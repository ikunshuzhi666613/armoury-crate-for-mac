import SwiftUI
import AppKit
import IOKit.hid

struct ROGView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var peripherals: ROGPeripheralManager
    @AppStorage("deviceDisplayName") private var deviceDisplayName: String = AppState.defaultDeviceDisplayName
    @AppStorage("auraPerformanceMode") private var auraPerformanceMode = false

    @State private var selectedTab: ROGSyncTab = .sync
    @State private var excludedIDs: Set<String> = []
    @State private var editorDevice: ROGDevice?
    @State private var showHueAlert = false
    @State private var syncSetting = ROGView.loadSyncSetting()
    @State private var syncMessage: String?
    @State private var syncMessageIsError = false
    @State private var showSyncOptions = false
    @State private var syncWorkItem: DispatchWorkItem?

    private enum ROGSyncTab: Int, CaseIterable {
        case sync, aura

        var title: String {
            switch self {
            case .sync: return L("同步设备")
            case .aura: return L("Aura灯效")
            }
        }
    }

    private var accent: AccentTheme { app.accentTheme }

    private var displayName: String {
        let value = deviceDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? AppState.defaultDeviceDisplayName : value
    }

    /// Built-in keyboard first (the laptop card), then keyboards, mouse and headset.
    private var displayDevices: [ROGDevice] {
        let builtIn = peripherals.devices.filter { $0.isBuiltIn && $0.lightingSupport.isControllable }
        let external = peripherals.devices.filter { !$0.isBuiltIn && $0.kind != .receiver && $0.lightingSupport.isControllable }
        let sorted = external.sorted {
            let a = Self.kindOrder($0.kind), b = Self.kindOrder($1.kind)
            if a != b { return a < b }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        return builtIn + sorted
    }

    private static func kindOrder(_ kind: ROGDeviceKind) -> Int {
        switch kind {
        case .keyboard: return 0
        case .mouse: return 1
        case .headset: return 2
        case .receiver: return 3
        case .unknown: return 4
        }
    }

    private var validIDs: Set<String> { Set(displayDevices.map(\.id)) }
    private var allSelected: Bool { excludedIDs.isDisjoint(with: validIDs) }
    private var selectedDevices: [ROGDevice] {
        displayDevices.filter { !excludedIDs.contains($0.id) }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("灯效 & Aura Sync"))
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)

                tabBar.padding(.top, 14)
                tabContent.padding(.top, 18)
            }
            .padding(.horizontal, 26)
            .padding(.top, 16)
            .padding(.bottom, 26)
        }
        .sheet(item: $editorDevice) { device in
            DeviceLightingSheet(device: device, builtInName: displayName)
                .environmentObject(app)
                .environmentObject(peripherals)
        }
        .alert(L("连接 Hue"), isPresented: $showHueAlert) {
            Button(L("好"), role: .cancel) {}
        } message: {
            Text(L("当前 macOS 版还没有接入 Hue 桥接协议。"))
        }
    }

    // MARK: Tabs

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(ROGSyncTab.allCases, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 9) {
                        Text(tab.title)
                            .font(.system(size: 15, weight: selectedTab == tab ? .semibold : .regular))
                            .foregroundStyle(selectedTab == tab ? Pal.textPrimary : Pal.textSecondary)
                        ZStack(alignment: .bottom) {
                            Rectangle().fill(Pal.border).frame(height: 1)
                            if selectedTab == tab {
                                LinearGradient(colors: [accent.primary.opacity(0),
                                                        accent.primary.opacity(0.9),
                                                        accent.primary.opacity(0)],
                                               startPoint: .leading, endPoint: .trailing)
                                    .frame(height: 2)
                            }
                        }
                    }
                    .frame(width: 148)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .sync: syncTab
        case .aura: auraTab
        }
    }

    // MARK: Sync devices tab

    private var syncTab: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("勾选要启用 Aura Sync 神光同步的设备；每个设备的统一灯效在「Aura灯效」里调整，点“设置设备灯光”可单独设置该设备。"))
                Text(L("*是否支持设备灯效因型号而异"))
                Text(L("有关 Windows 动态照明的详细信息，请参阅 FAQ。"))
            }
            .font(.system(size: 10.5, weight: .regular))
            .foregroundStyle(Pal.textSecondary)

            HStack(spacing: 7) {
                Button {
                    toggleAll()
                } label: {
                    HStack(spacing: 7) {
                        checkbox(allSelected, size: 14)
                        Text(L("全选"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Pal.textPrimary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(.leading, 12)
            .padding(.top, 14)

            if displayDevices.isEmpty {
                emptyDevices
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 4),
                          alignment: .leading, spacing: 14) {
                    ForEach(displayDevices) { device in
                        syncCard(device)
                    }
                }
                .padding(.top, 14)
            }

            bottomPanels.padding(.top, 18)
        }
    }

    private func syncCard(_ device: ROGDevice) -> some View {
        let selected = !excludedIDs.contains(device.id)
        let controllable = device.lightingSupport.isControllable
        return VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Image(systemName: cardIcon(for: device))
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(Pal.textPrimary.opacity(controllable ? 0.9 : 0.42))
                    Text(ROGDisplayName.name(for: device, builtInName: displayName))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Pal.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 122)
                .padding(.horizontal, 12)

                Button {
                    toggle(device.id)
                } label: {
                    checkbox(selected, size: 15)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(5)
                .help(selected ? L("不参与同步") : L("参与同步"))
            }

            LinearGradient(colors: [Color(hex: 0x1BCB83), Color(hex: 0x18B6D9),
                                    Color(hex: 0x7246FF), Color(hex: 0xE335A6),
                                    Color(hex: 0xF15F35)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 2)
                .opacity(selected ? 0.9 : 0.25)

            Button {
                if device.isBuiltIn {
                    app.navigate(to: .systemSettings)
                } else if device.kind == .keyboard || device.kind == .mouse || device.kind == .headset {
                    app.openPeripheralDetail(device)
                } else {
                    editorDevice = device
                }
            } label: {
                Text(controllable ? L("设置设备灯光") : L("设备详情"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(controllable ? Pal.textPrimary : Pal.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(Pal.panel)
        .overlay(Rectangle().strokeBorder(Pal.overlay(0.045), lineWidth: 1))
        .opacity(selected ? 1 : 0.56)
    }

    private var emptyDevices: some View {
        VStack(spacing: 8) {
            Image(systemName: "lightbulb")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Pal.textTertiary)
            Text(L("没有发现可显示的 ROG 设备"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Pal.textSecondary)
            Text(L("插上外设后会自动刷新。"))
                .font(.system(size: 10))
                .foregroundStyle(Pal.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 50)
        .padding(.bottom, 30)
    }

    private var bottomPanels: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 9) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Aura 性能模式"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text(L("若 Aura Sync 同步设备的灯效出现卡顿，开启 Aura 性能模式并选择流畅度以提升灯效流畅度。"))
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(Pal.textTertiary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(Pal.textTertiary)
                Toggle("", isOn: $auraPerformanceMode)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(accent.primary)
                Text(auraPerformanceMode ? "ON" : "OFF")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Pal.textSecondary)
                    .frame(width: 22, alignment: .leading)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Pal.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Pal.panel)

            HStack(alignment: .center, spacing: 9) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("连接 Hue"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text(L("请确认 Hue 桥接器与您的系统已连接至同一网络环境，并确保已通过 Hue 的附属应用程序检查及更新 Hue 桥接器固件至最新版本。"))
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(Pal.textTertiary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Button(L("搜索设备")) { showHueAlert = true }
                    .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
                    .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Pal.panel)
        }
    }

    // MARK: Aura effects / AI tabs

    private var auraTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("这里调整的是「同步设备」中已启用 Aura Sync 的设备共用的灯效和颜色。单独设置某台设备，请从「设备」页进入该设备的详情。"))
                .font(.system(size: 10.5))
                .foregroundStyle(Pal.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if selectedDevices.isEmpty {
                Text(L("当前没有启用神光同步的设备。请到「同步设备」里勾选要启用的设备。"))
                    .font(.system(size: 11))
                    .foregroundStyle(Pal.textTertiary)
                    .padding(.top, 20)
            } else if syncableDevices.isEmpty {
                Text(L("已勾选的设备没有可写的灯光接口。请换一个支持灯光控制的设备。"))
                    .font(.system(size: 11))
                    .foregroundStyle(Pal.textTertiary)
                    .padding(.top, 20)
            } else {
                syncAllCard
                Text(L("已启用 Aura Sync：") + syncableDevices.map { ROGDisplayName.name(for: $0, builtInName: displayName) }.joined(separator: "  ·  "))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear {
            let available = availableSyncEffects
            if !available.contains(syncSetting.effect), let first = available.first {
                syncSetting.effect = first
            }
        }
        .onChange(of: excludedIDs) { _, _ in
            syncMessage = nil
            let common = availableSyncEffects
            if !common.contains(syncSetting.effect), let first = common.first {
                syncSetting.effect = first
            }
        }
        .onChange(of: syncSetting) { _, _ in
            guard !syncableDevices.isEmpty, !availableSyncEffects.isEmpty else { return }
            scheduleSyncApply()
        }
    }

    // MARK: Aura Sync across all selected devices

    private var syncableDevices: [ROGDevice] {
        selectedDevices.filter { $0.lightingSupport.isControllable }
    }

    /// The only allowed compatibility exception is the ROG HARPE Ace OMNI
    /// scroll-wheel, which has no rainbow mode and uses 彩色循环 instead.
    private func syncTargetEffect(for effect: AuraEffect, device: ROGDevice) -> AuraEffect {
        let supported = device.lightingSupport.effects
        if supported.contains(effect) { return effect }
        if effect == .rainbowWave, allowsRainbowColorCycleFallback(device), supported.contains(.spectrumCycle) {
            return .spectrumCycle
        }
        return effect
    }

    private func supportsSyncEffect(_ effect: AuraEffect, device: ROGDevice) -> Bool {
        if device.lightingSupport.effects.contains(effect) { return true }
        return effect == .rainbowWave && allowsRainbowColorCycleFallback(device)
            && device.lightingSupport.effects.contains(.spectrumCycle)
    }

    /// The two devices whose firmware has no rainbow mode may use 彩色循环 for it.
    private func allowsRainbowColorCycleFallback(_ device: ROGDevice) -> Bool {
        device.productID == 0x1A94 || device.productID == 0x1B84
    }

    /// Strict Aura Sync rule: only modes every enabled device can render are offered.
    /// 彩虹 is the single exception (the HARPE OMNI mouse uses 彩色循环 for it).
    private static let syncEffectOrder: [AuraEffect] = [
        .staticColor, .breathing, .pulse, .spectrumCycle, .rainbowWave, .comet,
        .flash, .starryNight, .rainDrop, .reactive, .laser, .ripple, .current, .strobing,
    ]

    private var availableSyncEffects: [AuraEffect] {
        guard !syncableDevices.isEmpty else { return [] }
        return Self.syncEffectOrder.filter { effect in
            syncableDevices.allSatisfy { supportsSyncEffect(effect, device: $0) }
        }
    }

    private var effectiveSyncEffect: AuraEffect {
        let available = availableSyncEffects
        if available.contains(syncSetting.effect) { return syncSetting.effect }
        return available.first ?? .staticColor
    }

    private func syncDisplayTitle(_ effect: AuraEffect) -> String {
        switch effect {
        case .staticColor: return L("恒亮")
        case .spectrumCycle: return L("彩色循环")
        case .rainbowWave: return L("彩虹")
        case .pulse: return L("闪烁")
        case .starryNight: return L("繁星")
        case .reactive: return L("触发")
        case .current: return L("流光")
        case .strobing: return L("频闪")
        default: return effect.title
        }
    }

    private var canSyncBrightness: Bool {
        !syncableDevices.isEmpty && syncableDevices.allSatisfy { $0.lightingSupport.supportsBrightnessControl }
    }

    /// Keyboard firmware exposes an animation-speed field. The OMNI mouse and
    /// Delta S / Pelta receiver protocols do not, so the shared speed only goes
    /// to devices whose firmware can actually render it.
    private var syncSpeedTargets: [ROGDevice] {
        syncableDevices.filter { $0.lightingSupport.supportsAnimationSpeed }
    }

    private var syncSpeedUnsupportedNames: [String] {
        syncableDevices.filter { !$0.lightingSupport.supportsAnimationSpeed }
            .map { ROGDisplayName.name(for: $0, builtInName: displayName) }
    }

    private var canSyncSpeed: Bool {
        effectiveSyncEffect.hasSpeed && !syncSpeedTargets.isEmpty
    }

    private var syncAllCard: some View {
        let targets = syncableDevices
        let common = availableSyncEffects
        let skipped = selectedDevices.count - targets.count
        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center, spacing: 8) {
                SlashRule(tint: accent.primary)
                Text(L("基本灯效"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Spacer(minLength: 8)
                Text(L("已启用神光同步 \(targets.count) 台") + (skipped > 0 ? L(" · 跳过 \(skipped) 台") : ""))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                Button(L("设置")) { withAnimation(.easeInOut(duration: 0.16)) { showSyncOptions.toggle() } }
                    .buttonStyle(SyncOutlineButtonStyle())
                Button(L("恢复默认值")) { resetSyncSetting() }
                    .buttonStyle(SyncOutlineButtonStyle())
            }

            Text(L("点击灯效或颜色后立即写入所有已启用 Aura Sync 的设备，不需要再点应用；这里只显示所有已启用设备共同支持的灯效。彩虹仅在其他设备都支持时出现；龙鳞 Ace 与 ROG PELTA 可用彩色循环兼容。"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            let rainbowBlockers = syncableDevices.filter { !allowsRainbowColorCycleFallback($0) && !$0.lightingSupport.effects.contains(.rainbowWave) }
            if !common.contains(.rainbowWave) && !rainbowBlockers.isEmpty {
                Text(L("彩虹未显示：已启用的 \(rainbowBlockers.map(\.name).joined(separator: "、")) 不支持彩虹。取消勾选后可恢复。"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if common.isEmpty || targets.isEmpty {
                Text(L("当前所选设备没有共同可写的灯效接口。"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Pal.warning)
            } else {
                HStack(alignment: .top, spacing: 22) {
                    VStack(alignment: .leading, spacing: 12) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top),
                                                 count: max(1, min(5, common.count))),
                                  alignment: .leading, spacing: 14) {
                            ForEach(common) { effect in
                                syncEffectCell(effect)
                            }
                        }

                        if showSyncOptions {
                            syncColorOptions
                                .transition(.opacity)
                        }

                        let fallbackCount = targets.filter { syncTargetEffect(for: effectiveSyncEffect, device: $0) != effectiveSyncEffect }.count
                        if effectiveSyncEffect == .rainbowWave && fallbackCount > 0 {
                            let fallbackNames = targets
                                .filter { syncTargetEffect(for: effectiveSyncEffect, device: $0) != effectiveSyncEffect }
                                .map(\.name).joined(separator: "、")
                            Text(L("已启用设备里有 \(fallbackCount) 台（\(fallbackNames)）没有彩虹模式，会自动用「彩色循环」兼容。"))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Pal.textTertiary)
                        }
                        if skipped > 0 {
                            Text(L("已勾选的设备里有 \(skipped) 台没有可写灯光接口，会跳过同步。"))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Pal.textTertiary)
                        }

                        if let syncMessage {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: syncMessageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text(syncMessage)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundStyle(syncMessageIsError ? Pal.danger : Pal.success)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    syncPreview
                        .frame(width: 292)
                }
            }
        }
        .padding(16)
        .background(Pal.panel)
        .overlay(Rectangle().strokeBorder(Pal.overlay(0.09), lineWidth: 1))
    }

    private func syncEffectCell(_ effect: AuraEffect) -> some View {
        let selected = effectiveSyncEffect == effect
        return Button {
            syncSetting.effect = effect
            syncMessage = nil
        } label: {
            VStack(spacing: 8) {
                Image(systemName: syncGlyph(effect))
                    .font(.system(size: 34, weight: .light))
                    .frame(height: 42)
                Text(syncDisplayTitle(effect))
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

    private func syncGlyph(_ effect: AuraEffect) -> String {
        switch effect {
        case .staticColor: return "circle.circle"
        case .breathing: return "waveform"
        case .spectrumCycle: return "circle.hexagongrid"
        case .reactive: return "hand.tap"
        case .rainbowWave: return "water.waves"
        case .starryNight: return "sparkles"
        case .current: return "waveform.path"
        case .rainDrop: return "cloud.rain"
        case .pulse: return "dot.radiowaves.left.and.right"
        case .strobing: return "bolt.circle"
        case .laser: return "bolt.horizontal.fill"
        case .ripple: return "water.waves"
        case .comet: return "moon.stars.fill"
        case .flash: return "bolt.fill"
        case .quicksand: return "square.stack.fill"
        }
    }

    private var syncPreview: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 18)
            VStack(spacing: 11) {
                Image(systemName: syncGlyph(effectiveSyncEffect))
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(accent.primary)
                Text(L("设备与 Aura Sync 同步中"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Pal.textPrimary)
                Text(L("已启用 \(syncableDevices.count) 台设备"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 18)

            Rectangle().fill(Pal.border).frame(height: 1).padding(.bottom, 11)

            if canSyncBrightness {
                HStack {
                    Text(L("亮度"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Spacer()
                    Text("\(Int(syncSetting.brightness * 100))%")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
                }
                Slider(value: $syncSetting.brightness, in: 0.05...1.0)
                    .tint(accent.primary)
            } else {
                Text(L("亮度按各设备分别设置"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }

            if canSyncSpeed {
                HStack {
                    Text(L("统一速度"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Spacer()
                    Text(["", L("慢"), L("标准"), L("快")][min(3, max(1, syncSetting.speed))])
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
                }
                .padding(.top, 11)
                Slider(value: Binding(
                    get: { Double(syncSetting.speed) },
                    set: { syncSetting.speed = Int($0.rounded()) }
                ), in: 1...3, step: 1)
                .tint(accent.primary)

                if !syncSpeedUnsupportedNames.isEmpty {
                    Text(L("鼠标 / 耳机没有速度字段，保持各自速度：\(syncSpeedUnsupportedNames.joined(separator: "、"))"))
                        .font(.system(size: 9))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                }
            }

            Text(L("切换灯效 / 调整速度后立即生效 · 无需再点应用"))
                .font(.system(size: 9))
                .foregroundStyle(Pal.textTertiary)
                .padding(.top, 7)
        }
        .padding(16)
        .frame(minHeight: 335, alignment: .top)
        .background(Pal.panel.opacity(0.45))
        .overlay(Rectangle().strokeBorder(Pal.borderStrong, lineWidth: 1))
    }

    private var syncColorOptions: some View {
        HStack(spacing: 8) {
            Text(L("统一颜色"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Pal.textSecondary)
            if effectiveSyncEffect.usesColor {
                ForEach(syncColorPresets, id: \.name) { preset in
                    Button {
                        syncSetting.red = preset.red
                        syncSetting.green = preset.green
                        syncSetting.blue = preset.blue
                    } label: {
                        Circle()
                            .fill(Color(.sRGB, red: preset.red, green: preset.green, blue: preset.blue, opacity: 1))
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(Pal.overlay(isSyncColor(preset) ? 0.95 : 0.16),
                                                           lineWidth: isSyncColor(preset) ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .help(preset.name)
                }
                ColorPicker("", selection: syncColorBinding, supportsOpacity: false)
                    .labelsHidden()
                    .help(L("统一自定义颜色"))
            } else {
                Text(L("这个灯效由设备固件生成颜色"))
                    .font(.system(size: 10))
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(Pal.overlay(0.025))
        .overlay(Rectangle().strokeBorder(Pal.border, lineWidth: 1))
    }

    private struct SyncColorPreset {
        let name: String
        let red: Double
        let green: Double
        let blue: Double
    }

    private var syncColorPresets: [SyncColorPreset] {
        [
            .init(name: L("ROG 红"), red: 1.0, green: 0.176, blue: 0.333),
            .init(name: L("熔岩橙"), red: 1.0, green: 0.541, blue: 0.239),
            .init(name: L("赛博青"), red: 0.133, green: 0.898, blue: 1.0),
            .init(name: L("钴蓝"), red: 0.302, green: 0.549, blue: 1.0),
            .init(name: L("暗夜紫"), red: 0.659, green: 0.522, blue: 1.0),
            .init(name: L("纯白"), red: 0.949, green: 0.961, blue: 0.98),
        ]
    }

    private func isSyncColor(_ preset: SyncColorPreset) -> Bool {
        abs(syncSetting.red - preset.red) < 0.02 &&
        abs(syncSetting.green - preset.green) < 0.02 &&
        abs(syncSetting.blue - preset.blue) < 0.02
    }

    private var syncColorBinding: Binding<Color> {
        Binding(
            get: { Color(.sRGB, red: syncSetting.red, green: syncSetting.green, blue: syncSetting.blue, opacity: 1) },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? NSColor.white
                syncSetting.red = Double(ns.redComponent)
                syncSetting.green = Double(ns.greenComponent)
                syncSetting.blue = Double(ns.blueComponent)
            }
        )
    }

    private func resetSyncSetting() {
        syncSetting = LightingSetting()
        syncMessage = nil
        scheduleSyncApply()
    }

    private func scheduleSyncApply() {
        syncWorkItem?.cancel()
        let work = DispatchWorkItem { applySync() }
        syncWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: work)
    }

    private func applySync() {
        let targets = syncableDevices
        let effect = effectiveSyncEffect
        guard !targets.isEmpty, !availableSyncEffects.isEmpty else {
            syncMessage = L("当前所选设备没有共同可写的灯效。")
            syncMessageIsError = true
            return
        }

        var requests: [(device: ROGDevice, setting: LightingSetting)] = []
        var fallbackCount = 0
        for device in targets {
            var current = peripherals.setting(for: device.id)
            current.enabled = true
            let targetEffect = syncTargetEffect(for: effect, device: device)
            if targetEffect != effect { fallbackCount += 1 }
            current.effect = targetEffect
            if targetEffect.usesColor {
                current.red = syncSetting.red
                current.green = syncSetting.green
                current.blue = syncSetting.blue
            }
            if canSyncBrightness { current.brightness = syncSetting.brightness }
            if device.lightingSupport.supportsAnimationSpeed { current.speed = syncSetting.speed }
            requests.append((device, current))
        }
        // Fan out the whole batch instead of looping device-by-device on the main
        // actor. Sequential ACK waits (notably DELTA S) made the laptop's lights
        // visibly trail the rest; now every device starts its write together.
        let failuresByID = peripherals.applyLightingSimultaneously(requests)
        var success = 0
        var failures: [String] = []
        for request in requests {
            if let error = failuresByID[request.device.id] {
                failures.append("\(ROGDisplayName.name(for: request.device, builtInName: displayName))：\(error)")
            } else {
                success += 1
            }
        }
        if let data = try? JSONEncoder().encode(syncSetting) {
            UserDefaults.standard.set(data, forKey: "auraSyncSetting")
        }
        if failures.isEmpty {
            syncMessage = L("已同步到 \(success) 台设备 · \(syncDisplayTitle(effect))") + (fallbackCount > 0 ? L("（\(fallbackCount) 台使用彩色循环兼容）") : "")
            syncMessageIsError = false
        } else {
            syncMessage = L("成功 \(success) 台，失败 \(failures.count) 台：\(failures.first ?? "")")
            syncMessageIsError = true
        }
    }

    private static func loadSyncSetting() -> LightingSetting {
        guard let data = UserDefaults.standard.data(forKey: "auraSyncSetting"),
              let saved = try? JSONDecoder().decode(LightingSetting.self, from: data) else {
            return LightingSetting()
        }
        return saved
    }

    // MARK: Helpers

    private func checkbox(_ on: Bool, size: CGFloat) -> some View {
        Image(systemName: on ? "checkmark.square.fill" : "square")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(on ? Pal.textPrimary : Pal.textTertiary)
    }

    private func toggleAll() {
        if allSelected { excludedIDs = validIDs } else { excludedIDs = [] }
    }

    private func toggle(_ id: String) {
        if excludedIDs.contains(id) { excludedIDs.remove(id) } else { excludedIDs.insert(id) }
    }

    private func cardIcon(for device: ROGDevice) -> String {
        if device.isBuiltIn { return "laptopcomputer" }
        switch device.kind {
        case .keyboard: return "keyboard"
        case .mouse: return "computermouse"
        case .headset: return "headphones"
        case .receiver: return "antenna.radiowaves.left.and.right"
        case .unknown: return "gamecontroller"
        }
    }
}

/// Product names as they appear in the Windows Armoury Crate sync page.
private enum ROGDisplayName {
    static func name(for device: ROGDevice, builtInName: String) -> String {
        if device.isBuiltIn { return builtInName }
        switch device.productID {
        case 0x193C: return "ROG FALCHION / FALCHION NX"
        case 0x1B7E: return L("ROG 魔导士 ACE HFX")
        case 0x1A94, 0x1A92: return L("ROG 龙鳞 Ace AimLab 合作版")
        case 0x1943: return "ROG DELTA S"
        case 0x19FC: return "ROG STRIX FLARE II ANIMATE"
        case 0x1B84: return "ROG PELTA (2.4GHz)"
        default: return device.name
        }
    }
}

/// Sheet opened from a device card's "设置设备灯光".
private struct DeviceLightingSheet: View {
    let device: ROGDevice
    let builtInName: String
    @EnvironmentObject var app: AppState
    @EnvironmentObject var peripherals: ROGPeripheralManager
    @Environment(\.dismiss) private var dismiss

    private var accent: AccentTheme { app.accentTheme }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("设置设备灯光"))
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundStyle(Pal.textPrimary)
                        Text(ROGDisplayName.name(for: device, builtInName: builtInName))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Pal.textSecondary)
                    }
                    Spacer()
                    Button(L("完成")) { dismiss() }
                        .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
                }

                HStack(spacing: 9) {
                    Text(device.vendorProductID)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textSecondary)
                    Text("·").foregroundStyle(Pal.textTertiary)
                    Text(device.transport)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                    Spacer()
                    if let level = peripherals.batteryLevels[device.id] {
                        Image(systemName: "battery.75")
                        Text("\(level)%")
                        if peripherals.batteryCharging[device.id] == true {
                            Image(systemName: "bolt.fill").foregroundStyle(accent.primary)
                        }
                    }
                }
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Pal.textSecondary)

                Divider().overlay(Pal.border)

                if device.lightingSupport.isControllable {
                    LightingPanel(device: device, accent: accent)
                } else {
                    Text(L("这只设备当前没有可写的灯光接口。"))
                        .font(.system(size: 12))
                        .foregroundStyle(Pal.textTertiary)
                        .padding(.top, 16)
                }
            }
            .padding(24)
        }
        .frame(width: 800, height: 620)
        .background(Pal.bg0)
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
        Preset(id: L("ROG 红"), red: 1.0, green: 0.176, blue: 0.333),
        Preset(id: L("熔岩橙"), red: 1.0, green: 0.541, blue: 0.239),
        Preset(id: L("电光绿"), red: 0.714, green: 1.0, blue: 0.231),
        Preset(id: L("赛博青"), red: 0.133, green: 0.898, blue: 1.0),
        Preset(id: L("钴蓝"), red: 0.302, green: 0.549, blue: 1.0),
        Preset(id: L("暗夜紫"), red: 0.659, green: 0.522, blue: 1.0),
        Preset(id: L("霓虹粉"), red: 1.0, green: 0.357, blue: 0.784),
        Preset(id: L("纯白"), red: 0.949, green: 0.961, blue: 0.98),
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
                Text(L("AURA 灯光"))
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
                Text(setting.enabled ? L("灯光开启") : L("灯光关闭"))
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
                                Circle().strokeBorder(selected ? Color.white : Pal.overlay(0.14),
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
                    ColorPicker(L("自定义颜色"), selection: colorBinding, supportsOpacity: false)
                        .labelsHidden()
                        .help(L("自定义灯光颜色"))
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 10, weight: .semibold))
                    Text(L("「\(setting.effect.title)」使用键盘固件生成的色彩，不需要选择颜色；仍可调整亮度与速度。"))
                        .font(.system(size: 10.5, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Pal.textTertiary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8).fill(Pal.overlay(0.03)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Pal.border, lineWidth: 1))
            }

            if device.lightingSupport.supportsBrightnessControl {
                HStack(spacing: 10) {
                    Text(L("亮度"))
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
                     ? L("内建键盘的亮度请用 Fn+F2 / F3 背光键调节；此页只写入 Aura 光效。")
                     : L("ROG DELTA S 的亮度由耳机自身控制；此页写入灯效模式与颜色。"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }

            if device.lightingSupport.supportsAnimationSpeed && setting.effect.hasSpeed {
                HStack(spacing: 10) {
                    Text(L("动画速度"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Slider(value: Binding(
                        get: { Double(setting.speed) },
                        set: { setting.speed = Int($0.rounded()) }
                    ), in: 1...3, step: 1)
                    .tint(accent.primary)
                    Text(["", L("慢"), L("标准"), L("快")][min(3, max(1, setting.speed))])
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
                    Text(L("macOS 把内建键盘的 HID 接口列入「输入监控」保护；首次使用需要授权。"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Pal.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(L("申请权限")) {
                        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
                    }
                    .buttonStyle(GhostButtonStyle(accent: accent.primary))
                    Button(L("系统设置")) {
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
                Text(L("点击选项立即生效 · 无需再点应用"))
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
            return L("由内建键盘 Aura 固件执行（asusd 0x5D 协议）；速度三档，方向固定。")
        case .auraHeadsetDeltaS:
            return L("双耳罩同步的耳机固件灯效（G-Helper I2C-bridge 协议）。")
        case .auraMouseOmni:
            return L("通过 OMNI 通道 3 写入滚轮灯效；亮度 0–100%，无独立速度控制。")
        default:
            return setting.effect.usesColor
                ? L("光效由键盘固件执行，亮度按 0–100% 生效；颜色为单色，速度分慢 / 标准 / 快三档。")
                : L("光效由键盘固件执行，亮度按 0–100% 生效；颜色由固件自动生成，速度分慢 / 标准 / 快三档。")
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
                    .fill(selected ? accent.primary : Pal.overlay(0.04))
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
            feedback = L("已发送关闭灯光的指令")
            feedbackIsError = false
        } else if setting.effect == .staticColor {
            let r = Int((setting.red * 255).rounded())
            let g = Int((setting.green * 255).rounded())
            let b = Int((setting.blue * 255).rounded())
            if device.lightingSupport.supportsBrightnessControl {
                feedback = String(format: L("已发送 · #%02X%02X%02X · 亮度 %d%%"), r, g, b, Int(setting.brightness * 100))
            } else {
                feedback = String(format: L("已发送 · #%02X%02X%02X"), r, g, b)
            }
            feedbackIsError = false
        } else {
            var parts: [String] = [L("已发送"), setting.effect.title]
            if device.lightingSupport.supportsBrightnessControl {
                parts.append(L("亮度 \(Int(setting.effectBrightnessByte))%"))
            }
            if device.lightingSupport.supportsAnimationSpeed && setting.effect.hasSpeed {
                parts.append(L("速度档 \(setting.speed)/3"))
            }
            if device.lightingSupport == .auraMouseOmni { parts.append(L("滚轮")) }
            feedback = parts.joined(separator: " · ")
            feedbackIsError = false
        }
    }
}

private struct SyncOutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .buttonStyle(.plain)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Pal.textPrimary)
            .padding(.horizontal, 13)
            .frame(height: 26)
            .background(Pal.overlay(configuration.isPressed ? 0.09 : 0.035))
            .overlay(Rectangle().strokeBorder(Pal.overlay(0.18), lineWidth: 1))
            .contentShape(Rectangle())
    }
}
