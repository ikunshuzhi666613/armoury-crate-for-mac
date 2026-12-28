import Foundation
import IOKit
import IOKit.hid
import Combine

// MARK: - Models

struct ROGInterfaceInfo: Identifiable {
    let id: String
    let usagePage: Int
    let usage: Int
    let maxInputReportSize: Int
    let maxOutputReportSize: Int
    let maxFeatureReportSize: Int
    let device: IOHIDDevice
}

enum ROGLightingSupport {
    /// FALCHION (0x193C): direct per-LED reports + single-packet firmware effects.
    case auraKeyboard
    /// FALCHION ACE HFX (0x1B7E): firmware effects only; wave uses G-Helper's chunked 02/01/00 sequence.
    case auraKeyboardChunked
    /// ROG STRIX FLARE II ANIMATE (0x19FC): standard Aura 0x51 0x2C keyboard effects.
    case auraKeyboardStandard
    /// Built-in ROG N-KEY keyboard (0x19B6): asusd Aura laptop packets on report ID 0x5D.
    case auraLaptopKeyboard
    /// ROG HARPE ACE AIM LAB EDITION paired through the OMNI receiver (report ID 3).
    case auraMouseOmni
    /// ROG DELTA S headset (0x1943): two-earcup I2C bridge lighting protocol.
    case auraHeadsetDeltaS
    /// ROG PELTA (2.4GHz dongle, 0x1B84): vendor report 0xCC, keys 0x28 / 0x03 / 0x13.
    case auraHeadsetPelta
    case lampArray
    case none

    var label: String {
        switch self {
        case .auraKeyboard, .auraKeyboardChunked, .auraKeyboardStandard, .auraLaptopKeyboard, .auraMouseOmni, .auraHeadsetDeltaS, .auraHeadsetPelta:
            return L("灯光可控")
        case .lampArray: return L("LampArray（未适配）")
        case .none: return L("已识别")
        }
    }

    var isControllable: Bool {
        switch self {
        case .auraKeyboard, .auraKeyboardChunked, .auraKeyboardStandard, .auraLaptopKeyboard, .auraMouseOmni, .auraHeadsetDeltaS, .auraHeadsetPelta:
            return true
        default: return false
        }
    }

    /// Effects that will actually render on this device.
    var effects: [AuraEffect] {
        switch self {
        case .auraKeyboard, .auraKeyboardChunked, .auraKeyboardStandard: return AuraEffect.keyboardEffects
        case .auraLaptopKeyboard: return AuraEffect.laptopPerKeyEffects
        case .auraMouseOmni: return [.staticColor, .breathing, .spectrumCycle, .reactive]
        case .auraHeadsetDeltaS: return [.staticColor, .breathing, .strobing, .spectrumCycle, .rainbowWave]
        case .auraHeadsetPelta: return [.staticColor, .breathing, .strobing, .spectrumCycle]
        default: return []
        }
    }

    var supportsBrightnessControl: Bool {
        switch self {
        case .auraLaptopKeyboard, .auraHeadsetDeltaS: return false
        default: return isControllable
        }
    }

    var supportsAnimationSpeed: Bool {
        switch self {
        case .auraMouseOmni, .auraHeadsetDeltaS: return false
        case .auraLaptopKeyboard, .auraKeyboard, .auraKeyboardChunked, .auraKeyboardStandard: return true
        default: return false
        }
    }
}

enum ROGDeviceKind: String {
    case keyboard = "键盘"
    case mouse = "鼠标"
    case headset = "耳机"
    case receiver = "无线接收器"
    case unknown = "外设"
}

struct ROGDevice: Identifiable {
    let id: String
    let name: String
    let vendorID: Int
    let productID: Int
    let locationID: Int
    let serialNumber: String?
    let transport: String
    let interfaces: [ROGInterfaceInfo]
    let kind: ROGDeviceKind
    let lightingSupport: ROGLightingSupport
    let isBuiltIn: Bool
    let notes: String?

    /// The vendor-defined HID interface (usage page 0xFF00, usage 1) used for Aura reports.
    var vendorInterface: IOHIDDevice? {
        interfaces.first(where: { $0.usagePage == 0xFF00 && $0.usage == 1 })?.device
    }

    /// The HID interface to use for this device's lighting protocol.
    var lightingInterface: IOHIDDevice? {
        switch lightingSupport {
        case .auraKeyboard, .auraKeyboardChunked, .auraKeyboardStandard:
            return interfaces.first(where: { $0.usagePage == 0xFF00 && $0.usage == 1 })?.device
        case .auraLaptopKeyboard:
            return interfaces.first(where: { $0.usagePage == 0xFF89 })?.device ?? interfaces.first?.device
        case .auraMouseOmni:
            return interfaces.first(where: { $0.usagePage == 0xFF02 && $0.usage == 1 })?.device
        case .auraHeadsetDeltaS:
            return interfaces.first(where: { $0.usagePage == 0xFF00 && $0.usage == 2 })?.device
        case .auraHeadsetPelta:
            return interfaces.first(where: { $0.usagePage == 0x000C })?.device ?? interfaces.first?.device
        default:
            return nil
        }
    }

    /// FLARE II ANIMATE has a dedicated 1024-byte vendor collection (usage page 0xFF02).
    var animeMatrixInterface: IOHIDDevice? {
        interfaces.first(where: {
            $0.usagePage == 0xFF02 && $0.usage == 1 && $0.maxOutputReportSize >= 1024
        })?.device
    }

    var usagePages: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in interfaces {
            let label = String(format: "0x%04X", item.usagePage)
            if seen.insert(label).inserted { result.append(label) }
        }
        return result.sorted()
    }

    var vendorProductID: String {
        String(format: "0x%04X:0x%04X", vendorID, productID)
    }

    var serialDisplay: String {
        guard let serialNumber else { return "—" }
        let trimmed = serialNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }
}

/// Firmware-driven lighting effects understood by the FALCHION's Aura keyboard controller.
/// Mode bytes and report layout mirror OpenRGB's AsusAuraKeyboardController (GPL-2.0-or-later).
enum AuraEffect: String, CaseIterable, Identifiable, Codable {
    case staticColor
    case breathing
    case spectrumCycle
    case reactive
    case rainbowWave
    case starryNight
    case current
    case rainDrop
    case pulse
    case strobing
    case laser
    case ripple
    case comet
    case flash
    case quicksand

    var id: String { rawValue }

    /// Effects offered by the two USB Aura keyboards (the original 8).
    static let keyboardEffects: [AuraEffect] = [
        .staticColor, .breathing, .spectrumCycle, .reactive, .rainbowWave,
        .ripple, .starryNight, .quicksand, .current, .rainDrop,
    ]

    /// G614JV firmware probe (0x5D feature report byte 9) reports 0x03 = per-key.
    /// Per-key keyboards add Star / Rain / Highlight / Laser / Ripple / Comet / Flash.
    /// Order mirrors the Windows Armoury Crate 系统设置 → 灯光 grid.
    static let laptopPerKeyEffects: [AuraEffect] = [
        .staticColor, .breathing, .pulse, .spectrumCycle, .rainbowWave, .comet,
        .flash, .starryNight, .rainDrop, .reactive, .laser, .ripple,
    ]

    var title: String {
        switch self {
        case .staticColor: return L("静态")
        case .breathing: return L("呼吸")
        case .spectrumCycle: return L("光谱循环")
        case .reactive: return L("按键反应")
        case .rainbowWave: return L("彩虹波浪")
        case .starryNight: return L("星光")
        case .current: return L("流光")
        case .rainDrop: return L("雨滴")
        case .pulse: return L("脉冲")
        case .strobing: return L("频闪")
        case .laser: return L("激光")
        case .ripple: return L("涟漪")
        case .comet: return L("彗星")
        case .flash: return L("跳跃闪烁")
        case .quicksand: return L("流沙")
        }
    }

    var englishName: String {
        switch self {
        case .staticColor: return "STATIC"
        case .breathing: return "BREATHING"
        case .spectrumCycle: return "SPECTRUM CYCLE"
        case .reactive: return "REACTIVE"
        case .rainbowWave: return "RAINBOW WAVE"
        case .starryNight: return "STARRY NIGHT"
        case .current: return "CURRENT"
        case .rainDrop: return "RAIN DROP"
        case .pulse: return "PULSE"
        case .strobing: return "STROBING"
        case .laser: return "LASER"
        case .ripple: return "RIPPLE"
        case .comet: return "COMET"
        case .flash: return "FLASH"
        case .quicksand: return "QUICKSAND"
        }
    }

