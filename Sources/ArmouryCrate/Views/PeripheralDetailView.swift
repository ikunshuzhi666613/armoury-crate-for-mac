import SwiftUI
import AppKit

/// Detail page opened from a keyboard tile on 设备. It mirrors the Windows
/// ROG FALCHION / FALCHION NX page, but only keeps tabs that this macOS app
/// can really operate: 灯光, and 电量 where the firmware exposes a battery.
struct PeripheralDetailView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var peripherals: ROGPeripheralManager

    private var device: ROGDevice? {
        if let id = app.peripheralDetailID {
            return peripherals.devices.first(where: { $0.id == id })
        }
        // Documentation / CLI screenshot helper: `--page peripheralDetail`
        // opens the first external keyboard. Normal navigation always sets the id.
        if app.page == .peripheralDetail {
            return peripherals.devices.first(where: { $0.kind == .keyboard && !$0.isBuiltIn })
        }
        return nil
    }

    var body: some View {
        if let device {
            KeyboardDetailContent(device: device)
                .id(device.id)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "keyboard")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(Pal.textTertiary)
                Text("这个设备已经断开连接")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Button("返回设备") { app.navigate(to: .monitor) }
                    .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct KeyboardDetailContent: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var peripherals: ROGPeripheralManager
    let device: ROGDevice

    @State private var selectedTab: DetailTab = .lighting
    @State private var setting = LightingSetting()
    @State private var loaded = false
    @State private var autoApplyReady = false
    @State private var applyWorkItem: DispatchWorkItem?
    @State private var feedback: String?
    @State private var feedbackIsError = false
    @State private var audioVolume: Double = 56
    @State private var audioMuted = false
    @State private var audioLoaded = false

    @State private var matrixPixels: [UInt8] = AniMeMatrix.rogPattern()
    @State private var matrixBrightness: Double = 0.6
    @State private var matrixMode: MatrixMode = .draw
    @State private var matrixErase = false
    @State private var matrixLastPainted: Int?
    @State private var matrixTimer: Timer?
    @State private var matrixPhase: Double = 0
    @State private var matrixPlaying = false
    @State private var matrixFeedback: String?
    @State private var matrixFeedbackIsError = false

    private enum MatrixMode: String, CaseIterable {
        case draw = "画板"
        case wave = "波浪"
    }

    private enum DetailTab: Hashable {
        case lighting, anime, battery, audio

        var title: String {
            switch self {
            case .lighting: return "灯光"
            case .anime: return "AniMe 矩阵"
            case .battery: return "电量"
            case .audio: return "音量"
            }
        }
    }

    private var accent: AccentTheme { app.accentTheme }
    private var effects: [AuraEffect] { device.lightingSupport.effects }

    private var tabs: [DetailTab] {
        var result: [DetailTab] = []
        if device.lightingSupport.isControllable { result.append(.lighting) }
        if device.animeMatrixInterface != nil { result.append(.anime) }
        if peripherals.supportsBattery(device) { result.append(.battery) }
        if device.kind == .headset { result.append(.audio) }
        return result
    }

    /// The mouse's USB lamp-array interface has battery but no writable lighting,
    /// so the first available tab must become the active one automatically.
    private var activeTab: DetailTab {
        tabs.contains(selectedTab) ? selectedTab : (tabs.first ?? .lighting)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                tabBar.padding(.top, 14)
                tabContent.padding(.top, 18)
            }
            .padding(.horizontal, 26)
            .padding(.top, 16)
            .padding(.bottom, 28)
        }
        .onAppear {
            loadSetting()
            if device.kind == .headset { loadAudioIfNeeded() }
        }
        .onChange(of: activeTab) { _, tab in
            if tab != .anime { stopAniMeWave() }
            if tab == .audio { loadAudioIfNeeded() }
        }
        .onChange(of: matrixMode) { _, mode in
            if mode != .wave { stopAniMeWave() }
        }
        .onChange(of: setting) { _, _ in
            guard autoApplyReady else { return }
            scheduleApply()
        }
        .onDisappear {
            applyWorkItem?.cancel()
            applyWorkItem = nil
            stopAniMeWave()
        }
    }

    // MARK: Header + tabs

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                app.navigate(to: .monitor)
            } label: {
                Image(nsImage: ROGLogoAsset.eyeImage)
                    .resizable()
                    .renderingMode(.template)
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(Pal.textPrimary)
                    .frame(width: 50, height: 25)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("返回设备")

            Text(displayTitle)
                .font(.system(size: 25, weight: .heavy))
                .foregroundStyle(Pal.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer(minLength: 0)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 9) {
                        Text(tab.title)
                            .font(.system(size: 14.5, weight: activeTab == tab ? .semibold : .regular))
                            .foregroundStyle(activeTab == tab ? Pal.textPrimary : Pal.textSecondary)
                        ZStack(alignment: .bottom) {
                            Rectangle().fill(Pal.border).frame(height: 1)
                            if activeTab == tab {
                                LinearGradient(colors: [accent.primary.opacity(0),
                                                        accent.primary.opacity(0.9),
                                                        accent.primary.opacity(0)],
                                               startPoint: .leading, endPoint: .trailing)
                                    .frame(height: 2)
                            }
                        }
                    }
                    .frame(width: 142)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .lighting: lightingContent
        case .anime: animeMatrixContent
        case .battery: batteryContent
        case .audio: audioTab
        }
    }

    // MARK: Lighting tab

    private var lightingContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Toggle("", isOn: $setting.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(accent.primary)
                Text(setting.enabled ? "ON" : "OFF")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(setting.enabled ? Pal.textPrimary : Pal.textTertiary)
                Spacer()
                Button("重置") { restoreDefaults() }
                    .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
            }

            if effects.isEmpty {
                Text("这个设备没有可写的 Aura 灯光接口。")
                    .font(.system(size: 11))
                    .foregroundStyle(Pal.textTertiary)
                    .padding(.vertical, 30)
            } else {
                HStack(alignment: .top, spacing: 22) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("基本效果")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Pal.textPrimary)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 5),
                                  alignment: .leading, spacing: 14) {
                            ForEach(effects) { effect in
                                effectCell(effect)
                            }
                        }

                        Text(lightingScopeNote)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Pal.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)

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

                    previewPane
                        .frame(width: 292)
                }
            }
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
                    .font(.system(size: 35, weight: .light))
                    .frame(height: 44)
                Text(displayTitle(effect))
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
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

    // MARK: Right preview card

    private var previewPane: some View {
        VStack(alignment: .leading, spacing: 10) {
            Spacer(minLength: 8)
            VStack(spacing: 10) {
                Image(systemName: glyph(for: setting.effect))
                    .font(.system(size: 55, weight: .light))
                    .foregroundStyle(accent.primary.opacity(setting.enabled ? 1 : 0.3))
                Text(setting.enabled ? "当前灯效 · \(displayTitle(setting.effect))" : "灯光已关闭")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Text(effectHint)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 8)

            Rectangle().fill(Pal.border).frame(height: 1)

            if device.lightingSupport.supportsBrightnessControl {
                HStack {
                    Text("亮度").font(.system(size: 11, weight: .semibold)).foregroundStyle(Pal.textSecondary)
                    Spacer()
                    Text("\(Int(setting.brightness * 100))%")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
                }
                Slider(value: $setting.brightness, in: 0.05...1.0)
                    .tint(accent.primary)
            }

            if device.lightingSupport.supportsAnimationSpeed && setting.effect.hasSpeed {
                HStack {
                    Text("动画速度").font(.system(size: 11, weight: .semibold)).foregroundStyle(Pal.textSecondary)
                    Spacer()
                    Text(speedLabel).font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
                }
                Slider(value: Binding(get: { Double(setting.speed) }, set: { setting.speed = Int($0.rounded()) }),
                       in: 1...3, step: 1)
                    .tint(accent.primary)
            }

            if setting.effect.usesColor && setting.enabled {
                colorRow
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 325, alignment: .top)
        .background {
            ZStack {
                Pal.panel.opacity(0.38)
                LightingHatch()
            }
        }
        .overlay(Rectangle().strokeBorder(Pal.borderStrong.opacity(0.8), lineWidth: 1))
    }

    private var effectHint: String {
        if !setting.enabled { return "用上方开关重新打开灯光。" }
        switch setting.effect {
        case .staticColor: return "单色常亮，可调颜色、亮度和速度。"
        case .breathing: return "亮度缓慢呼吸渐变。"
        case .spectrumCycle: return "由固件生成的彩色循环。"
        case .reactive: return "按下按键时触发高亮。"
        case .rainbowWave: return "彩虹色波纹，由固件生成。"
        case .starryNight: return "随机闪烁的星光效果。"
        case .current: return "流动的光带效果。"
        case .rainDrop: return "雨滴落下的动态效果。"
        default: return setting.effect.subtitle
        }
    }

    private var colorRow: some View {
        HStack(spacing: 7) {
            ForEach(colorPresets, id: \.name) { preset in
                Button {
                    setting.red = preset.red
                    setting.green = preset.green
                    setting.blue = preset.blue
                } label: {
                    Circle()
                        .fill(Color(.sRGB, red: preset.red, green: preset.green, blue: preset.blue, opacity: 1))
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(Pal.overlay(isChosen(preset) ? 0.95 : 0.16),
                                                       lineWidth: isChosen(preset) ? 2 : 1))
                }
                .buttonStyle(.plain)
                .help(preset.name)
            }
            Spacer(minLength: 2)
            ColorPicker("", selection: colorBinding, supportsOpacity: false)
                .labelsHidden()
                .help("自定义颜色")
        }
    }

    private struct ColorPreset {
        let name: String
        let red: Double
        let green: Double
        let blue: Double
    }

    private var colorPresets: [ColorPreset] {
        [
            .init(name: "ROG 红", red: 1.0, green: 0.176, blue: 0.333),
            .init(name: "熔岩橙", red: 1.0, green: 0.541, blue: 0.239),
            .init(name: "电光绿", red: 0.714, green: 1.0, blue: 0.231),
            .init(name: "赛博青", red: 0.133, green: 0.898, blue: 1.0),
            .init(name: "钴蓝", red: 0.302, green: 0.549, blue: 1.0),
            .init(name: "暗夜紫", red: 0.659, green: 0.522, blue: 1.0),
            .init(name: "霓虹粉", red: 1.0, green: 0.357, blue: 0.784),
            .init(name: "纯白", red: 0.949, green: 0.961, blue: 0.98),
        ]
    }

    private func isChosen(_ preset: ColorPreset) -> Bool {
        abs(setting.red - preset.red) < 0.02 &&
        abs(setting.green - preset.green) < 0.02 &&
        abs(setting.blue - preset.blue) < 0.02
    }

    private var colorBinding: Binding<Color> {
        Binding(
            get: { Color(.sRGB, red: setting.red, green: setting.green, blue: setting.blue, opacity: 1) },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? NSColor.white
                setting.red = Double(ns.redComponent)
                setting.green = Double(ns.greenComponent)
                setting.blue = Double(ns.blueComponent)
                setting.enabled = true
            }
        )
    }

    private var speedLabel: String {
        ["", "慢", "标准", "快"][min(3, max(1, setting.speed))]
    }

    // MARK: AniMe Matrix tab

    private var animeMatrixContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Text("AniMe 矩阵")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Text("312 LED · HID 0xFF02 · 1024 字节帧")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
                Spacer(minLength: 8)
                Picker("", selection: $matrixMode) {
                    ForEach(MatrixMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 170)
                .tint(accent.primary)
            }

            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    matrixCanvas

                    HStack(spacing: 8) {
                        if matrixMode == .draw {
                            Button("清空") { applyMatrixPreset(AniMeMatrix.blankPixels()) }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                            Button("全亮") { applyMatrixPreset(AniMeMatrix.filledPixels()) }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                            Button("ROG") { applyMatrixPreset(AniMeMatrix.rogPattern()) }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                            Toggle("橡皮", isOn: $matrixErase)
                                .toggleStyle(.checkbox)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Pal.textSecondary)
                        } else {
                            Button(matrixPlaying ? "停止波浪" : "播放波浪") { toggleAniMeWave() }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                        }
                        Spacer(minLength: 0)
                    }

                    Text("24 行交错的 312 颗 LED。画板模式点击或拖动；“全亮 / ROG”会立即发送，手绘后用右侧「发送到键盘」。波浪为本地生成的连续帧。")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let matrixFeedback {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: matrixFeedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text(matrixFeedback)
                                .font(.system(size: 10.5, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(matrixFeedbackIsError ? Pal.danger : Pal.success)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("亮度")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Pal.textPrimary)
                        Spacer()
                        Text("\(Int((matrixBrightness * 100).rounded()))%")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Pal.textSecondary)
                    }
                    Slider(value: $matrixBrightness, in: 0...1)
                        .tint(accent.primary)

                    if matrixMode == .draw {
                        Button("发送到键盘") { sendMatrixFrame() }
                            .buttonStyle(GhostButtonStyle(accent: accent.primary))
                        Text("发送的是当前画板画面，不改变 Aura 键盘灯光。")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Pal.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(matrixPlaying ? "波浪正在写入，每 0.12 秒一帧。" : "点「播放波浪」开始，每 0.12 秒发送一帧。")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Pal.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text("此接口没有单独的亮度命令，亮度通过每颗 LED 的灰度值控制。")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("键盘 AniMe Matrix 帧写入已验证通过它自己的 1024 字节 HID 接口；尚未实现 Armoury Crate 的图片库和板载存储。")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 240, alignment: .leading)
            }
        }
    }

    private var matrixCanvas: some View {
        GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(AniMeMatrix.columns),
                           geo.size.height / CGFloat(AniMeMatrix.rows))
            let origin = CGPoint(x: (geo.size.width - cell * CGFloat(AniMeMatrix.columns)) / 2,
                                 y: (geo.size.height - cell * CGFloat(AniMeMatrix.rows)) / 2)
            Canvas { context, _ in
                for (index, point) in AniMeMatrix.coordinateByIndex.enumerated() {
                    let gcol = CGFloat(point.column + (point.row + 1) / 2)
                    let inset = cell * 0.12
                    let rect = CGRect(x: origin.x + gcol * cell + inset,
                                      y: origin.y + CGFloat(point.row) * cell + inset,
                                      width: cell - inset * 2,
                                      height: cell - inset * 2)
                    let path = Path(ellipseIn: rect)
                    let level = Double(matrixPixels[index]) / 255.0 * matrixBrightness
                    if level > 0.002 {
                        context.fill(path, with: .color(accent.primary.opacity(0.25 + 0.75 * level)))
                    } else {
                        context.fill(path, with: .color(Pal.overlay(0.10)))
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        guard matrixMode == .draw else { return }
                        paintMatrix(at: value.location, cell: cell, origin: origin)
                    }
                    .onEnded { _ in matrixLastPainted = nil }
            )
            .allowsHitTesting(matrixMode == .draw)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 390)
        .background(Pal.panel)
        .overlay(Rectangle().strokeBorder(Pal.overlay(0.1), lineWidth: 1))
        .clipShape(Rectangle())
    }

    private func paintMatrix(at point: CGPoint, cell: CGFloat, origin: CGPoint) {
        guard cell > 0 else { return }
        let row = Int(floor((point.y - origin.y) / cell))
        let gcol = Int(floor((point.x - origin.x) / cell))
        guard let index = AniMeMatrix.rawIndex(row: row, globalColumn: gcol) else { return }
        guard index != matrixLastPainted else { return }
        matrixLastPainted = index
        matrixPixels[index] = matrixErase ? 0 : 255
        matrixFeedback = nil
    }

    private func applyMatrixPreset(_ pixels: [UInt8]) {
        stopAniMeWave()
        matrixPixels = pixels
        matrixFeedback = nil
        _ = sendMatrixFrame()
    }

    @discardableResult
    private func sendMatrixFrame(showFeedback: Bool = true) -> Bool {
        let error = peripherals.writeAniMeMatrixFrame(for: device, levels: matrixPixels, brightness: matrixBrightness)
        if let error {
            matrixFeedback = error
            matrixFeedbackIsError = true
            stopAniMeWave()
            return false
        }
        if showFeedback {
            matrixFeedback = "已写入 AniMe Matrix"
            matrixFeedbackIsError = false
        }
        return true
    }

    private func toggleAniMeWave() {
        if matrixPlaying {
            stopAniMeWave()
            matrixFeedback = "波浪已停止"
            matrixFeedbackIsError = false
            return
        }
        matrixPhase = 0
        matrixPlaying = true
        matrixFeedback = nil
        matrixFeedbackIsError = false
        matrixPixels = AniMeMatrix.wavePixels(phase: 0)
        _ = sendMatrixFrame(showFeedback: false)
        matrixTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { _ in
            matrixPhase += 0.55
            matrixPixels = AniMeMatrix.wavePixels(phase: matrixPhase)
            _ = sendMatrixFrame(showFeedback: false)
        }
    }

    private func stopAniMeWave() {
        matrixTimer?.invalidate()
        matrixTimer = nil
        matrixPlaying = false
    }

    // MARK: Battery tab

    private var batteryContent: some View {
        let level = peripherals.batteryLevels[device.id]
        let charging = peripherals.batteryCharging[device.id] == true
        return HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 18) {
                Text("无线省电选项：")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)

                VStack(alignment: .leading, spacing: 11) {
                    Text("电量")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    HStack(alignment: .center, spacing: 16) {
                        Image(systemName: batterySymbol(level: level ?? 0))
                            .font(.system(size: 64, weight: .light))
                            .foregroundStyle(accent.primary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(level.map { "\($0)%" } ?? "读取中…")
                                .font(.system(size: 42, weight: .heavy, design: .rounded))
                                .foregroundStyle(Pal.textPrimary)
                                .monospacedDigit()
                            Text(charging ? "正在充电" : (level == nil ? "读取 HID 电量报告…" : "电池供电"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(charging ? Pal.success : Pal.textSecondary)
                        }
                    }
                }

                Rectangle().fill(Pal.border).frame(height: 1)

                VStack(alignment: .leading, spacing: 7) {
                    Text("电池信息")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    batteryInfoRow("连接方式", device.transport)
                    batteryInfoRow("刷新方式", batteryQueryLabel)
                    batteryInfoRow("充电状态", charging ? "正在充电" : (level == nil ? "读取中" : "未在充电"))
                }

                HStack(spacing: 10) {
                    Button("刷新电量") { peripherals.refreshBatteryLevels() }
                        .buttonStyle(GhostButtonStyle(accent: accent.primary))
                    Text("电量由设备固件报告，当前为只读信息。")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                }

                Text("Windows 版的低电量灯光警示、空闲后休眠和省电模式由设备固件设置，当前 macOS 版无法写入，因此没有显示这些选项。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            VStack(spacing: 10) {
                ZStack {
                    RadialGradient(colors: [accent.primary.opacity(0.25), .clear],
                                   center: .center, startRadius: 10, endRadius: 180)
                        .frame(width: 330, height: 240)
                        .blur(radius: 22)
                    if let art = ROGDeviceArt.image(for: device.name) {
                        Image(nsImage: art)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                    } else {
                        Image(systemName: "keyboard")
                            .font(.system(size: 70, weight: .light))
                            .foregroundStyle(Pal.textSecondary)
                    }
                }
                .frame(maxWidth: 360, maxHeight: 250)
                Text(displayTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Pal.textSecondary)
                Text("电池供电 · 可查看电量")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }
            .frame(maxWidth: 360)
            .padding(.top, 24)
        }
    }

    private func batteryInfoRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Pal.textPrimary)
        }
        .frame(height: 26)
    }

    private var lightingScopeNote: String {
        switch device.kind {
        case .keyboard:
            return "这里只列出该键盘实际支持的灯效；按键、触控条、固件更新在 macOS 上无法设置，所以没有放进标签栏。"
        case .mouse:
            return "这里只列出鼠标实际支持的灯效；DPI、轮询率、直线修正、定位角度和按键映射在 macOS 上无法设置，所以没有放进标签栏。"
        case .headset:
            return "这里只列出耳机实际支持的灯效；按键映射和固件更新在 macOS 上无法设置，所以没有放进标签栏。音量在「音量」标签中调整。"
        default:
            return "这里只列出设备实际支持的灯效。"
        }
    }

    private var batteryQueryLabel: String {
        switch device.productID {
        case 0x193C: return "HID 0x12 0x01 · 每 60 秒"
        case 0x1A94, 0x1A92: return "HID 0x12 0x07 · 每 60 秒"
        default: return "每 60 秒"
        }
    }

    private func batterySymbol(level: Int) -> String {
        switch level {
        case 88...: return "battery.100"
        case 63..<88: return "battery.75"
        case 38..<63: return "battery.50"
        case 13..<38: return "battery.25"
        default: return "battery.0"
        }
    }

    // MARK: Volume tab (ROG DELTA S)

    private var audioTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 20) {
                Image(systemName: audioMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(accent.primary)
                VStack(alignment: .leading, spacing: 3) {
                    Text("系统输出音量")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text("\(Int(audioVolume))%")
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .foregroundStyle(Pal.textPrimary)
                        .monospacedDigit()
                    Text(audioMuted ? "已静音" : "调节当前默认输出设备")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(audioMuted ? Pal.warning : Pal.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pal.panel)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("音量")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Spacer()
                    Text("\(Int(audioVolume))%")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textPrimary)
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
            }
            .padding(16)
            .background(Pal.panel)

            HStack(alignment: .top, spacing: 10) {
                Button("重新读取音量") { loadAudio(force: true) }
                    .buttonStyle(GhostButtonStyle(accent: accent.primary))
                Text("调整的是 macOS 当前默认输出设备的系统音量。如果默认输出不是 \(displayTitle)，请先在 系统设置 → 声音 中切换输出设备。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Windows 版的 7.1 环绕、麦克风降噪、音效均衡等设置没有搬到 macOS；这里只保留能真实控制的输出音量。")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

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

    // MARK: Names + mapping

    private var displayTitle: String {
        if device.isBuiltIn { return AppState.defaultDeviceDisplayName }
        switch device.productID {
        case 0x193C: return "ROG FALCHION / FALCHION NX"
        case 0x1B7E: return "ROG 魔导士 ACE HFX"
        case 0x1A94, 0x1A92: return "ROG 龙鳞 Ace AimLab 合作版"
        case 0x1943: return "ROG DELTA S"
        case 0x19FC: return "ROG STRIX FLARE II ANIMATE"
        case 0x1B84: return "ROG PELTA (2.4GHz)"
        default: return device.name
        }
    }

    private func displayTitle(_ effect: AuraEffect) -> String {
        switch effect {
        case .staticColor: return "恒亮"
        case .breathing: return "呼吸"
        case .spectrumCycle: return "彩色循环"
        case .reactive: return "触发"
        case .rainbowWave: return "彩虹"
        case .starryNight: return "星空"
        case .current: return "电流"
        case .rainDrop: return "雨滴"
        case .pulse: return "脉冲"
        case .strobing: return "闪烁"
        case .laser: return "激光"
        case .ripple: return "涟漪"
        case .comet: return "彗星"
        case .flash: return "跳跃闪烁"
        case .quicksand: return "流沙"
        }
    }

    private func glyph(for effect: AuraEffect) -> String {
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

    // MARK: State / apply

    private func loadSetting() {
        guard !loaded else { return }
        setting = peripherals.setting(for: device.id)
        if !effects.contains(setting.effect) { setting.effect = .staticColor }
        loaded = true
        DispatchQueue.main.async { autoApplyReady = true }
    }

    private func restoreDefaults() {
        setting = LightingSetting()
        feedback = nil
        scheduleApply()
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
        feedback = setting.enabled ? "已写入 · \(displayTitle(setting.effect))" : "已关闭灯光"
        feedbackIsError = false
    }
}

/// Subtle diagonal hatch behind the preview card, like the Windows Aura preview.
private struct LightingHatch: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            let step: CGFloat = 5
            var x: CGFloat = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += step
            }
            context.stroke(path, with: .color(Pal.overlay(0.025)), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}
