import Foundation
import AppKit

enum AppCategory: String {
    case game, utility, developer, creative, other
}

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all, games, utilities, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L("全部")
        case .games: return L("游戏")
        case .utilities: return L("工具")
        case .other: return L("其他")
        }
    }
}

struct AppItem: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let bundleIdentifier: String?
    let version: String?
    let category: AppCategory
    let isGame: Bool
    let isFromSteam: Bool

    var url: URL { URL(fileURLWithPath: path) }

    var categoryLabel: String {
        switch category {
        case .game: return L("游戏")
        case .utility: return L("实用工具")
        case .developer: return L("开发工具")
        case .creative: return L("创意 / 生产力")
        case .other: return L("应用")
        }
    }

    func matches(filter: LibraryFilter) -> Bool {
        switch filter {
        case .all: return true
        case .games: return category == .game
        case .utilities: return category == .utility || category == .developer
        case .other: return category == .other || category == .creative
        }
    }
}

@MainActor
final class AppLibrary: ObservableObject {
    @Published var apps: [AppItem] = []
    @Published var isScanning = false
    @Published var lastScan: Date?
    @Published var message: String?

    private let defaults = UserDefaults.standard
    private let customPathsKey = "customApplicationPaths"

    init() {
        scan()
    }

    var gamesCount: Int { apps.filter { $0.isGame }.count }
    var utilityCount: Int { apps.filter { $0.category == .utility || $0.category == .developer }.count }

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        let custom = defaults.stringArray(forKey: customPathsKey) ?? []
        Task {
            let result = await Task.detached(priority: .userInitiated) { Self.scanAll(customPaths: custom) }.value
            self.apps = result
            self.isScanning = false
            self.lastScan = Date()
        }
    }

    func addApplication(at url: URL) {
        guard url.pathExtension.lowercased() == "app" else {
            message = L("请选择一个 .app 应用程序。")
            return
        }
        var paths = defaults.stringArray(forKey: customPathsKey) ?? []
        if !paths.contains(url.path) {
            paths.append(url.path)
            defaults.set(paths, forKey: customPathsKey)
        }
        scan()
    }

    func launch(_ item: AppItem) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: item.url, configuration: configuration) { [weak self] _, error in
            guard let error else { return }
            Task { @MainActor in
                self?.message = L("无法启动「\(item.name)」：\(error.localizedDescription)")
            }
        }
    }

    func reveal(_ item: AppItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    // MARK: - Scanning

    nonisolated static func scanAll(customPaths: [String]) -> [AppItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var roots: [(url: URL, steam: Bool)] = [
            (URL(fileURLWithPath: "/Applications"), false),
            (home.appendingPathComponent("Applications"), false),
        ]
        let steam = home.appendingPathComponent("Library/Application Support/Steam/steamapps/common")
        if fm.fileExists(atPath: steam.path) { roots.append((steam, true)) }

        var found: [String: AppItem] = [:]

        for root in roots {
            guard let enumerator = fm.enumerator(
                at: root.url,
                includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator {
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if values?.isPackage == true || url.pathExtension.lowercased() == "app" {
                    if url.pathExtension.lowercased() == "app",
                       let item = makeItem(url: url, steam: root.steam) {
                        found[item.id] = item
                    }
                    enumerator.skipDescendants()
                    continue
                }
                // Do not recurse more than two levels below a root.
                let rootPath = root.url.path
                if url.path.hasPrefix(rootPath) {
                    let relative = url.path.dropFirst(rootPath.count).split(separator: "/")
                    if relative.count >= 3 {
                        enumerator.skipDescendants()
                    }
                }
            }
        }

        for path in customPaths {
            let url = URL(fileURLWithPath: path)
            if fm.fileExists(atPath: path), let item = makeItem(url: url, steam: false) {
                found[item.id] = item
            }
        }

        return found.values.sorted { lhs, rhs in
            if lhs.isGame != rhs.isGame { return lhs.isGame }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    nonisolated static func makeItem(url: URL, steam: Bool) -> AppItem? {
        let bundle = Bundle(url: url)
        let info = bundle?.infoDictionary
        let rawName = (info?["CFBundleDisplayName"] as? String)
            ?? (info?["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let identifier = info?["CFBundleIdentifier"] as? String
        let version = (info?["CFBundleShortVersionString"] as? String) ?? (info?["CFBundleVersion"] as? String)
        let categoryType = (info?["LSApplicationCategoryType"] as? String) ?? ""
        let category = classify(categoryType: categoryType)
        let isGame = category == .game || steam
        return AppItem(
            id: url.standardizedFileURL.path,
            name: name.isEmpty ? url.deletingPathExtension().lastPathComponent : name,
            path: url.standardizedFileURL.path,
            bundleIdentifier: identifier,
            version: version,
            category: category,
            isGame: isGame,
            isFromSteam: steam
        )
    }

    nonisolated static func classify(categoryType: String) -> AppCategory {
        let value = categoryType.lowercased()
        if value.contains("games") { return .game }
        if value.contains("utilities") { return .utility }
        if value.contains("developer") { return .developer }
        if value.contains("graphics") || value.contains("photography") || value.contains("video")
            || value.contains("music") || value.contains("productivity") || value.contains("education")
            || value.contains("entertainment") {
            return .creative
        }
        return .other
    }
}

/// Shared icon cache: NSWorkspace icon lookups are relatively expensive.
@MainActor
enum AppIconCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func icon(for path: String) -> NSImage {
        let key = path as NSString
        if let existing = cache.object(forKey: key) { return existing }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 96, height: 96)
        cache.setObject(icon, forKey: key)
        return icon
    }
}
