import SwiftUI
import AppKit
import IOKit.hid

/// The laptop keyboard's "灯光" tab inside 系统设置, laid out like the Windows
/// Armoury Crate screen: basic effect glyphs on the left, preview card on the right,
/// then a real link into our Aura Sync page for peripherals.
struct SystemLightingView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var peripherals: ROGPeripheralManager

    let device: ROGDevice

    @State private var setting = LightingSetting()
    @State private var loaded = false
    @State private var autoApplyReady = false
    @State private var applyWorkItem: DispatchWorkItem?
    @State private var feedback: String?
    @State private var feedbackIsError = false
    @State private var showDetails = false

    private var accent: AccentTheme { app.accentTheme }
    private var effects: [AuraEffect] { device.lightingSupport.effects }

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 20) {
                basicEffectsSection
                advancedEffectsSection

                if let feedback {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text(feedback)
                            .font(.system(size: 10.5, weight: .medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(feedbackIsError ? Pal.danger : Pal.success)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            VStack(alignment: .trailing, spacing: 10) {
                HStack(spacing: 8) {
                    Button(L("设置")) { showDetails = true }
                        .buttonStyle(GhostButtonStyle(accent: accent.primary))
                    Button(L("恢复默认值")) { restoreDefaults() }
                        .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
                }
                previewPane
            }
            .frame(width: 286, alignment: .topTrailing)
        }
        .onAppear {
            guard !loaded else { return }
            setting = peripherals.setting(for: device.id)
            if !effects.contains(setting.effect) { setting.effect = .staticColor }
            loaded = true
            DispatchQueue.main.async { autoApplyReady = true }
        }
        .onChange(of: setting) { _, _ in
            guard autoApplyReady else { return }
            scheduleApply()
        }
        .onChange(of: showDetails) { _, showing in
            guard !showing else { return }
            reloadSavedSetting()
        }
        .onDisappear {
            applyWorkItem?.cancel()
            applyWorkItem = nil
        }
        .sheet(isPresented: $showDetails) {
            lightingDetailSheet
                .environmentObject(app)
                .environmentObject(peripherals)
        }
    }

    // MARK: Basic effects

    private var basicEffectsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle(L("基本灯效"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top),
                                     count: max(1, min(5, effects.count))),
                      alignment: .leading, spacing: 14) {
                ForEach(effects) { effect in
                    effectCell(effect)
                }
            }
            Text(L("这里是内建 N-KEY 键盘实际支持的 \(effects.count) 种灯效；颜色、开关和完整参数在右上角「设置」里。"))
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        HStack(spacing: 7) {
            SlashRule(tint: accent.primary)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Pal.textPrimary)
        }
    }

    private func effectCell(_ effect: AuraEffect) -> some View {
        let selected = setting.effect == effect
        return Button {
            setting.enabled = true
            setting.effect = effect
            feedback = nil
        } label: {
            VStack(spacing: 8) {
                Image(systemName: glyph(for: effect))
                    .font(.system(size: 34, weight: .light))
                    .frame(height: 42)
                Text(displayTitle(effect))
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(selected ? accent.primary : Pal.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 5)
            .padding(.bottom, 7)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(selected ? accent.primary : Color.clear)
                    .frame(height: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(effect.subtitle)
    }

    private func displayTitle(_ effect: AuraEffect) -> String {
        switch effect {
        case .staticColor: return L("恒亮")
        case .spectrumCycle: return L("彩色循环")
        case .rainbowWave: return L("彩虹")
        case .starryNight: return L("繁星")
        case .rainDrop: return L("雨滴")
        case .reactive: return L("触发")
        case .pulse: return L("闪烁")
        default: return effect.title
        }
    }

    private func glyph(for effect: AuraEffect) -> String {
        switch effect {
        case .staticColor: return "circle.circle"
        case .breathing: return "waveform"
        case .spectrumCycle: return "circle.hexagongrid"
        case .rainbowWave: return "water.waves"
        case .pulse: return "dot.radiowaves.left.and.right"
        default: return effect.symbol
        }
    }

    // MARK: Right preview card

    private var previewPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L("灯光开关"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Pal.textSecondary)
                Spacer()
                Toggle("", isOn: $setting.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(accent.primary)
            }
            .padding(.bottom, 11)

            Rectangle().fill(Pal.border).frame(height: 1)

            Spacer(minLength: 20)
            VStack(spacing: 12) {
                Image(systemName: glyph(for: setting.effect))
                    .font(.system(size: 50, weight: .light))
                    .foregroundStyle(accent.primary.opacity(setting.enabled ? 1 : 0.3))
                Text(L("内建 N-KEY 键盘"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Pal.textPrimary)
                Text(setting.enabled ? L("当前效果 · \(displayTitle(setting.effect))") : L("灯光已关闭"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 20)

            Rectangle().fill(Pal.border).frame(height: 1).padding(.bottom, 11)

            if device.lightingSupport.supportsAnimationSpeed && setting.effect.hasSpeed {
                HStack {
                    Text(L("动画速度"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Spacer()
                    Text(speedLabel)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
                }
                Slider(value: Binding(get: { Double(setting.speed) }, set: { setting.speed = Int($0.rounded()) }),
                       in: 1...3, step: 1)
                    .tint(accent.primary)
                    .padding(.top, 3)
                HStack {
                    Text(L("慢")).font(.system(size: 9))
                    Spacer()
                    Text(L("标准")).font(.system(size: 9))
                    Spacer()
                    Text(L("快")).font(.system(size: 9))
                }
                .foregroundStyle(Pal.textTertiary)
                .padding(.top, -3)
            } else {
                Text(setting.effect == .staticColor ? L("静态颜色请在「设置」中调整。") : L("该灯效由键盘固件直接生成，固定速度。"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(L("亮度请用内建键盘 Fn+F2 / F3 调节；本页写入的是光效模式。"))
                .font(.system(size: 9))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .padding(17)
        .frame(maxWidth: .infinity)
        .frame(height: 382, alignment: .top)
        .background(Pal.panel.opacity(0.55))
        .overlay(Rectangle().strokeBorder(Pal.borderStrong, lineWidth: 1))
    }

    private var speedLabel: String {
        ["", L("慢"), L("标准"), L("快")][min(3, max(1, setting.speed))]
    }

    // MARK: Advanced section (real link to our Aura Sync page)

    private var advancedEffectsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(L("高级灯效"))
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "triangle.fill")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(LinearGradient(colors: [Color(hex: 0x31E48C), Color(hex: 0x15C7F1),
                                                              Color(hex: 0xA65BFF), Color(hex: 0xFFB934)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing))
                VStack(alignment: .leading, spacing: 5) {
                    Button(L("打开 Aura Sync")) { app.navigate(to: .rog) }
                        .buttonStyle(GhostButtonStyle(accent: accent.primary))
                    Text(L("为 FALCHION、FALCHION ACE HFX、HARPE ACE、DELTA S 等外设配置灯效。"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Sheet + apply logic

    private var lightingDetailSheet: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("设置内建键盘灯光"))
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundStyle(Pal.textPrimary)
                        Text(L("内建 N-KEY 键盘 · 颜色 / 开关 / 灯效参数"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Pal.textSecondary)
                    }
                    Spacer()
                    Button(L("完成")) { showDetails = false }
                        .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
                }

                Divider().overlay(Pal.border)
                LightingPanel(device: device, accent: accent)
            }
            .padding(24)
        }
        .frame(width: 800, height: 620)
        .background(Pal.bg0)
    }

    private func reloadSavedSetting() {
        let saved = peripherals.setting(for: device.id)
        autoApplyReady = false
        setting = saved
        DispatchQueue.main.async { autoApplyReady = true }
    }

    private func restoreDefaults() {
        setting = LightingSetting()
        feedback = nil
    }

    private func scheduleApply() {
        applyWorkItem?.cancel()
        let work = DispatchWorkItem { apply() }
        applyWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
    }

    private func apply() {
        let error = peripherals.applyLighting(to: device, setting: setting)
        if let error {
            feedback = error
            feedbackIsError = true
            return
        }
        feedback = setting.enabled ? L("已应用 · \(displayTitle(setting.effect))") : L("已关闭灯光")
        feedbackIsError = false
    }
}
