import Foundation
import Darwin
import IOKit
import IOKit.ps

// MARK: - Value types

struct BatteryInfo: Equatable {
    var percent: Double = 0
    var isCharging: Bool = false
    var isPluggedIn: Bool = false
    var fullyCharged: Bool = false
    var minutesRemaining: Int?
    var cycleCount: Int?
    var health: Double?
    var temperatureC: Double?
    var designCapacityMah: Int?
    var fullCapacityMah: Int?
    var voltage: Double?
    var amperage: Double?
}

struct GPUInfo: Equatable {
    var name: String = "GPU"
    var utilization: Double?      // 0...1
    var memoryUtilization: Double? // 0...1
    var temperatureC: Double?
}

struct SensorSnapshot: Equatable {
    var available: Bool = false
    var cpuTemperature: Double?
    var hottest: Double?
    var coreTemperatures: [Double] = []
    var fanSpeeds: [Double] = []
    var fanCount: Int = 0
    var temperatureKeys: [(String, Double)] = []

    static func == (lhs: SensorSnapshot, rhs: SensorSnapshot) -> Bool {
        lhs.available == rhs.available &&
        lhs.cpuTemperature == rhs.cpuTemperature &&
        lhs.hottest == rhs.hottest &&
        lhs.coreTemperatures == rhs.coreTemperatures &&
        lhs.fanSpeeds == rhs.fanSpeeds &&
        lhs.fanCount == rhs.fanCount &&
        lhs.temperatureKeys.map(\.0) == rhs.temperatureKeys.map(\.0) &&
        lhs.temperatureKeys.map(\.1) == rhs.temperatureKeys.map(\.1)
    }
}

struct CPUSample: Equatable {
    var total: Double = 0
    var user: Double = 0
    var system: Double = 0
    var perCore: [Double] = []
}

struct NetworkSample: Equatable {
    var rxRate: Double = 0
    var txRate: Double = 0
    var rxTotal: UInt64 = 0
    var txTotal: UInt64 = 0
}

struct MemorySample: Equatable {
    var used: UInt64 = 0
    var total: UInt64 = 0
    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var cached: UInt64 = 0
    var swapUsed: UInt64 = 0
    var swapTotal: UInt64 = 0
}

struct DiskSample: Equatable {
    var used: UInt64 = 0
    var total: UInt64 = 0
}

// MARK: - CPU

final class CPUSampler {
    private struct Ticks {
        var user: UInt64
        var system: UInt64
        var idle: UInt64
        var nice: UInt64
        var total: UInt64 { user + system + idle + nice }
        var busy: UInt64 { user + system + nice }
    }

    private var previous: [Ticks]?

    func sample() -> CPUSample {
        guard let current = read() else { return CPUSample() }
        defer { previous = current }
        guard let previous, previous.count == current.count else { return CPUSample() }

        var perCore: [Double] = []
        var sumBusy: UInt64 = 0
        var sumTotal: UInt64 = 0
        var sumUser: UInt64 = 0
        var sumSystem: UInt64 = 0
        var sumIdle: UInt64 = 0

        for (old, new) in zip(previous, current) {
            let totalDelta = new.total >= old.total ? new.total - old.total : 0
            let busyDelta = new.busy >= old.busy ? new.busy - old.busy : 0
            let idleDelta = new.idle >= old.idle ? new.idle - old.idle : 0
            perCore.append(totalDelta > 0 ? Double(busyDelta) / Double(totalDelta) : 0)

            sumBusy &+= busyDelta
            sumTotal &+= totalDelta
            sumUser &+= new.user >= old.user ? new.user - old.user : 0
            sumSystem &+= new.system >= old.system ? new.system - old.system : 0
            sumIdle &+= idleDelta
        }

        let total = sumTotal > 0 ? Double(sumBusy) / Double(sumTotal) : 0
        let active = sumUser + sumSystem + sumIdle // nice omitted on purpose is negligible
        var userPct = active > 0 ? Double(sumUser) / Double(active) : 0
        var systemPct = active > 0 ? Double(sumSystem) / Double(active) : 0
        // Normalise user+system to the total CPU usage.
        if userPct + systemPct > 0 && total > 0 {
            let scale = total / (userPct + systemPct)
            userPct *= scale
            systemPct *= scale
        }
        return CPUSample(total: total, user: userPct, system: systemPct, perCore: perCore)
    }

