import SwiftUI
import AppKit

/// Shared AniMe Matrix editor used by both the connected keyboard's detail tab
/// and the left-side AniMe Vision page. Frames go through the keyboard's
/// dedicated 0xFF02 1024-byte HID collection.
struct AniMeMatrixEditor: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var peripherals: ROGPeripheralManager
    let device: ROGDevice

    @State private var matrixPixels: [UInt8] = AniMeMatrix.rogPattern()
    @State private var matrixBrightness: Double = 0.6
    @State private var matrixMode: MatrixMode = .official
    @State private var matrixErase = false
    @State private var matrixLastPainted: Int?
    @State private var matrixTimer: Timer?
    @State private var matrixPhase: Double = 0
    @State private var matrixPlaying = false
    @State private var matrixFeedback: String?
    @State private var matrixFeedbackIsError = false
    @State private var officialAnimationID: String = AniMeMatrix.officialAnimations.first?.id ?? ""

    private var accent: AccentTheme { app.accentTheme }

    private enum MatrixMode: String, CaseIterable {
        case draw = "画板"
        case wave = "波浪"
        case official = "官方"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Text(L("AniMe 矩阵"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Text(L("312 LED · HID 0xFF02 · 1024 字节帧"))
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
                Spacer(minLength: 8)
                Picker("", selection: $matrixMode) {
                    ForEach(MatrixMode.allCases, id: \.self) { mode in
                        Text(L(mode.rawValue)).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 232)
                .tint(accent.primary)
            }

            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    matrixCanvas

                    HStack(spacing: 8) {
                        if matrixMode == .draw {
                            Button(L("清空")) { applyMatrixPreset(AniMeMatrix.blankPixels()) }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                            Button(L("全亮")) { applyMatrixPreset(AniMeMatrix.filledPixels()) }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                            Button("ROG") { applyMatrixPreset(AniMeMatrix.rogPattern()) }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                            Toggle(L("橡皮"), isOn: $matrixErase)
                                .toggleStyle(.checkbox)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Pal.textSecondary)
                        } else if matrixMode == .wave {
                            Button(matrixPlaying ? L("停止波浪") : L("播放波浪")) { toggleAniMeWave() }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                        } else {
                            Button(peripherals.officialPlaybackIsPlaying ? L("停止官方灯效") : L("播放官方灯效")) { toggleOfficialPlayback() }
                                .buttonStyle(GhostButtonStyle(accent: accent.primary))
                        }
                        Spacer(minLength: 0)
                    }

                    Text(L("12 行 × 37 列交错点阵，每下一行比上一行向右错开 2 格（312 颗 LED）。画板点击或拖动；“全亮 / ROG”会发送，手绘后用右侧「发送到键盘」。"))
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

                    if matrixMode == .official {
                        officialGallery
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(L("亮度"))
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
                        Button(L("发送到键盘")) { sendMatrixFrame() }
                            .buttonStyle(GhostButtonStyle(accent: accent.primary))
                        Text(L("发送的是当前画板画面，不改变 Aura 键盘灯光。"))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Pal.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if matrixMode == .wave {
                        Text(matrixPlaying ? L("波浪正在写入，每 0.12 秒一帧。") : L("点「播放波浪」开始，每 0.12 秒发送一帧。"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Pal.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(peripherals.officialPlaybackIsPlaying
                             ? L("正在播放官方灯效：\(playingOfficialTitle)（切页不中断）")
                             : L("点「播放官方灯效」或下方官方动画卡片开始播放。"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Pal.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(L("此接口没有单独的亮度命令，亮度通过每颗 LED 的灰度值控制。"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(L("9 段 ASUS 官方动画（7 段内容库 GIF + 2 段 ROG Logo）已逐帧转成 312 LED 数据；未实现本地 GIF 导入和板载存储。"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 240, alignment: .leading)
            }
        }
        .onAppear {
            if let playingID = peripherals.officialPlaybackID { officialAnimationID = playingID }
            if matrixMode == .official {
                if peripherals.officialPlaybackIsPlaying {
                    matrixBrightness = peripherals.officialPlaybackBrightness
                } else {
                    startOfficialPlayback(selectedOfficialAnimation)
                }
            }
        }
        .onChange(of: matrixMode) { _, mode in
            stopAniMeWave()
            if mode == .official {
                if !peripherals.officialPlaybackIsPlaying {
                    startOfficialPlayback(selectedOfficialAnimation)
                }
            } else {
                peripherals.stopOfficialPlayback()
            }
        }
        .onChange(of: matrixBrightness) { _, value in
            if matrixMode == .official { peripherals.setOfficialPlaybackBrightness(value) }
        }
        .onDisappear {
            // Only the page-local Wave effect stops with the view. Official ASUS
            // animations are owned by the manager and continue behind other pages.
            stopAniMeWave()
        }
    }

    private var matrixCanvas: some View {
        GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(AniMeMatrix.columns),
                           geo.size.height / CGFloat(AniMeMatrix.rows))
            let origin = CGPoint(x: (geo.size.width - cell * CGFloat(AniMeMatrix.columns)) / 2,
                                 y: (geo.size.height - cell * CGFloat(AniMeMatrix.rows)) / 2)
            let canvasPixels = matrixMode == .official ? peripherals.officialPlaybackFrame : matrixPixels
            Canvas { context, _ in
                for (index, point) in AniMeMatrix.coordinateByIndex.enumerated() {
                    let gcol = CGFloat(point.column)
                    let inset = cell * 0.12
                    let rect = CGRect(x: origin.x + gcol * cell + inset,
                                      y: origin.y + CGFloat(point.row) * cell + inset,
                                      width: cell - inset * 2,
                                      height: cell - inset * 2)
                    let path = Path(ellipseIn: rect)
                    let level = Double(canvasPixels[index]) / 255.0 * matrixBrightness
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
        .frame(height: 250)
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
            matrixFeedback = L("已写入 AniMe Matrix")
            matrixFeedbackIsError = false
        }
        return true
    }

    private func toggleAniMeWave() {
        if matrixPlaying {
            stopAniMeWave()
            matrixFeedback = L("波浪已停止")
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

    // MARK: Official ASUS AniMe Vision content library

    private var selectedOfficialAnimation: OfficialAniMeAnimation {
        AniMeMatrix.officialAnimations.first(where: { $0.id == officialAnimationID })
            ?? AniMeMatrix.officialAnimations[0]
    }

    private var playingOfficialTitle: String {
        AniMeMatrix.officialAnimations.first(where: { $0.id == peripherals.officialPlaybackID })?.title
            ?? selectedOfficialAnimation.title
    }

    private func toggleOfficialPlayback() {
        if peripherals.officialPlaybackIsPlaying {
            peripherals.stopOfficialPlayback()
            matrixFeedback = L("官方灯效已停止")
            matrixFeedbackIsError = false
            return
        }
        startOfficialPlayback(selectedOfficialAnimation)
    }

    private func startOfficialPlayback(_ animation: OfficialAniMeAnimation) {
        stopAniMeWave()
        if let error = peripherals.startOfficialPlayback(animation, brightness: matrixBrightness) {
            matrixFeedback = error
            matrixFeedbackIsError = true
            return
        }
        officialAnimationID = animation.id
        matrixFeedback = L("ASUS 官方灯效 · \(animation.title)")
        matrixFeedbackIsError = false
    }

    private var officialGallery: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L("ASUS 官方 AniMe 动画内容"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Text(L("\(AniMeMatrix.officialAnimations.count) 个动画 · GIF 逐帧转为 312 LED"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                ForEach(AniMeMatrix.officialAnimations) { animation in
                    Button {
                        startOfficialPlayback(animation)
                    } label: {
                        HStack(spacing: 8) {
                            matrixThumbnail(AniMeMatrix.officialPosters[animation.id] ?? AniMeMatrix.blankPixels())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(animation.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Pal.textPrimary)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.82)
                                Text(animation.id == officialAnimationID && matrixMode == .official && peripherals.officialPlaybackIsPlaying ? L("正在播放") : L("点击播放"))
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(accent.primary.opacity(0.95))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .background(Pal.panel)
                        .overlay(Rectangle().strokeBorder(
                            animation.id == officialAnimationID && matrixMode == .official
                                ? accent.primary.opacity(0.7) : Pal.overlay(0.08),
                            lineWidth: 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(animation.blurb)
                }
            }
        }
        .padding(.top, 2)
    }

    private func matrixThumbnail(_ pixels: [UInt8]) -> some View {
        Canvas { context, size in
            let cell = min(size.width / CGFloat(AniMeMatrix.columns),
                           size.height / CGFloat(AniMeMatrix.rows))
            let ox = (size.width - cell * CGFloat(AniMeMatrix.columns)) / 2
            let oy = (size.height - cell * CGFloat(AniMeMatrix.rows)) / 2
            for (index, point) in AniMeMatrix.coordinateByIndex.enumerated() {
                let gcol = CGFloat(point.column)
                let inset = cell * 0.14
                let rect = CGRect(x: ox + gcol * cell + inset,
                                  y: oy + CGFloat(point.row) * cell + inset,
                                  width: max(0.5, cell - inset * 2), height: max(0.5, cell - inset * 2))
                let level = Double(pixels[index]) / 255.0
                context.fill(Path(ellipseIn: rect),
                             with: .color(level > 0.01 ? accent.primary.opacity(0.25 + 0.75 * level) : Pal.overlay(0.10)))
            }
        }
        .frame(width: 74, height: 28)
        .background(Pal.bg0)
        .overlay(Rectangle().strokeBorder(Pal.overlay(0.08), lineWidth: 1))
    }

}
