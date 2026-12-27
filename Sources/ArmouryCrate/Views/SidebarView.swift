import SwiftUI

/// Armoury Crate 6–style navigation: near-black rail, red gradient selection bar,
/// small uppercase section labels and monochrome line icons.
struct SidebarView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var monitor: MonitorEngine
    @EnvironmentObject var performance: PerformanceController

    private struct NavEntry: Identifiable {
        let page: AppPage
        let label: String
        let icon: String
        var id: String { page.rawValue }
    }

    private let primary: [NavEntry] = [
        NavEntry(page: .dashboard, label: "首页", icon: "house.fill"),
        NavEntry(page: .monitor, label: "设备", icon: "cpu"),
    ]

    private let playground: [NavEntry] = [
        NavEntry(page: .rog, label: "灯效 & Aura Sync", icon: "lightbulb.fill"),
    ]

    private let assistant: [NavEntry] = [
        NavEntry(page: .performance, label: "情境设置档", icon: "slider.horizontal.3"),
        NavEntry(page: .library, label: "游戏库", icon: "gamecontroller.fill"),
        NavEntry(page: .fans, label: "风扇控制", icon: "fanblades.fill"),
        NavEntry(page: .processes, label: "进程", icon: "wrench.and.screwdriver.fill"),
    ]

    var body: some View {
        let accent = app.accentTheme
        Group {
            if app.isSidebarCollapsed {
                collapsedSidebar(accent: accent)
            } else {
                expandedSidebar(accent: accent)
            }
        }
        .frame(width: app.isSidebarCollapsed ? 56 : 212)
        .background(
            ZStack(alignment: .topLeading) {
                Pal.sidebar
                LinearGradient(colors: [accent.primary.opacity(0.11), .clear],
                               startPoint: .topLeading, endPoint: .center)
                if !app.isSidebarCollapsed {
                    SlashRule(tint: accent.primary)
                        .frame(width: 22, height: 18)
                        .offset(x: 3, y: 34)
                        .opacity(0.55)
                }
            }
            .ignoresSafeArea()
        )
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1).ignoresSafeArea()
        }
        .animation(.easeInOut(duration: 0.18), value: app.isSidebarCollapsed)
    }

    private func expandedSidebar(accent: AccentTheme) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                brandBlock(accent: accent)
                    .padding(.horizontal, 16)
                    .padding(.top, 42)
                    .padding(.bottom, 14)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(primary) { entry in navItem(entry, accent: accent) }

                        sectionLabel("游乐场")
                        ForEach(playground) { entry in navItem(entry, accent: accent) }
                        inactiveItem("AniMe Vision", icon: "rectangle.inset.filled.and.person.filled")

                        sectionLabel("助理")
                        ForEach(assistant) { entry in navItem(entry, accent: accent) }

                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }

                Spacer(minLength: 6)

                VStack(alignment: .leading, spacing: 0) {
                    navItem(NavEntry(page: .settings, label: "设置", icon: "gearshape.fill"), accent: accent)
                        .padding(.horizontal, 8)

                    HStack(spacing: 6) {
                        Circle().fill(accent.primary).frame(width: 4, height: 4)
                        Text("CPU \(Fmt.percent(monitor.snapshot.cpu.total))  ·  \(Fmt.temperature(monitor.snapshot.sensors.cpuTemperature))  ·  \(performance.appliedMode.title)")
                            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Pal.textTertiary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                }
            }
        .frame(width: 212)
    }

    /// Collapsed state, as in the real Armoury Crate: a 56pt icon-only rail.
    /// The hamburger stays at the top so the labels can be brought back.
    private func collapsedSidebar(accent: AccentTheme) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { app.isSidebarCollapsed = false }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Pal.textSecondary)
                    .frame(width: 36, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("展开侧边栏")
            .accessibilityLabel("展开侧边栏")
            .padding(.top, 42)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 2) {
                    ForEach(primary) { entry in railItem(entry, accent: accent) }
                    railGap
                    ForEach(playground) { entry in railItem(entry, accent: accent) }
                    Image(systemName: "rectangle.inset.filled.and.person.filled")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Pal.textTertiary.opacity(0.5))
                        .frame(width: 36, height: 34)
                        .help("AniMe Vision — 暂无对应功能")
                    railGap
                    ForEach(assistant) { entry in railItem(entry, accent: accent) }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .padding(.bottom, 8)
            }

            Spacer(minLength: 4)

            railItem(NavEntry(page: .settings, label: "设置", icon: "gearshape.fill"), accent: accent)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var railGap: some View { Color.clear.frame(height: 9) }

    private func railItem(_ entry: NavEntry, accent: AccentTheme) -> some View {
        let active = app.page == entry.page || (entry.page == .monitor && (app.page == .systemSettings || app.page == .peripheralDetail))
        return Button {
            app.navigate(to: entry.page)
        } label: {
            Image(systemName: entry.icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(active ? accent.primary : Pal.textSecondary.opacity(0.8))
                .frame(width: 36, height: 34)
                .background(active ? accent.primary.opacity(0.16) : Color.clear)
                .overlay(alignment: .leading) {
                    if active { Rectangle().fill(accent.primary).frame(width: 2) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(entry.label)
        .accessibilityLabel(entry.label)
    }

    private func brandBlock(accent: AccentTheme) -> some View {
        HStack(spacing: 7) {
            LogoMark(accent: accent, size: 23)
            Text("ARMOURY CRATE")
                .font(.system(size: 10.5, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(Pal.textPrimary)
            Spacer(minLength: 0)
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { app.isSidebarCollapsed = true }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("收起侧边栏")
            .accessibilityLabel("收起侧边栏")
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
            .tracking(0.9)
            .foregroundStyle(Pal.textTertiary)
            .padding(.horizontal, 12)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }

    private func navItem(_ entry: NavEntry, accent: AccentTheme) -> some View {
        let isActive = app.page == entry.page || (entry.page == .monitor && (app.page == .systemSettings || app.page == .peripheralDetail))
        return Button {
            app.navigate(to: entry.page)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 17)
                    .foregroundStyle(isActive ? accent.primary : Pal.textSecondary.opacity(0.8))
                Text(entry.label)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? Pal.textPrimary : Pal.textSecondary)
                Spacer(minLength: 0)
                if entry.page == .rog {
                    let count = environmentROGCount()
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Pal.textTertiary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Rectangle().fill(Color.white.opacity(0.08)))
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background {
                if isActive {
                    LinearGradient(colors: [accent.primary.opacity(0.42), accent.primary.opacity(0.04)],
                                   startPoint: .leading, endPoint: .trailing)
                }
            }
            .overlay(alignment: .leading) {
                if isActive {
                    Rectangle().fill(accent.primary).frame(width: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func inactiveItem(_ label: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .frame(width: 17)
            Text(label).font(.system(size: 12.5))
            Spacer(minLength: 0)
        }
        .foregroundStyle(Pal.textTertiary.opacity(0.55))
        .padding(.horizontal, 12)
        .frame(height: 32)
        .help("\(label) — 暂无对应功能")
    }

    @EnvironmentObject private var peripherals: ROGPeripheralManager

    private func environmentROGCount() -> Int {
        peripherals.devices.filter { !$0.isBuiltIn }.count
    }
}

/// Three short slanted red strokes — the "///" motif used as section bullets in Armoury Crate 6.
struct SlashRule: View {
    var tint: Color = Pal.textPrimary
    var count: Int = 3

    var body: some View {
        HStack(alignment: .center, spacing: 1) {
            ForEach(0..<count, id: \.self) { _ in
                Rectangle()
                    .fill(tint)
                    .frame(width: 3, height: 9)
                    .rotationEffect(.degrees(30))
            }
        }
    }
}