    private func read() -> [Ticks]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { return nil }
        defer {
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), size)
        }
        var ticks: [Ticks] = []
        ticks.reserveCapacity(Int(cpuCount))
        let stride = 4 // CPU_STATE_MAX
        for i in 0..<Int(cpuCount) {
            let base = i * stride
            let user = UInt64(UInt32(bitPattern: info[base + 0]))
            let system = UInt64(UInt32(bitPattern: info[base + 1]))
            let idle = UInt64(UInt32(bitPattern: info[base + 2]))
            let nice = UInt64(UInt32(bitPattern: info[base + 3]))
            ticks.append(Ticks(user: user, system: system, idle: idle, nice: nice))
        }
        return ticks
    }
}

// MARK: - Memory & Disk

enum MemorySampler {
    static func sample() -> MemorySample {
        var sample = MemorySample()
        sample.total = ProcessInfo.processInfo.physicalMemory
        let pageSize = UInt64(getpagesize())
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        if result == KERN_SUCCESS {
            let active = UInt64(stats.active_count) * pageSize
            let wired = UInt64(stats.wire_count) * pageSize
            let compressed = UInt64(stats.compressor_page_count) * pageSize
            let inactive = UInt64(stats.inactive_count) * pageSize
            let speculative = UInt64(stats.speculative_count) * pageSize
            let purgeable = UInt64(stats.purgeable_count) * pageSize
            sample.compressed = compressed
            sample.wired = wired
            sample.cached = inactive + speculative + purgeable
            sample.used = min(sample.total, active + wired + compressed)
            sample.app = active > purgeable ? active - purgeable : active
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            sample.swapTotal = UInt64(swap.xsu_total)
            sample.swapUsed = UInt64(swap.xsu_used)
        }
        return sample
    }
}

enum DiskSampler {
    static func sample() -> DiskSample {
        var sample = DiskSample()
        guard let attrs = try? FileManager.default.attributesOfFileSystem(forPath: "/") else { return sample }
        if let total = attrs[.systemSize] as? NSNumber { sample.total = total.uint64Value }
        if let free = attrs[.systemFreeSize] as? NSNumber { sample.used = sample.total > free.uint64Value ? sample.total - free.uint64Value : 0 }
        return sample
    }
}

// MARK: - Network

final class NetworkSampler {
    private var previous: (rx: UInt64, tx: UInt64, time: TimeInterval)?

    func sample() -> NetworkSample {
        let counters = Self.counters()
        let now = ProcessInfo.processInfo.systemUptime
        var sample = NetworkSample()
        sample.rxTotal = counters.rx
        sample.txTotal = counters.tx
        if let previous {
            let dt = now - previous.time
            if dt > 0.05 {
                func rate(_ current: UInt64, _ before: UInt64) -> Double {
                    current >= before ? Double(current - before) / dt : 0
                }
                sample.rxRate = rate(counters.rx, previous.rx)
                sample.txRate = rate(counters.tx, previous.tx)
            }
        }
        previous = (counters.rx, counters.tx, now)
        return sample
    }

