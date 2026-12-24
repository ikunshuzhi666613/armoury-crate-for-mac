import SwiftUI
import AppKit

/// The "设备" page: just the laptop itself and the peripherals that the HID layer recognised.
struct DevicesView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var monitor: MonitorEngine
    @EnvironmentObject var peripherals: ROGPeripheralManager
    @AppStorage("deviceDisplayName") private var deviceDisplayName: String = AppState.defaultDeviceDisplayName

    private var accent: AccentTheme { app.accentTheme }
    private var displayName: String {
        let value = deviceDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? AppState.defaultDeviceDisplayName : value
    }

    private var peripheralsShown: [ROGDevice] {
        peripherals.devices.filter { !$0.isBuiltIn && $0.kind != .receiver }
    }

    private var receiver: ROGDevice? {
        peripherals.devices.first { $0.kind == .receiver }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text("设备")
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundStyle(Pal.textPrimary)
                    Spacer()
                    Text("DEVICES")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .tracking(1.3)
                        .foregroundStyle(Pal.textTertiary)
                }

                laptopCard
                    .padding(.top, 8)

                HStack(spacing: 7) {
                    SlashRule(tint: accent.primary)
                    Text("已识别的外设")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text("(\(peripheralsShown.count))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                    Spacer()
                    Text("点击卡片进入 Aura Sync")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Pal.textTertiary)
                }
                .padding(.top, 4)

                if peripheralsShown.isEmpty {
                    emptyPeripheralCard
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        ForEach(peripheralsShown) { device in
                            peripheralCard(device)
                        }
                    }
                }

                if let receiver {
                    HStack(spacing: 10) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Pal.textSecondary)
                        Text(receiver.name)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Pal.textSecondary)
                        Text(String(format: "VID 0x%04X · PID 0x%04X · %@", receiver.vendorID, receiver.productID, receiver.transport))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(Pal.textTertiary)
                        Spacer()
                        HStack(spacing: 5) {
                            Circle().fill(accent.primary).frame(width: 5, height: 5)
                            Text("已连接")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Pal.textSecondary)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .overlay(Rectangle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 26)
        }
    }

    // MARK: Laptop card

    private var laptopCard: some View {
        HStack(alignment: .center, spacing: 26) {
            Group {
                if let art = ROGLaptopAsset.image {
                    Image(nsImage: art)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                } else {
                    ROGLaptopLineArtView()
                }
            }
            .frame(width: 330, height: 292)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text("本机")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Pal.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(accent.primary.opacity(0.18))
                    Circle().fill(accent.primary).frame(width: 5, height: 5)
                    Text("已连接")
                        .font(.system(size: 10))
                        .foregroundStyle(Pal.textSecondary)
                }
                Text(displayName)
                    .font(.system(size: 31, weight: .black))
                    .foregroundStyle(Pal.textPrimary)
                Text("系统型号 · \(monitor.info.model)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundStyle(Pal.textTertiary)
                    .padding(.bottom, 5)

                infoRow("处理器", monitor.info.cpuName)
                infoRow("显卡", monitor.gpuName)
                infoRow("内存", Fmt.bytes(monitor.info.memoryBytes))
                infoRow("系统", monitor.info.osVersion)
                infoRow("主机名", monitor.info.hostName)

                HStack(spacing: 8) {
                    statChip("\(monitor.info.physicalCores) 核 / \(monitor.info.logicalCores) 线程")
                    statChip("内置键盘")
                    statChip("HID 已连接")
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .background(Pal.panel)
        .overlay(Rectangle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(Pal.textTertiary)
                .frame(width: 48, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
    }

    private func statChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
            .foregroundStyle(Pal.textSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .overlay(Rectangle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    // MARK: Peripheral cards

    private func peripheralCard(_ device: ROGDevice) -> some View {
        Button {
            app.navigate(to: .rog)
        } label: {
            HStack(spacing: 14) {
                Group {
                    if let art = ROGDeviceArt.image(for: device.name) {
                        Image(nsImage: art)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                    } else {
                        Image(systemName: "gamecontroller")
                            .font(.system(size: 38, weight: .thin))
                            .foregroundStyle(Pal.textPrimary)
                    }
                }
                .frame(width: 118, height: 92)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Circle().fill(accent.primary).frame(width: 5, height: 5)
                        Text(kindLabel(device.kind))
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .tracking(0.5)
                            .foregroundStyle(Pal.textTertiary)
                    }
                    Text(device.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(String(format: "VID 0x%04X · PID 0x%04X", device.vendorID, device.productID))
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                    if let level = peripherals.batteryLevels[device.id] {
                        HStack(spacing: 4) {
                            Image(systemName: "battery.75")
                            Text("\(level)%")
                            if peripherals.batteryCharging[device.id] == true {
                                Image(systemName: "bolt.fill")
                                    .foregroundStyle(accent.primary)
                            }
                        }
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Pal.textSecondary)
                    }
                    if device.lightingSupport.isControllable {
                        Text("灯光可控 · 点击打开 Aura Sync")
                            .font(.system(size: 8.5))
                            .foregroundStyle(Pal.textTertiary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
            .background(Pal.panel)
            .overlay(Rectangle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emptyPeripheralCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "gamecontroller")
                .font(.system(size: 28, weight: .thin))
                .foregroundStyle(Pal.textTertiary)
            Text("暂未识别到外设")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
            Text("请确认 ROG 外设已通过 USB 或无线接收器连接")
                .font(.system(size: 10))
                .foregroundStyle(Pal.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 150)
        .overlay(Rectangle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func kindLabel(_ kind: ROGDeviceKind) -> String {
        switch kind {
        case .keyboard: return "KEYBOARD · 键盘"
        case .mouse: return "MOUSE · 鼠标"
        case .headset: return "HEADSET · 耳机"
        case .receiver: return "RECEIVER"
        case .unknown: return "DEVICE"
        }
    }
}
