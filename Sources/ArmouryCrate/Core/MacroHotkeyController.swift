import Foundation
import Combine
import AppKit
import ApplicationServices
import IOKit.hid

enum MacroHotkey: Int, CaseIterable, Identifiable {
    case m1, m2, m3, m4, m5
    var id: Int { rawValue }
    var label: String { "M\(rawValue + 1)" }

    var reportsSystemVolume: Bool {
        self == .m1 || self == .m2
    }

    /// The key's "System default" behavior. M1/M2 stay as macOS volume keys,
    /// M5 opens Armoury Crate (like the Windows utility), M3/M4 have no default.
    var defaultAction: MacroHotkeyAction {
        self == .m5 ? .openDashboard : .system
    }

    var defaultDescription: String {
        if reportsSystemVolume { return L("默认：系统音量键") }
        if defaultAction != .system { return L("默认：\(defaultAction.title)") }
        return L("默认无动作")
    }
}

enum MacroHotkeyAction: String, CaseIterable, Identifiable {
    case system
    case none
    case volumeDown
    case volumeUp
    case toggleSystemMute
    case cyclePerformance
    case openDashboard
    case openDevices
    case openPerformance
    case openFans
    case openLighting
    case openSystemSettings
    case openPreferences

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L("系统默认")
        case .none: return L("无操作")
        case .volumeDown: return L("音量减")
        case .volumeUp: return L("音量加")
        case .toggleSystemMute: return L("切换系统静音")
        case .cyclePerformance: return L("切换性能模式")
        case .openDashboard: return L("打开 Armoury Crate")
        case .openDevices: return L("设备")
        case .openPerformance: return L("情境设置档")
        case .openFans: return L("风扇控制")
        case .openLighting: return L("灯效 & Aura Sync")
        case .openSystemSettings: return L("系统设置")
        case .openPreferences: return L("设置")
        }
    }

    var page: AppPage? {
        switch self {
        case .openDashboard: return .dashboard
        case .openDevices: return .monitor
        case .openPerformance: return .performance
        case .openFans: return .fans
        case .openLighting: return .rog
        case .openSystemSettings: return .systemSettings
        case .openPreferences: return .settings
        default: return nil
        }
    }
}

/// Reads the five M keys from the built-in ASUS N-KEY HID interface.
///
/// M1/M2 arrive as standard Consumer usages (Volume Down/Up); M3–M5 arrive on
/// ASUS vendor page 0xFF31 as 0x7C / 0xAE / 0x38. Binding a different action to
/// M1/M2 also needs a CGEventTap so the original volume action is swallowed.
final class MacroHotkeyController: ObservableObject {
    static let defaultsKey = "macroHotkeyActions"

    @Published private(set) var bindings: [MacroHotkeyAction]
    @Published private(set) var isListening = false
    @Published private(set) var canSuppressSystemVolume = false
    @Published private(set) var powerKeyFiltered = false
    @Published private(set) var lastPressed: MacroHotkey?

    var onCyclePerformance: (() -> Void)?
    var onOpenPage: ((AppPage) -> Void)?

    private let agentMode: Bool
    private var manager: IOHIDManager?
    private var eventTap: CFMachPort?
    private var eventTapSource: CFRunLoopSource?
    private var started = false
    private var suppressedUsage: Int32?
    private var suppressUntil: TimeInterval = 0

    init(agentMode: Bool = false) {
        self.agentMode = agentMode
        let raw = UserDefaults.standard.stringArray(forKey: Self.defaultsKey) ?? []
        var parsed = MacroHotkey.allCases.map { _ in MacroHotkeyAction.system }
        for i in 0..<min(parsed.count, raw.count) {
            if let action = MacroHotkeyAction(rawValue: raw[i]) { parsed[i] = action }
        }
        bindings = parsed
    }

    func start() {
        guard !started else { return }
        started = true
        installPowerKeyFilter()
        startHIDInput()
        refreshAccessibility()
    }

