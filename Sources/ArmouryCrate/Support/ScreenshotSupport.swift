import AppKit

/// Self-screenshot helper used for UI verification and documentation:
/// `ArmouryCrate --screenshot /tmp/shot.png --page dashboard --screenshot-delay 5 --quit-after-shot`
enum ScreenshotSupport {
    static func requestedPath() -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--screenshot"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    static func requestedDelay() -> Double {
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--screenshot-delay"), index + 1 < arguments.count,
           let value = Double(arguments[index + 1]) {
            return max(0.2, value)
        }
        return 4.0
    }

    static func shouldQuitAfterShot() -> Bool {
        CommandLine.arguments.contains("--quit-after-shot")
    }

    @MainActor
    static func runIfRequested() async {
        guard let path = requestedPath() else { return }
        let delay = requestedDelay()
        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        await MainActor.run {
            capture(to: path)
        }
        if shouldQuitAfterShot() {
            try? await Task.sleep(nanoseconds: 300_000_000)
            exit(0)
        }
    }

    @MainActor
    static func capture(to path: String) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil && $0.frame.width > 500 }),
              let view = window.contentView else {
            FileHandle.standardError.write(Data("screenshot: no main window\n".utf8))
            return
        }
        view.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else {
            FileHandle.standardError.write(Data("screenshot: no bitmap rep\n".utf8))
            return
        }
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("screenshot: png encode failed\n".utf8))
            return
        }
        do {
            let url = URL(fileURLWithPath: path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
            FileHandle.standardError.write(Data("screenshot: wrote \(path) \(Int(rep.pixelsWide))x\(Int(rep.pixelsHigh))\n".utf8))
        } catch {
            FileHandle.standardError.write(Data("screenshot: write failed \(error)\n".utf8))
        }
    }
}
