import Foundation

enum LoginItemManager {
    static let label = "com.armourycrate.mac.login"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    /// Writes a per-user LaunchAgent and bootstraps it. Returns an error message on failure.
    static func enable() -> String? {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            return L("登录时启动需要从打包后的 .app 运行。")
        }
        let executable = Bundle.main.executablePath ?? CommandLine.arguments[0]
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua",
        ]
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            let directory = plistURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: plistURL, options: .atomic)
        } catch {
            return L("无法写入 LaunchAgent：\(error.localizedDescription)")
        }

        let domain = "gui/\(getuid())"
        _ = PerformanceController.runProcess("/bin/launchctl", ["bootout", "\(domain)/\(label)"])
        let result = PerformanceController.runProcess("/bin/launchctl", ["bootstrap", domain, plistURL.path])
        if result.status != 0 {
            // The plist stays in place: it will load on next login even if bootstrap was refused.
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return L("已写入 LaunchAgent，但立即加载失败：\(detail.isEmpty ? L("退出码 \(result.status)") : detail)")
        }
        return nil
    }

    static func disable() -> String? {
        _ = PerformanceController.runProcess("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
        do {
            if FileManager.default.fileExists(atPath: plistURL.path) {
                try FileManager.default.removeItem(at: plistURL)
            }
            return nil
        } catch {
            return L("无法移除 LaunchAgent：\(error.localizedDescription)")
        }
    }
}