    static func counters() -> (rx: UInt64, tx: UInt64) {
        var addressList: UnsafeMutablePointer<ifaddrs>?
        var rx: UInt64 = 0
        var tx: UInt64 = 0
        guard getifaddrs(&addressList) == 0, let first = addressList else { return (0, 0) }
        defer { freeifaddrs(addressList) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            let flags = Int32(entry.pointee.ifa_flags)
            if (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0,
               let addr = entry.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
               let data = entry.pointee.ifa_data {
                let name = String(cString: entry.pointee.ifa_name)
                let skipped = ["awdl", "llw", "utun", "bridge", "ap1", "anpi", "gif", "stf"]
                if !skipped.contains(where: { name.hasPrefix($0) }) {
                    let ifdata = data.assumingMemoryBound(to: if_data.self).pointee
                    rx &+= UInt64(ifdata.ifi_ibytes)
                    tx &+= UInt64(ifdata.ifi_obytes)
                }
            }
            cursor = entry.pointee.ifa_next
        }
        return (rx, tx)
    }
}

// MARK: - Battery

enum BatterySampler {
    static func sample() -> BatteryInfo? {
        guard let infoRef = IOPSCopyPowerSourcesInfo() else { return nil }
        let info = infoRef.takeRetainedValue()
        guard let listRef = IOPSCopyPowerSourcesList(info) else { return nil }
        let list = listRef.takeRetainedValue() as [CFTypeRef]

        for item in list {
            guard let descRef = IOPSGetPowerSourceDescription(info, item) else { continue }
            guard let desc = descRef.takeUnretainedValue() as? [String: Any] else { continue }
            guard let isPresent = desc["Is Present"] as? Bool, isPresent else { continue }

            var battery = BatteryInfo()
            let current = desc["Current Capacity"] as? Int ?? 0
            let maximum = desc["Max Capacity"] as? Int ?? 100
            battery.percent = maximum > 0 ? min(100, Double(current) / Double(maximum) * 100) : 0
            battery.isCharging = desc["Is Charging"] as? Bool ?? false
            battery.fullyCharged = desc["Is Charged"] as? Bool ?? false
            let state = desc["Power Source State"] as? String ?? ""
            battery.isPluggedIn = (state == "AC Power")
            if battery.isCharging {
                let t = desc["Time to Full Charge"] as? Int ?? 0
                if t > 0, t != 65535 { battery.minutesRemaining = t }
            } else if !battery.fullyCharged {
                let t = desc["Time to Empty"] as? Int ?? 0
                if t > 0, t != 65535 { battery.minutesRemaining = t }
            }
            battery.voltage = (desc["Voltage"] as? Int).map { Double($0) / 1000.0 }
            battery.amperage = (desc["Current"] as? Int).map { Double($0) / 1000.0 }

            if let reg = registryProperties() {
                battery.cycleCount = reg["CycleCount"] as? Int
                let design = reg["DesignCapacity"] as? Int
                let full = reg["MaxCapacity"] as? Int
                battery.designCapacityMah = design
                battery.fullCapacityMah = full
                if let design, design > 0, let full { battery.health = Double(full) / Double(design) }
                if let temp = reg["Temperature"] as? Int, temp > 0 {
                    battery.temperatureC = Double(temp) / 10.0 - 273.15
                }
            }
            return battery
        }
        return nil
    }

    private static func registryProperties() -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var propertiesRef: Unmanaged<CFMutableDictionary>?
        let result = IORegistryEntryCreateCFProperties(service, &propertiesRef, kCFAllocatorDefault, 0)
        guard result == KERN_SUCCESS, let propertiesRef else { return nil }
        return propertiesRef.takeRetainedValue() as? [String: Any]
    }
}

// MARK: - GPU

final class GPUSampler {
    /// The IOPCIDevice "model" property gives the marketing GPU name instantly
    /// (system_profiler takes several seconds on some machines).
    static func registryName() -> String? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOPCIDevice"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var fallback: String?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let property = IORegistryEntryCreateCFProperty(service, "model" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else { continue }
            var name: String?
            if let data = property as? Data {
                name = String(data: data, encoding: .utf8)
            } else if let string = property as? String {
                name = string
            }
            guard var cleaned = name?.trimmingCharacters(in: CharacterSet(charactersIn: "\0 \n\t")) else { continue }
            while cleaned.hasSuffix("\0") || cleaned.hasSuffix(" ") { cleaned.removeLast() }
            guard !cleaned.isEmpty else { continue }
            let lowered = cleaned.lowercased()
            if lowered.contains("geforce") || lowered.contains("radeon") || lowered.contains("apple") || lowered.contains("intel") {
                return cleaned
            }
            if fallback == nil { fallback = cleaned }
        }
        return fallback
    }

    func sample(name: String) -> GPUInfo? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var best: GPUInfo?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var propertiesRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propertiesRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let propertiesRef,
                  let properties = propertiesRef.takeRetainedValue() as? [String: Any],
                  let stats = properties["PerformanceStatistics"] as? [String: Any] else { continue }

            var info = GPUInfo(name: name)
            if let value = Self.number(stats["Device Utilization %"]) {
                info.utilization = min(1, max(0, value / 100.0))
            } else if let value = Self.number(stats["GPU Core Utilization %"]) {
                info.utilization = min(1, max(0, value / 100.0))
            }
            if let value = Self.number(stats["GPU Memory Utilization %"]) {
                info.memoryUtilization = min(1, max(0, value / 100.0))
            }
            if let value = Self.number(stats["Temperature(C)"]) {
                info.temperatureC = value
            }
            if info.utilization != nil { best = info }
            if best == nil { best = info }
        }
        return best
    }

    private static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        return nil
    }
}

