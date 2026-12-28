import Foundation
import SwiftUI
import AppKit

enum AppPage: String, CaseIterable, Identifiable {
    case dashboard
    case monitor
    case systemSettings
    case peripheralDetail
    case performance
    case fans
    case rog
    case animeVision
    case library
    case processes
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .monitor: return "Devices"
        case .systemSettings: return "System Settings"
        case .peripheralDetail: return "Peripheral Settings"
        case .performance: return "Scenario Profiles"
        case .fans: return "Fan Xpert"
        case .rog: return L("灯效 & Aura Sync")
        case .animeVision: return "AniMe Vision"
        case .library: return "Game Library"
        case .processes: return "Process Manager"
        case .settings: return "Settings"
        }
    }

    var chineseTitle: String {
        switch self {
        case .dashboard: return L("首页")
        case .monitor: return L("设备")
        case .systemSettings: return L("系统设置")
        case .peripheralDetail: return L("设备设置")
        case .performance: return L("情境设置档")
        case .fans: return L("风扇控制")
        case .rog: return L("灯效 & Aura Sync")
        case .animeVision: return "AniMe Vision"
        case .library: return L("游戏库")
        case .processes: return L("进程")
        case .settings: return L("设置")
        }
    }

    var subtitle: String {
        switch self {
        case .dashboard: return "HOME · COMMAND CENTER"
        case .monitor: return "SYSTEM TELEMETRY"
        case .systemSettings: return "DEVICE SETUP"
        case .peripheralDetail: return "PERIPHERAL SETTINGS"
        case .performance: return "PERFORMANCE"
        case .fans: return "THERMAL"
        case .rog: return "ROG PERIPHERALS"
        case .animeVision: return "ANIME MATRIX"
        case .library: return "GAME LIBRARY"
        case .processes: return "PROCESS WATCH"
        case .settings: return "PREFERENCES"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2.fill"
        case .monitor: return "waveform.path.ecg"
        case .systemSettings: return "slider.horizontal.3"
        case .peripheralDetail: return "keyboard"
        case .performance: return "speedometer"
        case .fans: return "fanblades.fill"
        case .rog: return "lightbulb.fill"
        case .animeVision: return "rectangle.inset.filled.and.person.filled"
        case .library: return "gamecontroller.fill"
        case .processes: return "list.bullet.rectangle.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var group: String {
        switch self {
        case .dashboard, .monitor, .systemSettings, .peripheralDetail: return L("系统")
        case .performance, .fans, .rog, .animeVision: return L("控制")
        case .library, .processes: return L("应用")
        case .settings: return L("其他")
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    static var defaultDeviceDisplayName: String { L("ROG 枪神 7") }
    @Published var page: AppPage = .dashboard
    @Published var isSidebarCollapsed: Bool = false {
        didSet { UserDefaults.standard.set(isSidebarCollapsed, forKey: "sidebarCollapsed") }
    }
    @Published var launchPage: AppPage = .dashboard {
        didSet { UserDefaults.standard.set(launchPage.rawValue, forKey: "launchPage") }
    }
    @Published var peripheralDetailID: String?
    @Published var accentTheme: AccentTheme {
        didSet { UserDefaults.standard.set(accentTheme.rawValue, forKey: "accentTheme") }
    }
    @Published var appearanceMode: AppAppearance = .dark {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: "appearanceMode") }
    }
    @Published var language: AppLanguage = .zhHans {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "appLanguage")
            Localization.shared.language = language
        }
    }
    @Published var customAccentColor: Color = Color(hex: AccentTheme.defaultCustomAccentHex) {
        didSet { AccentTheme.storeCustomAccent(customAccentColor) }
    }
    @Published var refreshInterval: Double {
        didSet {
            UserDefaults.standard.set(refreshInterval, forKey: "refreshInterval")
            monitor.setInterval(refreshInterval)
        }
    }
    @Published var showMenuBar: Bool {
        didSet { UserDefaults.standard.set(showMenuBar, forKey: "showMenuBar") }
    }
    @Published var launchAtLogin: Bool = false
    @Published var settingsError: String?
    /// A user-picked image shown behind all pages. The file is copied into
    /// Application Support so moving the original afterwards does not break it.
    @Published private(set) var customBackgroundImage: NSImage?
    @Published private(set) var customBackgroundImageName: String?

    let monitor: MonitorEngine
    let performance: PerformanceController
    let library: AppLibrary
    let processes: ProcessStore
    let peripherals: ROGPeripheralManager
    let fans: FanController
    let hotkeys: MacroHotkeyController

    private let defaults = UserDefaults.standard
    private static let customBackgroundPathKey = "customBackgroundImagePath"
    private static let customBackgroundNameKey = "customBackgroundImageName"
    private static let customBackgroundPrefix = "custom-background-"

    private static var customBackgroundDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("ArmouryCrate", isDirectory: true)
    }

    init() {
        let defaults = UserDefaults.standard
        isSidebarCollapsed = defaults.bool(forKey: "sidebarCollapsed")
        let savedLaunch = AppPage(rawValue: defaults.string(forKey: "launchPage") ?? "") ?? .dashboard
        launchPage = savedLaunch
        page = savedLaunch
        accentTheme = AccentTheme(rawValue: defaults.string(forKey: "accentTheme") ?? "") ?? .crimson
        appearanceMode = AppAppearance(rawValue: defaults.string(forKey: "appearanceMode") ?? "") ?? .dark
        let savedLanguage = AppLanguage(rawValue: defaults.string(forKey: "appLanguage") ?? "") ?? .zhHans
        language = savedLanguage
        Localization.shared.language = savedLanguage
        if let text = defaults.string(forKey: AccentTheme.customAccentDefaultsKey),
           let hex = UInt32(text, radix: 16) {
            customAccentColor = Color(hex: hex)
        }
        let storedInterval = defaults.double(forKey: "refreshInterval")
        refreshInterval = storedInterval > 0 ? storedInterval : 1.0
        showMenuBar = defaults.object(forKey: "showMenuBar") as? Bool ?? true
        launchAtLogin = LoginItemManager.isEnabled
        if let path = defaults.string(forKey: Self.customBackgroundPathKey),
           let image = NSImage(contentsOfFile: path), image.isValid {
            customBackgroundImage = image
            customBackgroundImageName = defaults.string(forKey: Self.customBackgroundNameKey)
                ?? URL(fileURLWithPath: path).lastPathComponent
        }

        monitor = MonitorEngine()
        performance = PerformanceController()
        library = AppLibrary()
        processes = ProcessStore()
        peripherals = ROGPeripheralManager()
        fans = FanController(smc: monitor.smc)
        hotkeys = MacroHotkeyController()
        performance.fanModeHandler = { [fans] mode in
            switch mode {
            case .mac: fans.restoreAuto()
            case .silent: fans.applyPreset(0)
            case .balanced: fans.restoreAuto()
            case .turbo: fans.applyPreset(40)
            case .manual: fans.applyManual()
            }
        }
        hotkeys.onOpenPage = { [weak self] page in
            guard let self else { return }
            self.navigate(to: page)
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
        }
        hotkeys.onCyclePerformance = { [weak self] in
            guard let self else { return }
            let modes = PerformanceMode.allCases
            guard let index = modes.firstIndex(of: self.performance.appliedMode) else {
                self.performance.request(.mac)
                return
            }
            self.performance.request(modes[(index + 1) % modes.count])
        }
        if !CommandLine.arguments.contains("--no-hotkeys") { hotkeys.start() }

        monitor.setInterval(refreshInterval)

        // Debug / documentation helper: `--page monitor` opens a given page at launch.
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--page"), index + 1 < arguments.count,
           let requested = AppPage(rawValue: arguments[index + 1]) {
            page = requested
        }
    }

    func navigate(to page: AppPage) {
        withAnimation(.easeInOut(duration: 0.18)) {
            self.page = page
        }
    }

    func openPeripheralDetail(_ device: ROGDevice) {
        peripheralDetailID = device.id
        navigate(to: .peripheralDetail)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        settingsError = nil
        if enabled {
            if let error = LoginItemManager.enable() {
                settingsError = error
                launchAtLogin = LoginItemManager.isEnabled
                return
            }
            launchAtLogin = true
        } else {
            if let error = LoginItemManager.disable() {
                settingsError = error
                launchAtLogin = LoginItemManager.isEnabled
                return
            }
            launchAtLogin = false
        }
    }

    func toggleSampling() {
        monitor.isPaused.toggle()
    }

    /// Copy a chosen image into Application Support and make it the active
    /// background. Returns a user-facing error string instead of throwing.
    @discardableResult
    func setCustomBackgroundImage(from url: URL) -> String? {
        guard let data = try? Data(contentsOf: url), let image = NSImage(data: data), image.isValid else {
            return L("无法读取图片：请选择 PNG、JPEG、HEIC 或 TIFF 图片。")
        }
        let fm = FileManager.default
        let directory = Self.customBackgroundDirectory
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let ext = url.pathExtension.isEmpty ? "image" : url.pathExtension.lowercased()
            let destination = directory.appendingPathComponent("custom-background-\(UUID().uuidString.prefix(8)).\(ext)")
            try data.write(to: destination, options: .atomic)
            // Remove older copies only after the new image was written successfully.
            if let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                for file in files where file.lastPathComponent.hasPrefix(Self.customBackgroundPrefix) && file != destination {
                    try? fm.removeItem(at: file)
                }
            }
            customBackgroundImage = image
            customBackgroundImageName = url.lastPathComponent
            defaults.set(destination.path, forKey: Self.customBackgroundPathKey)
            defaults.set(url.lastPathComponent, forKey: Self.customBackgroundNameKey)
            return nil
        } catch {
            return L("保存背景图片失败：\(error.localizedDescription)")
        }
    }

    func clearCustomBackgroundImage() {
        customBackgroundImage = nil
        customBackgroundImageName = nil
        defaults.removeObject(forKey: Self.customBackgroundPathKey)
        defaults.removeObject(forKey: Self.customBackgroundNameKey)
        let fm = FileManager.default
        if let files = try? fm.contentsOfDirectory(at: Self.customBackgroundDirectory, includingPropertiesForKeys: nil) {
            for file in files where file.lastPathComponent.hasPrefix(Self.customBackgroundPrefix) {
                try? fm.removeItem(at: file)
            }
        }
    }

    func resetPreferences() {
        clearCustomBackgroundImage()
        accentTheme = .crimson
        appearanceMode = .dark
        language = .zhHans
        customAccentColor = Color(hex: AccentTheme.defaultCustomAccentHex)
        launchPage = .dashboard
        refreshInterval = 1.0
        showMenuBar = true
        performance.keepAwakeInTurbo = true
        settingsError = nil
    }
}
