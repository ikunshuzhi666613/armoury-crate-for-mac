import SwiftUI

struct PerformanceView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var performance: PerformanceController

    var body: some View {
        let accent = app.accentTheme
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 15) {
                header(accent: accent)
                HStack(alignment: .top, spacing: 12) {
                    ForEach(PerformanceMode.allCases) { mode in
                        modeCard(mode, accent: accent)
                    }
                }
                HStack(alignment: .top, spacing: 14) {
                    currentStateCard(accent: accent)
                    mappingCard(accent: accent)
                }
                disclaimerCard(accent: accent)
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 26)
        }
    }

    private func header(accent: AccentTheme) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Scenario Profiles")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)
                Text("PERFORMANCE  //  POWER POLICY")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer()
            if performance.isApplying {
                HStack(spacing: 7) {
                    ProgressView().controlSize(.small)
                    Text(L("等待管理员授权…"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Pal.textSecondary)
                }
            }
            Button {
                performance.refresh()
            } label: {
                Label(L("刷新状态"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
        }
    }

    private func tint(for mode: PerformanceMode, accent: AccentTheme) -> Color {
        switch mode {
        case .mac: return accent.primary
        case .silent: return Pal.info
        case .balanced: return accent.secondary
        case .turbo: return Pal.warning
        case .manual: return Pal.success
        }
    }

    private func index(for mode: PerformanceMode) -> String {
        switch mode {
        case .mac: return "00"
        case .silent: return "01"
        case .balanced: return "02"
        case .turbo: return "03"
        case .manual: return "04"
        }
    }

    private func modeCard(_ mode: PerformanceMode, accent: AccentTheme) -> some View {
        let active = performance.appliedMode == mode
        let color = tint(for: mode, accent: accent)
        return Button {
            performance.request(mode)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(color.opacity(0.14))
                        Image(systemName: mode.symbol)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(color)
                    }
                    .frame(width: 42, height: 42)
                    Spacer()
                    Text(index(for: mode))
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(color.opacity(0.55))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title)
                        .font(.system(size: 21, weight: .heavy))
                        .foregroundStyle(Pal.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                    Text(mode.englishName)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .tracking(1.8)
                        .foregroundStyle(color)
                }
                Text(mode.detail)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Pal.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    if active {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(color)
                        Text(L("当前生效"))
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(color)
                    } else {
                        Text(L("点击应用"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Pal.textTertiary)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Pal.textTertiary)
                    }
                    Spacer()
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 210, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(active ? color.opacity(0.07) : Pal.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(active ? color.opacity(0.62) : Pal.border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(performance.isApplying)
        .opacity(performance.isApplying && !active ? 0.65 : 1)
    }

    private func currentStateCard(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: L("当前电源状态"), trailing: "LIVE STATE")

            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(accent.primary.opacity(0.12))
                    Image(systemName: performance.appliedMode.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(accent.primary)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("\(performance.appliedMode.title)模式"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Pal.textPrimary)
                    Text(performance.appliedMode.englishName)
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .tracking(1.4)
                        .foregroundStyle(accent.primary)
                }
                Spacer()
                Tag(text: performance.powerSourceLabel, color: performance.onACPower ? Pal.success : Pal.warning)
            }

            Rectangle().fill(Pal.border).frame(height: 1)

            SpecRow(label: L("低电量模式 · AC 电源"),
                    value: performance.lowPowerAC.map { $0 ? L("已开启") : L("已关闭") } ?? L("未知"))
            SpecRow(label: L("低电量模式 · 电池"),
                    value: performance.lowPowerBattery.map { $0 ? L("已开启") : L("已关闭") } ?? L("未知"))
            SpecRow(label: L("防空闲睡眠"),
                    value: performance.caffeinateActive ? L("运行中 · caffeinate") : L("未运行"),
                    mono: true)

            Toggle(isOn: $performance.keepAwakeInTurbo) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("增强模式下阻止空闲睡眠"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text(L("caffeinate -i -w <本应用 PID>"))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                }
            }
            .toggleStyle(.switch)
            .tint(accent.primary)
            .padding(.top, 2)

            if performance.isApplying {
                Text(L("正在等待 macOS 管理员授权窗口…"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Pal.warning)
            }
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 15)
    }

    private func mappingCard(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: L("在 Mac 上如何实现"), trailing: "MAPPING")

            mappingRow(number: "00", title: PerformanceMode.mac.title, command: "lowpowermode 0 · fan auto",
                       detail: PerformanceMode.mac.detail, tint: accent.primary)
            mappingRow(number: "01", title: PerformanceMode.silent.title, command: "lowpowermode 1 · fan 0%",
                       detail: PerformanceMode.silent.detail, tint: Pal.info)
            mappingRow(number: "02", title: PerformanceMode.balanced.title, command: "lowpowermode 0 · fan auto",
                       detail: PerformanceMode.balanced.detail, tint: accent.secondary)
            mappingRow(number: "03", title: PerformanceMode.turbo.title, command: "lowpowermode 0 · fan 40% · caffeinate",
                       detail: PerformanceMode.turbo.detail, tint: Pal.warning)
            mappingRow(number: "04", title: PerformanceMode.manual.title, command: "Fan Xpert · custom",
                       detail: PerformanceMode.manual.detail, tint: Pal.success)

            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Pal.textTertiary)
                Text(L("修改 pmset 需要管理员授权；仅静音 / 解除低电量时才弹窗。"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 15)
    }

    private func mappingRow(number: String, title: String, command: String, detail: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(number)
                .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                .foregroundStyle(tint)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Pal.textPrimary)
                    Text(command)
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4).fill(tint.opacity(0.09)))
                }
                Text(detail)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func disclaimerCard(accent: AccentTheme) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(accent.primary)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("关于性能调校的边界"))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Pal.textPrimary)
                Text(L("macOS 不允许用户态锁定 CPU 频率或修改 GPU 功耗墙。这里的模式组合使用低电量策略、防睡眠与 ACPI WMNB 三风扇控制；Aura 灯效同步等能力可到「ROG 外设」页查看本机实际能力。"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Pal.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(accent.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(accent.primary.opacity(0.2), lineWidth: 1)
        )
    }
}
