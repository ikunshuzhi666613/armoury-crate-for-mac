import Foundation
import Combine

enum PerformanceMode: String, CaseIterable, Identifiable {
    case mac
    case silent
    case balanced
    case turbo
    case manual

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mac: return "Mac"
        case .silent: return L("静音")
        case .balanced: return L("性能")
        case .turbo: return L("增强")
        case .manual: return L("自定义")
        }
    }

    var englishName: String {
        switch self {
        case .mac: return "MAC"
        case .silent: return "SILENT"
        case .balanced: return "PERFORMANCE"
        case .turbo: return "ENHANCED"
        case .manual: return "CUSTOM"
        }
    }

    var symbol: String {
        switch self {
        case .mac: return "apple.logo"
        case .silent: return "leaf.fill"
        case .balanced: return "dial.medium.fill"
        case .turbo: return "bolt.fill"
        case .manual: return "wrench.adjustable"
        }
    }

    var tagline: String {
        switch self {
        case .mac: return L("macOS 默认调度")
        case .silent: return L("低功耗 · 更安静")
        case .balanced: return L("日常使用 · 自动调度")
        case .turbo: return L("释放性能 · 保持唤醒")
        case .manual: return L("用户设定 · 自定义控制")
        }
    }

    var detail: String {
        switch self {
        case .mac:
            return L("使用 macOS 默认电源管理，风扇由固件自动控制。")
        case .silent:
            return L("风扇固定 0% · 开启 macOS 低电量模式，降低 CPU 频率上限与后台活动。")
        case .balanced:
            return L("风扇自动控制 · 关闭低电量模式，由 macOS 的调度器在性能与续航之间自动平衡。")
        case .turbo:
            return L("风扇固定 40% · 关闭低电量模式，并可阻止空闲睡眠，让持续负载任务保持高性能状态。")
        case .manual:
            return L("风扇使用 Fan Xpert 中的自定义转速，不修改电源策略。")
        }
    }

    /// The exact command we run when this mode needs an administrator.
    var pmsetCommand: String? {
        switch self {
        case .mac, .balanced, .turbo: return "pmset -a lowpowermode 0"
        case .silent: return "pmset -a lowpowermode 1"
        case .manual: return nil
        }
    }
}

struct StatusMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
}

@MainActor
final class PerformanceController: ObservableObject {
    @Published private(set) var appliedMode: PerformanceMode = .balanced
    @Published private(set) var lowPowerAC: Bool?
    @Published private(set) var lowPowerBattery: Bool?
    @Published private(set) var onACPower: Bool = true
    @Published private(set) var isApplying: Bool = false
    @Published var pendingMode: PerformanceMode?
    @Published var message: StatusMessage?
    @Published private(set) var caffeinateActive = false
    @Published var keepAwakeInTurbo: Bool {
        didSet {
            UserDefaults.standard.set(keepAwakeInTurbo, forKey: "keepAwakeInTurbo")
            guard oldValue != keepAwakeInTurbo else { return }
            if keepAwakeInTurbo {
                if appliedMode == .turbo && !caffeinateActive { startCaffeinate() }
            } else {
                stopCaffeinate()
            }
        }
    }

    private var caffeinateProcess: Process?
    private let defaults = UserDefaults.standard

    init() {
        if defaults.object(forKey: "keepAwakeInTurbo") == nil {
            keepAwakeInTurbo = true
        } else {
            keepAwakeInTurbo = defaults.bool(forKey: "keepAwakeInTurbo")
        }
        loadInitialState()
    }

    // MARK: - Derived state

    var lowPowerAny: Bool { (lowPowerAC ?? false) || (lowPowerBattery ?? false) }
    var lowPowerAll: Bool { (lowPowerAC ?? false) && (lowPowerBattery ?? false) }
    var powerSourceLabel: String { onACPower ? L("交流电源") : L("电池供电") }

    var powerModeSummary: String {
        if lowPowerAll { return L("低电量模式：已开启（AC + 电池）") }
        if lowPowerAny { return L("低电量模式：仅部分电源开启") }
        return L("低电量模式：已关闭")
    }

    // MARK: - Initial state

    private func loadInitialState() {
        let settings = Self.readPowerSettings()
        apply(settings: settings)
        appliedMode = lowPowerAny ? .silent : .mac
    }

    private func apply(settings: PowerSettings) {
        lowPowerAC = settings.acLowPower
        lowPowerBattery = settings.batteryLowPower
        onACPower = settings.onAC
    }

    // MARK: - Public API

    /// Re-read pmset state (cheap; run off the main thread).
    func refresh() {
        Task {
            let settings = await Task.detached(priority: .utility) { Self.readPowerSettings() }.value
            self.apply(settings: settings)
        }
    }

    /// The user pressed a mode card. Decides whether an administrator prompt is needed.
    func request(_ mode: PerformanceMode) {
        guard !isApplying else { return }
        let needsPowerChange = needsAdminFor(mode)
        if needsPowerChange {
            pendingMode = mode
        } else {
            applyLocally(mode)
        }
    }

    private func needsAdminFor(_ mode: PerformanceMode) -> Bool {
        switch mode {
        case .silent:
            return !lowPowerAll
        case .mac, .balanced, .turbo:
            return lowPowerAny
        case .manual:
            return false
        }
    }

