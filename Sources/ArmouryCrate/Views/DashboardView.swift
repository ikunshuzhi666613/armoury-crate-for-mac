import SwiftUI
import AppKit

/// Dashboard built after the official Armoury Crate 6 home screen:
/// a device line-drawing column on the left and a dense "System Monitor" block on the right.
struct DashboardView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var monitor: MonitorEngine
    @EnvironmentObject var performance: PerformanceController
    @EnvironmentObject var peripherals: ROGPeripheralManager
    @AppStorage("deviceDisplayName") private var deviceDisplayName: String = AppState.defaultDeviceDisplayName

    private var accent: AccentTheme { app.accentTheme }
    private var displayName: String {
        let value = deviceDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? AppState.defaultDeviceDisplayName : value
    }
    private var snapshot: SystemSnapshot { monitor.snapshot }

    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    HStack(alignment: .top, spacing: 22) {
                        deviceColumn
                            .padding(.top, 95)
                            .frame(width: app.isSidebarCollapsed ? 480 : 380)
                            .frame(maxHeight: .infinity, alignment: .top)
                        systemMonitorColumn
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                    .frame(height: max(560, geo.size.height - 82), alignment: .top)
                }
                .padding(.horizontal, 26)
                .padding(.top, 6)
                .padding(.bottom, 16)
                .frame(minHeight: geo.size.height, alignment: .top)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L("首页"))
                .font(.system(size: 27, weight: .heavy))
                .foregroundStyle(Pal.textPrimary)
            Spacer()
            HStack(spacing: 18) {
                Text(Date().shortClock)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
                    .monospacedDigit()
                Image(systemName: "speaker.wave.2")
                Image(systemName: "bell")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Pal.textSecondary)
        }
    }

    // MARK: Left — device drawing

    private var deviceColumn: some View {
        VStack(spacing: 0) {
            Group {
                if let officialLaptop = ROGLaptopAsset.image {
                    Image(nsImage: officialLaptop)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 240, height: 162)
                } else {
                    ROGLaptopView(accent: accent)
                        .frame(width: 240, height: 160)
                }
            }
            .padding(.top, 2)

            Spacer(minLength: 18)

            Text(displayName)
                .font(.system(size: 18, weight: .black))
                .italic()
                .tracking(1.2)
                .foregroundStyle(Pal.textPrimary)

            Text(monitor.info.cpuName)
                .font(.system(size: 9.5, weight: .regular))
                .foregroundStyle(Pal.textSecondary)
                .lineLimit(1)
                .padding(.top, 5)

            Text(monitor.gpuName)
                .font(.system(size: 9, weight: .regular))
                .foregroundStyle(Pal.textTertiary)
                .lineLimit(1)
                .padding(.top, 2)

            Button {
                app.navigate(to: .settings)
            } label: {
                Text(L("系统设置"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                    .frame(width: 190, height: 27)
                    .overlay(Rectangle().strokeBorder(Pal.overlay(0.55), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .padding(.top, 12)

            devicesStrip
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
    }

    private var devicesStrip: some View {
        let source = peripherals.devices.filter { !$0.isBuiltIn && $0.kind != .receiver }
        let kindOrder: (ROGDeviceKind) -> Int = { kind in
            switch kind {
            case .keyboard: return 0
            case .mouse: return 1
            case .headset: return 2
            case .receiver: return 3
            case .unknown: return 4
            }
        }
        let sorted = source.sorted {
            let a = kindOrder($0.kind), b = kindOrder($1.kind)
            if a != b { return a < b }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        let collapsed = app.isSidebarCollapsed
        let shown = Array(sorted.prefix(collapsed ? 4 : 3))
        let total = source.count + 1   // this laptop is one of the devices too
        let columns = Array(repeating: GridItem(.flexible(), spacing: 9),
                            count: collapsed ? 4 : 3)
        let iconHeight: CGFloat = collapsed ? 72 : 62
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                SlashRule(tint: accent.primary)
                Text(L("设备 (\(total))"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Spacer()
                Button {
                    app.navigate(to: .rog)
                } label: {
                    HStack(spacing: 3) {
                        Text(L("显示所有"))
                        Image(systemName: "chevron.up")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textSecondary)
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(shown) { device in
                    Button {
                        app.navigate(to: .rog)
                    } label: {
                        VStack(spacing: 3) {
                            if let art = ROGDeviceArt.image(for: device.name) {
                                Image(nsImage: art)
                                    .resizable()
                                    .interpolation(.high)
                                    .aspectRatio(contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: iconHeight)
                            } else {
                                Image(systemName: deviceSymbol(device.kind))
                                    .font(.system(size: 27, weight: .thin))
                                    .foregroundStyle(Pal.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: iconHeight)
                            }
                            Text(device.name)
                                .font(.system(size: collapsed ? 8.5 : 8.2, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Pal.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(height: 24, alignment: .top)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Pal.overlay(0.10), lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func deviceSymbol(_ kind: ROGDeviceKind) -> String {
        switch kind {
        case .keyboard: return "keyboard"
        case .mouse: return "computermouse"
        case .headset: return "headphones"
        case .receiver: return "antenna.radiowaves.left.and.right"
        case .unknown: return "gamecontroller"
        }
    }

    // MARK: Right — System Monitor

    private var systemMonitorColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 8) {
                    SlashRule(tint: accent.primary)
                    Text(L("系统使用率"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                }
                HStack(alignment: .top, spacing: 24) {
                    statColumn("CPU", rows: cpuRows)
                    statColumn("GPU", rows: gpuRows)
                }
                HStack(alignment: .top, spacing: 24) {
                    statColumn(L("风扇"), rows: fanRows2)
                    statColumn(L("内存"), rows: memoryRows2)
                }
                .padding(.top, 24)
            }
            .padding(16)

            Spacer(minLength: 12)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    SlashRule(tint: accent.primary)
                    Text(L("操作模式"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Spacer()
                    Button(L("编辑手动模式")) { app.navigate(to: .fans) }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Pal.textSecondary)
                        .buttonStyle(.plain)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .overlay(Rectangle().strokeBorder(Pal.overlay(0.45), lineWidth: 0.7))
                }
                fanModeStrip
            }
            .padding(16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var gpuRows: [OfficialStat] {
        [
            OfficialStat(label: L("频率"), value: "—"),
            OfficialStat(label: L("使用率"), value: snapshot.gpu?.utilization.map { Fmt.percent($0) } ?? "--",
                         fraction: snapshot.gpu?.utilization),
            OfficialStat(label: L("内存频率"), value: "—"),
            OfficialStat(label: L("温度"), value: snapshot.gpu?.temperatureC.map { String(format: "%.0f °C", $0) } ?? "--"),
            OfficialStat(label: L("电压"), value: "—"),
            OfficialStat(label: "Max TGP", value: "—"),
            OfficialStat(label: L("显存占用"), value: snapshot.gpu?.memoryUtilization.map { Fmt.percent($0) } ?? "--",
                         fraction: snapshot.gpu?.memoryUtilization),
        ]
    }

    private var cpuRows: [OfficialStat] {
        [
            OfficialStat(label: L("频率"), value: String(format: "%.0f MHz", cpuGHz * 1000)),
            OfficialStat(label: L("使用率"), value: Fmt.percent(snapshot.cpu.total), fraction: snapshot.cpu.total),
            OfficialStat(label: L("内存频率"), value: "—"),
            OfficialStat(label: L("温度"), value: Fmt.temperature(snapshot.sensors.cpuTemperature)),
            OfficialStat(label: L("电压"), value: "—"),
            OfficialStat(label: L("核心 / 线程"), value: "\(monitor.info.physicalCores) / \(monitor.info.logicalCores)"),
            OfficialStat(label: L("主频上限"), value: String(format: "%.2f GHz", cpuMaxGHz)),
        ]
    }

    private var fanRows2: [OfficialStat] {
        [
            OfficialStat(label: L("CPU 风扇"), value: snapshot.sensors.fanSpeeds.first.map { "\(Int($0)) RPM" } ?? "—"),
            OfficialStat(label: L("GPU 风扇"), value: "—"),
            OfficialStat(label: L("系统风扇"), value: "—"),
            OfficialStat(label: L("风扇音量"), value: "—"),
            OfficialStat(label: "SMC FNum", value: snapshot.sensors.fanCount == 0 ? L("0（未暴露）") : "OK"),
        ]
    }

    private var memoryRows2: [OfficialStat] {
        [
            OfficialStat(label: L("存储"), value: "\(Fmt.bytes(snapshot.disk.used)) / \(Fmt.bytes(snapshot.disk.total))",
                         fraction: snapshot.diskFraction),
            OfficialStat(label: "RAM", value: "\(Fmt.bytes(snapshot.memory.used)) / \(Fmt.bytes(snapshot.memory.total))",
                         fraction: snapshot.memoryFraction),
            OfficialStat(label: L("交换空间"), value: "\(Fmt.bytes(snapshot.memory.swapUsed)) / \(Fmt.bytes(snapshot.memory.swapTotal))"),
            OfficialStat(label: L("缓存"), value: Fmt.bytes(snapshot.memory.cached)),
            OfficialStat(label: L("可用"), value: Fmt.bytes(snapshot.memory.total > snapshot.memory.used ? snapshot.memory.total - snapshot.memory.used : 0)),
            OfficialStat(label: L("已用比例"), value: Fmt.percent(snapshot.memoryFraction)),
            OfficialStat(label: L("内存压力"), value: "—"),
        ]
    }

    private func statColumn(_ title: String, rows: [OfficialStat]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(Pal.textPrimary)
                Spacer(minLength: 6)
                SlashRule(tint: Pal.textTertiary).opacity(0.5)
            }
            ForEach(rows) { row in
                OfficialStatRow(row: row)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cpuGHz: Double {
        Double(StaticSystemInfo.sysctlInt("hw.cpufrequency") ?? 0) / 1_000_000_000
    }
    private var cpuMaxGHz: Double {
        Double(StaticSystemInfo.sysctlInt("hw.cpufrequency_max") ?? 0) / 1_000_000_000
    }

    private var frequencyRows: [OfficialStat] {
        [
            OfficialStat(label: "CPU", value: String(format: "%.2f GHz", cpuGHz)),
            OfficialStat(label: "CPU Max", value: String(format: "%.2f GHz", cpuMaxGHz)),
            OfficialStat(label: "Load 1m", value: String(format: "%.2f", snapshot.loadAverage[0])),
            OfficialStat(label: "Load 5m", value: String(format: "%.2f", snapshot.loadAverage[1])),
            OfficialStat(label: "Load 15m", value: String(format: "%.2f", snapshot.loadAverage[2])),
        ]
    }

    private var temperatureRows: [OfficialStat] {
        [
            OfficialStat(label: "CPU Package", value: Fmt.temperature(snapshot.sensors.cpuTemperature)),
            OfficialStat(label: "CPU Core Max", value: Fmt.temperature(snapshot.sensors.coreTemperatures.max())),
            OfficialStat(label: "GPU", value: snapshot.gpu?.temperatureC.map { String(format: "%.1f °C", $0) } ?? "--"),
            OfficialStat(label: "Battery", value: snapshot.battery?.temperatureC.map { String(format: "%.1f °C", $0) } ?? "--"),
        ]
    }

    private var usageRows: [OfficialStat] {
        [
            OfficialStat(label: "CPU (Average)", value: Fmt.percent(snapshot.cpu.total), fraction: snapshot.cpu.total),
            OfficialStat(label: "GPU", value: snapshot.gpu?.utilization.map { Fmt.percent($0) } ?? "--", fraction: snapshot.gpu?.utilization),
            OfficialStat(label: "RAM Usage", value: Fmt.percent(snapshot.memoryFraction), fraction: snapshot.memoryFraction),
            OfficialStat(label: "Disk", value: Fmt.percent(snapshot.diskFraction), fraction: snapshot.diskFraction),
        ]
    }

    private var fanRows: [OfficialStat] {
        [
            OfficialStat(label: "Fan Count", value: "\(snapshot.sensors.fanCount)"),
            OfficialStat(label: "Fan 1", value: snapshot.sensors.fanSpeeds.first.map { "\(Int($0)) RPM" } ?? "—"),
            OfficialStat(label: "Control", value: "—"),
            OfficialStat(label: "SMC FNum", value: snapshot.sensors.fanCount == 0 ? L("0 (未暴露)") : "OK"),
        ]
    }

    private var voltageRows: [OfficialStat] {
        let battery = snapshot.battery
        let voltage = battery?.voltage
        let current = battery?.amperage
        let power = (voltage ?? 0) * abs(current ?? 0)
        return [
            OfficialStat(label: "Battery Voltage", value: voltage.map { String(format: "%.2f V", $0) } ?? "--"),
            OfficialStat(label: "Battery Current", value: current.map { String(format: "%.2f A", $0) } ?? "--"),
            OfficialStat(label: "Battery Power", value: battery == nil ? "--" : String(format: "%.1f W", power)),
        ]
    }

    private struct FanModeOption: Identifiable {
        let id: String
        let label: String
        let symbol: String
        let mode: PerformanceMode?
    }

    private let fanModeOptions: [FanModeOption] = [
        .init(id: "windows", label: "Windows", symbol: "window.horizontal", mode: nil),
        .init(id: "silent", label: L("安静"), symbol: "wind", mode: .silent),
        .init(id: "performance", label: L("性能"), symbol: "speedometer", mode: .balanced),
        .init(id: "turbo", label: L("增强"), symbol: "wind.circle", mode: .turbo),
        .init(id: "manual", label: L("手动"), symbol: "wrench.adjustable", mode: nil),
    ]

    private var fanModeStrip: some View {
        HStack(spacing: 6) {
            ForEach(fanModeOptions) { option in
                let active = option.mode == performance.appliedMode
                Button {
                    if let mode = option.mode { performance.request(mode) }
                } label: {
                    VStack(spacing: 7) {
                        Image(systemName: option.symbol)
                            .font(.system(size: 24, weight: .light))
                            .foregroundStyle(active ? accent.primary : Pal.textSecondary)
                        Text(option.label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(active ? Pal.textPrimary : Pal.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 76)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(active ? accent.primary : Pal.overlay(0.10))
                            .frame(height: active ? 2 : 1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(option.mode == nil ? L("\(option.label) — 尚未实现（此 Mac 没有可写风扇）") : L("切换 \(option.label) 模式"))
            }
        }
    }
}

// MARK: - Stat rows

struct OfficialStat: Identifiable {
    let label: String
    let value: String
    var fraction: Double? = nil
    var id: String { label }
}

struct OfficialStatRow: View {
    let row: OfficialStat
    @State private var shown: Double = 0

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Text(row.label)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(Pal.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(row.value)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Pal.textPrimary)
                    .lineLimit(1)
            }
            if let fraction = row.fraction {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Pal.overlay(0.10)).frame(height: 2)
                        Rectangle()
                            .fill(LinearGradient(colors: [Color(hex: 0x6E48FF), Color(hex: 0xDD3CF0), Color(hex: 0xFF3C5C)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(2, geo.size.width * min(1, max(0, shown))), height: 2)
                    }
                }
                .frame(height: 2)
                .onAppear {
                    withAnimation(.easeOut(duration: 0.65)) { shown = fraction }
                }
                .onChange(of: fraction) { _, value in
                    withAnimation(.easeOut(duration: 0.3)) { shown = value }
                }
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Monochrome line-art laptop

/// White wireframe laptop — the Mac stand-in for Armoury Crate's device line drawing.
struct ROGLaptopLineArtView: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Canvas { context, size in
                    let ink = Color.white
                    func stroke(_ path: Path, _ opacity: Double = 0.6, _ width: CGFloat = 0.8) {
                        context.stroke(path, with: .color(ink.opacity(opacity)), lineWidth: width)
                    }
                    func line(_ a: CGPoint, _ b: CGPoint, _ opacity: Double = 0.4) {
                        var p = Path()
                        p.move(to: a)
                        p.addLine(to: b)
                        stroke(p, opacity)
                    }

                    // Screen
                    let screen = CGRect(x: w * 0.15, y: h * 0.05, width: w * 0.70, height: h * 0.45)
                    stroke(Path(roundedRect: screen, cornerRadius: 3), 0.72, 1.0)
                    stroke(Path(roundedRect: screen.insetBy(dx: 6, dy: 6), cornerRadius: 2), 0.28, 0.7)

                    // Diagonal hatch around screen corners
                    for i in 0..<7 {
                        let offset = CGFloat(i) * 7
                        if offset < 44 {
                            line(CGPoint(x: screen.maxX - 8 - offset, y: screen.minY + 8),
                                 CGPoint(x: screen.maxX - 8, y: screen.minY + 8 + offset), 0.22)
                        }
                    }
                    for i in 0..<6 {
                        let offset = CGFloat(i) * 8
                        line(CGPoint(x: screen.minX + 10 + offset, y: screen.maxY - 8),
                             CGPoint(x: screen.minX + 10, y: screen.maxY - 8 - offset), 0.22)
                    }

                    // Screen center guides and crosshair
                    line(CGPoint(x: w * 0.5, y: screen.minY + 8), CGPoint(x: w * 0.5, y: screen.maxY - 8), 0.12)
                    line(CGPoint(x: screen.minX + 8, y: h * 0.275), CGPoint(x: screen.maxX - 8, y: h * 0.275), 0.12)
                    for x in stride(from: screen.minX + 20, to: screen.maxX - 10, by: 22) {
                        line(CGPoint(x: x, y: screen.maxY - 13), CGPoint(x: x, y: screen.maxY - 9), 0.28)
                    }

                    // Hinge
                    stroke(Path(CGRect(x: w * 0.24, y: h * 0.51, width: w * 0.52, height: 3)), 0.55)
                    line(CGPoint(x: w * 0.08, y: h * 0.555), CGPoint(x: w * 0.92, y: h * 0.555), 0.42)

                    // Deck trapezoid
                    var deck = Path()
                    deck.move(to: CGPoint(x: w * 0.075, y: h * 0.56))
                    deck.addLine(to: CGPoint(x: w * 0.925, y: h * 0.56))
                    deck.addLine(to: CGPoint(x: w * 1.0, y: h * 0.90))
                    deck.addLine(to: CGPoint(x: 0.0, y: h * 0.90))
                    deck.closeSubpath()
                    stroke(deck, 0.62, 1.0)
                    line(CGPoint(x: w * 0.02, y: h * 0.92), CGPoint(x: w * 0.98, y: h * 0.92), 0.25)

                    // Keys (three thin rows)
                    let rows = 3
                    let cols = 15
                    let startX = w * 0.135, endX = w * 0.865
                    let keyW = (endX - startX) / CGFloat(cols)
                    for r in 0..<rows {
                        let y = h * 0.60 + CGFloat(r) * h * 0.072
                        for c in 0..<cols {
                            let rect = CGRect(x: startX + CGFloat(c) * keyW + 1,
                                              y: y, width: keyW - 3, height: h * 0.052)
                            stroke(Path(roundedRect: rect, cornerRadius: 1), 0.33, 0.7)
                        }
                    }

                    // Trackpad + highlight bar
                    let pad = CGRect(x: w * 0.40, y: h * 0.82, width: w * 0.20, height: h * 0.045)
                    stroke(Path(roundedRect: pad, cornerRadius: 1), 0.42, 0.7)

                    // Outer framing ticks
                    for x in stride(from: w * 0.08, through: w * 0.92, by: w * 0.14) {
                        line(CGPoint(x: x, y: h * 0.955), CGPoint(x: x, y: h * 0.975), 0.22)
                    }
                }

                Image(nsImage: ROGLogoAsset.eyeImage)
                    .resizable()
                    .renderingMode(.template)
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(Pal.overlay(0.72))
                    .frame(width: w * 0.34)
                    .offset(y: -h * 0.125)

            }
        }
    }
}


/// Official Armoury Crate laptop artwork, cropped from the ASUS Armoury Crate 6
/// documentation screenshot (see docs/reference/armoury-crate-6-cn-home.png).
enum ROGLaptopAsset {
    static let image: NSImage? = {
        guard let url = Bundle.main.url(forResource: "ROGLaptopOfficial", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()
}


/// Official ROG product renders used as device tiles in the Armoury Crate 6 home screen.
enum ROGDeviceArt {
    static func load(_ name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }
    static func image(for name: String) -> NSImage? {
        let n = name.uppercased()
        if n.contains("DELTA S") { return load("ROGIconDeltaS") }
        if n.contains("HFX") { return load("ROGIconFalchionHFX") }
        if n.contains("FALCHION") { return load("ROGIconFalchion") }
        if n.contains("HARPE") { return load("ROGIconHarpe") }
        if n.contains("OMNI") { return load("ROGIconOmni") }
        return nil
    }
}
