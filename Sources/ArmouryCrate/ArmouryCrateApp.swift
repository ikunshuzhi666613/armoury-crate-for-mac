import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: "ApplePersistenceIgnoreState")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // A screenshot run (or closing the main window) can leave a "no window" state
    // that SwiftUI would restore on the next Dock click. The app has exactly one
    // window, so disable state restoration and always open it fresh.
    func applicationShouldSaveSecureApplicationState(_ app: NSApplication) -> Bool { false }
    func applicationShouldRestoreSecureApplicationState(_ app: NSApplication) -> Bool { false }
}

struct ArmouryCrateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var app = AppState()

    init() {
        // SwiftUI's window restoration can remember a closed/no-window state from
        // screenshot runs, leaving the single window invisible on the next launch.
        UserDefaults.standard.set(true, forKey: "ApplePersistenceIgnoreState")
        if CommandLine.arguments.contains("--selftest") {
            SelfTest.run()
            exit(0)
        }
        if !CommandLine.arguments.contains("--hotkey-agent") {
            HotkeyAgentManager.ensureInstalled()
        }
    }

    /// MenuBarExtra(isInserted:) may write its current value back into the binding on
    /// every scene update. Filtering out no-op writes avoids a SwiftUI update loop.
    private var menuBarInsertionBinding: Binding<Bool> {
        Binding(
            get: { app.showMenuBar },
            set: { newValue in
                if app.showMenuBar != newValue { app.showMenuBar = newValue }
            }
        )
    }

    var body: some Scene {
        Window("Armoury Crate", id: "main") {
            RootView()
                .environmentObject(app)
                .environmentObject(app.monitor)
                .environmentObject(app.performance)
                .environmentObject(app.library)
                .environmentObject(app.processes)
                .environmentObject(app.peripherals)
                .environmentObject(app.fans)
                .environmentObject(app.hotkeys)
                .environment(\.accent, app.accentTheme)
                .preferredColorScheme(app.appearanceMode.colorScheme)
                .environment(\.locale, app.language.locale)
                .frame(minWidth: 1120, minHeight: 730)
                .background(WindowConfigurator(appearance: app.appearanceMode))
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 820)

        MenuBarExtra(isInserted: menuBarInsertionBinding) {
            MenuBarContent()
                .environmentObject(app)
                .environmentObject(app.monitor)
                .environmentObject(app.performance)
                .environmentObject(app.hotkeys)
        } label: {
            MenuBarLabel()
                .environmentObject(app.monitor)
        }
        .menuBarExtraStyle(.menu)
    }
}

/// Configures the hosting NSWindow for a borderless-feeling dark workstation look.
struct WindowConfigurator: NSViewRepresentable {
    let appearance: AppAppearance

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in apply(to: view) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { [weak nsView] in apply(to: nsView) }
    }

    private func apply(to view: NSView?) {
        guard let window = view?.window else { return }
        window.isMovableByWindowBackground = true
        window.titlebarAppearsTransparent = true
        window.appearance = appearance.windowAppearance
        window.backgroundColor = NSColor(name: nil) { current in
            let isDark = current.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: 0x07090D) : NSColor(hex: 0xF2F2EE)
        }
        window.isOpaque = true
    }
}

struct MenuBarLabel: View {
    @EnvironmentObject var monitor: MonitorEngine

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "cpu")
            Text(Fmt.percent(monitor.snapshot.cpu.total))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
        }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var monitor: MonitorEngine
    @EnvironmentObject var performance: PerformanceController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(L("CPU \(Fmt.percent(monitor.snapshot.cpu.total)) · 内存 \(Fmt.percent(monitor.snapshot.memoryFraction))"))

        Divider()

        ForEach(PerformanceMode.allCases) { mode in
            Button {
                performance.request(mode)
            } label: {
                if performance.appliedMode == mode {
                    Text(L("● \(mode.title)模式"))
                } else {
                    Text(mode.title + L("模式"))
                }
            }
        }

        Divider()

        Button(L("打开 Armoury Crate")) {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button(L("退出")) {
            NSApp.terminate(nil)
        }
    }
}
