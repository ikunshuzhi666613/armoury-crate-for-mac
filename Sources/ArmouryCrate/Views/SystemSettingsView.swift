import SwiftUI
import AppKit

/// The laptop's "系统设置" page, opened by clicking the laptop in 设备.
/// It follows the Windows Armoury Crate system-settings format, but only exposes
/// controls that really work on macOS; unavailable Windows-only controls are not faked.
struct SystemSettingsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var monitor: MonitorEngine
    @EnvironmentObject var performance: PerformanceController
    @EnvironmentObject var peripherals: ROGPeripheralManager
    @AppStorage("deviceDisplayName") private var deviceDisplayName: String = AppState.defaultDeviceDisplayName

    @State private var selectedTab: SystemTab = .system
    @State private var showRenameAlert = false
    @State private var renameDraft = ""
    @State private var audioVolume: Double = 56
    @State private var audioMuted = false
    @State private var audioLoaded = false

    private enum SystemTab: Int, CaseIterable {
        case system, memory, gpu, shortcuts, lighting, audio

        var title: String {
            switch self {
            case .system: return "系统配置"
            case .memory: return "内存"
            case .gpu: return "GPU 性能"
            case .shortcuts: return "自定义快捷键"
            case .lighting: return "灯光"
            case .audio: return "音频"
            }
        }
    }

    private var accent: AccentTheme { app.accentTheme }

    private var displayName: String {
        let value = deviceDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? AppState.defaultDeviceDisplayName : value
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                tabBar.padding(.top, 16)
                tabContent.padding(.top, 18)
            }
            .padding(.horizontal, 26)
            .padding(.top, 16)
            .padding(.bottom, 26)
        }
        .alert("设备名称", isPresented: $showRenameAlert) {
            TextField("设备名称", text: $renameDraft)
            Button("保存") {
                deviceDisplayName = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("首页和设备页显示的笔记本名称。留空会恢复默认名称。")
        }
        .onAppear { loadAudioIfNeeded() }
    }

    // MARK: Header + tabs

    private var header: some View {
        HStack(alignment: .center, spacing: 7) {
            Button {
                app.navigate(to: .monitor)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                    .frame(width: 28, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("返回设备")

            Text("系统设置")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(Pal.textPrimary)

            Spacer(minLength: 0)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(SystemTab.allCases, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 9) {
                        Text(tab.title)
                            .font(.system(size: 13.5, weight: selectedTab == tab ? .semibold : .regular))
                            .foregroundStyle(selectedTab == tab ? Pal.textPrimary : Pal.textSecondary)
                            .lineLimit(1)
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
                    .frame(width: 128)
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
        case .system: systemTab
        case .memory: memoryTab
        case .gpu: gpuTab
        case .shortcuts: shortcutsTab
        case .lighting: lightingTab
        case .audio: audioTab
        }
    }

    // MARK: 系统配置

    private var systemTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            cpuCoreBar

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 4),
                      alignment: .leading, spacing: 12) {
                SystemOptionTile(icon: "leaf.fill", title: "低电量模式",
                                 detail: "通过 pmset 开启 macOS 低电量模式，限制 CPU 频率与后台活动。",
                                 status: performance.lowPowerAny ? "ON" : "OFF",
                                 active: performance.lowPowerAny, accent: accent) {
                    toggleLowPower()
                }
                SystemOptionTile(icon: "bolt.circle.fill", title: "增强模式保持唤醒",
                                 detail: "在增强模式下用 caffeinate 阻止空闲睡眠，持续负载不掉性能。",
                                 status: performance.keepAwakeInTurbo ? "ON" : "OFF",
                                 active: performance.keepAwakeInTurbo, accent: accent) {
                    performance.keepAwakeInTurbo.toggle()
                }
                SystemOptionTile(icon: "keyboard.fill", title: "内建键盘灯光",
                                 detail: "N-KEY 内建键盘的 5 种 Aura 光效，需要「输入监控」权限。",
                                 status: "打开", active: false, accent: accent) {
                    app.navigate(to: .rog)
                }
                SystemOptionTile(icon: "power", title: "登录时自动启动",
                                 detail: "登录 macOS 时自动启动 Armoury Crate（用户级 LaunchAgent）。",
                                 status: app.launchAtLogin ? "ON" : "OFF",
                                 active: app.launchAtLogin, accent: accent) {
                    app.setLaunchAtLogin(!app.launchAtLogin)
                }
                SystemOptionTile(icon: "cpu", title: "菜单栏 CPU",
                                 detail: "在菜单栏显示实时 CPU 使用率，点开可切换性能模式。",
                                 status: app.showMenuBar ? "ON" : "OFF",
                                 active: app.showMenuBar, accent: accent) {
                    app.showMenuBar.toggle()
                }
                SystemOptionTile(icon: "timer", title: "刷新间隔",
                                 detail: "监控数据的采样周期，点击切换 0.5 / 1 / 2 / 5 秒。",
                                 status: refreshIntervalLabel, active: false, accent: accent) {
                    cycleRefreshInterval()
                }
                SystemOptionTile(icon: "house", title: "启动页面",
                                 detail: "下次打开应用时进入的页面，点击切换。",
                                 status: app.launchPage.chineseTitle, active: false, accent: accent) {
                    cycleLaunchPage()
                }
                SystemOptionTile(icon: "pencil", title: "设备名称",
                                 detail: "首页和设备页显示的笔记本名称。",
                                 status: "修改", active: false, accent: accent) {
                    renameDraft = displayName
                    showRenameAlert = true
                }
            }

            if let error = app.settingsError {
                MessageBanner(message: StatusMessage(text: error, isError: true))
            }

            Text("CPU 核心数为只读硬件信息。macOS 不允许运行时关闭核心；风扇曲线、GPU 功耗墙、独显直连和电池充电上限需要 ASUS 固件/驱动，因此这里不提供这些设置。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
    }

    private var refreshIntervalLabel: String {
        app.refreshInterval == 0.5 ? "0.5 s" : "\(Int(app.refreshInterval)) s"
    }

    private func cycleRefreshInterval() {
        let options: [Double] = [0.5, 1, 2, 5]
        let index = options.firstIndex(where: { abs($0 - app.refreshInterval) < 0.01 }) ?? 1
        app.refreshInterval = options[(index + 1) % options.count]
    }

    private func cycleLaunchPage() {
        let pages = AppPage.allCases
        guard let index = pages.firstIndex(of: app.launchPage) else {
            app.launchPage = .dashboard
            return
        }
        app.launchPage = pages[(index + 1) % pages.count]
    }

    private func toggleLowPower() {
        if performance.lowPowerAny {
            performance.request(.balanced)
        } else {
            performance.request(.silent)
        }
    }

    private var cpuCoreBar: some View {
        HStack(alignment: .center, spacing: 9) {
            HStack(spacing: 6) {
                Text("CPU 核心设置")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Image(systemName: "info.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(Pal.textTertiary)
                    .help("这是 CPU 的只读拓扑。macOS 不允许关闭 P-Core / E-Core。")
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                Text("P-Core").font(.system(size: 11, weight: .medium)).foregroundStyle(Pal.textSecondary)
                coreValueBox("\(pCoreCount)")
                Text("E-Core").font(.system(size: 11, weight: .medium)).foregroundStyle(Pal.textSecondary)
                coreValueBox(eCoreCount.map(String.init) ?? "—")
            }
            .opacity(0.7)
            Text("只读")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Pal.textTertiary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Rectangle().strokeBorder(Pal.border, lineWidth: 1))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Pal.panel)
    }

    private func coreValueBox(_ value: String) -> some View {
        Text(value)
            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(Pal.textPrimary)
            .frame(width: 52, height: 25)
            .background(Pal.panelRaised)
            .overlay(Rectangle().strokeBorder(Pal.borderStrong, lineWidth: 1))
    }

    private var pCoreCount: Int {
        let name = monitor.info.cpuName.uppercased()
        if name.contains("13980HX") { return 8 }
        return max(1, monitor.info.physicalCores)
    }

    /// macOS on this Hackintosh reports only the P-core count via hw.physicalcpu.
    /// The i9-13980HX is an 8P + 16E part (24 cores / 32 threads); known hybrid models
    /// are labelled from the model string, everything else falls back to "—".
    private var eCoreCount: Int? {
        let name = monitor.info.cpuName.uppercased()
        if name.contains("13980HX") { return 16 }
        if name.contains("13950HX") || name.contains("13900HX") { return 16 }
        if name.contains("13700HX") || name.contains("13650HX") { return 8 }
        return nil
    }

    // MARK: 内存

    private var memoryTab: some View {
        let m = monitor.snapshot.memory
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("内存使用")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Spacer()
                    Text("\(Fmt.bytes(m.used)) / \(Fmt.bytes(m.total))")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
                }
                ProgressView(value: monitor.snapshot.memoryFraction)
                    .tint(accent.primary)
                    .scaleEffect(x: 1, y: 1.5, anchor: .center)
                HStack {
                    Text("总内存").font(.system(size: 10.5)).foregroundStyle(Pal.textTertiary)
                    Spacer()
                    Text(Fmt.bytes(m.total))
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textSecondary)
                }
            }
            .padding(16)
            .background(Pal.panel)

            VStack(alignment: .leading, spacing: 0) {
                metricRow("App 内存", Fmt.bytes(m.app))
                metricDivider
                metricRow("联动内存", Fmt.bytes(m.wired))
                metricDivider
                metricRow("已压缩", Fmt.bytes(m.compressed))
                metricDivider
                metricRow("已缓存", Fmt.bytes(m.cached))
                metricDivider
                metricRow("交换空间", "\(Fmt.bytes(m.swapUsed)) / \(Fmt.bytes(m.swapTotal))")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Pal.panel)

            Text("macOS 的内存由系统统一调度，这里显示实时状态；Windows 版 Armoury Crate 的内存设置项无法直接应用到 macOS。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: GPU 性能

    private var gpuTab: some View {
        let gpu = monitor.snapshot.gpu
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "memorychip")
                    .font(.system(size: 23, weight: .light))
                    .foregroundStyle(accent.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(monitor.gpuName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text("当前显卡 · 只读状态")
                        .font(.system(size: 10))
                        .foregroundStyle(Pal.textTertiary)
                }
                Spacer()
            }
            .padding(16)
            .background(Pal.panel)

            VStack(alignment: .leading, spacing: 0) {
                metricRow("GPU 使用率", gpu?.utilization.map { Fmt.percent($0) } ?? "—")
                metricDivider
                metricRow("显存占用", gpu?.memoryUtilization.map { Fmt.percent($0) } ?? "—")
                metricDivider
                metricRow("温度", gpu?.temperatureC.map { String(format: "%.0f °C", $0) } ?? "—")
                metricDivider
                metricRow("频率 / 电压", "—")
                metricDivider
                metricRow("Max TGP", "—")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Pal.panel)

            Text("GPU 功耗墙、独显直连 / MUX、超频等 Windows 版设置依赖 ASUS 驱动，macOS 无法控制；此页只显示本机能读到的 GPU 运行状态。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 自定义快捷键

    private var shortcutsTab: some View {
        VStack(spacing: 10) {
            Image(systemName: "keyboard.badge.ellipsis")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(Pal.textTertiary)
            Text("暂无可自定义的快捷键")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Pal.textSecondary)
            Text("Windows 版的 Fn 组合键、宏键由 ASUS 固件 / 驱动处理，本应用不能改写。系统级快捷键可在 macOS 的「系统设置 → 键盘 → 键盘快捷键」中调整。")
                .font(.system(size: 10.5))
                .foregroundStyle(Pal.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 80)
        .padding(.top, 70)
    }

    // MARK: 灯光

    private var lightingTab: some View {
        let builtIn = peripherals.devices.first(where: { $0.isBuiltIn })
        return VStack(alignment: .leading, spacing: 14) {
            if let device = builtIn {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 8) {
                        Image(systemName: "keyboard")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Pal.textPrimary)
                        Text("内建键盘灯光")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Pal.textPrimary)
                        Text(device.lightingSupport.label)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(Pal.textTertiary)
                        Spacer()
                    }
                    LightingPanel(device: device, accent: accent)
                }
                .padding(16)
                .background(Pal.panel)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(Pal.textTertiary)
                    Text("未识别到内建 N-KEY 键盘")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Text("确认应用已在「系统设置 → 隐私与安全性 → 输入监控」中授权后重新打开。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Pal.textTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .background(Pal.panel)
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("外设灯光")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text("ROG FALCHION、FALCHION ACE HFX、HARPE ACE、DELTA S 及 OMNI 接收器。")
                        .font(.system(size: 10))
                        .foregroundStyle(Pal.textTertiary)
                }
                Spacer()
                Button("打开灯效 & Aura Sync") { app.navigate(to: .rog) }
                    .buttonStyle(GhostButtonStyle(accent: accent.primary))
            }
            .padding(16)
            .background(Pal.panel)
        }
    }

    // MARK: 音频

    private var audioTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: audioMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(accent.primary)
                        .frame(width: 24)
                    Text("系统输出音量")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Spacer()
                    Text("\(Int(audioVolume))%")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
                        .monospacedDigit()
                }

                Slider(value: $audioVolume, in: 0...100, onEditingChanged: { editing in
                    if !editing && audioLoaded { applyAudioVolume() }
                })
                .tint(accent.primary)

                Toggle("静音", isOn: $audioMuted)
                    .toggleStyle(.switch)
                    .tint(accent.primary)
                    .onChange(of: audioMuted) { _, newValue in
                        if audioLoaded { applyAudioMuted(newValue) }
                    }

                Text("这里调的是 macOS 当前默认输出设备的音量；与 Windows 版 Armoury Crate 的麦克风降噪等音频功能无关。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .background(Pal.panel)

            Button("刷新系统音量") { loadAudio(force: true) }
                .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
        }
    }

    // MARK: Small shared pieces

    private var metricDivider: some View {
        Rectangle().fill(Pal.border).frame(height: 1)
    }

    private func metricRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Pal.textPrimary)
        }
        .frame(height: 30)
    }

    // MARK: System audio

    private func loadAudioIfNeeded() {
        guard !audioLoaded else { return }
        loadAudio(force: false)
    }

    private func loadAudio(force: Bool) {
        guard force || !audioLoaded else { return }
        let volumeText = Self.osascript("output volume of (get volume settings)")
        let muteText = Self.osascript("output muted of (get volume settings)")
        if let value = Double(volumeText) { audioVolume = min(100, max(0, value)) }
        if !muteText.isEmpty { audioMuted = (muteText == "true") }
        audioLoaded = true
    }

    private func applyAudioVolume() {
        _ = Self.osascript("set volume output volume \(Int(audioVolume.rounded()))")
    }

    private func applyAudioMuted(_ muted: Bool) {
        _ = Self.osascript("set volume output muted \(muted ? "true" : "false")")
    }

    private static func osascript(_ script: String) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return ""
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

/// The tile used by the 系统配置 page. Button behavior is explicit so the check
/// state never looks like a decorative screenshot element.
private struct SystemOptionTile: View {
    let icon: String
    let title: String
    let detail: String
    let status: String
    let active: Bool
    let accent: AccentTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Spacer(minLength: 0)
                    Text(status)
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(active ? accent.primary : Pal.textTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background((active ? accent.primary : Pal.textSecondary).opacity(0.08))
                        .overlay(RoundedRectangle(cornerRadius: 2)
                            .strokeBorder((active ? accent.primary : Pal.borderStrong).opacity(0.55), lineWidth: 1))
                        .lineLimit(1)
                }
                .frame(height: 16)

                Image(systemName: icon)
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(Pal.textPrimary.opacity(0.9))
                    .frame(maxWidth: .infinity)
                    .frame(height: 68)

                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                Text(detail)
                    .font(.system(size: 9.2, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)
                    .padding(.top, 6)

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
            .background(Pal.panel)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(active ? accent.primary : accent.primary.opacity(0.35))
                    .frame(height: active ? 2 : 1)
            }
            .overlay(alignment: .topLeading) {
                Rectangle().fill(active ? accent.primary.opacity(0.6) : Color.clear).frame(height: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(detail)
    }
}
