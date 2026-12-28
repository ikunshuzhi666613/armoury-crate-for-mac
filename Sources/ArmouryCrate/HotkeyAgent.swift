import Foundation
import AppKit

/// Entry point for the lightweight background M5 listener (`--hotkey-agent`).
/// It is launched at login by a user LaunchAgent, not as a second visible app,
/// so it shares the app's TCC identity and can receive N-KEY input monitoring.
enum HotkeyAgent {
    static func run() -> Never {
        let controller = MacroHotkeyController(agentMode: true)
        controller.onOpenPage = { _ in
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL,
                                               configuration: config,
                                               completionHandler: nil)
        }
        controller.start()
        RunLoop.main.run()
        exit(1)
    }
}

/// Installs/refreshes a per-user LaunchAgent for the background M5 listener.
/// Every app launch rewrites the agent path and reloads the job if needed.
enum HotkeyAgentManager {
    static let label = "com.armourycrate.mac.hotkeyagent"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static func ensureInstalled() {
        guard Bundle.main.bundleURL.pathExtension == "app",
              let executable = Bundle.main.executablePath else { return }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable, "--hotkey-agent"],
            "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false],
            "ProcessType": "Background",
            "LimitLoadToSessionType": "Aqua",
        ]
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            let directory = plistURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if (try? Data(contentsOf: plistURL)) != data {
                try data.write(to: plistURL, options: .atomic)
            }
        } catch {
            return
        }
        let domain = "gui/\(getuid())"
        _ = PerformanceController.runProcess("/bin/launchctl", ["bootout", "\(domain)/\(label)"])
        _ = PerformanceController.runProcess("/bin/launchctl", ["bootstrap", domain, plistURL.path])
    }
}

@main
enum ArmouryCrateLauncher {
    static func main() {
        if CommandLine.arguments.contains("--hotkey-agent") {
            HotkeyAgent.run()
        }
        ArmouryCrateApp.main()
    }
}
