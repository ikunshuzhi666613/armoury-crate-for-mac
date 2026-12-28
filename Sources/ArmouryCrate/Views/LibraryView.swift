import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var library: AppLibrary

    @State private var query = ""
    @State private var filter: LibraryFilter = .all

    private var filtered: [AppItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return library.apps.filter { item in
            guard item.matches(filter: filter) else { return false }
            guard !needle.isEmpty else { return true }
            return item.name.lowercased().contains(needle)
                || (item.bundleIdentifier ?? "").lowercased().contains(needle)
        }
    }

    var body: some View {
        let accent = app.accentTheme
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 13) {
                header(accent: accent)
                toolbar(accent: accent)
                if let message = library.message {
                    MessageBanner(message: StatusMessage(text: message, isError: true))
                }
                if library.isScanning && library.apps.isEmpty {
                    scanningState()
                } else if filtered.isEmpty {
                    emptyState(accent: accent)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 252), spacing: 11, alignment: .top)],
                              alignment: .leading, spacing: 11) {
                        ForEach(filtered) { item in
                            AppCard(item: item, accent: accent)
                        }
                    }
                }
                footer(accent: accent)
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)
            .padding(.bottom, 22)
        }
    }

    private func header(accent: AccentTheme) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Game Library")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Pal.textPrimary)
                Text("GAME LIBRARY  //  \(library.apps.count) APPS · \(library.gamesCount) GAMES")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(Pal.textTertiary)
            }
            Spacer()
            Button {
                scan()
            } label: {
                Label(library.isScanning ? L("扫描中…") : L("扫描"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(GhostButtonStyle(accent: Pal.textSecondary))
            .disabled(library.isScanning)

            Button {
                addApplication()
            } label: {
                Label(L("添加应用…"), systemImage: "plus")
            }
            .buttonStyle(GhostButtonStyle(accent: accent.primary))
        }
    }

    private func toolbar(accent: AccentTheme) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Pal.textTertiary)
                TextField(L("搜索应用名称或 Bundle ID…"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Pal.textPrimary)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Pal.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .frame(maxWidth: 290)
            .background(RoundedRectangle(cornerRadius: 9).fill(Pal.panel))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Pal.border, lineWidth: 1))

            HStack(spacing: 5) {
                ForEach(LibraryFilter.allCases) { option in
                    ActionChip(label: "\(option.title) \(count(for: option))",
                               tint: accent.primary,
                               isActive: filter == option) {
                        withAnimation(.easeInOut(duration: 0.15)) { filter = option }
                    }
                }
            }

            Spacer()
            if library.isScanning {
                ProgressView().controlSize(.small)
            }
            Text(L("\(filtered.count) 个结果"))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(Pal.textTertiary)
        }
    }

    private func count(for filter: LibraryFilter) -> Int {
        switch filter {
        case .all: return library.apps.count
        case .games: return library.gamesCount
        case .utilities: return library.utilityCount
        case .other: return library.apps.count - library.gamesCount - library.utilityCount
        }
    }

    private func scanningState() -> some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(L("正在扫描应用程序…"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 54)
        .panel(radius: 15)
    }

    private func emptyState(accent: AccentTheme) -> some View {
        VStack(spacing: 12) {
            Image(systemName: query.isEmpty ? "gamecontroller" : "magnifyingglass")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Pal.textTertiary)
            Text(query.isEmpty ? (filter == .games ? L("还没有发现游戏") : L("这一分类暂时没有应用")) : L("没有匹配的应用"))
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Pal.textPrimary)
            Text(query.isEmpty
                 ? L("Steam 游戏会自动出现在这里，也可以用「添加应用…」手动加入任意 .app。")
                 : L("试试其他关键词，或清空搜索。"))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Pal.textSecondary)
            if !query.isEmpty {
                Button(L("清空搜索")) { query = "" }
                    .buttonStyle(GhostButtonStyle(accent: accent.primary))
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .panel(radius: 15)
    }

    private func footer(accent: AccentTheme) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "folder")
                .font(.system(size: 10))
                .foregroundStyle(Pal.textTertiary)
            Text(L("扫描路径：/Applications · ~/Applications · Steam common · 手动添加的应用。双击卡片或点击 ▶ 启动。"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
            Spacer()
            if let last = library.lastScan {
                Text(L("上次扫描 \(last.shortClock)"))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary)
            }
        }
        .padding(.top, 2)
    }

    private func scan() {
        library.scan()
    }

    private func addApplication() {
        let panel = NSOpenPanel()
        panel.title = L("添加应用程序")
        panel.message = L("选择一个 .app 应用（可多选）")
        panel.prompt = L("添加")
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        if panel.runModal() == .OK {
            for url in panel.urls where url.pathExtension.lowercased() == "app" {
                library.addApplication(at: url)
            }
        }
    }
}

struct AppCard: View {
    let item: AppItem
    let accent: AccentTheme
    @EnvironmentObject var library: AppLibrary

    @State private var hovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(nsImage: AppIconCache.icon(for: item.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(item.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Pal.textPrimary)
                        .lineLimit(1)
                    if item.isGame {
                        Image(systemName: "star.fill")
                            .font(.system(size: 7.5))
                            .foregroundStyle(accent.secondary)
                    }
                }
                HStack(spacing: 4) {
                    if let version = item.version {
                        Text("v\(version)")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(Pal.textTertiary)
                            .lineLimit(1)
                    }
                    Text(item.isFromSteam ? L("Steam · 游戏") : item.categoryLabel)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Pal.textTertiary)
                        .lineLimit(1)
                }
                Text(item.bundleIdentifier ?? "—")
                    .font(.system(size: 8.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(Pal.textTertiary.opacity(0.8))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                library.launch(item)
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(accent.primary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(accent.primary.opacity(0.12)))
                    .overlay(Circle().strokeBorder(accent.primary.opacity(0.28), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help(L("启动 \(item.name)"))
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hovering ? Pal.panelRaised : Pal.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(hovering ? accent.primary.opacity(0.4) : Pal.border, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { library.launch(item) }
        .contextMenu {
            Button(L("启动")) { library.launch(item) }
            Button(L("在访达中显示")) { library.reveal(item) }
            Divider()
            Button(L("复制路径")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.path, forType: .string)
            }
        }
        .help(item.path)
    }
}