    var symbol: String {
        switch self {
        case .staticColor: return "circle.fill"
        case .breathing: return "wind"
        case .spectrumCycle: return "paintpalette.fill"
        case .reactive: return "hand.tap.fill"
        case .rainbowWave: return "water.waves"
        case .starryNight: return "sparkles"
        case .current: return "waveform.path"
        case .rainDrop: return "cloud.rain.fill"
        case .pulse: return "heart.fill"
        case .strobing: return "bolt.circle.fill"
        case .laser: return "bolt.horizontal.fill"
        case .ripple: return "water.waves"
        case .comet: return "moon.stars.fill"
        case .flash: return "bolt.fill"
        case .quicksand: return "square.stack.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .staticColor: return L("单色常亮，可调颜色与亮度")
        case .breathing: return L("亮度缓慢呼吸渐变")
        case .spectrumCycle: return L("全彩循环渐变（固件配色）")
        case .reactive: return L("按下按键时触发高亮")
        case .rainbowWave: return L("彩虹色波纹（固件配色，可调速度）")
        case .starryNight: return L("随机闪烁的星光效果")
        case .current: return L("流动的光带效果")
        case .rainDrop: return L("雨滴落下的动态效果")
        case .pulse: return L("明暗脉冲（内建键盘）")
        case .strobing: return L("快速爆闪（ROG DELTA S）")
        case .laser: return L("激光灯效（内建 per-key 键盘）")
        case .ripple: return L("涟漪扩散灯光（内建 per-key 键盘）")
        case .comet: return L("彗星拖尾效果（内建 per-key 键盘）")
        case .flash: return L("跳跃闪烁（内建 per-key 键盘）")
        case .quicksand: return L("流沙动画效果（Aura 键盘）")
        }
    }

    /// Whether the effect reads the selected colour. Spectrum Cycle / Rainbow Wave use firmware colours.
    var usesColor: Bool {
        self != .spectrumCycle && self != .rainbowWave && self != .ripple && self != .quicksand
    }

    var hasSpeed: Bool { self != .staticColor }

    /// Mode byte for the 0x51 0x2C effect command.
    var modeByte: UInt8 {
        switch self {
        case .staticColor: return 0     // Static firmware mode (FALCHION still uses direct reports)
        case .breathing: return 1
        case .spectrumCycle: return 2
        case .reactive: return 3
        case .rainbowWave: return 4
        case .starryNight: return 6
        case .current: return 8
        case .rainDrop: return 9
        case .pulse: return 10
        case .strobing: return 3
        case .ripple: return 5
        case .quicksand: return 7
        case .laser, .comet, .flash: return 0x0F
        }
    }

    /// Mode byte for the built-in N-KEY keyboard (0x5D 0xB3, asusd AuraModeNum).
    var laptopModeByte: UInt8 {
        switch self {
        case .staticColor: return 0
        case .breathing: return 1
        case .spectrumCycle: return 2
        case .rainbowWave: return 3
        case .starryNight: return 4
        case .rainDrop: return 5
        case .reactive: return 6
        case .laser: return 7
        case .ripple: return 8
        case .pulse: return 10
        case .comet: return 11
        case .flash: return 12
        case .strobing, .current, .quicksand: return 0
        }
    }

}

struct LightingSetting: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var brightness: Double
    var enabled: Bool
    var effect: AuraEffect
    /// Animation speed step: 1 (slow) … 3 (fast). Converted to the raw Aura speed byte.
    var speed: Int

    init(red: Double = 1.0, green: Double = 0.18, blue: Double = 0.33,
         brightness: Double = 0.8, enabled: Bool = true,
         effect: AuraEffect = .staticColor, speed: Int = 2) {
        self.red = red
        self.green = green
        self.blue = blue
        self.brightness = brightness
        self.enabled = enabled
        self.effect = effect
        self.speed = min(3, max(1, speed))
    }

    private enum CodingKeys: String, CodingKey {
        case red, green, blue, brightness, enabled, effect, speed
    }

    /// Forward/backward compatible decoder: settings saved before effects existed default to Static.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        red = try container.decodeIfPresent(Double.self, forKey: .red) ?? 1.0
        green = try container.decodeIfPresent(Double.self, forKey: .green) ?? 0.18
        blue = try container.decodeIfPresent(Double.self, forKey: .blue) ?? 0.33
        brightness = try container.decodeIfPresent(Double.self, forKey: .brightness) ?? 0.8
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        effect = try container.decodeIfPresent(AuraEffect.self, forKey: .effect) ?? .staticColor
        speed = min(3, max(1, try container.decodeIfPresent(Int.self, forKey: .speed) ?? 2))
    }

    /// Direct per-LED colour, already scaled by brightness/enabled state.
    var rgb: (UInt8, UInt8, UInt8) {
        let factor = enabled ? brightness : 0
        return (
            UInt8(max(0, min(255, red * factor * 255)).rounded()),
            UInt8(max(0, min(255, green * factor * 255)).rounded()),
            UInt8(max(0, min(255, blue * factor * 255)).rounded())
        )
    }

    /// Unscaled colour used by firmware effect commands (brightness travels separately).
    var rawRGB: (UInt8, UInt8, UInt8) {
        (
            UInt8(max(0, min(255, red * 255)).rounded()),
            UInt8(max(0, min(255, green * 255)).rounded()),
            UInt8(max(0, min(255, blue * 255)).rounded())
        )
    }

    /// G-Helper sends brightness as a direct 0…100 percentage for firmware effects.
    var effectBrightnessByte: UInt8 {
        UInt8(min(100, max(0, Int((brightness * 100).rounded()))))
    }

    /// External Aura keyboards accept a 0…255 speed threshold (smaller = faster).
    /// The N-KEY 0x5D keyboard's three levels are 30 / 20 / 10 tick thresholds.
    /// Sending the same 30 / 20 / 10 to 0x51 keyboards made the laptop one tier
    /// slower; the original 255 / 30 / 10 made it faster. 38 / 25 / 13 left the
    /// The field is integer, so after 24 still read as slightly fast, the next
    /// step down is 23 for 标准. Slow/fast stay at 37/12. We expose
    /// 1 = 慢, 2 = 标准, 3 = 快.
    var effectSpeedByte: UInt8 {
        let table: [UInt8] = [0, 37, 23, 12]
        return table[min(3, max(1, speed))]
    }
}

// MARK: - Manager

@MainActor
final class ROGPeripheralManager: ObservableObject {
    @Published private(set) var devices: [ROGDevice] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var hidAvailable = true
    @Published private(set) var hidOpenResult: Int32 = 0
    @Published private(set) var batteryLevels: [String: Int] = [:]
    @Published private(set) var batteryCharging: [String: Bool] = [:]
    @Published var message: StatusMessage?
    @Published var lightingSettings: [String: LightingSetting] = [:] {
        didSet { persistLighting() }
    }

    // AniMe official animation playback lives on the manager, not the page, so
    // navigating to other pages does not stop the keyboard animation.
    @Published private(set) var officialPlaybackID: String?
    @Published private(set) var officialPlaybackFrame: [UInt8] = AniMeMatrix.blankPixels()
    @Published private(set) var officialPlaybackIsPlaying = false
    @Published private(set) var officialPlaybackBrightness: Double = 0.6

    private var manager: IOHIDManager?
    private var timer: Timer?
    private var batteryTimer: Timer?
    private var lastSignature = ""
    private var omniMousePID: Int?
    private var omniQueryAttempted = false
    private var omniCollector: HIDReplyCollector?
    nonisolated(unsafe) private var deltaSCollector: HIDReplyCollector?
    private var peltaCollector: HIDReplyCollector?
    private var batteryCollector: HIDReplyCollector?
    private var officialTimer: Timer?
    private var officialAnimation: OfficialAniMeAnimation?
    private var officialFrames: [[UInt8]] = []
    private var officialFrameIndex = 0
    private var officialDeviceID: String?
    private let defaults = UserDefaults.standard

