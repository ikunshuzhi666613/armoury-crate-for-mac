import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum AppMeta {
    static let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.1.3"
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
    @State private var selectedTab: SettingsTab = .general
    @State private var feedbackMessage: String?
    @State private var feedbackMessageIsError = false
    @State private var feedbackNote = ""
    @State private var feedbackContact = ""
    @State private var themeExpanded = true
    @State private var imageStyleExpanded = true
    @State private var backgroundImageError: String?

    private enum SettingsTab: Int, CaseIterable {
        case general, updates, about, feedback

        var title: String {
            switch self {
            case .general: return L("一般设置")
            case .updates: return L("更新中心")
            case .about: return L("关于")
            case .feedback: return L("反馈")
            }
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("设置"))
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)

                settingsTabBar.padding(.top, 14)
                settingsTabContent.padding(.top, 16)
            }
            .padding(.horizontal, 26)
            .padding(.top, 16)
            .padding(.bottom, 26)
        }
        .alert(L("恢复默认设置？"), isPresented: $showResetConfirmation) {
            Button(L("恢复默认"), role: .destructive) { app.resetPreferences() }
            Button(L("取消"), role: .cancel) {}
        } message: {
            Text(L("将重置主题、自定义背景、启动页面、刷新频率、菜单栏与唤醒偏好。不会删除已添加的应用、灯光设置或 LaunchAgent。"))
        }
    }

    // MARK: Windows-style settings shell

    private var settingsTabBar: some View {
        let accent = app.accentTheme
        return HStack(spacing: 0) {
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 9) {
                        Text(tab.title)
                            .font(.system(size: 15, weight: selectedTab == tab ? .semibold : .regular))
                            .foregroundStyle(selectedTab == tab ? Pal.textPrimary : Pal.textSecondary)
                        ZStack(alignment: .bottom) {
                            Rectangle().fill(Pal.border).frame(height: 1)
                            if selectedTab == tab {
                                LinearGradient(colors: [accent.primary.opacity(0),
                                                        accent.primary.opacity(0.9),
                                                        accent.primary.opacity(0)],
                                               startPoint: .leading, endPoint: .trailing)
                                    .frame(height: 2)
                            }
                        }
                    }
                    .frame(width: 148)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var settingsTabContent: some View {
        switch selectedTab {
        case .general: generalTab
        case .updates: updatesTab
        case .about: aboutTab
        case .feedback: feedbackTab
        }
    }

    private var generalTab: some View {
        let accent = app.accentTheme
        return VStack(alignment: .leading, spacing: 18) {
            startPageSection
            languageSection
            customThemeSection(accent: accent)
            deviceImageStyleSection
            moreSettingsSection(accent: accent)
        }
    }

    // MARK: Start page

    private var startPageSection: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("启动页面"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Text(L("选择您的登录页面"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer(minLength: 20)
            Menu {
                ForEach(AppPage.allCases.filter { $0 != .peripheralDetail }) { page in
                    Button(page.chineseTitle) { app.launchPage = page }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(app.launchPage.chineseTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Pal.textPrimary)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Pal.textSecondary)
                }
                .padding(.horizontal, 10)
                .frame(width: 182, height: 28)
                .background(Pal.panelRaised)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Pal.borderStrong, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Pal.panel)
    }

    private var languageSection: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("界面语言"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Text(L("选择软件界面语言，切换后立即生效。"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer(minLength: 20)
            Picker("", selection: $app.language) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.nativeName).tag(language)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 182)
            .help(L("界面语言"))
        }
        .padding(16)
        .background(Pal.panel)
        .overlay(Rectangle().strokeBorder(Pal.overlay(0.06), lineWidth: 1))
    }

    // MARK: Themes

    private var themeGridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .leading), count: 4)
    }

    private var darkThemeOrder: [AccentTheme] {
        [.crimson, .volt, .cyan, .ultraviolet, .anniversary, .custom]
    }

    private func customThemeSection(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            collapsibleHeader(L("自定义主题"), expanded: $themeExpanded)

            if themeExpanded {
                VStack(alignment: .leading, spacing: 12) {
                    themeModeTitle(L("深色模式"), accent: accent)
                    LazyVGrid(columns: themeGridColumns, alignment: .leading, spacing: 12) {
                        ForEach(darkThemeOrder, id: \.self) { theme in
                            themeChoice(theme, currentAccent: accent)
                        }
                    }

                    themeModeTitle(L("浅色模式"), accent: accent)
                    LazyVGrid(columns: themeGridColumns, alignment: .leading, spacing: 12) {
                        lightThemeOption
                    }

                    themeModeTitle(L("根据系统设置"), accent: accent)
                    LazyVGrid(columns: themeGridColumns, alignment: .leading, spacing: 12) {
                        systemThemeOption
                    }

                    // The custom-background option is one of the theme cards above.
                    // Its image and free-form accent color are edited only while it
                    // is the selected option, not merged into the other themes.
                    if accent == .custom {
                        Rectangle().fill(Pal.border).frame(height: 1)
                        customBackgroundEditor(accent: accent)
                    }
                }
                .padding(16)
                .background(Pal.panel)
            }
        }
    }

    private func customBackgroundEditor(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            themeModeTitle(L("自定义背景设置"), accent: accent)
            HStack(alignment: .center, spacing: 13) {
                ZStack {
                    if let image = app.customBackgroundImage {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(colors: [accent.primary.opacity(0.22), Color(hex: 0x161616)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 25, weight: .light))
                            .foregroundStyle(accent.primary.opacity(0.75))
                    }
                }
                .frame(width: 184, height: 76)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Pal.overlay(0.14), lineWidth: 1))

                VStack(alignment: .leading, spacing: 5) {
                    Text(app.customBackgroundImage == nil ? L("未选择背景图片") : L("已启用自定义背景"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    if let name = app.customBackgroundImageName, app.customBackgroundImage != nil {
                        Text(name)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Pal.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 360, alignment: .leading)
                    } else {
                        Text(L("选择一张图片作为所有页面的背景；不选图片也可以只使用下面的自定义主题色。"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Pal.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 8) {
                        Button(L("选择图片…")) { chooseCustomBackgroundImage() }
                            .buttonStyle(GhostButtonStyle(accent: accent.primary))
                        if app.customBackgroundImage != nil {
                            Button(L("移除背景")) {
                                app.clearCustomBackgroundImage()
                                backgroundImageError = nil
                            }
                            .buttonStyle(GhostButtonStyle(accent: accent.primary))
                        }
                    }
                    if let error = backgroundImageError {
                        Text(error)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Pal.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Pal.panelRaised)
            .overlay(Rectangle().strokeBorder(Pal.overlay(0.08), lineWidth: 1))

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("自定义主题色"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                    Text(L("不限于内置主题，可自由选择任意颜色；只影响强调色，不更换背景图片。"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Text(String(format: "#%06X", AccentTheme.hex(for: app.customAccentColor)))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Pal.textSecondary)
                ColorPicker(L("主题色"), selection: $app.customAccentColor, supportsOpacity: false)
                    .labelsHidden()
                    .help(L("自定义主题色"))
            }
            .padding(12)
            .background(Pal.panelRaised)
            .overlay(Rectangle().strokeBorder(Pal.overlay(0.08), lineWidth: 1))
        }
    }

    private func chooseCustomBackgroundImage() {
        let panel = NSOpenPanel()
        panel.title = L("选择背景图片")
        panel.message = L("选择一张图片作为 Armoury Crate 的页面背景")
        panel.prompt = L("设为背景")
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let error = app.setCustomBackgroundImage(from: url) {
            backgroundImageError = error
        } else {
            backgroundImageError = nil
        }
    }

    private func themeModeTitle(_ title: String, accent: AccentTheme) -> some View {
        HStack(spacing: 7) {
            SlashRule(tint: accent.primary)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Pal.textPrimary)
        }
    }

    private func themeChoice(_ theme: AccentTheme, currentAccent: AccentTheme) -> some View {
        let selected = app.appearanceMode == .dark && app.accentTheme == theme
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                app.appearanceMode = .dark
                app.accentTheme = theme
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(selected ? currentAccent.primary : Pal.textSecondary)
                themePreview(theme)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(theme.displayName)
    }

    private func themePreview(_ theme: AccentTheme) -> some View {
        ZStack {
            if theme == .anniversary {
                LinearGradient(colors: [Color(hex: 0x1C1811), Color(hex: 0x0B0A08)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                HStack(spacing: 2) {
                    Text("20")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .italic()
                        .foregroundStyle(Color(hex: 0xD6BE7E))
                    Image(nsImage: ROGLogoAsset.eyeImage)
                        .resizable()
                        .renderingMode(.template)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 45, height: 26)
                        .foregroundStyle(Color(hex: 0xD6BE7E))
                }
            } else if theme == .custom {
                if let image = app.customBackgroundImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(colors: themePreviewColors(theme),
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                LinearGradient(colors: [Color.black.opacity(0.12), Color.black.opacity(0.38)],
                               startPoint: .top, endPoint: .bottom)
                themePreviewLabel(theme)
            } else {
                LinearGradient(colors: themePreviewColors(theme),
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                themePreviewLabel(theme)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous)
            .strokeBorder(theme == .anniversary ? Color(hex: 0xB89C57).opacity(0.65) : Pal.overlay(0.06),
                          lineWidth: 1))
    }

    private func themePreviewColors(_ theme: AccentTheme) -> [Color] {
        switch theme {
        case .crimson: return [Color(hex: 0x3D3F43), Color(hex: 0x1F2023)]
        case .volt: return [Color(hex: 0xC2A77F), Color(hex: 0x7D664D)]
        case .cyan: return [Color(hex: 0x146B6B), Color(hex: 0x063637)]
        case .ultraviolet: return [Color(hex: 0x80603C), Color(hex: 0x473321)]
        case .anniversary: return [Color(hex: 0x1C1811), Color(hex: 0x0B0A08)]
        case .custom: return [app.customAccentColor, Color(hex: 0x151519)]
        }
    }

    @ViewBuilder
    private func themePreviewLabel(_ theme: AccentTheme) -> some View {
        switch theme {
        case .crimson:
            Text("ROG").font(.system(size: 21, weight: .black, design: .rounded)).italic()
                .foregroundStyle(Color(hex: 0xED3440))
        case .volt:
            Text("TUF GAMING").font(.system(size: 14, weight: .heavy)).tracking(0.8)
                .foregroundStyle(Color.white)
        case .cyan:
            Text("ASUS PRIME").font(.system(size: 14, weight: .heavy)).tracking(0.8)
                .foregroundStyle(Color(hex: 0xE7F8F4))
        case .ultraviolet:
            Text("ProArt").font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color(hex: 0xF8EAD7))
        case .anniversary:
            EmptyView()
        case .custom:
            Text(L("自定义背景"))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.white)
        }
    }

    private var lightThemeOption: some View {
        let selected = app.appearanceMode == .light
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { app.appearanceMode = .light }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(selected ? app.accentTheme.primary : Pal.textSecondary)
                ZStack {
                    LinearGradient(colors: [Color(hex: 0xF1F1F1), Color(hex: 0xD4D4D4)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Text("ROG").font(.system(size: 21, weight: .black, design: .rounded)).italic()
                        .foregroundStyle(Color(hex: 0x242424))
                }
                .frame(height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Pal.overlay(0.06), lineWidth: 1))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("浅色模式"))
    }

    private var systemThemeOption: some View {
        let selected = app.appearanceMode == .system
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { app.appearanceMode = .system }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(selected ? app.accentTheme.primary : Pal.textSecondary)
                ZStack {
                    HStack(spacing: 0) {
                        Color(hex: 0x1A1A1A)
                        Color(hex: 0xECECEC)
                    }
                    Text("ROG").font(.system(size: 21, weight: .black, design: .rounded)).italic()
                        .foregroundStyle(Color.white)
                }
                .frame(height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Pal.overlay(0.06), lineWidth: 1))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("根据系统设置切换深色或浅色"))
    }

    // MARK: Device picture style

    private var deviceImageStyleSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            collapsibleHeader(L("设备图片风格"), expanded: $imageStyleExpanded)

            if imageStyleExpanded {
                HStack(alignment: .center, spacing: 12) {
                    Text(L("选择你喜欢的显示风格。如选择实拍风格图片但加载失败，将自动显示线稿风格。"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Button(L("重新加载图片")) { peripherals.rescan() }
                        .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
                        .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Pal.panel)
            }
        }
    }

    private func collapsibleHeader(_ title: String, expanded: Binding<Bool>) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) { expanded.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Pal.textSecondary)
                    .rotationEffect(.degrees(expanded.wrappedValue ? 0 : 180))
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Existing macOS preferences kept below the reference sections

    private func moreSettingsSection(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(L("更多设置"))
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Pal.textPrimary)

            HStack(alignment: .center, spacing: 12) {
                settingLabel(L("设备名称"), L("首页和设备页显示的笔记本名称；留空则使用默认名称。CPU / GPU 型号自动从系统信息读取。"))
                Spacer()
                TextField(AppState.defaultDeviceDisplayName, text: $deviceDisplayName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .padding(.horizontal, 10)
                    .frame(width: 220, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Pal.overlay(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Pal.border, lineWidth: 1))
            }
            .padding(16)
            .panel(radius: 15)

            behaviorCard(accent: accent)
        }
    }

    // MARK: Update centre

    private var updatesTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Armoury Crate for Mac")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)
                Text(L("当前版本 \(AppMeta.version) (\(AppMeta.build))"))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Pal.textSecondary)
                Text(L("这个版本没有后台自动更新。点击下面的按钮会打开 GitHub Releases，可下载最新的 universal 压缩包并手动替换应用。"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Pal.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(L("打开 GitHub Releases")) { openReleasesPage() }
                        .buttonStyle(GhostButtonStyle(accent: app.accentTheme.primary))
                    Text("github.com/ikunshuzhi666613/armoury-crate-for-mac")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(radius: 15)
        }
    }

    private func openReleasesPage() {
        if let url = URL(string: "https://github.com/ikunshuzhi666613/armoury-crate-for-mac/releases") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: About tab

    private var aboutTab: some View {
        let accent = app.accentTheme
        return VStack(alignment: .leading, spacing: 14) {
            aboutCard(accent: accent)
            capabilityCard(accent: accent)
        }
    }

    // MARK: Feedback

    private static let feedbackEmailAddress = "lanyuan.qaq@gmail.com"

    private var feedbackTab: some View {
        let accent = app.accentTheme
        let report = DeviceFeedbackReport.make(peripherals: peripherals, info: monitor.info, gpuName: monitor.gpuName)
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 9) {
                    Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(accent.primary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("反馈与设备信息"))
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(Pal.textPrimary)
                        Text(L("发现未适配的 ROG 设备、灯效或异常？把接口信息一起发到开发者邮箱，方便针对性适配。"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Pal.textTertiary)
                    }
                    Spacer(minLength: 12)
                    Text(L("\(peripherals.devices.count) 台 ASUS HID 设备"))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Pal.textSecondary)
                }
                HStack(spacing: 6) {
                    Image(systemName: "envelope.fill")
                        .font(.system(size: 10))
                    Text(L("收件人：\(Self.feedbackEmailAddress)"))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    Spacer()
                    Text(L("点击发送只会打开邮件草稿，不会自动发送。"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                }
                .foregroundStyle(Pal.textSecondary)
                .padding(10)
                .background(Pal.panelRaised)
                .overlay(Rectangle().strokeBorder(Pal.border, lineWidth: 1))
                Text(L("报告不会自动上传，不包含设备序列号；发送前你可以在邮件里预览和修改。报告将作为反馈邮件正文的一部分。"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Pal.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(radius: 15)

            VStack(alignment: .leading, spacing: 8) {
                Text(L("反馈内容"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                TextEditor(text: $feedbackNote)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Pal.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 96)
                    .background(Pal.panelRaised)
                    .overlay(Rectangle().strokeBorder(Pal.border, lineWidth: 1))
                TextField(L("联系方式（可选，例如邮箱或 QQ）"), text: $feedbackContact)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Pal.textPrimary)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Pal.panelRaised)
                    .overlay(Rectangle().strokeBorder(Pal.border, lineWidth: 1))
                HStack(spacing: 10) {
                    Button(L("发送反馈")) { sendFeedback(report: report) }
                        .buttonStyle(PrimaryButtonStyle(tint: accent.primary))
                    Button(L("复制设备信息")) { copyFeedbackReport(report) }
                        .buttonStyle(GhostButtonStyle(accent: accent.primary))
                    Spacer(minLength: 8)
                    Text(L("我会在邮件中收到反馈内容和下方设备信息"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                }
                if let feedbackMessage {
                    HStack(spacing: 6) {
                        Image(systemName: feedbackMessageIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text(feedbackMessage)
                            .font(.system(size: 10, weight: .medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(feedbackMessageIsError ? Pal.danger : Pal.success)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(radius: 15)

            VStack(alignment: .leading, spacing: 8) {
                Text(L("将随反馈邮件发送的设备信息（可预览 / 复制）"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                ScrollView(showsIndicators: true) {
                    Text(report)
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 350)
                .background(Pal.panelRaised)
                .overlay(Rectangle().strokeBorder(Pal.border, lineWidth: 1))
            }
            .padding(16)
            .panel(radius: 15)
        }
    }

    private func copyFeedbackReport(_ report: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        feedbackMessageIsError = false
        feedbackMessage = L("设备信息已复制到剪贴板。")
    }

    private func feedbackEmailBody(report: String) -> String {
        let note = feedbackNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let contact = feedbackContact.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = [L("反馈内容：\n\(note.isEmpty ? L("（未填写）") : note)")]
        if !contact.isEmpty { parts.append(L("联系方式：\(contact)")) }
        parts.append(L("设备信息：\n\(report)"))
        return parts.joined(separator: "\n\n")
    }

    private func sendFeedback(report: String) {
        let note = feedbackNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty else {
            feedbackMessageIsError = true
            feedbackMessage = L("请先填写反馈内容。")
            return
        }
        let subject = L("Armoury Crate for Mac 反馈 · \(monitor.info.model)")
        let body = feedbackEmailBody(report: report)

        if let service = NSSharingService(named: .composeEmail) {
            service.recipients = [Self.feedbackEmailAddress]
            service.subject = subject
            if service.canPerform(withItems: [body]) {
                service.perform(withItems: [body])
                feedbackMessageIsError = false
                feedbackMessage = L("已打开邮件草稿，收件人是 \(Self.feedbackEmailAddress)；请在邮件里点发送。")
                return
            }
        }

        var components = URLComponents()
        components.scheme = "mailto"
        components.path = Self.feedbackEmailAddress
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        if let url = components.url {
            NSWorkspace.shared.open(url)
            feedbackMessageIsError = false
            feedbackMessage = L("已打开邮件草稿，收件人是 \(Self.feedbackEmailAddress)；请在邮件里点发送。")
        } else {
            copyFeedbackReport(report)
            feedbackMessageIsError = true
            feedbackMessage = L("未能打开邮件应用。设备信息已复制，请发到 \(Self.feedbackEmailAddress)。")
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
            CardTitle(text: L("外观"), trailing: "ACCENT THEME")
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
                                .fill(selected ? theme.primary.opacity(0.075) : Pal.overlay(0.025))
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
                settingLabel(L("设备名称"), L("首页和设备页显示的笔记本名称；留空则使用默认名称。CPU / GPU 型号自动从系统信息读取。"))
                Spacer()
                TextField(AppState.defaultDeviceDisplayName, text: $deviceDisplayName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Pal.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .padding(.horizontal, 10)
                    .frame(width: 220, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Pal.overlay(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Pal.border, lineWidth: 1))
            }
        }
        .padding(16)
        .panel(radius: 15)
    }

    // MARK: Behavior

    private func behaviorCard(accent: AccentTheme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(text: L("采样与显示"), trailing: "BEHAVIOR")

            HStack(alignment: .center, spacing: 12) {
                settingLabel(L("刷新频率"), L("监控数据采样间隔，越短越实时、开销略高。"))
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
                settingLabel(L("在菜单栏显示 CPU 使用率"), L("使用 MenuBarExtra 显示实时百分比，可快速切换性能模式。"))
                Spacer()
                Toggle("", isOn: $app.showMenuBar)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(accent.primary)
            }

            divider

            HStack(alignment: .center, spacing: 12) {
                settingLabel(L("登录时自动启动"), L("写入 ~/Library/LaunchAgents 的当前用户 LaunchAgent，不安装任何后台服务。"))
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
            CardTitle(text: L("本机能力"), trailing: "CAPABILITIES")

            HStack(alignment: .center, spacing: 12) {
                settingLabel(L("增强模式下保持唤醒"), L("使用 caffeinate -i 阻止空闲系统睡眠，显示与硬盘仍按系统计划作息。"))
                Spacer()
                Toggle("", isOn: $performance.keepAwakeInTurbo)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(accent.primary)
            }

            divider

            HStack(spacing: 9) {
                capabilityTile(L("GPU 指标"),
                               monitor.snapshot.gpu?.utilization != nil ? L("可用") : L("不可用"),
                               monitor.snapshot.gpu?.name ?? monitor.gpuName,
                               ok: monitor.snapshot.gpu?.utilization != nil)
                capabilityTile(L("风扇转速"), fans.canControlFans ? L("可控制") : L("不可用"),
                               fans.canControlFans ? (fans.usesACPIFans ? L("ACPI 三风扇 · WMNB") : L("SMC 键已就绪")) : L("FNum = 0 · F0Tg 缺失"), ok: fans.canControlFans)
                capabilityTile(L("ROG 灯光"), L("\(controllableROG) 台可控"),
                               L("识别 \(peripherals.devices.filter { !$0.isBuiltIn }.count) 台外设"), ok: controllableROG > 0)
                capabilityTile(L("性能模式"), "pmset + caffeinate", L("如需修改将请求管理员授权"), ok: true)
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
        .background(RoundedRectangle(cornerRadius: 9).fill(Pal.overlay(0.028)))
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
                Button(L("恢复默认设置")) { showResetConfirmation = true }
                    .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
            }

            Text(L("为 macOS 打造的 ROG 风格系统控制中心：实时监控 CPU / GPU / 内存 / 磁盘 / 网络 / 电池 / SMC 温度，提供性能模式、风扇控制、ROG 外设灯效、游戏库与进程管理。系统级数据均来自本机真实的 XNU、IOKit 与 AppleSMC 接口。"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Pal.warning)
                    .padding(.top, 1)
                Text(L("功能边界：Aura Sync 同步、AniMe Matrix、CPU 超频与 GPU 功耗墙依赖 ASUS Windows 驱动或专用内核扩展，macOS 用户态无法直接控制；G614JV 的三风扇曲线通过 ACPI WMNB 助手控制。Aura USB 协议参考 OpenRGB（GPL-2.0-or-later）。"))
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
