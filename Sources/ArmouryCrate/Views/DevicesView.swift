import SwiftUI
import AppKit

/// The "设备" page, following the real Windows Armoury Crate: one quiet row of
/// product pictures (laptop first, then the peripherals the HID layer can see).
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

    private var shownDevices: [ROGDevice] {
        peripherals.devices.filter { !$0.isBuiltIn }.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L("设备"))
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(Pal.textPrimary)
                    Spacer()
                    Text(L("已连接 \(shownDevices.count + 1) 个设备"))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                }
                .padding(.bottom, 2)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)],
                          alignment: .leading, spacing: 24) {
                    laptopTile
                    ForEach(shownDevices) { device in
                        peripheralTile(device)
                    }
                }

                if shownDevices.isEmpty {
                    Text(L("未识别到其他 ROG 外设。确认设备已通过 USB 或 OMNI 接收器连接。"))
                        .font(.system(size: 11))
                        .foregroundStyle(Pal.textTertiary)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 30)
        }
    }

    // MARK: Tiles

    private var laptopTile: some View {
        Button {
            app.navigate(to: .systemSettings)
        } label: {
            VStack(spacing: 5) {
            Group {
                if let art = ROGLaptopAsset.image {
                    Image(nsImage: art)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 52, weight: .thin))
                        .foregroundStyle(Pal.textPrimary)
                }
            }
            .frame(height: 112)
            .frame(maxWidth: .infinity)

            Text(displayName)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Pal.textPrimary)
                .lineLimit(1)
            Text(monitor.info.cpuName)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(monitor.gpuName)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("\(monitor.info.cpuName)\n\(monitor.gpuName)\n点击打开系统设置"))
    }

    private func peripheralTile(_ device: ROGDevice) -> some View {
        Button {
            if device.kind == .keyboard || device.kind == .mouse || device.kind == .headset {
                app.openPeripheralDetail(device)
            } else {
                app.navigate(to: .rog)
            }
        } label: {
            VStack(spacing: 5) {
                Group {
                    if let art = ROGDeviceArt.image(for: device.name) {
                        Image(nsImage: art)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                    } else {
                        Image(systemName: tileSymbol(device.kind))
                            .font(.system(size: 38, weight: .thin))
                            .foregroundStyle(Pal.textSecondary)
                    }
                }
                .frame(height: 112)
                .frame(maxWidth: .infinity)

                Text(device.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                if let level = peripherals.batteryLevels[device.id] {
                    HStack(spacing: 3) {
                        Image(systemName: "battery.75")
                        Text("\(level)%")
                        if peripherals.batteryCharging[device.id] == true {
                            Image(systemName: "bolt.fill")
                                .foregroundStyle(accent.primary)
                        }
                    }
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Pal.textSecondary)
                } else {
                    Text(kindLabel(device.kind))
                        .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                }
            }
            .padding(.horizontal, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("点击进入 \(device.name) 的设备详情"))
    }

    private func tileSymbol(_ kind: ROGDeviceKind) -> String {
        switch kind {
        case .keyboard: return "keyboard"
        case .mouse: return "computermouse"
        case .headset: return "headphones"
        case .receiver: return "antenna.radiowaves.left.and.right"
        case .unknown: return "gamecontroller"
        }
    }

    private func kindLabel(_ kind: ROGDeviceKind) -> String {
        switch kind {
        case .keyboard: return L("键盘")
        case .mouse: return L("鼠标")
        case .headset: return L("耳机")
        case .receiver: return L("无线接收器")
        case .unknown: return L("设备")
        }
    }
}