    /// Known ASUS PIDs (from public OpenRGB device tables and USB descriptors).
    /// FALCHION's 68 (ANSI) / 69 (ISO) LEDs use sparse key-matrix codes such as 0x00…0x04,
    /// 0x08…0x0C, 0x10…, up to 0x74 — NOT consecutive indices 0…68. Sending 0…68 only reaches
    /// about 40 of the 68 LEDs (the "only half the keyboard changes" bug). The two layouts differ
    /// only in a few keys (0x0B, 0x62, 0x69), so we send the 70-code union, which covers both.
    nonisolated private static let falchionAuraLEDCodes: [UInt8] = [
        0x00, 0x01, 0x02, 0x03, 0x04, 0x08, 0x09, 0x0A, 0x0B, 0x0C,
        0x10, 0x11, 0x12, 0x13, 0x14, 0x18, 0x19, 0x1A, 0x1B, 0x20,
        0x21, 0x22, 0x23, 0x28, 0x29, 0x2A, 0x2B, 0x30, 0x31, 0x32,
        0x33, 0x34, 0x38, 0x39, 0x3A, 0x3B, 0x40, 0x41, 0x42, 0x43,
        0x48, 0x49, 0x4A, 0x4B, 0x4C, 0x50, 0x51, 0x52, 0x53, 0x54,
        0x58, 0x59, 0x5A, 0x5B, 0x5C, 0x60, 0x61, 0x62, 0x63, 0x64,
        0x68, 0x69, 0x6A, 0x6B, 0x6C, 0x70, 0x71, 0x72, 0x73, 0x74,
    ]

    private static let knownPIDs: [Int: (kind: ROGDeviceKind, support: ROGLightingSupport, note: String?)] = [
        0x193C: (.keyboard, .auraKeyboard, L("Aura USB 键盘协议 · 静态颜色 + 9 种固件动态光效（参考 G-Helper / OpenRGB）")),
        0x1B7E: (.keyboard, .auraKeyboardChunked, L("Aura USB 键盘协议 · 静态色 + 9 种动态光效 · 波浪使用分块报文（参考 G-Helper）")),
        0x19FC: (.keyboard, .auraKeyboardStandard, L("ROG STRIX FLARE II ANIMATE · Standard Aura 0x51 0x2C 键盘协议 · 10 种灯效 · AniMe Matrix 312 LED（0xFF02）")),
        0x1B84: (.headset, .auraHeadsetPelta, L("ROG PELTA 2.4GHz 接收器 · 0xCC 灯光协议（4 种灯效 + 亮度）· 系统音频输出")),
        0x1943: (.headset, .auraHeadsetDeltaS, L("ROG DELTA S · 双耳罩 Aura 灯效（G-Helper I2C-bridge 协议）")),
        0x1ACE: (.receiver, .lampArray, L("ROG OMNI RECEIVER · 经 0x01 通道查询配对设备；鼠标灯效通过通道 3 控制。")),
        0x19B6: (.keyboard, .auraLaptopKeyboard, L("内建 ROG N-KEY 键盘 · 固件回报 per-key · Aura USB 光效（asusd 0x5D 协议）· 需在「输入监控」中授权")),
    ]

    init() {
        loadLighting()
        setupManager()
        refreshNow()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshNow() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }

