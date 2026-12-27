import SwiftUI
import AppKit
import IOKit.hid

struct ROGView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var peripherals: ROGPeripheralManager

    private var externalDevices: [ROGDevice] {
        peripherals.devices.filter { !$0.isBuiltIn }
    }

    private var supportedCount: Int {
        peripherals.devices.filter { $0.lightingSupport.isControllable }.count
    }

    var body: some View {
        let accent = app.accentTheme
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header(accent: accent)
                summaryCard(accent: accent)

                if peripherals.devices.isEmpty {
                    emptyState(accent: accent)
                } else {
                    ForEach(peripherals.devices) { device in
                        deviceCard(device, accent: accent)
                    }
                }

                footerNote(accent: accent)
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 26)
        }
    }

    private func header(accent: AccentTheme) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("灯效 & Aura Sync")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)
                Text("ROG PERIPHERALS  //  HID  AURA  LIGHTING")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer()
            Button {
                peripherals.rescan()
            } label: {
                Label("重新扫描", systemImage: "arrow.clockwise")
            }
            .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
        }
    }

    private func summaryCard(accent: AccentTheme) -> some View {
        HStack(spacing: 0) {
            summaryTile("已识别 ROG 外设", "\(externalDevices.count)", "devices", accent.primary)
            dividerLine
            summaryTile("支持灯光控制", "\(supportedCount)", "controlled", Pal.success)
            dividerLine
            summaryTile("HID 接口", "\(peripherals.devices.reduce(0) { $0 + $1.interfaces.count })", "interfaces", Pal.info)
            dividerLine
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    StatusDot(color: Pal.success, pulsing: true)
                    Text("自动扫描中")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                }
                Text("插拔即时刷新 · 1.5 秒兜底 · VID 0x0B05")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 13)
        .panel(radius: 14)
    }

    private var dividerLine: some View {
        Rectangle().fill(Pal.border).frame(width: 1).padding(.vertical, 4)
    }

    private func summaryTile(_ label: String, _ value: String, _ caption: String, _ tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value)
                .font(.system(size: 25, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Pal.textSecondary)
                Text(caption.uppercased())
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(Pal.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
    }

    private func emptyState(accent: AccentTheme) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "cable.connector.slash")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Pal.textTertiary)
            Text("未检测到 ASUS / ROG 外设")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Pal.textPrimary)
            Text("请连接 ROG 键盘、鼠标、耳机或接收器，随后点击「重新扫描」。")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 46)
        .panel(radius: 15)
    }

    private func deviceIcon(_ kind: ROGDeviceKind) -> String {
        switch kind {
        case .keyboard: return "keyboard.fill"
        case .mouse: return "computermouse.fill"
        case .headset: return "headphones"
        case .receiver: return "antenna.radiowaves.left.and.right"
        case .unknown: return "gamecontroller.fill"
        }
    }

    private func deviceCard(_ device: ROGDevice, accent: AccentTheme) -> some View {
        let controllable = device.lightingSupport.isControllable
        let supportTint: Color = controllable ? Pal.success : (device.isBuiltIn ? Pal.textTertiary : Pal.warning)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill((controllable ? accent.primary : Pal.textSecondary).opacity(0.10))
                    Image(systemName: deviceIcon(device.kind))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(controllable ? accent.primary : Pal.textSecondary)
                }
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Text(device.name)
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(Pal.textPrimary)
                        Tag(text: device.kind.rawValue, color: Pal.textSecondary)
                        if device.isBuiltIn {
                            Tag(text: "内建", color: Pal.info)
                        }
                    }
                    HStack(spacing: 8) {
                        Text(device.vendorProductID)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Pal.textSecondary)
                        Text("·")
                            .foregroundStyle(Pal.textTertiary)
                        Text(device.transport)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                        Text("·")
                            .foregroundStyle(Pal.textTertiary)
                        Text("SN \(device.serialDisplay)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(Pal.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    HStack(spacing: 6) {
                        ForEach(device.usagePages, id: \.self) { page in
                            Text(page)
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(Pal.textTertiary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.045)))
                        }
                        Text("\(device.interfaces.count) 个 HID 接口")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(Pal.textTertiary)
                        Spacer()
                    }
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 5) {
                        Circle().fill(supportTint).frame(width: 6, height: 6)
                        Text(device.lightingSupport.label)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(supportTint)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(supportTint.opacity(0.10)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(supportTint.opacity(0.25), lineWidth: 1))
                    if let level = peripherals.batteryLevels[device.id] {
                        HStack(spacing: 4) {
                            Image(systemName: "battery.75")
                            Text("\(level)%")
                            if peripherals.batteryCharging[device.id] == true {
                                Image(systemName: "bolt.fill")
                                    .foregroundStyle(accent.primary)
                            }
                        }
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Pal.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                    }
                }
            }

            if let note = device.notes {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(Pal.textTertiary)
                        .padding(.top, 1)
                    Text(note)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if device.lightingSupport.isControllable {
                Divider().overlay(Pal.border)
                LightingPanel(device: device, accent: accent)
            }
        }
        .padding(17)
        .panel(radius: 15)
    }

    private func footerNote(accent: AccentTheme) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Pal.textTertiary)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text("实现说明")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Pal.textSecondary)
                Text("设备通过 IOHIDManager（VID 0x0B05）枚举，图标与型号来自 HID 描述符。当前适配 ROG FALCHION（静态逐灯 + 光效）与 ROG FALCHION ACE HFX（固件静态 + 光效，波浪为 3 包分块序列）。协议按 G-Helper 的 AuraKeyboard 实现校正（参考 OpenRGB 的报文布局），无需驱动、不改固件。DELTA S、OMNI RECEIVER、内建 N-KEY 只做识别，不会发送未知数据包。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }
}

