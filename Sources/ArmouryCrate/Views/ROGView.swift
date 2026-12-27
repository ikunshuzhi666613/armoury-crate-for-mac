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
    @State private var syncSetting = LightingSetting()
    @State private var syncMessage: String?
    @State private var syncMessageIsError = false
    @State private var syncGeneration = 0

    private enum ROGSyncTab: Int, CaseIterable {
        case sync, aura

        var title: String {
            switch self {
            case .sync: return "同步设备"
            case .aura: return "Aura灯效"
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
        let builtIn = peripherals.devices.filter { $0.isBuiltIn }
        let external = peripherals.devices.filter { !$0.isBuiltIn && $0.kind != .receiver }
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
                Text("灯效 & Aura Sync")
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
        .alert("连接 Hue", isPresented: $showHueAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text("当前 macOS 版还没有接入 Hue 桥接协议。")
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
                Text("在被选取的设备上应用 Aura Sync 灯效，或点击“设置设备灯光”快捷键以设置该设备灯效。")
                Text("*是否支持设备灯效因型号而异")
                Text("有关 Windows 动态照明的详细信息，请参阅 FAQ。")
            }
            .font(.system(size: 10.5, weight: .regular))
            .foregroundStyle(Pal.textSecondary)

            HStack(spacing: 7) {
                Button {
                    toggleAll()
                } label: {
                    HStack(spacing: 7) {
                        checkbox(allSelected, size: 14)
                        Text("全选")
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
                syncAllCard
                    .padding(.top, 12)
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
                .help(selected ? "不参与同步" : "参与同步")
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
                Text(controllable ? "设置设备灯光" : "设备详情")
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
            Text("没有发现可显示的 ROG 设备")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Pal.textSecondary)
            Text("插上外设后会自动刷新。")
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
                    Text("Aura 性能模式")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text("若 Aura Sync 同步设备的灯效出现卡顿，开启 Aura 性能模式并选择流畅度以提升灯效流畅度。")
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
                    Text("连接 Hue")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text("请确认 Hue 桥接器与您的系统已连接至同一网络环境，并确保已通过 Hue 的附属应用程序检查及更新 Hue 桥接器固件至最新版本。")
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(Pal.textTertiary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Button("搜索设备") { showHueAlert = true }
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
            Text("以下是按设备单独设置灯效；如果要所有设备一起变，请回到「同步设备」里使用「Aura Sync · 神光同步」。")
                .font(.system(size: 10.5))
                .foregroundStyle(Pal.textSecondary)

            if selectedDevices.isEmpty {
                Text("当前没有勾选任何设备。回到「同步设备」勾选后再设置灯光。")
                    .font(.system(size: 11))
                    .foregroundStyle(Pal.textTertiary)
                    .padding(.top, 20)
            } else {
                ForEach(selectedDevices) { device in
                    VStack(alignment: .leading, spacing: 11) {
                        HStack(spacing: 8) {
                            Image(systemName: cardIcon(for: device))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Pal.textPrimary)
                            Text(ROGDisplayName.name(for: device, builtInName: displayName))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Pal.textPrimary)
                            Spacer(minLength: 8)
                            if let level = peripherals.batteryLevels[device.id] {
                                Text("\(level)%")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Pal.textSecondary)
                            }
                            Text(device.lightingSupport.label)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(device.lightingSupport.isControllable ? Pal.success : Pal.textTertiary)
                        }
                        if device.lightingSupport.isControllable {
                            LightingPanel(device: device, accent: accent)
                                .id("\(device.id)-\(syncGeneration)")
                        } else {
                            Text("此设备当前只读，未发现可写的灯光接口。")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Pal.textTertiary)
                        }
                    }
                    .padding(15)
                    .background(Pal.panel)
                    .overlay(Rectangle().strokeBorder(Pal.overlay(0.05), lineWidth: 1))
                }
            }
        }
        .onChange(of: excludedIDs) { _, _ in syncMessage = nil }
    }

    // MARK: Aura Sync across all selected devices

    private var syncableDevices: [ROGDevice] {
        selectedDevices.filter { $0.lightingSupport.isControllable }
    }

    /// Only effects that every selected controllable device actually supports are offered.
    private var commonSyncEffects: [AuraEffect] {
        let sets = syncableDevices.map { Set($0.lightingSupport.effects) }
        guard var common = sets.first else { return [] }
        for other in sets.dropFirst() { common.formIntersection(other) }
        return AuraEffect.allCases.filter { common.contains($0) }
    }

    private var effectiveSyncEffect: AuraEffect {
        let common = commonSyncEffects
        if common.contains(syncSetting.effect) { return syncSetting.effect }
        return common.first ?? .staticColor
    }

    private func syncDisplayTitle(_ effect: AuraEffect) -> String {
        switch effect {
        case .staticColor: return "恒亮"
        case .spectrumCycle: return "彩色循环"
        case .rainbowWave: return "彩虹"
        default: return effect.title
        }
    }

    private var syncAllCard: some View {
        let targets = syncableDevices
        let common = commonSyncEffects
        let skipped = selectedDevices.count - targets.count
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                SlashRule(tint: accent.primary)
                Text("Aura Sync · 神光同步")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Spacer(minLength: 8)
                Text("已选 \(targets.count) 台可控设备" + (skipped > 0 ? " · \(skipped) 台不支持灯效会跳过" : ""))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }

            Text("同一个灯效 + 同一个颜色写入所有已选设备。只显示这些设备共同支持的灯效；亮度与速度仍按各设备分别设置。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            if common.isEmpty || targets.isEmpty {
                Text("当前所选设备没有共同可写的灯效接口。")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Pal.warning)
            } else {
                HStack(spacing: 8) {
                    ForEach(common) { effect in
                        syncEffectButton(effect)
                    }
                    Spacer(minLength: 8)
                }

                HStack(spacing: 8) {
                    Text("统一颜色")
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
                            .help("统一自定义颜色")
                    } else {
                        Text("这个灯效由设备固件生成颜色")
                            .font(.system(size: 10))
                            .foregroundStyle(Pal.textTertiary)
                    }
                    Spacer(minLength: 8)
                    Button("同步到所选设备") { applySync() }
                        .buttonStyle(PrimaryButtonStyle(tint: accent.primary))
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
        }
        .padding(15)
        .background(Pal.panel)
        .overlay(Rectangle().strokeBorder(Pal.overlay(0.09), lineWidth: 1))
    }

    private func syncEffectButton(_ effect: AuraEffect) -> some View {
        let selected = effectiveSyncEffect == effect
        return Button {
            syncSetting.effect = effect
            syncMessage = nil
        } label: {
            HStack(spacing: 5) {
                Image(systemName: effect.symbol)
                    .font(.system(size: 9, weight: .semibold))
                Text(syncDisplayTitle(effect))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Color.black.opacity(0.85) : Pal.textSecondary)
            .padding(.horizontal, 7)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(selected ? accent.primary : Pal.overlay(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(selected ? Color.clear : Pal.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(effect.subtitle)
    }

    private struct SyncColorPreset {
        let name: String
        let red: Double
        let green: Double
        let blue: Double
    }

    private var syncColorPresets: [SyncColorPreset] {
        [
            .init(name: "ROG 红", red: 1.0, green: 0.176, blue: 0.333),
            .init(name: "熔岩橙", red: 1.0, green: 0.541, blue: 0.239),
            .init(name: "赛博青", red: 0.133, green: 0.898, blue: 1.0),
            .init(name: "钴蓝", red: 0.302, green: 0.549, blue: 1.0),
            .init(name: "暗夜紫", red: 0.659, green: 0.522, blue: 1.0),
            .init(name: "纯白", red: 0.949, green: 0.961, blue: 0.98),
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

    private func applySync() {
        let targets = syncableDevices
        let effect = effectiveSyncEffect
        guard !targets.isEmpty, !commonSyncEffects.isEmpty else {
            syncMessage = "当前所选设备没有共同可写的灯效。"
            syncMessageIsError = true
            return
        }

        var success = 0
        var failures: [String] = []
        for device in targets {
            var current = peripherals.setting(for: device.id)
            current.enabled = true
            current.effect = effect
            if effect.usesColor {
                current.red = syncSetting.red
                current.green = syncSetting.green
                current.blue = syncSetting.blue
            }
            if let error = peripherals.applyLighting(to: device, setting: current) {
                failures.append("\(ROGDisplayName.name(for: device, builtInName: displayName))：\(error)")
            } else {
                success += 1
            }
        }
        syncGeneration += 1
        if failures.isEmpty {
            syncMessage = "已同步到 \(success) 台设备 · \(syncDisplayTitle(effect))"
            syncMessageIsError = false
        } else {
            syncMessage = "成功 \(success) 台，失败 \(failures.count) 台：\(failures.first ?? "")"
            syncMessageIsError = true
        }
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
        case 0x1B7E: return "ROG 魔导士 ACE HFX"
        case 0x1A94, 0x1A92: return "ROG 龙鳞 Ace AimLab 合作版"
        case 0x1943: return "ROG DELTA S"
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
                        Text("设置设备灯光")
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundStyle(Pal.textPrimary)
                        Text(ROGDisplayName.name(for: device, builtInName: builtInName))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Pal.textSecondary)
                    }
                    Spacer()
                    Button("完成") { dismiss() }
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
                    Text("这只设备当前没有可写的灯光接口。")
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
                .background(RoundedRectangle(cornerRadius: 8).fill(Pal.overlay(0.03)))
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