        // On macOS 26, opening any vendor HID collection needs Input Monitoring.
        // Ask once per fresh TCC state; without this the device list works but every write is denied.
        NSLog("ArmouryCrate HID access preflight: %@", String(describing: IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)))
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            }
        }

        batteryTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshBatteryLevels() }
        }
        if let batteryTimer { RunLoop.main.add(batteryTimer, forMode: .common) }
    }

    deinit {
        timer?.invalidate()
        batteryTimer?.invalidate()
        officialTimer?.invalidate()
    }

    private func setupManager() {
        let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = hidManager
        let matching: [String: Any] = [kIOHIDVendorIDKey: 0x0B05]
        IOHIDManagerSetDeviceMatching(hidManager, matching as CFDictionary)

        // Device removal/addition is event-driven: as soon as macOS sees the USB/HID change,
        // refresh the list instead of waiting for the next poll. The 1.5 s timer is only a fallback.
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(hidManager, rogDeviceChangedCallback, context)
        IOHIDManagerRegisterDeviceRemovalCallback(hidManager, rogDeviceChangedCallback, context)
        IOHIDManagerScheduleWithRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)

        let result = IOHIDManagerOpen(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))
        hidOpenResult = Int32(bitPattern: UInt32(bitPattern: result))
        hidAvailable = result == kIOReturnSuccess
    }

    func refreshNow() {
        guard let manager else { return }
        guard let deviceSet = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else {
            devices = []
            return
        }

        struct Accumulator {
            var name: String = "ROG Device"
            var productID: Int = 0
            var locationID: Int = 0
            var serial: String?
            var transport: String = "USB"
            var interfaces: [ROGInterfaceInfo] = []
        }

        var grouped: [String: Accumulator] = [:]
        for (idx, device) in deviceSet.enumerated() {
            let vendor = Self.intProperty(device, kIOHIDVendorIDKey) ?? 0
            guard vendor == 0x0B05 else { continue }
            let product = Self.intProperty(device, kIOHIDProductIDKey) ?? 0
            let location = Self.intProperty(device, "LocationID") ?? 0
            let usagePage = Self.intProperty(device, "PrimaryUsagePage") ?? Self.intProperty(device, kIOHIDPrimaryUsagePageKey) ?? 0
            let usage = Self.intProperty(device, "PrimaryUsage") ?? Self.intProperty(device, kIOHIDPrimaryUsageKey) ?? 0
            let name = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "ROG Device"
            let key = "\(product)-\(location == 0 ? name : String(location))"
            var entry = grouped[key] ?? Accumulator()
            entry.name = name
            entry.productID = product
            entry.locationID = location
            if entry.serial == nil {
                entry.serial = IOHIDDeviceGetProperty(device, kIOHIDSerialNumberKey as CFString) as? String
            }
            if let transport = IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String {
                entry.transport = transport
            }
            let info = ROGInterfaceInfo(
                id: "\(key)-\(usagePage)-\(usage)-\(idx)",
                usagePage: usagePage,
                usage: usage,
                maxInputReportSize: Self.intProperty(device, kIOHIDMaxInputReportSizeKey) ?? 0,
                maxOutputReportSize: Self.intProperty(device, kIOHIDMaxOutputReportSizeKey) ?? 0,
                maxFeatureReportSize: Self.intProperty(device, kIOHIDMaxFeatureReportSizeKey) ?? 0,
                device: device
            )
            if !entry.interfaces.contains(where: { $0.usagePage == usagePage && $0.usage == usage }) {
                entry.interfaces.append(info)
            }
            grouped[key] = entry
        }

        var result: [ROGDevice] = []
        for (key, entry) in grouped {
            let known = Self.knownPIDs[entry.productID]
            let kind = known?.kind ?? Self.inferKind(name: entry.name, interfaces: entry.interfaces)
            var support = known?.support ?? .none
            if case .none = support, entry.interfaces.contains(where: { $0.usagePage == 0x59 && $0.usage == 1 }) {
                support = .lampArray
            }
            let builtIn = entry.productID == 0x19B6
            result.append(ROGDevice(
                id: key,
                name: entry.name,
                vendorID: 0x0B05,
                productID: entry.productID,
                locationID: entry.locationID,
                serialNumber: entry.serial,
                transport: entry.transport,
                interfaces: entry.interfaces,
                kind: kind,
                lightingSupport: support,
                isBuiltIn: builtIn,
                notes: known?.note
            ))
        }
        result.sort { lhs, rhs in
            if lhs.isBuiltIn != rhs.isBuiltIn { return !lhs.isBuiltIn }
            if lhs.name != rhs.name { return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending }
            return lhs.productID < rhs.productID
        }

        // Receiver gone → forget the paired mouse and query again when it comes back.
        if !result.contains(where: { $0.productID == 0x1ACE }) && omniQueryAttempted {
            omniQueryAttempted = false
            omniMousePID = nil
        }

        if let omni = result.first(where: { $0.productID == 0x1ACE }) {
            if !omniQueryAttempted {
                omniQueryAttempted = true
                if let pid = queryOMNIPairedMouse(using: omni) { omniMousePID = pid }
            }
            if omniMousePID == 0x1A94 {
                let mouse = ROGDevice(
                    id: "omni-mouse-1A94",
                    name: "ROG HARPE ACE AIM LAB EDITION",
                    vendorID: 0x0B05,
                    productID: 0x1A94,
                    locationID: omni.locationID,
                    serialNumber: omni.serialNumber,
                    transport: "USB · OMNI",
                    interfaces: omni.interfaces,
                    kind: .mouse,
                    lightingSupport: .auraMouseOmni,
                    isBuiltIn: false,
                    notes: L("通过 ROG OMNI RECEIVER 配对 · 滚轮灯效：静态 / 呼吸 / 光谱循环 / 按键反应")
                )
                result.append(mouse)
                result.sort { lhs, rhs in
                    if lhs.isBuiltIn != rhs.isBuiltIn { return !lhs.isBuiltIn }
                    if lhs.name != rhs.name { return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending }
                    return lhs.productID < rhs.productID
                }
            }
        }

        let signature = result.map { "\($0.id):\($0.interfaces.count):\($0.lightingSupport.label)" }.joined(separator: "|")
        guard signature != lastSignature else { return }
        lastSignature = signature
        devices = result

        // Battery levels belong to devices that are still present.
        let liveIDs = Set(result.map { $0.id })
        batteryLevels = batteryLevels.filter { liveIDs.contains($0.key) }
        batteryCharging = batteryCharging.filter { liveIDs.contains($0.key) }
        refreshBatteryLevels()
    }

    /// Ask the built-in N-KEY firmware which backlight hardware it really has.
    /// Protocol from asusctl `firmware_probe.rs` / G-Helper `AuraProbe`:
    /// 0x5D B9 + "ASUS Tech.Inc." + query 0x5D 05 20 31 00 20, then read feature 0x5D.
    /// Byte 9 of the reply is 0x02 multi-zone, 0x03 per-key, 0x04 single-zone.
    func laptopAuraFirmwareInfo() -> String {
        guard let device = devices.first(where: { $0.productID == 0x19B6 }),
              let handle = device.lightingInterface else { return "N-KEY device/interface not found" }
        let open = IOHIDDeviceOpen(handle, IOOptionBits(kIOHIDOptionsTypeNone))
        guard open == kIOReturnSuccess else {
            return "probe open failed: \(Self.describe(ioReturn: open))"
        }
        defer { IOHIDDeviceClose(handle, IOOptionBits(kIOHIDOptionsTypeNone)) }

        let query: [UInt8] = [0x05, 0x20, 0x31, 0x00, 0x20]
        let probes: [[UInt8]] = [
            [0x5D, 0xB9],
            [0x5D] + Array("ASUS Tech.Inc.".utf8),
            [0x5D] + query,
        ]
        for probe in probes {
            _ = Self.sendNumberedReport(handle: handle, reportID: 0x5D, bytes: probe)
            usleep(35_000)
        }
        var reply = [UInt8](repeating: 0, count: 64)
        reply[0] = 0x5D
        var length = CFIndex(reply.count)
        let result = reply.withUnsafeMutableBufferPointer { ptr in
            IOHIDDeviceGetReport(handle, kIOHIDReportTypeFeature, CFIndex(0x5D), ptr.baseAddress!, &length)
        }
        guard result == kIOReturnSuccess, length >= 10 else {
            return "probe read failed: \(Self.describe(ioReturn: result)) len=\(length)"
        }
        let bytes = Array(reply.prefix(min(Int(length), 18)))
        let echoed = bytes.count >= 6 && Array(bytes.prefix(5)) == query
        let type = bytes.count > 9 ? bytes[9] : 0
        let name: String
        switch type {
        case 0x02: name = "multi-zone (4-zone)"
        case 0x03: name = "per-key"
        case 0x04: name = "single-zone"
        default: name = "unknown"
        }
        return String(format: "type=0x%02X (%@) echoed=%@ year=0x%02X reply=%@",
                      type, name, echoed ? "yes" : "no", bytes.count > 10 ? bytes[10] : 0,
                      bytes.map { String(format: "%02X", $0) }.joined(separator: " "))
    }

    // MARK: - Peripheral battery (G-Helper 0x12 queries)

    /// G-Helper's battery queries: keyboards 0x12 0x01 (percentage at byte 10 after the
    /// report ID), mice 0x12 0x07 (percentage at byte 4). Both packets are documented
    /// in AsusKeyboard.cs / AsusMouse.cs; Falchion uses report 0, the OMNI Harpe uses 3.
    private func batterySpec(for device: ROGDevice) -> (handle: IOHIDDevice, reportID: UInt8, keyboard: Bool)? {
        switch device.productID {
        case 0x193C:              // ROG FALCHION
            guard let handle = device.lightingInterface else { return nil }
            return (handle, 0, true)
        case 0x1A94:              // ROG HARPE ACE AIM LAB EDITION via OMNI receiver
            guard let handle = device.lightingInterface else { return nil }
            return (handle, 3, false)
        case 0x1A92:              // ROG HARPE ACE AIM LAB EDITION (USB cable)
            guard let handle = device.interfaces.first(where: { $0.usagePage == 0xFF01 && $0.usage == 1 })?.device else { return nil }
            return (handle, 0, false)
        default:
            return nil
        }
    }

    /// True for the models whose firmware exposes a battery percentage to Armoury Crate.
    func supportsBattery(_ device: ROGDevice) -> Bool {
        batterySpec(for: device) != nil
    }

    func refreshBatteryLevels() {
        for device in devices where batterySpec(for: device) != nil {
            if let answer = queryBattery(device) {
                batteryLevels[device.id] = answer.0
                batteryCharging[device.id] = answer.1
            }
        }
    }

    private func queryBattery(_ device: ROGDevice) -> (Int, Bool)? {
        guard let spec = batterySpec(for: device) else { return nil }
        if batteryCollector == nil { batteryCollector = HIDReplyCollector() }
        let collector = batteryCollector!
        IOHIDDeviceRegisterInputReportCallback(spec.handle, collector.buffer, 64, hidReplyCallback,
                                               Unmanaged.passUnretained(collector).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(spec.handle, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        guard IOHIDDeviceOpen(spec.handle, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return nil }
        defer { IOHIDDeviceClose(spec.handle, IOOptionBits(kIOHIDOptionsTypeNone)) }

        collector.reports.removeAll()
        var data = [UInt8](repeating: 0, count: 64)
        if spec.reportID == 0 {
            data[0] = 0x12
            data[1] = spec.keyboard ? 0x01 : 0x07
        } else {
            data[0] = spec.reportID
            data[1] = 0x12
            data[2] = 0x07
        }
        let written = data.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(spec.handle, kIOHIDReportTypeOutput, CFIndex(spec.reportID), $0.baseAddress!, 64)
        }
        guard written == kIOReturnSuccess else { return nil }

        let deadline = Date().addingTimeInterval(0.3)
        while Date() < deadline {
            for report in collector.reports {
                if let answer = parseBattery(report, keyboard: spec.keyboard) { return answer }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.003))
        }
        return nil
    }

    private func parseBattery(_ report: [UInt8], keyboard: Bool) -> (Int, Bool)? {
        guard report.count >= 12 else { return nil }
        let command: UInt8 = keyboard ? 0x01 : 0x07
        let offset: Int
        if report[0] == 0x12 && report[1] == command {
            offset = 0
        } else if (report[0] == 0x00 || report[0] == 0x03) && report[1] == 0x12 && report[2] == command {
            offset = 1
        } else {
            return nil
        }
        let levelIndex = keyboard ? offset + 10 : offset + 4
        let chargeIndex = keyboard ? offset + 8 : offset + 9
        guard report.count > max(levelIndex, chargeIndex) else { return nil }
        let level = Int(report[levelIndex])
        guard level <= 100 else { return nil }
        return (level, report[chargeIndex] != 0)
    }

    /// Re-query paired OMNI devices and re-scan HID.
    func rescan() {
        omniQueryAttempted = false
        omniMousePID = nil
        refreshNow()
    }

    /// Read the OMNI receiver's paired-device list using its channel-1 report 0x01 0xA0.
    /// The response carries 16-bit PIDs in slots at offsets 5, 9, 13 … (we need 0x1A94).
    private func queryOMNIPairedMouse(using omni: ROGDevice) -> Int? {
        guard let iface = omni.interfaces.first(where: { $0.usagePage == 0xFF02 && $0.usage == 1 })?.device else {
            return nil
        }
        let collector = HIDReplyCollector()
        omniCollector = collector
        IOHIDDeviceRegisterInputReportCallback(iface, collector.buffer, 64, hidReplyCallback,
                                               Unmanaged.passUnretained(collector).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(iface, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        guard IOHIDDeviceOpen(iface, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return nil }
        defer { IOHIDDeviceClose(iface, IOOptionBits(kIOHIDOptionsTypeNone)) }

        var request = [UInt8](repeating: 0, count: 64)
        request[0] = 0x01
        request[1] = 0xA0
        let wr = request.withUnsafeBufferPointer { pointer in
            IOHIDDeviceSetReport(iface, kIOHIDReportTypeOutput, 1, pointer.baseAddress!, 64)
        }
        guard wr == kIOReturnSuccess else { return nil }
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))

        for report in collector.reports where report.count >= 7 && report[0] == 0x01 {
            for offset in stride(from: 5, to: report.count - 1, by: 4) {
                let pid = Int(report[offset]) | (Int(report[offset + 1]) << 8)
                if pid == 0 { break }
                if pid == 0x1A94 { return pid }
            }
        }
        return nil
    }

    private static func inferKind(name: String, interfaces: [ROGInterfaceInfo]) -> ROGDeviceKind {
        let lowered = name.lowercased()
        if lowered.contains("receiver") { return .receiver }
        if lowered.contains("delta") || lowered.contains("headset") || lowered.contains("cetra") { return .headset }
        if lowered.contains("falchion") || lowered.contains("azoth") || lowered.contains("scope") { return .keyboard }
        if interfaces.contains(where: { $0.usagePage == 1 && ($0.usage == 6 || $0.usage == 7) }) { return .keyboard }
        if interfaces.contains(where: { $0.usagePage == 1 && $0.usage == 2 }) { return .mouse }
        return .unknown
    }

    private static func intProperty(_ device: IOHIDDevice, _ key: String) -> Int? {
        if let value = IOHIDDeviceGetProperty(device, key as CFString) as? Int { return value }
        if let number = IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber { return number.intValue }
        return nil
    }

    // MARK: - Lighting

    func setting(for deviceID: String) -> LightingSetting {
        lightingSettings[deviceID] ?? LightingSetting()
    }

    func updateSetting(_ setting: LightingSetting, for deviceID: String) {
        lightingSettings[deviceID] = setting
    }

    /// Apply a lighting setting to a supported ROG device. Returns nil on success.
    func applyLighting(to device: ROGDevice, setting: LightingSetting) -> String? {
        let error = applyLightingHardware(to: device, setting: setting)
        if error == nil { updateSetting(setting, for: device.id) }
        return error
    }

    /// Send an Aura Sync batch. All devices are opened and written in parallel,
    /// so an ACK-heavy device (for example DELTA S) no longer holds up the laptop
    /// or external keyboards. `group.wait()` intentionally keeps batches serial:
    /// a newer debounced selection cannot overlap an older write to the same device.
    func applyLightingSimultaneously(_ requests: [(device: ROGDevice, setting: LightingSetting)]) -> [String: String] {
        guard !requests.isEmpty else { return [:] }
        let started = Date()
        let lock = NSLock()
        var failures: [String: String] = [:]
        let group = DispatchGroup()
        let queue = DispatchQueue.global(qos: .userInitiated)
        let runLoopRequests = requests.filter { $0.device.lightingSupport == .auraHeadsetDeltaS }
        let backgroundRequests = requests.filter { $0.device.lightingSupport != .auraHeadsetDeltaS }
        for request in backgroundRequests {
            group.enter()
            queue.async {
                let error = self.applyLightingHardware(to: request.device, setting: request.setting)
                if let error {
                    lock.lock()
                    failures[request.device.id] = error
                    lock.unlock()
                }
                group.leave()
            }
        }
        // DELTA S registers an IOHID input callback and waits for ACKs on the
        // current RunLoop. IOHIDDeviceScheduleWithRunLoop must stay on the main
        // run loop (moving it to a GCD worker crashes with EXC_BAD_INSTRUCTION in
        // CFRunLoopRemoveSource). Run it here while the other devices are being
        // written concurrently on the background queue.
        for request in runLoopRequests {
            let error = applyLightingHardware(to: request.device, setting: request.setting)
            if let error {
                lock.lock()
                failures[request.device.id] = error
                lock.unlock()
            }
        }
        group.wait()
        for request in requests where failures[request.device.id] == nil {
            updateSetting(request.setting, for: request.device.id)
        }
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        NSLog("ArmouryCrate Aura Sync parallel apply: %d devices in %d ms", requests.count, elapsed)
        return failures
    }

    /// Hardware-only portion of lighting application; safe to call off MainActor.
    nonisolated private func applyLightingHardware(to device: ROGDevice, setting: LightingSetting) -> String? {
        guard device.lightingSupport.isControllable else {
            return L("该设备暂不支持灯光控制。")
        }
        guard let handle = device.lightingInterface else {
            return L("未找到可用的灯光 HID 接口。")
        }
        let result = IOHIDDeviceOpen(handle, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            if device.lightingSupport == .auraLaptopKeyboard {
                return L("内建键盘需要 macOS「输入监控」权限：请在 系统设置 → 隐私与安全性 → 输入监控 中允许 Armoury Crate，然后重新打开应用。")
            }
            return L("无法打开 HID 设备：\(Self.describe(ioReturn: result))")
        }
        defer { IOHIDDeviceClose(handle, IOOptionBits(kIOHIDOptionsTypeNone)) }

        let error: String?
        switch device.lightingSupport {
        case .auraKeyboard: error = applyFalchion(handle: handle, setting: setting)
        case .auraKeyboardChunked: error = applyHFX(handle: handle, setting: setting)
        case .auraKeyboardStandard: error = applyStandardKeyboard(handle: handle, setting: setting)
        case .auraLaptopKeyboard: error = applyLaptop(handle: handle, setting: setting)
        case .auraMouseOmni: error = applyMouse(handle: handle, setting: setting)
        case .auraHeadsetDeltaS: error = applyDeltaS(handle: handle, setting: setting)
        case .auraHeadsetPelta: error = applyPeltaHeadset(handle: handle, setting: setting)
        default: error = L("该设备暂不支持灯光控制。")
        }
        NSLog("ArmouryCrate HID apply: %@ [%@] -> %@", device.name, setting.effect.rawValue, error ?? "OK")
        return error
    }

    // MARK: ROG STRIX FLARE II ANIMATE (standard Aura 0x51 0x2C effects)

    nonisolated private func applyStandardKeyboard(handle: IOHIDDevice, setting: LightingSetting) -> String? {
        let report = Self.effectReport(setting: setting)
        let writeResult = Self.sendReport(handle: handle, report: report)
        if writeResult != kIOReturnSuccess {
            return L("写入光效数据失败：\(Self.describe(ioReturn: writeResult))")
        }
        usleep(25_000)
        return nil
    }

    // MARK: FALCHION (direct per-LED static + single-packet firmware effects)

    nonisolated private func applyFalchion(handle: IOHIDDevice, setting: LightingSetting) -> String? {
        if setting.enabled && setting.effect != .staticColor {
            let writeResult = Self.sendReport(handle: handle, report: Self.effectReport(setting: setting))
            if writeResult != kIOReturnSuccess {
                return L("写入光效数据失败：\(Self.describe(ioReturn: writeResult))")
            }
            usleep(25_000)
            return nil
        }
        let ledCodes = Self.falchionAuraLEDCodes
        let (red, green, blue) = setting.rgb
        var index = 0
        while index < ledCodes.count {
            let count = min(15, ledCodes.count - index)
            var report = [UInt8](repeating: 0, count: 65)
            report[1] = 0xC0
            report[2] = 0x81
            report[3] = UInt8(count)
            for slot in 0..<count {
                let base = 5 + slot * 4
                report[base] = ledCodes[index + slot]
                report[base + 1] = red
                report[base + 2] = green
                report[base + 3] = blue
            }
            let writeResult = Self.sendReport(handle: handle, report: report)
            if writeResult != kIOReturnSuccess {
                return L("写入灯光数据失败：\(Self.describe(ioReturn: writeResult))")
            }
            usleep(25_000)
            index += count
        }
        return nil
    }

    // MARK: FALCHION ACE HFX (firmware effects, chunked wave)

    nonisolated private func applyHFX(handle: IOHIDDevice, setting: LightingSetting) -> String? {
        if setting.effect == .staticColor || !setting.enabled {
            let writeResult = Self.sendReport(handle: handle, report: Self.staticEffectReport(setting: setting))
            if writeResult != kIOReturnSuccess {
                return L("写入灯光数据失败：\(Self.describe(ioReturn: writeResult))")
            }
            usleep(25_000)
            return nil
        }
        if setting.effect == .rainbowWave {
            for tag in [2, 1, 0] {
                var report = [UInt8](repeating: 0, count: 65)
                report[1] = 0x51
                report[2] = 0x2C
                report[3] = setting.effect.modeByte
                report[4] = UInt8(tag)
                if tag == 2 {
                    report[5] = setting.effectSpeedByte
                    report[6] = setting.effectBrightnessByte
                    report[7] = 1
                    report[9] = 0x02
                }
                let writeResult = Self.sendReport(handle: handle, report: report)
                if writeResult != kIOReturnSuccess {
                    return L("写入彩虹波浪分块失败（tag \(tag)）：\(Self.describe(ioReturn: writeResult))")
                }
                usleep(25_000)
            }
            return nil
        }
        let writeResult = Self.sendReport(handle: handle, report: Self.effectReport(setting: setting))
        if writeResult != kIOReturnSuccess {
            return L("写入光效数据失败：\(Self.describe(ioReturn: writeResult))")
        }
        usleep(25_000)
        return nil
    }

    // MARK: Built-in N-KEY keyboard (asusd 5D Aura protocol)

    nonisolated private func applyLaptop(handle: IOHIDDevice, setting: LightingSetting) -> String? {
        let mode: UInt8 = setting.enabled ? setting.effect.laptopModeByte : 0
        let speeds: [UInt8] = [0, 0xE1, 0xEB, 0xF5]     // low / med / high (asusd)
        let speed = speeds[min(3, max(1, setting.speed))]
        var color: (UInt8, UInt8, UInt8) = (0, 0, 0)
        if setting.enabled {
            color = setting.effect.usesColor ? setting.rawRGB : (255, 255, 255)
        }
        var effect = [UInt8](repeating: 0, count: 17)
        effect[0] = 0x5D
        effect[1] = 0xB3
        effect[2] = 0x00                  // zone 0 = all zones
        effect[3] = mode
        effect[4] = color.0
        effect[5] = color.1
        effect[6] = color.2
        effect[7] = speed
        effect[8] = 0x00                  // direction (not exposed in the UI)
        let set = [UInt8]([0x5D, 0xB5] + [UInt8](repeating: 0, count: 15))
        let apply = [UInt8]([0x5D, 0xB4] + [UInt8](repeating: 0, count: 15))
        for packet in [effect, set, apply] {
            let r = Self.sendNumberedReport(handle: handle, reportID: 0x5D, bytes: packet)
            if r != kIOReturnSuccess {
                return L("内建键盘 Aura 写入失败：\(Self.describe(ioReturn: r))")
            }
            usleep(12_000)
        }
        return nil
    }

    // MARK: OMNI mouse (ROG HARPE ACE AIM LAB EDITION, scroll-wheel lighting)

    nonisolated private func applyMouse(handle: IOHIDDevice, setting: LightingSetting) -> String? {
        var mode: UInt8 = 0
        if !setting.enabled {
            mode = 0xF0                    // LightingMode.Off
        } else {
            switch setting.effect {
            case .breathing: mode = 1
            case .spectrumCycle: mode = 2
            case .reactive: mode = 4
            default: mode = 0
            }
        }
        let (red, green, blue) = (setting.enabled && setting.effect.usesColor) ? setting.rawRGB : (0, 0, 0)
        var packet = [UInt8](repeating: 0, count: 64)
        packet[0] = 0x03
        packet[1] = 0x51
        packet[2] = 0x28
        packet[3] = 0x01                  // LightingZone.Scrollwheel
        packet[4] = 0x00
        packet[5] = mode
        packet[6] = setting.effectBrightnessByte
        packet[7] = red
        packet[8] = green
        packet[9] = blue
        let writeResult = Self.sendNumberedReport(handle: handle, reportID: 3, bytes: packet)
        if writeResult != kIOReturnSuccess {
            return L("OMNI 鼠标灯效写入失败：\(Self.describe(ioReturn: writeResult))")
        }
        usleep(15_000)
        var flush = [UInt8](repeating: 0, count: 64)
        flush[0] = 0x03
        flush[1] = 0x50
        flush[2] = 0x03
        let flushResult = Self.sendNumberedReport(handle: handle, reportID: 3, bytes: flush)
        if flushResult != kIOReturnSuccess {
            return L("OMNI 鼠标设置提交失败：\(Self.describe(ioReturn: flushResult))")
        }
        usleep(15_000)
        return nil
    }

    // MARK: ROG DELTA S headset (two earcup I2C-bridge LED controllers)

    /// Diagnostics: read Delta S status (0x12 0x13) and light config (0x12 0x03).
    /// G-Helper's ParseLighting reads mode from config[5], brightness config[6], colour config[7..9].
    func deltaSLightingStateSummary() -> String {
        usleep(300_000)
        guard let device = devices.first(where: { $0.productID == 0x1943 }), let handle = device.lightingInterface else {
            return "no Delta S"
        }
        if deltaSCollector == nil { deltaSCollector = HIDReplyCollector() }
        let collector = deltaSCollector!
        IOHIDDeviceRegisterInputReportCallback(handle, collector.buffer, 64, hidReplyCallback,
                                               Unmanaged.passUnretained(collector).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(handle, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        guard IOHIDDeviceOpen(handle, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return "open failed" }
        defer { IOHIDDeviceClose(handle, IOOptionBits(kIOHIDOptionsTypeNone)) }

        func read(_ command: UInt8) -> [UInt8]? {
            var data = [UInt8](repeating: 0, count: 64)
            data[0] = 0xCC; data[1] = 0x12; data[2] = command
            collector.reports.removeAll()
            let wr = data.withUnsafeBufferPointer {
                IOHIDDeviceSetReport(handle, kIOHIDReportTypeOutput, 0, $0.baseAddress!, 64)
            }
            guard wr == kIOReturnSuccess else { return nil }
            let deadline = Date().addingTimeInterval(0.5)
            while Date() < deadline {
                for r in collector.reports where r.count >= 12 && r[0] == 0xCC && r[1] == 0x12 && r[2] == command {
                    return r
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.003))
            }
            return nil
        }
        let status = read(0x13)
        let config = read(0x03)
        func hex(_ r: [UInt8]?) -> String {
            guard let r else { return "nil" }
            return r.prefix(16).map { String(format: "%02X", $0) }.joined(separator: " ")
        }
        var summary = "status=[" + hex(status) + "] config=[" + hex(config) + "]"
        if let c = config, c.count >= 12 {
            summary += " mode=\(c[5]) brightness=\(c[6]) rgb=\(c[7]),\(c[8]),\(c[9])"
        }
        return summary
    }

    // MARK: ROG PELTA headset (0xCC vendor reports through the 2.4GHz dongle)

    /// Read the PELTA's light on/off (0x12 0x13) and config (0x12 0x03).
    func peltaLightingStateSummary() -> String {
        usleep(200_000)
        guard let device = devices.first(where: { $0.productID == 0x1B84 }), let handle = device.lightingInterface else {
            return "no Pelta"
        }
        if peltaCollector == nil { peltaCollector = HIDReplyCollector() }
        let collector = peltaCollector!
        IOHIDDeviceRegisterInputReportCallback(handle, collector.buffer, 64, hidReplyCallback,
                                               Unmanaged.passUnretained(collector).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(handle, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        guard IOHIDDeviceOpen(handle, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return "open failed" }
        defer { IOHIDDeviceClose(handle, IOOptionBits(kIOHIDOptionsTypeNone)) }

        func read(_ command: UInt8) -> [UInt8]? {
            var data = [UInt8](repeating: 0, count: 64)
            data[0] = 0xCC; data[1] = 0x12; data[2] = command
            collector.reports.removeAll()
            let wr = data.withUnsafeBufferPointer {
                IOHIDDeviceSetReport(handle, kIOHIDReportTypeOutput, 0xCC, $0.baseAddress!, 64)
            }
            guard wr == kIOReturnSuccess else { return nil }
            let deadline = Date().addingTimeInterval(0.6)
            while Date() < deadline {
                for r in collector.reports where r.count >= 12 && r[0] == 0xCC && r[1] == 0x12 && r[2] == command {
                    return r
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.003))
            }
            return nil
        }
        let status = read(0x13)
        let config = read(0x03)
        func hex(_ r: [UInt8]?) -> String {
            guard let r else { return "nil" }
            return r.prefix(12).map { String(format: "%02X", $0) }.joined(separator: " ")
        }
        var summary = "on=[" + hex(status) + "] cfg=[" + hex(config) + "]"
        if let c = config, c.count >= 10 {
            summary += " mode=\(c[5]) brightness=\(c[6]) rgb=\(c[7]),\(c[8]),\(c[9])"
        }
        return summary
    }

    nonisolated private func applyPeltaHeadset(handle: IOHIDDevice, setting: LightingSetting) -> String? {
        var report = [UInt8](repeating: 0, count: 64)
        report[0] = 0xCC
        report[1] = 0x51
        report[2] = 0x28
        report[3] = 0x00
        report[4] = 0x00
        if !setting.enabled {
            report[5] = 1
            report[6] = 0
            report[7] = 0; report[8] = 0; report[9] = 0xFF   // pelta-ctl lighting_off()
        } else {
            switch setting.effect {
            case .breathing: report[5] = 2
            case .strobing: report[5] = 3
            case .spectrumCycle: report[5] = 4
            default: report[5] = 1
            }
            report[6] = UInt8(max(0, min(100, Int((setting.brightness * 100).rounded()))))
            let (red, green, blue) = setting.rawRGB
            report[7] = red; report[8] = green; report[9] = blue
        }
        let writeResult = IOHIDDeviceSetReport(handle, kIOHIDReportTypeOutput, 0xCC,
                                               &report, CFIndex(report.count))
        if writeResult != kIOReturnSuccess {
            return L("写入 PELTA 灯光失败：\(Self.describe(ioReturn: writeResult))")
        }
        usleep(25_000)
        return nil
    }

    nonisolated private func applyDeltaS(handle: IOHIDDevice, setting: LightingSetting) -> String? {
        // Every Delta S command must be ACKed (echoed) before the next one is sent.
        // G-Helper's WriteForResponse is synchronous; firing ~40 commands with a fixed
        // sleep alone left the headset's I2C bridge lighting unchanged.
        // Keep the collector alive on the manager: an input-report callback registered
        // with a run loop can still fire after applyDeltaS returns. (A local collector
        // produced a dangling-context SIGSEGV on the second lighting application.)
        if deltaSCollector == nil { deltaSCollector = HIDReplyCollector() }
        let collector = deltaSCollector!
        IOHIDDeviceRegisterInputReportCallback(handle, collector.buffer, 64, hidReplyCallback,
                                               Unmanaged.passUnretained(collector).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(handle, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)

        func send(_ bytes: [UInt8]) -> Bool {
            var data = bytes
            if data.count < 64 { data += [UInt8](repeating: 0, count: 64 - data.count) }
            if data.count > 64 { data = Array(data.prefix(64)) }
            collector.reports.removeAll()
            RunLoop.current.run(until: Date().addingTimeInterval(0.002))
            collector.reports.removeAll()
            let r = data.withUnsafeBufferPointer { buffer in
                IOHIDDeviceSetReport(handle, kIOHIDReportTypeOutput, 0, buffer.baseAddress!, 64)
            }
            guard r == kIOReturnSuccess else { return false }
            let deadline = Date().addingTimeInterval(0.25)
            while Date() < deadline {
                for report in collector.reports where report.count >= 7 {
                    if report[1] == data[1] && report[2] == data[2] {
                        if report[5] == 0xFF && report[6] == 0xAA { return false }   // firmware NAK
                        return true
                    }
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.003))
            }
            return false
        }
        func register(_ controller: UInt8, _ reg: UInt8, _ payload: [UInt8]) -> Bool {
            return send([0xCC, 0x80, 0x00, controller, 0x00, 0x01, reg, UInt8(payload.count)] + payload)
        }
        func pause(_ paused: Bool) -> Bool {
            return send([0xCC, 0x60, 0x10, 0x00, 0x00, paused ? 0x00 : 0x01])
        }
        var ok = true
        func frame(_ mode: UInt8, _ color: (UInt8, UInt8, UInt8)?) {
            guard ok else { return }
            ok = pause(true)
            if let c = color {
                var leds: [UInt8] = [0x18]
                for _ in 0..<8 { leds += [c.0, c.2, c.1] }   // controllers take R B G
                for controller: UInt8 in [0xCC, 0xCE] {
                    ok = ok && register(controller, 0x00, [0x81, 0x60])
                    ok = ok && register(controller, 0x03, leds)
                }
                guard ok else { return }
                ok = pause(false)
                ok = ok && pause(true)
            }
            guard ok else { return }
            var config = [UInt8](repeating: 0, count: 17)
            config[0] = 0x10
            config[2] = mode
            config[16] = 0x01
            for controller: UInt8 in [0xCC, 0xCE] {
                ok = ok && register(controller, 0x00, [0x80, 0x20])
                ok = ok && register(controller, 0x03, config)
            }
            for commit: UInt8 in [0x55, 0xAA] {
                for controller: UInt8 in [0xCC, 0xCE] {
                    ok = ok && register(controller, 0x00, [0x80, 0xA0])
                    ok = ok && register(controller, 0x01, [commit])
                }
                usleep(20_000)
            }
            ok = ok && pause(false)
        }

        // If the headset was left in Aura "Music" (direct) mode by Armoury Crate,
        // ordinary lighting frames are ignored until direct mode is switched off.
        // This mirrors G-Helper's ExitMusic(): PauseBus(true); SetDirectMode(false); PauseBus(false).
        _ = pause(true)
        for controller: UInt8 in [0xCC, 0xCE] {
            ok = ok && register(controller, 0x00, [0x80, 0x20])
            ok = ok && register(controller, 0x01, [0x00])
            ok = ok && register(controller, 0x00, [0x80, 0x2F])
            ok = ok && register(controller, 0x01, [0x01])
        }
        _ = pause(false)
        guard ok else { return L("ROG DELTA S 退出音乐灯效模式失败") }

        let raw = setting.rawRGB
        if !setting.enabled {
            frame(1, (0, 0, 0))
            frame(1, (0, 0, 0))
            return ok ? nil : L("ROG DELTA S 关闭灯效失败")
        }
        var mode: UInt8 = 1
        switch setting.effect {
        case .breathing: mode = 2
        case .strobing: mode = 3
        case .spectrumCycle: mode = 4
        case .rainbowWave: mode = 5
        default: mode = 1
        }
        let hasColor = setting.effect != .spectrumCycle && setting.effect != .rainbowWave
        if hasColor {
            frame(mode, (0, 0, 0))
            frame(mode, raw)
        } else {
            frame(mode, nil)
            frame(mode, nil)
        }
        return ok ? nil : L("ROG DELTA S 灯效写入失败")
    }

    nonisolated private static func sendNumberedReport(handle: IOHIDDevice, reportID: UInt8, bytes: [UInt8]) -> IOReturn {
        var data = bytes
        if data.isEmpty || data[0] != reportID { data.insert(reportID, at: 0) }
        if data.count < 64 { data += [UInt8](repeating: 0, count: 64 - data.count) }
        if data.count > 64 { data = Array(data.prefix(64)) }
        return data.withUnsafeBufferPointer { pointer in
            IOHIDDeviceSetReport(handle, kIOHIDReportTypeOutput, CFIndex(reportID), pointer.baseAddress!, 64)
        }
    }

    /// HFX has its own key layout, so solid colour uses the firmware Static mode (0x00).
    /// Black + brightness 0 = lights off.
    nonisolated static func staticEffectReport(setting: LightingSetting) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: 65)
        report[1] = 0x51
        report[2] = 0x2C
        report[3] = 0x00
        report[5] = 30
        report[6] = setting.enabled ? setting.effectBrightnessByte : 0
        report[7] = 0
        report[9] = 0x02
        if setting.enabled {
            let (red, green, blue) = setting.rawRGB
            report[10] = red
            report[11] = green
            report[12] = blue
        }
        return report
    }

    nonisolated private static func sendReport(handle: IOHIDDevice, report: [UInt8]) -> IOReturn {
        // Per hidapi semantics: when the first byte is 0x00, the report ID is 0 and the
        // 64 bytes after it are the actual report payload.
        let reportID = report[0]
        let payload = Array(report.dropFirst())
        return payload.withUnsafeBufferPointer { pointer in
            IOHIDDeviceSetReport(handle,
                                 kIOHIDReportTypeOutput,
                                 CFIndex(reportID),
                                 pointer.baseAddress!,
                                 CFIndex(payload.count))
        }
    }

    /// Builds the 65-byte `0x51 0x2C` firmware effect command.
    ///
    /// The original OpenRGB byte layout (color_mode = 16 for single-colour effects, an empty
    /// 7-slot palette for wave) was ACKed by the FALCHION but three effects did not animate.
    /// G-Helper's actively-tested AsusKeyboard::BuildAuraPacket sends instead:
    ///   [7] colour mode: 0 = solid/single colour, 1 = random/firmware colours; 16 is for TWO
    ///       alternating colours, not the single-colour case.
    ///   [8] direction: 0 for wave (G-Helper does not set an OpenRGB direction value here).
    ///   [10..12] primary colour. (colour2 / background stay black; we expose one colour.)
    ///   brightness is a 0…100 percentage, speed is 255 (slow) / 30 (normal) / 10 (fast).
    nonisolated static func effectReport(setting: LightingSetting) -> [UInt8] {
        let effect = setting.effect
        var report = [UInt8](repeating: 0, count: 65)
        report[0] = 0x00
        report[1] = 0x51
        report[2] = 0x2C
        report[3] = effect.modeByte
        report[4] = 0x00
        report[5] = setting.effectSpeedByte
        report[6] = setting.effectBrightnessByte
        report[7] = 0x00
        report[8] = 0x00
        report[9] = 0x02                              // per-LED keyboard marker

        // OpenRGB's per-LED Aura packets: Wave and Ripple carry percentage-positioned
        // colour stops (up to 7), Quicksand carries 6 colours. Other colour modes use
        // one primary colour at 10..12.
        if effect == .rainbowWave || effect == .ripple {
            let stops = Self.auraColorStops
            report[10] = UInt8(stops.count)
            for (i, color) in stops.enumerated() {
                report[11 + i * 4] = UInt8((100 * (i + 1)) / stops.count)
                report[12 + i * 4] = color.0
                report[13 + i * 4] = color.1
                report[14 + i * 4] = color.2
            }
        } else if effect == .quicksand {
            let stops = Array(Self.auraColorStops.prefix(6))
            for (i, color) in stops.enumerated() {
                report[10 + i * 3] = color.0
                report[11 + i * 3] = color.1
                report[12 + i * 3] = color.2
            }
        } else if effect.usesColor {
            let (red, green, blue) = setting.rawRGB
            report[10] = red
            report[11] = green
            report[12] = blue
        }
        return report
    }

    /// Seven-position Aura colour stop used by Wave / Ripple / Quicksand.
    nonisolated private static let auraColorStops: [(UInt8, UInt8, UInt8)] = [
        (255, 0, 0), (255, 128, 0), (255, 255, 0), (0, 255, 0),
        (0, 255, 255), (0, 0, 255), (150, 0, 255),
    ]

    /// Safe AniMe Matrix frame write (interface 0xFF02, unnumbered 1024-byte report).
    /// No report ID prefix; macOS takes reportID 0 and a 1024-byte payload.
    func writeAniMeMatrixFrame(for device: ROGDevice, levels: [UInt8], brightness: Double) -> String? {
        guard let handle = device.animeMatrixInterface else { return L("没有找到 AniMe Matrix 接口") }
        guard levels.count == AniMeMatrix.ledCount else { return L("AniMe Matrix 帧长度不对") }
        let frame = AniMeMatrix.frame(levels: levels, brightness: brightness)
        let opened = IOHIDDeviceOpen(handle, IOOptionBits(kIOHIDOptionsTypeNone))
        guard opened == kIOReturnSuccess else {
            return L("打开 AniMe Matrix 接口失败：\(Self.describe(ioReturn: opened))")
        }
        defer { IOHIDDeviceClose(handle, IOOptionBits(kIOHIDOptionsTypeNone)) }
        let result = frame.withUnsafeBufferPointer { pointer in
            IOHIDDeviceSetReport(handle, kIOHIDReportTypeOutput, 0, pointer.baseAddress!, CFIndex(frame.count))
        }
        guard result == kIOReturnSuccess else {
            return L("写入 AniMe Matrix 帧失败：\(Self.describe(ioReturn: result))")
        }
        usleep(12_000)
        return nil
    }

    // MARK: - Official AniMe animation playback

    /// Start (or restart) an official animation. Runs on the manager's run loop,
    /// so it survives navigation away from AniMe Vision and keyboard detail tabs.
    func startOfficialPlayback(_ animation: OfficialAniMeAnimation, brightness: Double) -> String? {
        stopOfficialPlayback()
        guard let device = devices.first(where: { $0.animeMatrixInterface != nil }) else {
            return L("没有找到 AniMe Matrix 键盘")
        }
        guard let frames = AniMeMatrix.officialFrames(for: animation), !frames.isEmpty else {
            return L("读取官方灯效失败：\(animation.title)")
        }
        officialAnimation = animation
        officialDeviceID = device.id
        officialFrames = frames
        officialFrameIndex = 0
        officialPlaybackID = animation.id
        officialPlaybackBrightness = max(0, min(1, brightness))
        officialPlaybackFrame = frames[0]
        officialPlaybackIsPlaying = true

        if let error = writeAniMeMatrixFrame(for: device, levels: frames[0], brightness: officialPlaybackBrightness) {
            officialPlaybackIsPlaying = false
            return error
        }

        let step = max(1, Int((animation.fps / 14.0).rounded()))
        let interval = Double(step) / animation.fps
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.advanceOfficialPlayback() }
        }
        officialTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        return nil
    }

    func stopOfficialPlayback() {
        officialTimer?.invalidate()
        officialTimer = nil
        officialPlaybackIsPlaying = false
    }

    func setOfficialPlaybackBrightness(_ value: Double) {
        officialPlaybackBrightness = max(0, min(1, value))
    }

    private func advanceOfficialPlayback() {
        guard officialPlaybackIsPlaying, let animation = officialAnimation,
              let deviceID = officialDeviceID,
              let device = devices.first(where: { $0.id == deviceID }),
              !officialFrames.isEmpty else {
            stopOfficialPlayback()
            return
        }
        let step = max(1, Int((animation.fps / 14.0).rounded()))
        officialFrameIndex = (officialFrameIndex + step) % officialFrames.count
        let frame = officialFrames[officialFrameIndex]
        if writeAniMeMatrixFrame(for: device, levels: frame,
                                 brightness: officialPlaybackBrightness) != nil {
            stopOfficialPlayback()
            return
        }
        officialPlaybackFrame = frame
    }

    nonisolated private static func describe(ioReturn: IOReturn) -> String {
        String(format: "0x%08X", ioReturn)
    }

    // MARK: - Persistence

    private func loadLighting() {
        guard let data = defaults.data(forKey: "rogLightingSettings"),
              let decoded = try? JSONDecoder().decode([String: LightingSetting].self, from: data) else { return }
        lightingSettings = decoded
    }

    private func persistLighting() {
        if let data = try? JSONEncoder().encode(lightingSettings) {
            defaults.set(data, forKey: "rogLightingSettings")
        }
    }
}


/// Collects HID input reports for a single short, synchronous query (used by the OMNI receiver).
final class HIDReplyCollector {
    var reports: [[UInt8]] = []
    let buffer: UnsafeMutablePointer<UInt8>

    init() {
        buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        buffer.initialize(repeating: 0, count: 64)
    }

    deinit {
        buffer.deinitialize(count: 64)
        buffer.deallocate()
    }
}

private let hidReplyCallback: IOHIDReportCallback = { context, _, _, _, _, report, length in
    guard let context = context else { return }
    let collector = Unmanaged<HIDReplyCollector>.fromOpaque(context).takeUnretainedValue()
    collector.reports.append(Array(UnsafeBufferPointer(start: report, count: length)))
}


/// Called by IOHIDManager when a matching ASUS HID device is added or removed.
private let rogDeviceChangedCallback: IOHIDDeviceCallback = { context, _, _, _ in
    guard let context else { return }
    let manager = Unmanaged<ROGPeripheralManager>.fromOpaque(context).takeUnretainedValue()
    DispatchQueue.main.async { manager.refreshNow() }
    // IOHIDManager sometimes delivers the removal callback just before its device snapshot updates.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { manager.refreshNow() }
}