    func binding(for key: MacroHotkey) -> MacroHotkeyAction { bindings[key.rawValue] }

    func setBinding(_ action: MacroHotkeyAction, for key: MacroHotkey) {
        guard bindings[key.rawValue] != action else { return }
        bindings[key.rawValue] = action
        UserDefaults.standard.set(bindings.map(\.rawValue), forKey: Self.defaultsKey)
        if key.reportsSystemVolume && action != .system {
            refreshAccessibility()
        }
    }

    func resetBindings() {
        bindings = MacroHotkey.allCases.map { _ in .system }
        UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
    }

    func refreshAccessibility() {
        canSuppressSystemVolume = AXIsProcessTrusted()
        if canSuppressSystemVolume && eventTap == nil { createEventTap() }
    }

    func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        refreshAccessibility()
    }

    // MARK: Consumer Power filter

    /// The N-KEY keyboard may also emit a Consumer Power usage (0x0C:0x0030)
    /// alongside Fn/M key presses, which macOS treats as the shutdown key.
    /// Map that one usage to an undefined value at the HID event-system level.
    /// This works without Accessibility permission (hidutil writes the device's
    /// UserKeyMapping) and is applied again whenever the app starts.
    private func installPowerKeyFilter() {
        let match = "{\"VendorID\":0x0b05,\"ProductID\":0x19b6}"
        let payload = "{\"UserKeyMapping\":[{\"HIDKeyboardModifierMappingSrc\":0xC00000030,\"HIDKeyboardModifierMappingDst\":0xFF000001}]}"
        _ = runHidutil(["--matching", match, "--set", payload])
        if let output = runHidutil(["--matching", match, "--get", "UserKeyMapping"]) {
            let nums = output.split(whereSeparator: { !$0.isNumber }).compactMap { UInt64($0) }
            powerKeyFiltered = nums.contains(0xC00000030) && nums.contains(0xFF000001)
        }
    }

    private func runHidutil(_ arguments: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
        p.arguments = ["property"] + arguments
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: HID input

    private func startHIDInput() {
        guard manager == nil else { return }
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // Match by vendor only: codeless vendor+product matching returned no
        // devices for N-KEY on this build, while the same manager with only the
        // vendor key delivers the N-KEY input-value callbacks (verified with a
        // standalone IOHIDManager listener). The callback filters to N-KEY.
        let match: [String: Any] = [kIOHIDVendorIDKey: 0x0B05]
        IOHIDManagerSetDeviceMatching(m, match as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputValueCallback(m, macroHIDValueCallback, context)
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let r = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = m
        isListening = r == kIOReturnSuccess
    }

    /// Runs on the main run loop (the manager is scheduled there).
    fileprivate func handleHIDValue(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let device = IOHIDElementGetDevice(element)
        guard let product = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String,
              product.contains("N-KEY") else { return }
        let intValue = IOHIDValueGetIntegerValue(value)
        guard intValue != 0 else { return }
        let page = IOHIDElementGetUsagePage(element)
        let usage = IOHIDElementGetUsage(element)
        let key: MacroHotkey?
        switch (page, usage) {
        case (0xFF31, 0x7C): key = .m3
        case (0xFF31, 0xAE): key = .m4
        case (0xFF31, 0x38): key = .m5
        case (0x0C, 0xE9): key = .m1
        case (0x0C, 0xEA): key = .m2
        default: key = nil
        }
        guard let key else { return }
        if agentMode {
            // The login agent exists only to launch Armoury Crate when it is not
            // open. It must not compete with the main app for the other bindings.
            guard key == .m5 else { return }
            let action = bindings[key.rawValue]
            if action == .system || action == .openDashboard { onOpenPage?(.dashboard) }
            return
        }
        lastPressed = key
        let chosen = bindings[key.rawValue]
        if chosen == .system {
            if key.defaultAction != .system { perform(key.defaultAction) }
            return
        }

        if key.reportsSystemVolume {
            // Use the usage that this key actually sent instead of assuming
            // which of M1/M2 is volume down/up (users can swap them).
            suppressedUsage = usage == 0xE9 ? 1 : 0 // NX_KEYTYPE_SOUND_DOWN / SOUND_UP
            suppressUntil = ProcessInfo.processInfo.systemUptime + 0.35
        }
        perform(chosen)
    }

    private func perform(_ action: MacroHotkeyAction) {
        switch action {
        case .system, .none:
            break
        case .volumeDown:
            adjustVolume(-6)
        case .volumeUp:
            adjustVolume(6)
        case .toggleSystemMute:
            toggleSystemMute()
        case .cyclePerformance:
            onCyclePerformance?()
        case .openDashboard, .openDevices, .openPerformance, .openFans,
             .openLighting, .openSystemSettings, .openPreferences:
            if let page = action.page { onOpenPage?(page) }
        }
    }

    // MARK: Volume actions

    private func osascript(_ source: String) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", source]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func adjustVolume(_ delta: Int) {
        guard let current = Double(osascript("output volume of (get volume settings)")),
              let target = Optional(max(0, min(100, Int(current.rounded()) + delta))) else { return }
        _ = osascript("set volume output volume \(target)")
    }

    private func toggleSystemMute() {
        let muted = osascript("output muted of (get volume settings)").lowercased() == "true"
        _ = osascript("set volume output muted \(muted ? "false" : "true")")
    }

    // MARK: Suppress the original Consumer volume event after M1/M2 is rebound

    private func createEventTap() {
        guard eventTap == nil else { return }
        let mask = CGEventMask(1 << 14) // NX_SYSDEFINED / CGEventType.systemDefined
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                          place: .headInsertEventTap,
                                          options: .defaultTap,
                                          eventsOfInterest: mask,
                                          callback: macroEventTapCallback,
                                          userInfo: context) else { return }
        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        eventTapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, CFRunLoopMode.commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    /// Runs on the main run loop. Returns true only for the system-defined
    /// volume event that belongs to a rebound M1/M2 press.
    fileprivate func shouldSuppress(_ event: CGEvent) -> Bool {
        guard let ns = NSEvent(cgEvent: event),
              ns.type == .systemDefined, ns.subtype.rawValue == 8 else { return false }
        let data1 = ns.data1
        let keyCode = (data1 & 0xFFFF0000) >> 16
        let keyState = (data1 & 0x0000FF00) >> 8
        guard keyState == 0x0A else { return false } // key down
        // Extra safety net if the hidutil mapping is unavailable: swallow the
        // NX_POWER_KEY event produced by the keyboard's spurious Consumer Power.
        if keyCode == 6 { return true }
        guard let expected = suppressedUsage, ProcessInfo.processInfo.systemUptime <= suppressUntil else { return false }
        guard keyCode == expected else { return false }
        suppressedUsage = nil
        suppressUntil = 0
        return true
    }

    fileprivate func reenableEventTap() {
        if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true) }
    }
}

private func macroHIDValueCallback(context: UnsafeMutableRawPointer?, result: IOReturn,
                                   sender: UnsafeMutableRawPointer?, value: IOHIDValue) {
    guard let context else { return }
    let controller = Unmanaged<MacroHotkeyController>.fromOpaque(context).takeUnretainedValue()
    controller.handleHIDValue(value)
}

private func macroEventTapCallback(proxy: CGEventTapProxy, type: CGEventType,
                                   event: CGEvent, refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let controller = Unmanaged<MacroHotkeyController>.fromOpaque(refcon).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        controller.reenableEventTap()
        return Unmanaged.passUnretained(event)
    }
    if type.rawValue == 14, controller.shouldSuppress(event) { return nil }
    return Unmanaged.passUnretained(event)
}
