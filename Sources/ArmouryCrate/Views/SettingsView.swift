import SwiftUI

enum AppMeta {
    static let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.1.0"
    static let build = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
}

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var performance: PerformanceController
    @EnvironmentObject var monitor: MonitorEngine
    @EnvironmentObject var peripherals: ROGPeripheralManager
    @EnvironmentObject var fans: FanController

    @State private var showResetConfirmation = false
    @AppStorage("deviceDisplayName") private var deviceDisplayName: String = AppState.defaultDeviceDisplayName

    var body: some View {
        let accent = app.accentTheme
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header(accent: accent)
                appearanceCard(accent: accent)
                behaviorCard(accent: accent)
                capabilityCard(accent: accent)
                aboutCard(accent: accent)
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 26)
        }
        .alert("恢复默认设置？", isPresented: $showResetConfirmation) {
            Button("恢复默认", role: .destructive) { app.resetPreferences() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将重置主题色、刷新频率、菜单栏与唤醒偏好。不会删除已添加的应用、灯光设置或 LaunchAgent。")
        }
    }

    private func header(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Settings")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(Pal.textPrimary)
            Text("PREFERENCES  //  ARMOURY CRATE FOR MAC")
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .tracking(1.3)
                .foregroundStyle(Pal.textTertiary)
        }
    }

    // MARK: Appearance

    private func appearanceCard(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            CardTitle(text: "外观", trailing: "ACCENT THEME")
            HStack(spacing: 9) {
                ForEach(AccentTheme.allCases) { theme in
                    let selected = app.accentTheme == theme
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { app.accentTheme = theme }
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(LinearGradient(colors: [theme.primary, theme.secondary],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 22, height: 22)
                                .shadow(color: theme.primary.opacity(0.45), radius: 4)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(theme.chineseName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(Pal.textPrimary)
                                Text(theme.displayName)
                                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Pal.textTertiary)
                            }
                            Spacer(minLength: 2)
                            if selected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(theme.primary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(selected ? theme.primary.opacity(0.075) : Color.white.opacity(0.025))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(selected ? theme.primary.opacity(0.55) : Pal.border, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(Pal.border).padding(.vertical, 2)

            HStack(alignment: .center, spacing: 12) {
                settingLabel("设备名称", "首页和设备页显示的笔记本名称；留空则使用默认名称。CPU / GPU 型号自动从系统信息读取。")
                Spacer()
                TextField(AppState.defaultDeviceDisplayName, text: $deviceDisplayName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .padding(.horizontal, 10)
                    .frame(width: 220, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Pal.border, lineWidth: 1))
            }
        }
        .padding(16)
        .panel(radius: 15)
    }

    // MARK: Behavior

    private func behaviorCard(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(text: "采样与显示", trailing: "BEHAVIOR")

            HStack(alignment: .center, spacing: 12) {
                settingLabel("刷新频率", "监控数据采样间隔，越短越实时、开销略高。")
                Spacer()
                HStack(spacing: 5) {
                    ForEach([0.5, 1.0, 2.0, 5.0], id: \.self) { option in
                        ActionChip(label: option == 0.5 ? "0.5s" : "\(Int(option))s",
                                   tint: accent.primary,
                                   isActive: abs(app.refreshInterval - option) < 0.01) {
                            app.refreshInterval = option
                        }
                    }
                }
            }

            divider

            HStack(alignment: .center, spacing: 12) {
                settingLabel("在菜单栏显示 CPU 使用率", "使用 MenuBarExtra 显示实时百分比，可快速切换性能模式。")
                Spacer()
                Toggle("", isOn: $app.showMenuBar)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(accent.primary)
            }

            divider

            HStack(alignment: .center, spacing: 12) {
                settingLabel("登录时自动启动", "写入 ~/Library/LaunchAgents 的当前用户 LaunchAgent，不安装任何后台服务。")
                Spacer()
                Toggle("", isOn: Binding(
                    get: { app.launchAtLogin },
                    set: { app.setLaunchAtLogin($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(accent.primary)
            }

            if let error = app.settingsError {
                MessageBanner(message: StatusMessage(text: error, isError: true))
            }
        }
        .padding(16)
        .panel(radius: 15)
    }

    private var divider: some View {
        Rectangle().fill(Pal.border).frame(height: 1)
    }

    private func settingLabel(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Pal.textPrimary)
            Text(detail)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Capabilities

    private func capabilityCard(accent: AccentTheme) -> some View {
        let controllableROG = peripherals.devices.filter { $0.lightingSupport.isControllable }.count
        return VStack(alignment: .leading, spacing: 11) {
            CardTitle(text: "本机能力", trailing: "CAPABILITIES")

            HStack(alignment: .center, spacing: 12) {
                settingLabel("极速模式下保持唤醒", "使用 caffeinate -i 阻止空闲系统睡眠，显示与硬盘仍按系统计划作息。")
                Spacer()
                Toggle("", isOn: $performance.keepAwakeInTurbo)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(accent.primary)
            }

            divider

            HStack(spacing: 9) {
                capabilityTile("GPU 指标",
                               monitor.snapshot.gpu?.utilization != nil ? "可用" : "不可用",
                               monitor.snapshot.gpu?.name ?? monitor.gpuName,
                               ok: monitor.snapshot.gpu?.utilization != nil)
                capabilityTile("风扇转速", fans.canControlFans ? "可控制" : "不可用",
                               fans.canControlFans ? "SMC 键已就绪" : "FNum = 0 · F0Tg 缺失", ok: fans.canControlFans)
                capabilityTile("ROG 灯光", "\(controllableROG) 台可控",
                               "识别 \(peripherals.devices.filter { !$0.isBuiltIn }.count) 台外设", ok: controllableROG > 0)
                capabilityTile("性能模式", "pmset + caffeinate", "如需修改将请求管理员授权", ok: true)
            }
        }
        .padding(16)
        .panel(radius: 15)
    }

    private func capabilityTile(_ title: String, _ value: String, _ detail: String, ok: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle().fill(ok ? Pal.success : Pal.warning).frame(width: 5, height: 5)
                Text(title)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
            }
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Pal.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(detail)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.028)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Pal.border, lineWidth: 1))
    }

    // MARK: About

    private func aboutCard(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center, spacing: 13) {
                LogoMark(accent: accent, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Armoury Crate for Mac")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(Pal.textPrimary)
                    Text("Version \(AppMeta.version) (\(AppMeta.build))  ·  macOS 14+  ·  Apple Silicon / Intel")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                }
                Spacer()
                Button("恢复默认设置") { showResetConfirmation = true }
                    .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
            }

            Text("为 macOS 打造的 ROG 风格系统控制中心：实时监控 CPU / GPU / 内存 / 磁盘 / 网络 / 电池 / SMC 温度，提供性能模式、风扇控制、ROG 外设灯效、游戏库与进程管理。系统级数据均来自本机真实的 XNU、IOKit 与 AppleSMC 接口。")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Pal.warning)
                    .padding(.top, 1)
                Text("功能边界：Aura Sync 同步、AniMe Matrix、风扇曲线、CPU 超频与 GPU 功耗墙依赖 ASUS Windows 驱动或专用内核扩展，macOS 用户态无法直接控制。本应用只提供本机可验证的真实功能，并对未适配的设备如实标注。Aura USB 协议参考 OpenRGB（GPL-2.0-or-later）。")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Pal.warning.opacity(0.055)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Pal.warning.opacity(0.18), lineWidth: 1))

            HStack {
                Text("Built for the ROG faithful  ·  Not affiliated with ASUS")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
                Spacer()
                Text("© 2026")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
            }
        }
        .padding(16)
        .panel(radius: 15)
    }
}