// MARK: - Static system information

struct StaticSystemInfo {
    let model: String
    let cpuName: String
    let physicalCores: Int
    let logicalCores: Int
    let memoryBytes: UInt64
    let osVersion: String
    let kernelVersion: String
    let hostName: String

    static func load() -> StaticSystemInfo {
        let model = sysctlString("hw.model") ?? "Mac"
        let cpu = sysctlString("machdep.cpu.brand_string") ?? sysctlString("hw.model") ?? "Apple Silicon"
        let physical = sysctlInt("hw.physicalcpu") ?? ProcessInfo.processInfo.processorCount
        let logical = sysctlInt("hw.logicalcpu") ?? ProcessInfo.processInfo.processorCount
        var uts = utsname()
        uname(&uts)
        let kernel = withUnsafePointer(to: &uts.release) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) }
        }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osString = "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        return StaticSystemInfo(
            model: model,
            cpuName: cpu.trimmingCharacters(in: .whitespacesAndNewlines),
            physicalCores: max(1, physical),
            logicalCores: max(1, logical),
            memoryBytes: ProcessInfo.processInfo.physicalMemory,
            osVersion: osString,
            kernelVersion: kernel,
            hostName: ProcessInfo.processInfo.hostName
        )
    }

    static func sysctlInt(_ name: String) -> Int? {
        var value: Int64 = 0
        var size = MemoryLayout<Int64>.size
        if sysctlbyname(name, &value, &size, nil, 0) == 0 { return Int(value) }
        var value32: Int32 = 0
        var size32 = MemoryLayout<Int32>.size
        if sysctlbyname(name, &value32, &size32, nil, 0) == 0 { return Int(value32) }
        return nil
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        if let zero = buffer.firstIndex(of: 0) { buffer = Array(buffer[..<zero]) }
        return String(bytes: buffer, encoding: .utf8)
    }
}

// MARK: - Formatting helpers

enum Fmt {
    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .memory
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        f.isAdaptive = true
        f.includesUnit = true
        f.includesCount = true
        return f
    }()

    static func bytes(_ value: UInt64) -> String {
        byteFormatter.string(fromByteCount: Int64(clamping: value))
    }

    static func bytes(_ value: Double) -> String {
        byteFormatter.string(fromByteCount: Int64(value))
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond < 1024 { return String(format: "%.0f B/s", bytesPerSecond) }
        if bytesPerSecond < 1024 * 1024 { return String(format: "%.1f KB/s", bytesPerSecond / 1024) }
        return String(format: "%.1f MB/s", bytesPerSecond / 1024 / 1024)
    }

    static func percent(_ fraction: Double) -> String {
        String(format: "%.0f%%", min(100, max(0, fraction * 100)))
    }

    static func percent1(_ fraction: Double) -> String {
        String(format: "%.1f%%", min(100, max(0, fraction * 100)))
    }

    static func uptime(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let minutes = (total % 3600) / 60
        if days > 0 { return L("\(days)天 \(hours)小时") }
        if hours > 0 { return L("\(hours)小时 \(minutes)分钟") }
        return L("\(minutes)分钟")
    }

    static func duration(minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        return h > 0 ? L("\(h)小时\(m)分") : L("\(m)分钟")
    }

    static func temperature(_ value: Double?) -> String {
        guard let value else { return "--" }
        return String(format: "%.0f°C", value)
    }
}
