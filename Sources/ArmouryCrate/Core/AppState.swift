import Foundation
import SwiftUI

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
        case .rog: return "灯效 & Aura Sync"
        case .animeVision: return "AniMe Vision"
        case .library: return "Game Library"
        case .processes: return "Process Manager"
        case .settings: return "Settings"
        }
    }

    var chineseTitle: String {
        switch self {
        case .dashboard: return "首页"
        case .monitor: return "设备"
        case .systemSettings: return "系统设置"
        case .peripheralDetail: return "设备设置"
        case .performance: return "情境设置档"
        case .fans: return "风扇控制"
        case .rog: return "灯效 & Aura Sync"
        case .animeVision: return "AniMe Vision"
        case .library: return "游戏库"
        case .processes: return "进程"
        case .settings: return "设置"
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
        case .dashboard, .monitor, .systemSettings, .peripheralDetail: return "系统"
        case .performance, .fans, .rog, .animeVision: return "控制"
        case .library, .processes: return "应用"
        case .settings: return "其他"
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    static let defaultDeviceDisplayName = "ROG 枪神 7"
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

    let monitor: MonitorEngine
    let performance: PerformanceController
    let library: AppLibrary
    let processes: ProcessStore
    let peripherals: ROGPeripheralManager
    let fans: FanController

    private let defaults = UserDefaults.standard

    init() {
        let defaults = UserDefaults.standard
        isSidebarCollapsed = defaults.bool(forKey: "sidebarCollapsed")
        let savedLaunch = AppPage(rawValue: defaults.string(forKey: "launchPage") ?? "") ?? .dashboard
        launchPage = savedLaunch
        page = savedLaunch
        accentTheme = AccentTheme(rawValue: defaults.string(forKey: "accentTheme") ?? "") ?? .crimson
        appearanceMode = AppAppearance(rawValue: defaults.string(forKey: "appearanceMode") ?? "") ?? .dark
        let storedInterval = defaults.double(forKey: "refreshInterval")
        refreshInterval = storedInterval > 0 ? storedInterval : 1.0
        showMenuBar = defaults.object(forKey: "showMenuBar") as? Bool ?? true
        launchAtLogin = LoginItemManager.isEnabled

        monitor = MonitorEngine()
        performance = PerformanceController()
        library = AppLibrary()
        processes = ProcessStore()
        peripherals = ROGPeripheralManager()
        fans = FanController(smc: monitor.smc)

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

    func resetPreferences() {
        accentTheme = .crimson
        appearanceMode = .dark
        launchPage = .dashboard
        refreshInterval = 1.0
        showMenuBar = true
        performance.keepAwakeInTurbo = true
        settingsError = nil
    }
}
