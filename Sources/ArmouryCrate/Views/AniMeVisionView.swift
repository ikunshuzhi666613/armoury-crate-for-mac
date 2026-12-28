import SwiftUI

/// Left-side AniMe Vision page. The same editor is also kept inside the
/// FLARE II ANIMATE detail tab; this page just gives it a top-level home.
struct AniMeVisionView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var peripherals: ROGPeripheralManager

    private var matrixDevices: [ROGDevice] {
        peripherals.devices.filter { $0.animeMatrixInterface != nil }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text("AniMe Vision")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)

                Text("ANIME MATRIX · 312 LED")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(Pal.textTertiary)
                    .padding(.top, 5)

                if let device = matrixDevices.first {
                    HStack(spacing: 10) {
                        Image(systemName: "keyboard")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(app.accentTheme.primary)
                            .frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Pal.textPrimary)
                            Text(L("已连接 · 1024 字节帧 · HID 0xFF02"))
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(Pal.textTertiary)
                        }
                        Spacer(minLength: 10)
                        Button(L("设备详情")) {
                            app.openPeripheralDetail(device)
                        }
                        .buttonStyle(GhostButtonStyle(accent: app.accentTheme.primary))
                    }
                    .padding(12)
                    .background(Pal.panel)
                    .overlay(Rectangle().strokeBorder(Pal.overlay(0.09), lineWidth: 1))
                    .padding(.top, 16)

                    Text(L("AniMe Matrix 是这块键盘的 312 颗 LED 点阵，与 Aura 轴灯分开控制。"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .padding(.top, 10)

                    AniMeMatrixEditor(device: device)
                        .padding(.top, 16)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "rectangle.inset.filled.and.person.filled")
                            .font(.system(size: 36, weight: .light))
                            .foregroundStyle(Pal.textTertiary)
                        Text(L("还没有连接支持 AniMe Matrix 的键盘"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Pal.textPrimary)
                        Text(L("连接 ROG STRIX FLARE II ANIMATE 后，这里会出现 312 颗 LED 的点阵控制。"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Pal.textTertiary)
                        Button(L("前往设备")) { app.navigate(to: .monitor) }
                            .buttonStyle(GhostButtonStyle(accent: app.accentTheme.primary))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 90)
                    .padding(.horizontal, 20)
                    .background(Pal.panel)
                    .overlay(Rectangle().strokeBorder(Pal.overlay(0.09), lineWidth: 1))
                    .padding(.top, 18)
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 16)
            .padding(.bottom, 26)
        }
    }
}
