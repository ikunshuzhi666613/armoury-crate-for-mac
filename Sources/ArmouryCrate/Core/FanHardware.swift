import Foundation

struct ACPIFanReading: Equatable {
    let cpu: Double
    let gpu: Double
    let mid: Double

    var speeds: [Double] { [cpu, gpu, mid] }
}

/// Talks to the setuid ACPI fan helper. The helper was needed because this
/// spoofed Mac exposes FNum=0 while the real G614JV has three EC fans (CFAN,
/// GFAN and SFAN) reachable through the WMNB mailbox.
enum FanHardware {
    static let helperPath = "/usr/local/libexec/armouryfan"

    static var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: helperPath)
    }

    static func readStatus() -> ACPIFanReading? {
        guard let reply = run(["status"]),
              let ok = reply["ok"] as? Bool, ok,
              let cpu = (reply["cpu"] as? NSNumber)?.doubleValue,
              let gpu = (reply["gpu"] as? NSNumber)?.doubleValue,
              let mid = (reply["mid"] as? NSNumber)?.doubleValue else { return nil }
        return ACPIFanReading(cpu: cpu, gpu: gpu, mid: mid)
    }

    @discardableResult
    static func set(percent: Int) -> Bool {
        let clamped = max(0, min(100, percent))
        guard let reply = run(["set", String(clamped)]),
              let ok = reply["ok"] as? Bool else { return false }
        return ok
    }

    @discardableResult
    static func restoreAuto() -> Bool {
        guard let reply = run(["auto"]),
              let ok = reply["ok"] as? Bool else { return false }
        return ok
    }

    private static func run(_ arguments: [String]) -> [String: Any]? {
        guard isInstalled else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: helperPath)
        process.arguments = arguments
        let pipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errorPipe
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        _ = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }
}