// MARK: - Lighting controls

struct LightingPanel: View {
    @EnvironmentObject var peripherals: ROGPeripheralManager
    let device: ROGDevice
    let accent: AccentTheme

    @State private var setting = LightingSetting()
    @State private var loaded = false
    @State private var feedback: String?
    @State private var feedbackIsError = false
    @State private var autoApplyReady = false
    @State private var applyWorkItem: DispatchWorkItem?

    private struct Preset: Identifiable {
        let id: String
        let red: Double
        let green: Double
        let blue: Double
    }

    private let presets: [Preset] = [
        Preset(id: "ROG 红", red: 1.0, green: 0.176, blue: 0.333),
        Preset(id: "熔岩橙", red: 1.0, green: 0.541, blue: 0.239),
        Preset(id: "电光绿", red: 0.714, green: 1.0, blue: 0.231),
        Preset(id: "赛博青", red: 0.133, green: 0.898, blue: 1.0),
        Preset(id: "钴蓝", red: 0.302, green: 0.549, blue: 1.0),
        Preset(id: "暗夜紫", red: 0.659, green: 0.522, blue: 1.0),
        Preset(id: "霓虹粉", red: 1.0, green: 0.357, blue: 0.784),
        Preset(id: "纯白", red: 0.949, green: 0.961, blue: 0.98),
    ]

