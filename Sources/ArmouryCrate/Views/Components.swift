import SwiftUI
import Charts
import AppKit

// MARK: - Brand mark

struct LogoMark: View {
    var accent: AccentTheme = .crimson
    var size: CGFloat = 34

    var body: some View {
        Image(nsImage: ROGLogoAsset.eyeImage)
            .resizable()
            .renderingMode(.template)
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .foregroundStyle(
                LinearGradient(colors: [accent.primary, accent.secondary],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .shadow(color: accent.primary.opacity(0.45), radius: size * 0.22, y: size * 0.05)
            .frame(width: size, height: size)
    }
}

// MARK: - Live pill & banner

struct LivePill: View {
    var text: String = "LIVE"
    var tint: Color = Pal.success
    var body: some View {
        HStack(spacing: 6) {
            StatusDot(color: tint, pulsing: true)
            Text(text)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 7).fill(tint.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(tint.opacity(0.25), lineWidth: 1))
    }
}

struct MessageBanner: View {
    let message: StatusMessage
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: message.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12, weight: .bold))
            Text(message.text)
                .font(.system(size: 12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(message.isError ? Pal.danger : Pal.success)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill((message.isError ? Pal.danger : Pal.success).opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder((message.isError ? Pal.danger : Pal.success).opacity(0.25), lineWidth: 1)
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

// MARK: - Gauges

struct GaugeRing: View {
    let fraction: Double
    var tint: Color
    var lineWidth: CGFloat = 7

    var body: some View {
        ZStack {
            Circle().stroke(Pal.overlay(0.055), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.005, min(1, fraction)))
                .stroke(
                    AngularGradient(colors: [tint.opacity(0.45), tint, tint.opacity(0.85)],
                                    center: .center, startAngle: .degrees(0), endAngle: .degrees(360)),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(0.55), radius: 5)
        }
    }
}

struct GaugeStat: View {
    let title: String
    let value: String
    let fraction: Double
    let tint: Color
    var size: CGFloat = 86

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                GaugeRing(fraction: fraction, tint: tint, lineWidth: 6.5)
                Text(value)
                    .font(.system(size: size * 0.22, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Pal.textPrimary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
            }
            .frame(width: size, height: size)

            Text(title)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(Pal.textTertiary)
        }
    }
}

// MARK: - Stat card

struct StatCard: View {
    let label: String
    let subtitle: String
    let value: String
    let detail: String
    var fraction: Double? = nil
    let tint: Color
    let symbol: String
    var valueSize: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textSecondary)
                Spacer(minLength: 4)
                Text(subtitle)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(Pal.textTertiary)
            }
            Text(value)
                .font(.system(size: valueSize, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Pal.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            if let fraction {
                MeterBar(value: fraction, tint: tint, height: 4)
            }
            Text(detail)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 14)
    }
}

// MARK: - Charts

struct LoadHistoryChart: View {
    let history: [HistoryPoint]
    var accent: AccentTheme
    var showGPU: Bool = true
    var height: CGFloat = 175

    var body: some View {
        Group {
            if history.count < 2 {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(Pal.overlay(0.02))
                    VStack(spacing: 8) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(Pal.textTertiary)
                        Text(L("正在采集实时数据…"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Pal.textTertiary)
                    }
                }
            } else {
                Chart {
                    ForEach(history) { point in
                        AreaMark(x: .value(L("时间"), point.date), y: .value("CPU", point.cpu))
                            .foregroundStyle(
                                LinearGradient(colors: [accent.primary.opacity(0.30), accent.primary.opacity(0.0)],
                                               startPoint: .top, endPoint: .bottom)
                            )
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value(L("时间"), point.date), y: .value("CPU", point.cpu),
                                 series: .value(L("系列"), "CPU"))
                            .foregroundStyle(accent.primary)
                            .lineStyle(StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.catmullRom)
                        if showGPU {
                            LineMark(x: .value(L("时间"), point.date), y: .value("GPU", point.gpu),
                                     series: .value(L("系列"), "GPU"))
                                .foregroundStyle(accent.secondary)
                                .lineStyle(StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                                .interpolationMethod(.catmullRom)
                        }
                    }
                }
                .chartYScale(domain: 0...1)
                .chartXAxis(.hidden)
                .chartLegend(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 0.5, 1]) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(Pal.overlay(0.08))
                        AxisValueLabel {
                            if let fraction = value.as(Double.self) {
                                Text("\(Int(fraction * 100))%")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(Pal.textTertiary)
                            }
                        }
                    }
                }
            }
        }
        .frame(height: height)
    }
}

struct NetworkHistoryChart: View {
    let history: [HistoryPoint]
    var height: CGFloat = 150

    var body: some View {
        Group {
            if history.count < 2 {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(Pal.overlay(0.02))
                    Text(L("正在采集实时数据…"))
                        .font(.system(size: 11)).foregroundStyle(Pal.textTertiary)
                }
            } else {
                Chart {
                    ForEach(history) { point in
                        AreaMark(x: .value(L("时间"), point.date), y: .value(L("下载"), point.rx),
                                 series: .value(L("方向"), L("下载")))
                            .foregroundStyle(LinearGradient(colors: [Pal.success.opacity(0.28), Pal.success.opacity(0)],
                                                            startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value(L("时间"), point.date), y: .value(L("下载"), point.rx),
                                 series: .value(L("方向"), L("下载")))
                            .foregroundStyle(Pal.success)
                            .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round))
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value(L("时间"), point.date), y: .value(L("上传"), point.tx),
                                 series: .value(L("方向"), L("上传")))
                            .foregroundStyle(Pal.warning)
                            .lineStyle(StrokeStyle(lineWidth: 1.4, lineCap: .round))
                            .interpolationMethod(.catmullRom)
                    }
                }
                .chartXAxis(.hidden)
                .chartLegend(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(Pal.overlay(0.08))
                        AxisValueLabel {
                            if let rate = value.as(Double.self) {
                                Text(Fmt.rate(rate))
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(Pal.textTertiary)
                            }
                        }
                    }
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - Small helpers

struct LegendDot: View {
    let label: String
    let tint: Color
    var value: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 6, height: 6).shadow(color: tint.opacity(0.6), radius: 3)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
            if let value {
                Text(value)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Pal.textPrimary)
            }
        }
    }
}

struct CardTitle: View {
    let text: String
    var trailing: String? = nil
    var tint: Color = Pal.textTertiary

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Pal.textPrimary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .tracking(1.0)
                    .foregroundStyle(tint)
            }
        }
    }
}

struct ActionChip: View {
    let label: String
    let tint: Color
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isActive ? Color.black.opacity(0.85) : Pal.textSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isActive ? tint : Pal.overlay(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isActive ? Color.clear : Pal.overlay(0.09), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

extension Date {
    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var shortClock: String {
        Date.clockFormatter.string(from: self)
    }
}
