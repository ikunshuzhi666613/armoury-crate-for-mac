import SwiftUI

struct FansView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var monitor: MonitorEngine
    @EnvironmentObject var fans: FanController
    @State private var helperInstallInProgress = false

    var body: some View {
        let accent = app.accentTheme
        let snapshot = monitor.snapshot
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 15) {
                header(accent: accent)
                temperatureStrip(accent: accent, snapshot: snapshot)

                if FanHelperInstaller.isAvailable && !FanHelperInstaller.installedMatchesBundled {
                    bundledHelperCard(accent: accent)
                }

                if fans.canControlFans {
                    fanControlCard(accent: accent, snapshot: snapshot)
                } else {
                    unavailableCard(accent: accent)
                    unlockCard(accent: accent)
                }

                if let message = fans.message {
                    MessageBanner(message: message)
                }

                HStack(alignment: .top, spacing: 10) {
                    if fans.usesACPIFans {
                        note("fanblades.fill", L("控制器路径"), L("ASUS WMNB → ACPI EC：CFAN（CPU）/ GFAN（GPU）/ SFAN（南桥）"), tint: Pal.textTertiary)
                        note("lock.shield.fill", L("安全原则"), L("经 root 助手写入 WMNB 风扇曲线与出厂模式字节；不改动其他 EC 寄存器。"), tint: Pal.success)
                    } else {
                        note("fanblades.fill", L("控制器路径"), L("SMC 风扇键 F0Md（模式）/ F0Tg（目标 RPM）/ F0Ac（实际 RPM）"), tint: Pal.textTertiary)
                        note("lock.shield.fill", L("安全原则"), L("只写入已确认存在的标准 AppleSMC 风扇键；没有可写键时保持只读，不改动 EC。"), tint: Pal.success)
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 26)
        }
    }

    private func header(accent: AccentTheme) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Fan Xpert")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)
                Text(fans.usesACPIFans ? "THERMAL  //  ASUS ACPI WMNB FAN CONTROL" : "THERMAL  //  APPLE SMC FAN CONTROL")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer()
            Button {
                monitor.refreshNow()
                fans.message = nil
            } label: {
                Label(L("重新检测"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
        }
    }

    private func temperatureStrip(accent: AccentTheme, snapshot: SystemSnapshot) -> some View {
        let sensors = snapshot.sensors
        let avg = sensors.coreTemperatures.isEmpty ? nil :
            sensors.coreTemperatures.reduce(0, +) / Double(sensors.coreTemperatures.count)
        return HStack(spacing: 12) {
            tempTile(L("CPU 封装"), Fmt.temperature(sensors.cpuTemperature), accent.primary, "thermometer.medium")
            tempTile(L("CPU 核心平均"), avg.map { String(format: "%.0f°C", $0) } ?? "--", Pal.info, "cpu")
            tempTile("GPU", snapshot.gpu?.temperatureC.map { String(format: "%.0f°C", $0) } ?? "--", accent.secondary, "rectangle.on.rectangle")
            tempTile(L("风扇转速"), sensors.fanCount > 0 ? "\(Int(sensors.fanSpeeds.first ?? 0)) RPM" : L("不可用"),
                     sensors.fanCount > 0 ? Pal.success : Pal.warning, "fanblades.fill")
        }
    }

    private func tempTile(_ label: String, _ value: String, _ tint: Color, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9).fill(tint.opacity(0.11))
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
                Text(value)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Pal.textPrimary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 12)
    }

    // MARK: - Controllable hardware

    private func fanControlCard(accent: AccentTheme, snapshot: SystemSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            CardTitle(text: L("自定义转速"), trailing: fans.mode == .manual ? "CUSTOM" : "AUTO")

            HStack(spacing: 14) {
                ForEach(Array(snapshot.sensors.fanSpeeds.enumerated()), id: \.offset) { index, rpm in
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().stroke(Pal.overlay(0.06), lineWidth: 6)
                            Circle()
                                .trim(from: 0, to: min(1, max(0.02, rpm / 6500)))
                                .stroke(accent.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: "fanblades.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(accent.primary)
                        }
                        .frame(width: 52, height: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fanName(index))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Pal.textSecondary)
                            Text("\(Int(rpm)) RPM")
                                .font(.system(size: 17, weight: .heavy, design: .rounded))
                                .foregroundStyle(Pal.textPrimary)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 11).fill(Pal.overlay(0.03)))
                }
            }

            if fans.usesACPIFans {
                HStack {
                    Text(L("目标占空比"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Spacer()
                    Text("\(Int(fans.targetPercent))%")
                        .font(.system(size: 14, weight: .heavy, design: .monospaced))
                        .foregroundStyle(accent.primary)
                }
                Slider(value: $fans.targetPercent, in: 0...100, step: 1)
                    .tint(accent.primary)
            } else {
                HStack {
                    Text(L("目标转速"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Pal.textSecondary)
                    Spacer()
                    Text("\(Int(fans.targetRPM)) RPM")
                        .font(.system(size: 14, weight: .heavy, design: .monospaced))
                        .foregroundStyle(accent.primary)
                }
                Slider(value: $fans.targetRPM, in: 1200...6000, step: 100)
                    .tint(accent.primary)
            }

            HStack(spacing: 10) {
                Button(L("锁定转速")) { fans.applyManual() }
                    .buttonStyle(PrimaryButtonStyle(tint: accent.primary))
                Button(L("恢复自动控制")) { fans.restoreAuto() }
                    .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
                Spacer()
                Text(fans.mode == .manual ? L("散热器当前由自定义转速控制") : L("散热器当前由固件自动控制"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }
        }
        .padding(17)
        .panel(radius: 15)
    }

    private func fanName(_ index: Int) -> String {
        switch index {
        case 0: return L("CPU 风扇")
        case 1: return L("GPU 风扇")
        default: return L("南桥风扇")
        }
    }

    // MARK: - Bundled ACPI helper installer

    private func bundledHelperCard(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(accent.primary.opacity(0.12))
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(accent.primary)
                }
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(L("随包风扇助手"))
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(Pal.textPrimary)
                        Tag(text: "G614JV · ACPI", color: accent.primary)
                    }
                    Text(L("随包内置，不必另装 AsusSMC：CPU、GPU 与南桥三把 ACPI 风扇可读取和控制。"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Pal.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(L("安装需要一次管理员密码；写入 /usr/local/libexec/armouryfan，不装 kext，不需要重启。"))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                installBundledHelper()
            } label: {
                Label(helperInstallInProgress ? L("正在安装…") : (fans.usesACPIFans ? L("更新随包风扇助手") : L("安装随包风扇助手")), systemImage: "lock.open.fill")
            }
            .buttonStyle(PrimaryButtonStyle(tint: accent.primary))
            .disabled(helperInstallInProgress)
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 15)
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(accent.primary.opacity(0.22), lineWidth: 1))
    }

    private func installBundledHelper() {
        guard !helperInstallInProgress else { return }
        helperInstallInProgress = true
        fans.message = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let failure = FanHelperInstaller.installBundledHelper()
            DispatchQueue.main.async {
                helperInstallInProgress = false
                if let failure {
                    fans.message = StatusMessage(text: failure, isError: true)
                } else {
                    fans.message = StatusMessage(text: L("随包风扇助手已安装。"), isError: false)
                    monitor.refreshNow()
                }
            }
        }
    }

    // MARK: - Unavailable

    private func unavailableCard(accent: AccentTheme) -> some View {
        HStack(alignment: .top, spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Pal.warning.opacity(0.09))
                Image(systemName: "fanblades.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Pal.warning)
            }
            .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(L("本机没有可用的 SMC 风扇控制接口"))
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(Pal.textPrimary)
                    Tag(text: "LIMITED", color: Pal.warning)
                }
                Text(L("AppleSMC 可以读取温度，但 FNum = 0：当前系统没有向 macOS 暴露风扇转速与控制键（F0Ac / F0Tg / F0Md）。这通常出现在没有 EC / WMI 驱动的 ASUS ROG 黑苹果机型上。"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Pal.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    diagnostic("AppleSMC", fans.smcAvailable ? L("已连接 · \(fans.keyCount) 键") : L("不可用"), ok: fans.smcAvailable)
                    diagnostic(L("风扇数量 FNum"), "\(fans.fanCount)", ok: fans.fanCount > 0)
                    diagnostic(L("转速 / 模式键"), L("F0Ac / F0Tg / F0Md 缺失"), ok: false)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Pal.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Pal.warning.opacity(0.22), lineWidth: 1)
        )
    }

    private func diagnostic(_ label: String, _ value: String, ok: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(ok ? Pal.success : Pal.warning)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
                Text(value)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Pal.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Pal.overlay(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Pal.border, lineWidth: 1))
    }

    private func unlockCard(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: L("如何解锁风扇控制"), trailing: "OPTIONAL DRIVER")
            stepRow("1", L("安装能对接 ASUS EC / WMI 的驱动（例如 AsusSMC，或带有对应 SSDT 的 VirtualSMC 插件）。需要重启并由该驱动暴露标准 SMC 风扇键。"))
            stepRow("2", L("重启后回到本页，点击右上角「重新检测」。"))
            stepRow("3", L("当 F0Ac（实际转速）、F0Tg（目标转速）与 F0Md（模式）出现后，此页会自动显示转速滑块、锁定转速与「恢复自动控制」。"))
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Pal.warning)
                    .padding(.top, 1)
                Text(L("不同 ROG 机型的驱动支持差异很大。请不要用来源不明的 EC 写入工具；本应用在没有可写键时不会尝试盲写。"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
        .padding(17)
        .panel(radius: 15)
    }

    private func stepRow(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(number)
                .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.black.opacity(0.82))
                .frame(width: 18, height: 18)
                .background(RoundedRectangle(cornerRadius: 5).fill(app.accentTheme.primary))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func note(_ symbol: String, _ title: String, _ text: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .foregroundStyle(tint)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Pal.textPrimary)
                Text(text)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 12)
    }
}
