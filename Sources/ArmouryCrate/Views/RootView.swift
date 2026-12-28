import SwiftUI

struct GridPattern: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 46
            var path = Path()
            var x: CGFloat = 0
            while x <= size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y: CGFloat = 0
            while y <= size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            context.stroke(path, with: .color(Pal.overlay(0.018)), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var performance: PerformanceController

    var body: some View {
        let accent = app.accentTheme
        HStack(spacing: 0) {
            SidebarView()
            ZStack {
                background(accent: accent)
                pageContent
                    .id(app.page)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(.easeInOut(duration: 0.22), value: app.page)
        }
        .background(Pal.bg0)
        .overlay(alignment: .topTrailing) {
            if let message = performance.message {
                MessageBanner(message: message)
                    .frame(maxWidth: 560)
                    .padding(.top, 18)
                    .padding(.trailing, 24)
                    .shadow(color: .black.opacity(0.5), radius: 14, y: 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: message.id) {
                        try? await Task.sleep(nanoseconds: 4_200_000_000)
                        if performance.message?.id == message.id {
                            withAnimation(.easeInOut(duration: 0.2)) { performance.message = nil }
                        }
                    }
            }
        }
        .alert(L("需要管理员授权"), isPresented: pendingAlertBinding) {
            Button(L("继续")) { performance.confirmPending() }
            Button(L("取消"), role: .cancel) { performance.cancelPending() }
        } message: {
            Text(pendingAlertMessage)
        }
        .onAppear {
            performance.refresh()
        }
        .task {
            await ScreenshotSupport.runIfRequested()
        }
    }

    private var pendingAlertBinding: Binding<Bool> {
        Binding(
            get: { performance.pendingMode != nil },
            set: { isPresented in if !isPresented { performance.cancelPending() } }
        )
    }

    private var pendingAlertMessage: String {
        guard let mode = performance.pendingMode, let command = mode.pmsetCommand else {
            return ""
        }
        return L("切换到「\(mode.title)」模式需要修改系统电源设置（\(command)）。\n\nmacOS 随后会弹出管理员授权窗口，输入密码即可生效。不会安装任何驱动或后台服务。")
    }

    @ViewBuilder
    private func background(accent: AccentTheme) -> some View {
        ZStack {
            Pal.bg0
            if app.accentTheme == .custom, let image = app.customBackgroundImage {
                GeometryReader { geo in
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                // Keep cards, labels and controls readable on bright photos while
                // still showing enough of the chosen image as a theme.
                Rectangle()
                    .fill(Pal.bg0.opacity(0.62))
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            LinearGradient(colors: [accent.primary.opacity(0.10), .clear],
                           startPoint: .topLeading, endPoint: .center)
            // The real Armoury Crate home carries a very large, barely visible ROG eye
            // and the "20th anniversary" type behind the content.
            if accent == .anniversary {
                GeometryReader { geo in
                    ZStack(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: -24) {
                            Text("20")
                                .font(.system(size: max(120, geo.size.height * 0.33), weight: .black, design: .rounded))
                                .italic()
                            Text("TH ANNIVERSARY")
                                .font(.system(size: 24, weight: .heavy, design: .default))
                                .tracking(7)
                        }
                        .foregroundStyle(Pal.overlay(0.026))
                        .offset(x: geo.size.width * 0.07, y: geo.size.height * 0.035)

                        Image(nsImage: ROGLogoAsset.eyeImage)
                            .resizable()
                            .renderingMode(.template)
                            .aspectRatio(contentMode: .fit)
                            .foregroundStyle(Pal.overlay(0.033))
                            .rotationEffect(.degrees(-8))
                            .frame(width: geo.size.width * 0.66)
                            .offset(x: geo.size.width * 0.30, y: geo.size.height * 0.46)
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var pageContent: some View {
        switch app.page {
        case .dashboard: DashboardView()
        case .monitor: DevicesView()
        case .systemSettings: SystemSettingsView()
        case .peripheralDetail: PeripheralDetailView()
        case .performance: PerformanceView()
        case .fans: FansView()
        case .rog: ROGView()
        case .animeVision: AniMeVisionView()
        case .library: LibraryView()
        case .processes: ProcessesView()
        case .settings: SettingsView()
        }
    }
}