    /// Called after the user confirms the in-app authorization explanation.
    func confirmPending() {
        guard let mode = pendingMode else { return }
        pendingMode = nil
        guard let command = mode.pmsetCommand else { return }
        runPrivileged(command: command, mode: mode)
    }

    func cancelPending() {
        pendingMode = nil
    }

    private func runPrivileged(command: String, mode: PerformanceMode) {
        guard !isApplying else { return }
        isApplying = true
        message = nil
        let script = "do shell script \"\(command)\" with administrator privileges"
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Self.runProcess("/usr/bin/osascript", ["-e", script])
            }.value
            self.isApplying = false
            if result.status == 0 {
                self.refreshAfterDelay()
                self.applyLocally(mode)
                self.message = StatusMessage(text: L("已应用「\(mode.title)」模式"), isError: false)
            } else {
                let raw = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.contains("User canceled") || raw.contains("-128") || raw.localizedCaseInsensitiveContains("cancel") {
                    self.message = StatusMessage(text: L("已取消管理员授权，设置未更改。"), isError: true)
                } else {
                    self.message = StatusMessage(text: L("授权或 pmset 执行失败：\(raw.isEmpty ? L("退出码 \(result.status)") : raw)"), isError: true)
                }
            }
        }
    }

    private func refreshAfterDelay() {
        Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            let settings = await Task.detached(priority: .utility) { Self.readPowerSettings() }.value
            self.apply(settings: settings)
            // Verify that the write really took effect.
            if let mode = self.requestedMode {
                let ok: Bool
                switch mode {
                case .silent: ok = self.lowPowerAll
                case .mac, .balanced, .turbo: ok = !self.lowPowerAny
                case .manual: ok = true
                }
                if !ok {
                    self.message = StatusMessage(text: L("pmset 已返回成功，但系统低电量状态没有变化，请检查电源设置。"), isError: true)
                }
            }
        }
    }

    private var requestedMode: PerformanceMode?

    /// AppState wires this to the fan controller after successful mode apply.
    var fanModeHandler: ((PerformanceMode) -> Void)?

    /// Apply the parts of the mode that do not need administrator rights.
    private func applyLocally(_ mode: PerformanceMode) {
        requestedMode = mode
        if mode == .turbo {
            if keepAwakeInTurbo { startCaffeinate() }
        } else {
            stopCaffeinate()
        }
        appliedMode = mode
        defaults.set(mode.rawValue, forKey: "lastPerformanceMode")
        fanModeHandler?(mode)
    }

    // MARK: - Caffeinate

    private func startCaffeinate() {
        guard !caffeinateActive else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        // -i: prevent idle system sleep, -w: tie lifetime to this app's PID.
        process.arguments = ["-i", "-w", String(getpid())]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            caffeinateProcess = process
            caffeinateActive = true
        } catch {
            caffeinateActive = false
            message = StatusMessage(text: L("无法启动 caffeinate：\(error.localizedDescription)"), isError: true)
        }
    }

    private func stopCaffeinate() {
        if let process = caffeinateProcess, process.isRunning {
            process.terminate()
        }
        caffeinateProcess = nil
        caffeinateActive = false
    }

    /// Called on application termination.
    func shutdown() {
        stopCaffeinate()
    }

    // MARK: - pmset parsing

    struct PowerSettings {
        var acLowPower: Bool?
        var batteryLowPower: Bool?
        var onAC: Bool
    }

    nonisolated static func readPowerSettings() -> PowerSettings {
        var settings = PowerSettings(acLowPower: nil, batteryLowPower: nil, onAC: true)

        let custom = runProcess("/usr/bin/pmset", ["-g", "custom"]).stdout
        var section: String?
        for line in custom.split(separator: "\n") {
            if line.hasSuffix(":") {
                if line.contains("AC Power") { section = "ac" }
                else if line.contains("Battery Power") { section = "battery" }
                else { section = nil }
                continue
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("lowpowermode") {
                let parts = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
                if let last = parts.last, let value = Int(last) {
                    if section == "ac" { settings.acLowPower = value == 1 }
                    if section == "battery" { settings.batteryLowPower = value == 1 }
                }
            }
        }
        if settings.acLowPower == nil && settings.batteryLowPower == nil {
            // Unknown layouts: fall back to "currently in use".
            let current = runProcess("/usr/bin/pmset", ["-g"]).stdout
            if let range = current.range(of: "lowpowermode") {
                let tail = current[range.upperBound...].prefix(12)
                if let value = Int(tail.trimmingCharacters(in: .whitespaces)) {
                    settings.acLowPower = value == 1
                    settings.batteryLowPower = value == 1
                }
            }
        }

        let batt = runProcess("/usr/bin/pmset", ["-g", "batt"]).stdout
        if batt.contains("Battery Power") { settings.onAC = false }
        else if batt.contains("AC Power") { settings.onAC = true }
        return settings
    }

    struct ProcessResult {
        var status: Int32
        var stdout: String
        var stderr: String
    }

    nonisolated static func runProcess(_ path: String, _ arguments: [String]) -> ProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return ProcessResult(
                status: process.terminationStatus,
                stdout: String(data: outData, encoding: .utf8) ?? "",
                stderr: String(data: errData, encoding: .utf8) ?? ""
            )
        } catch {
            return ProcessResult(status: -1, stdout: "", stderr: error.localizedDescription)
        }
    }
}
