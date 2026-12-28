import Foundation

/// Installs the `armouryfan` setuid-root helper that ships inside the app bundle.
/// A one-time macOS administrator prompt is shown. The helper is copied to the
/// fixed path that FanHardware uses, with owner root and mode 4755.
enum FanHelperInstaller {
    static var bundledURL: URL? {
        Bundle.main.url(forResource: "armouryfan", withExtension: nil)
    }

    static var isAvailable: Bool {
        bundledURL != nil
    }

    /// True only when the helper on disk is byte-for-byte the bundled helper.
    /// A newer app version can therefore prompt to refresh an older helper.
    static var installedMatchesBundled: Bool {
        guard let bundled = bundledURL?.path else { return false }
        return FileManager.default.contentsEqual(atPath: bundled, andPath: FanHardware.helperPath)
    }

    /// Returns nil on success, otherwise a localized error message.
    static func installBundledHelper() -> String? {
        guard let source = bundledURL?.path, FileManager.default.isExecutableFile(atPath: source) else {
            return L("应用包内未找到随包风扇助手。")
        }
        let script = """
        on run argv
            do shell script "/bin/mkdir -p /usr/local/libexec && /usr/bin/install -o root -g wheel -m 4755 " & quoted form of (item 1 of argv) & " /usr/local/libexec/armouryfan && /usr/bin/xattr -d com.apple.quarantine /usr/local/libexec/armouryfan 2>/dev/null || true" with administrator privileges
        end run
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script, source]
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return L("安装风扇助手失败。") + " " + error.localizedDescription }
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        _ = outPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let detail = (String(data: errData, encoding: .utf8) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if detail.contains("-128") || detail.lowercased().contains("cancel") {
                return L("安装已取消。")
            }
            if detail.isEmpty { return L("安装风扇助手失败。") }
            return L("安装风扇助手失败。") + " " + String(detail.prefix(400))
        }
        guard FileManager.default.isExecutableFile(atPath: FanHardware.helperPath) else {
            return L("安装后未找到风扇助手。")
        }
        return nil
    }
}