    private var colorBinding: Binding<Color> {
        Binding(
            get: {
                Color(.sRGB, red: setting.red, green: setting.green, blue: setting.blue, opacity: 1)
            },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? NSColor.white
                setting.red = Double(ns.redComponent)
                setting.green = Double(ns.greenComponent)
                setting.blue = Double(ns.blueComponent)
                setting.enabled = true
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AURA 灯光")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(accent.primary)
                Text("\(transportLabel) · \(setting.effect.title)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                Spacer()
                Toggle("", isOn: $setting.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(accent.primary)
                    .controlSize(.small)
                Text(setting.enabled ? "灯光开启" : "灯光关闭")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(setting.enabled ? Pal.textSecondary : Pal.textTertiary)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6, alignment: .leading)],
                      alignment: .leading, spacing: 6) {
                ForEach(device.lightingSupport.effects) { effect in
                    effectButton(effect)
                }
            }

            if setting.effect.usesColor {
                HStack(spacing: 8) {
                    ForEach(presets) { preset in
                        let selected = isSelected(preset) && setting.enabled
                        Button {
                            setting.red = preset.red
                            setting.green = preset.green
                            setting.blue = preset.blue
                            setting.enabled = true
                        } label: {
                            Circle()
                                .fill(Color(.sRGB, red: preset.red, green: preset.green, blue: preset.blue, opacity: 1))
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle().strokeBorder(selected ? Color.white : Color.white.opacity(0.14),
                                                      lineWidth: selected ? 2 : 1)
                            )
                            .overlay(
                                Circle().strokeBorder(accent.primary.opacity(selected ? 0.9 : 0), lineWidth: 2)
                                    .padding(-3)
                            )
                            .frame(width: 28, height: 28)
                            .help(preset.id)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 4)
                    ColorPicker("自定义颜色", selection: colorBinding, supportsOpacity: false)
                        .labelsHidden()
                        .help("自定义灯光颜色")
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 10, weight: .semibold))
                    Text("「\(setting.effect.title)」使用键盘固件生成的色彩，不需要选择颜色；仍可调整亮度与速度。")
                        .font(.system(size: 10.5, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Pal.textTertiary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.03)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Pal.border, lineWidth: 1))
            }

            if device.lightingSupport.supportsBrightnessControl {
                HStack(spacing: 10) {
                    Text("亮度")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Slider(value: $setting.brightness, in: 0.05...1.0)
                        .tint(accent.primary)
                    Text("\(Int(setting.brightness * 100))%")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
                        .frame(width: 38, alignment: .trailing)
                        .monospacedDigit()
                }
            } else {
                Text(device.lightingSupport == .auraLaptopKeyboard
                     ? "内建键盘的亮度请用 Fn+F2 / F3 背光键调节；此页只写入 Aura 光效。"
                     : "ROG DELTA S 的亮度由耳机自身控制；此页写入灯效模式与颜色。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }

            if device.lightingSupport.supportsAnimationSpeed && setting.effect.hasSpeed {
                HStack(spacing: 10) {
                    Text("动画速度")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Slider(value: Binding(
                        get: { Double(setting.speed) },
                        set: { setting.speed = Int($0.rounded()) }
                    ), in: 1...3, step: 1)
                    .tint(accent.primary)
                    Text(["", "慢", "标准", "快"][min(3, max(1, setting.speed))])
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                        .frame(width: 38, alignment: .trailing)
                }
            }

            if setting.effect != .staticColor {
                Text(capabilityHint)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if device.lightingSupport == .auraLaptopKeyboard {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Pal.warning)
                    Text("macOS 把内建键盘的 HID 接口列入「输入监控」保护；首次使用需要授权。")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Pal.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button("申请权限") {
                        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
                    }
                    .buttonStyle(GhostButtonStyle(accent: accent.primary))
                    Button("系统设置") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8).fill(Pal.warning.opacity(0.055)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Pal.warning.opacity(0.18), lineWidth: 1))
            }


            HStack(spacing: 8) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(accent.primary)
                Text("点击选项立即生效 · 无需再点应用")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)

                Spacer(minLength: 8)

                if let feedback {
                    HStack(spacing: 5) {
                        Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text(feedback)
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(2)
                    }
                    .foregroundStyle(feedbackIsError ? Pal.danger : Pal.success)
                    .multilineTextAlignment(.trailing)
                }
            }
        }
        .onAppear {
            if !loaded {
                setting = peripherals.setting(for: device.id)
                if !device.lightingSupport.effects.contains(setting.effect) {
                    setting.effect = .staticColor
                }
                loaded = true
                DispatchQueue.main.async { autoApplyReady = true }
            }
        }
        .onChange(of: setting) { _, _ in
            guard autoApplyReady else { return }
            scheduleApply()
        }
        .onDisappear {
            applyWorkItem?.cancel()
            applyWorkItem = nil
        }
    }

    /// Every click, color pick or slider movement writes to the device after a short
    /// debounce (so dragging a slider does not flood the HID endpoint).
    private func scheduleApply() {
        applyWorkItem?.cancel()
        let work = DispatchWorkItem { apply() }
        applyWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
    }

    private var transportLabel: String {
        switch device.lightingSupport {
        case .auraKeyboard, .auraKeyboardChunked: return "Aura USB Keyboard"
        case .auraLaptopKeyboard: return "Aura Keyboard (N-KEY)"
        case .auraMouseOmni: return "Aura Mouse (OMNI)"
        case .auraHeadsetDeltaS: return "Aura Headset (DELTA S)"
        default: return "Aura"
        }
    }

    private var capabilityHint: String {
        switch device.lightingSupport {
        case .auraLaptopKeyboard:
            return "由内建键盘 Aura 固件执行（asusd 0x5D 协议）；速度三档，方向固定。"
        case .auraHeadsetDeltaS:
            return "双耳罩同步的耳机固件灯效（G-Helper I2C-bridge 协议）。"
        case .auraMouseOmni:
            return "通过 OMNI 通道 3 写入滚轮灯效；亮度 0–100%，无独立速度控制。"
        default:
            return setting.effect.usesColor
                ? "光效由键盘固件执行，亮度按 0–100% 生效；颜色为单色，速度分慢 / 标准 / 快三档。"
                : "光效由键盘固件执行，亮度按 0–100% 生效；颜色由固件自动生成，速度分慢 / 标准 / 快三档。"
        }
    }

    private func effectButton(_ effect: AuraEffect) -> some View {
        let selected = setting.effect == effect
        return Button {
            setting.effect = effect
            feedback = nil
        } label: {
            HStack(spacing: 5) {
                Image(systemName: effect.symbol)
                    .font(.system(size: 9, weight: .semibold))
                Text(effect.title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Color.black.opacity(0.85) : Pal.textSecondary)
            .padding(.horizontal, 7)
            .frame(height: 26)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? accent.primary : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(selected ? Color.clear : Pal.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(effect.subtitle)
    }

    private func isSelected(_ preset: Preset) -> Bool {
        abs(setting.red - preset.red) < 0.02 &&
        abs(setting.green - preset.green) < 0.02 &&
        abs(setting.blue - preset.blue) < 0.02
    }

    private func apply() {
        let error = peripherals.applyLighting(to: device, setting: setting)
        if let error {
            feedback = error
            feedbackIsError = true
        } else if !setting.enabled {
            feedback = "已发送关闭灯光的指令"
            feedbackIsError = false
        } else if setting.effect == .staticColor {
            let r = Int((setting.red * 255).rounded())
            let g = Int((setting.green * 255).rounded())
            let b = Int((setting.blue * 255).rounded())
            if device.lightingSupport.supportsBrightnessControl {
                feedback = String(format: "已发送 · #%02X%02X%02X · 亮度 %d%%", r, g, b, Int(setting.brightness * 100))
            } else {
                feedback = String(format: "已发送 · #%02X%02X%02X", r, g, b)
            }
            feedbackIsError = false
        } else {
            var parts: [String] = ["已发送", setting.effect.title]
            if device.lightingSupport.supportsBrightnessControl {
                parts.append("亮度 \(Int(setting.effectBrightnessByte))%")
            }
            if device.lightingSupport.supportsAnimationSpeed && setting.effect.hasSpeed {
                parts.append("速度档 \(setting.speed)/3")
            }
            if device.lightingSupport == .auraMouseOmni { parts.append("滚轮") }
            feedback = parts.joined(separator: " · ")
            feedbackIsError = false
        }
    }
}
