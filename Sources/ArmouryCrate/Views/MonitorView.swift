import SwiftUI

struct MonitorView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var monitor: MonitorEngine

    var body: some View {
        let accent = app.accentTheme
        let snapshot = monitor.snapshot
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header(accent: accent)
                HStack(alignment: .top, spacing: 14) {
                    cpuCard(accent: accent, snapshot: snapshot)
                    VStack(spacing: 14) {
                        gpuCard(accent: accent, snapshot: snapshot)
                        batteryCard(snapshot: snapshot)
                    }
                    .frame(width: 286)
                }
                HStack(alignment: .top, spacing: 14) {
                    coresCard(accent: accent, snapshot: snapshot)
                    sensorsCard(accent: accent, snapshot: snapshot)
                        .frame(width: 286)
                }
                networkCard(snapshot: snapshot)
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 26)
        }
    }

    private func header(accent: AccentTheme) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("System Monitor")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)
                Text(L("SYSTEM TELEMETRY  //  \(Int(monitor.interval * 1000)) ms 采样 · \(monitor.history.count) 个采样点"))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer()
            Button {
                monitor.isPaused.toggle()
            } label: {
                Label(monitor.isPaused ? L("继续采样") : L("暂停采样"),
                      systemImage: monitor.isPaused ? "play.fill" : "pause.fill")
            }
            .buttonStyle(GhostButtonStyle(accent: monitor.isPaused ? accent.primary : Pal.textSecondary))
        }
    }

    // MARK: CPU

    private func cpuCard(accent: AccentTheme, snapshot: SystemSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: L("CPU 实时负载"), trailing: "PROCESSOR")
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(Fmt.percent1(snapshot.cpu.total))
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Pal.textPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("用户  \(Fmt.percent1(snapshot.cpu.user))"))
                    Text(L("系统  \(Fmt.percent1(snapshot.cpu.system))"))
                }
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(Pal.textTertiary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L("\(monitor.info.physicalCores) 核 / \(monitor.info.logicalCores) 线程"))
                    Text(L("平均负载  \(String(format: "%.2f", snapshot.loadAverage[0]))"))
                }
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(Pal.textTertiary)
            }
            HStack(spacing: 14) {
                LegendDot(label: "CPU", tint: accent.primary, value: Fmt.percent(snapshot.cpu.total))
                LegendDot(label: "GPU", tint: accent.secondary,
                          value: snapshot.gpu?.utilization.map { Fmt.percent($0) } ?? "--")
                Spacer()
            }
            LoadHistoryChart(history: monitor.history, accent: accent, showGPU: true, height: 168)
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 15)
    }

    // MARK: GPU

    private func gpuCard(accent: AccentTheme, snapshot: SystemSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            CardTitle(text: "GPU", trailing: "ACCELERATOR")
            Text(snapshot.gpu?.name ?? monitor.gpuName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Pal.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            if let gpu = snapshot.gpu {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.percent(gpu.utilization ?? 0))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Pal.textPrimary)
                    Text(L("使用率"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                    Spacer()
                    Text(Fmt.temperature(gpu.temperatureC))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(accent.secondary)
                }
                MeterBar(value: gpu.utilization ?? 0, tint: accent.secondary, height: 4)
                HStack {
                    Text(L("显存占用"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                    Spacer()
                    Text(Fmt.percent(gpu.memoryUtilization ?? 0))
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textSecondary)
                }
                MeterBar(value: gpu.memoryUtilization ?? 0, tint: Pal.info.opacity(0.8), height: 3)
            } else {
                Text(L("未检测到 GPU 利用率数据"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                Text(L("IOAccelerator 未暴露 PerformanceStatistics。"))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
            }
        }
        .padding(16)
        .panel(radius: 15)
    }

    // MARK: Battery

    private func batteryCard(snapshot: SystemSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: L("电池"), trailing: "POWER")
            if let battery = snapshot.battery {
                HStack(spacing: 12) {
                    ZStack {
                        GaugeRing(fraction: battery.percent / 100, tint: battery.isCharging ? Pal.success : Pal.warning, lineWidth: 5)
                        Text("\(Int(battery.percent))%")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Pal.textPrimary)
                    }
                    .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(battery.isCharging ? L("正在充电") : (battery.isPluggedIn ? L("已接通电源") : L("电池供电")))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Pal.textPrimary)
                        if let minutes = battery.minutesRemaining {
                            Text(battery.isCharging ? L("预计 \(Fmt.duration(minutes: minutes)) 充满") : L("预计剩余 \(Fmt.duration(minutes: minutes))"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Pal.textTertiary)
                        } else if battery.fullyCharged {
                            Text(L("电量已充满")).font(.system(size: 10, weight: .medium)).foregroundStyle(Pal.textTertiary)
                        }
                        Text(L("健康度 \(battery.health.map { String(format: "%.0f%%", $0 * 100) } ?? "—") · \(battery.cycleCount.map { L("\($0) 次循环") } ?? "—")"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Pal.textTertiary)
                    }
                }
                HStack(spacing: 6) {
                    miniValue(L("满充容量"), battery.fullCapacityMah.map { "\($0) mAh" } ?? "—")
                    miniValue(L("设计容量"), battery.designCapacityMah.map { "\($0) mAh" } ?? "—")
                    miniValue(L("温度"), battery.temperatureC.map { String(format: "%.0f°C", $0) } ?? "—")
                }
            } else {
                Text(L("未检测到电池"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textSecondary)
                Text(L("该设备可能使用交流电源供电。"))
                    .font(.system(size: 10))
                    .foregroundStyle(Pal.textTertiary)
            }
        }
        .padding(16)
        .panel(radius: 15)
    }

    private func miniValue(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Pal.textTertiary)
            Text(value)
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(Pal.textSecondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 7).fill(Pal.overlay(0.035)))
    }

    // MARK: Per-core

    private func coresCard(accent: AccentTheme, snapshot: SystemSnapshot) -> some View {
        let cores = snapshot.cpu.perCore
        return VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: L("每核心负载"), trailing: "\(cores.count) THREADS")
            if cores.isEmpty {
                Text(L("等待 CPU 采样…"))
                    .font(.system(size: 11)).foregroundStyle(Pal.textTertiary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 8, alignment: .leading)],
                          alignment: .leading, spacing: 8) {
                    ForEach(Array(cores.enumerated()), id: \.offset) { index, value in
                        VStack(spacing: 4) {
                            HStack(spacing: 4) {
                                Text("C\(String(format: "%02d", index))")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Pal.textTertiary)
                                Spacer()
                                Text(Fmt.percent(value))
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(value > 0.75 ? Pal.warning : Pal.textPrimary)
                            }
                            MeterBar(value: value, tint: accent.primary, height: 3)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Pal.overlay(0.03)))
                    }
                }
            }
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 15)
    }

    // MARK: Sensors

    private func sensorsCard(accent: AccentTheme, snapshot: SystemSnapshot) -> some View {
        let sensors = snapshot.sensors
        return VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: L("温度与散热"), trailing: "SMC")
            if sensors.available {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.temperature(sensors.cpuTemperature))
                        .font(.system(size: 31, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Pal.textPrimary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("CPU 封装")).font(.system(size: 11, weight: .semibold)).foregroundStyle(Pal.textSecondary)
                        Text(L("最高 \(Fmt.temperature(sensors.hottest))"))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(Pal.textTertiary)
                    }
                }
                if !sensors.coreTemperatures.isEmpty {
                    let avg = sensors.coreTemperatures.reduce(0, +) / Double(sensors.coreTemperatures.count)
                    SpecRow(label: L("核心平均"), value: String(format: "%.0f°C", avg))
                    SpecRow(label: L("核心最高"), value: Fmt.temperature(sensors.coreTemperatures.max()))
                }
                SpecRow(label: "GPU", value: snapshot.gpu?.temperatureC.map { String(format: "%.0f°C", $0) } ?? "—")
                SpecRow(label: L("电池"), value: snapshot.battery?.temperatureC.map { String(format: "%.0f°C", $0) } ?? "—")
                SpecRow(label: L("风扇"), value: sensors.fanCount > 0 ? "\(Int(sensors.fanSpeeds.first ?? 0)) RPM" : L("未检测到 (FNum=0)"))

                HStack(spacing: 6) {
                    StatusDot(color: Pal.success)
                    Text(L("AppleSMC 已连接 · \(monitor.smc.totalKeyCount) 键"))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                }
                .padding(.top, 2)
            } else {
                Text(L("AppleSMC 不可用"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textSecondary)
                Text(L("无法读取温度传感器。"))
                    .font(.system(size: 10)).foregroundStyle(Pal.textTertiary)
            }
        }
        .padding(17)
        .panel(radius: 15)
    }

    // MARK: Network

    private func networkCard(snapshot: SystemSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            CardTitle(text: L("网络吞吐"), trailing: "NETWORK")
            HStack(spacing: 14) {
                LegendDot(label: L("下载"), tint: Pal.success, value: Fmt.rate(snapshot.network.rxRate))
                LegendDot(label: L("上传"), tint: Pal.warning, value: Fmt.rate(snapshot.network.txRate))
                Spacer()
                Text(L("累计 ↓ \(Fmt.bytes(snapshot.network.rxTotal)) · ↑ \(Fmt.bytes(snapshot.network.txTotal))"))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
            }
            NetworkHistoryChart(history: monitor.history, height: 130)
        }
        .padding(17)
        .panel(radius: 15)
    }
}
