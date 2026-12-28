import Foundation
import CSMC

/// Reads temperatures and fans from the AppleSMC service, and (when the machine
/// exposes fan control keys) writes fan mode / target RPM.
final class SMCReader {
    private(set) var isAvailable = false
    private var temperatureKeys: [UInt32] = []
    private var fanActualKeys: [UInt32] = []
    private var fanModeKeys: [UInt32] = []
    private var fanTargetKeys: [UInt32] = []
    private var discovered = false

    /// Fan count reported by the "FNum" key (0 on machines without SMC fan access).
    private(set) var fanCount = 0
    /// Number of keys advertised by the SMC (useful for diagnostics).
    private(set) var totalKeyCount = 0
    /// True when we found writable target/mode keys for every reported fan.
    private(set) var canControlFans = false

    init() {
        isAvailable = smc_open() == 0
        if isAvailable { discover() }
    }

    deinit {
        if isAvailable { smc_close() }
    }

    // MARK: - Four-character codes

    static func fourCC(_ string: String) -> UInt32 {
        var value: UInt32 = 0
        for byte in string.utf8.prefix(4) {
            value = (value << 8) | UInt32(byte)
        }
        return value
    }

    static func string(_ value: UInt32) -> String {
        let bytes: [UInt8] = [
            UInt8((value >> 24) & 0xFF), UInt8((value >> 16) & 0xFF),
            UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF),
        ]
        return String(bytes: bytes, encoding: .ascii) ?? "????"
    }

    // MARK: - Discovery

    private func discover() {
        guard isAvailable, !discovered else { return }
        discovered = true
        let count = Int(smc_key_count())
        totalKeyCount = count
        for index in 0..<min(count, 4096) {
            let key = smc_key_at(UInt32(index))
            guard key != 0 else { continue }
            let name = Self.string(key)
            guard name.count == 4 else { continue }
            var data = [UInt8](repeating: 0, count: 32)
            var size: UInt32 = 0
            var type: UInt32 = 0
            let err = data.withUnsafeMutableBufferPointer { buffer in
                smc_read_key(key, buffer.baseAddress, &size, &type)
            }
            guard err == 0, size > 0, size <= 32 else { continue }
            let typeString = Self.string(type)

            if name.hasPrefix("T"), typeString == "sp78" {
                temperatureKeys.append(key)
            }

            if name == "FNum" {
                if let value = Self.decode(typeString, Array(data.prefix(Int(size)))) {
                    fanCount = max(0, Int(value))
                }
            } else if name.count == 4, name.hasPrefix("F"), name.hasSuffix("Ac") {
                fanActualKeys.append(key)
            } else if name.count == 4, name.hasPrefix("F"), name.hasSuffix("Md") {
                fanModeKeys.append(key)
            } else if name.count == 4, name.hasPrefix("F"), name.hasSuffix("Tg") {
                fanTargetKeys.append(key)
            }
        }
        fanActualKeys.sort { Self.string($0) < Self.string($1) }
        fanModeKeys.sort { Self.string($0) < Self.string($1) }
        fanTargetKeys.sort { Self.string($0) < Self.string($1) }
        fanCount = min(fanCount, fanActualKeys.count)
        canControlFans = fanCount > 0 && fanModeKeys.count >= fanCount && fanTargetKeys.count >= fanCount
    }

    // MARK: - Reading

    private func readValue(_ key: UInt32) -> (value: Double?, type: UInt32, size: UInt32)? {
        var data = [UInt8](repeating: 0, count: 32)
        var size: UInt32 = 0
        var type: UInt32 = 0
        let err = data.withUnsafeMutableBufferPointer { buffer in
            smc_read_key(key, buffer.baseAddress, &size, &type)
        }
        guard err == 0 else { return nil }
        let bytes = Array(data.prefix(Int(size)))
        return (Self.decode(Self.string(type), bytes), type, size)
    }

    func read() -> SensorSnapshot {
        guard isAvailable else { return SensorSnapshot() }
        var snapshot = SensorSnapshot(available: true)
        var temps: [(String, Double, UInt32)] = []

        for key in temperatureKeys {
            guard let reading = readValue(key), let value = reading.value else { continue }
            // Ignore unpopulated sensor slots (SMC reports 0 for these).
            guard value > 5, value < 125 else { continue }
            temps.append((Self.string(key), value, key))
        }

        // Per-core CPU temperatures are keys like TC0C, TC1C, ... TC9C.
        var cores: [(Int, Double)] = []
        for (name, value, _) in temps where name.hasPrefix("TC") && name.hasSuffix("C") {
            let middle = name.dropFirst(2).dropLast()
            if let index = Int(middle) { cores.append((index, value)) }
        }
        cores.sort { $0.0 < $1.0 }
        snapshot.coreTemperatures = cores.map(\.1)

        // The CPU package/proximity sensor: TC0P is the standard package key.
        if let package = temps.first(where: { $0.0 == "TC0P" })?.1 ?? temps.first(where: { $0.0 == "TC0D" })?.1 {
            snapshot.cpuTemperature = package
        } else {
            snapshot.cpuTemperature = cores.map(\.1).max()
        }
        snapshot.hottest = temps.map(\.1).max()
        snapshot.temperatureKeys = temps.map { ($0.0, $0.1) }.sorted { $0.0 < $1.0 }

        var fans: [Double] = []
        for key in fanActualKeys.prefix(max(0, fanCount)) {
            if let reading = readValue(key), let rpm = reading.value, rpm >= 0, rpm < 20000 {
                fans.append(rpm)
            }
        }
        snapshot.fanSpeeds = fans
        snapshot.fanCount = fanCount
        return snapshot
    }

    // MARK: - Fan control

    /// Put a fan into manual mode and set a target RPM.
    /// Returns a human-readable error on failure, or nil on success.
    func setFanTarget(index: Int, rpm: Int) -> String? {
        guard canControlFans, index >= 0, index < fanCount else {
            return L("未检测到可写的 SMC 风扇控制键（F\(index)Md / F\(index)Tg）")
        }
        let clamp = max(0, min(rpm, 7000))
        // FPE2 is unsigned 14.2 fixed point, big-endian.
        let encoded = UInt16(min(0xFFFF, clamp * 4))
        var targetBytes: [UInt8] = [UInt8(encoded >> 8), UInt8(encoded & 0xFF)]
        let targetKey = fanTargetKeys[index]
        let targetType = Self.fourCC("fpe2")
        let targetCode = targetBytes.withUnsafeMutableBufferPointer { buffer in
            smc_write_key(targetKey, buffer.baseAddress, 2, targetType)
        }
        if targetCode != 0 { return L("写入 \(Self.string(targetKey)) 失败（错误 \(targetCode)）") }

        var mode: UInt8 = 1
        let modeCode = withUnsafePointer(to: &mode) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: 1) { rebound in
                smc_write_key(fanModeKeys[index], rebound, 1, Self.fourCC("ui8 "))
            }
        }
        if modeCode != 0 { return L("写入 \(Self.string(fanModeKeys[index])) 失败（错误 \(modeCode)）") }
        return nil
    }

    /// Return a fan to automatic control.
    @discardableResult
    func setFanAuto(index: Int) -> String? {
        guard index >= 0, index < fanModeKeys.count else { return L("没有可用的风扇模式键") }
        var mode: UInt8 = 0
        let code = withUnsafePointer(to: &mode) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: 1) { rebound in
                smc_write_key(fanModeKeys[index], rebound, 1, Self.fourCC("ui8 "))
            }
        }
        return code == 0 ? nil : L("恢复自动模式失败（错误 \(code)）")
    }

    // MARK: - Key decoders

    static func decode(_ type: String, _ bytes: [UInt8]) -> Double? {
        func u16() -> UInt16? {
            guard bytes.count >= 2 else { return nil }
            return (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
        }
        switch type {
        case "sp78":
            guard let raw = u16() else { return nil }
            return Double(Int16(bitPattern: raw)) / 256.0
        case "sp96":
            guard let raw = u16() else { return nil }
            return Double(Int16(bitPattern: raw)) / 64.0
        case "fpe2":
            guard let raw = u16() else { return nil }
            return Double(raw) / 4.0
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
            return Double(Float(bitPattern: bits))
        case "ui8 ", "si8 ":
            guard let first = bytes.first else { return nil }
            return type == "si8 " ? Double(Int8(bitPattern: first)) : Double(first)
        case "ui16":
            guard let raw = u16() else { return nil }
            return Double(raw)
        case "si16":
            guard let raw = u16() else { return nil }
            return Double(Int16(bitPattern: raw))
        case "ui32", "si32":
            guard bytes.count >= 4 else { return nil }
            let raw = (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
            return type == "si32" ? Double(Int32(bitPattern: raw)) : Double(raw)
        default:
            return nil
        }
    }
}
