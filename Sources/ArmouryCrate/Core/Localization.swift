import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case zhHans = "zh-Hans"
    case en
    case ko
    case ja
    case ru

    var id: String { rawValue }

    /// Endonyms: labels in a language picker should be readable to whoever uses it.
    var nativeName: String {
        switch self {
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .ko: return "한국어"
        case .ja: return "日本語"
        case .ru: return "Русский"
        }
    }

    var locale: Locale {
        switch self {
        case .zhHans: return Locale(identifier: "zh-Hans")
        case .en: return Locale(identifier: "en")
        case .ko: return Locale(identifier: "ko")
        case .ja: return Locale(identifier: "ja")
        case .ru: return Locale(identifier: "ru")
        }
    }
}

/// Runtime lookup for the app's own five-language catalogue. Literal UI strings
/// go through `L(...)`. Interpolated strings are matched against the original
/// template after replacing each Swift interpolation with a numbered marker
/// (⟦0⟧, ⟦1⟧ …), so translations can reorder words without losing values.
final class Localization {
    static let shared = Localization()

    var language: AppLanguage = .zhHans

    private struct Pattern {
        let regex: NSRegularExpression
        let template: String
        let sourcePlaceholders: [Int]
        let literalLength: Int

        func translate(_ text: String) -> String? {
            let ns = text as NSString
            let range = NSRange(location: 0, length: ns.length)
            guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
            var result = template
            for (capture, source) in sourcePlaceholders.enumerated() {
                guard capture + 1 < match.numberOfRanges else { return nil }
                let value = ns.substring(with: match.range(at: capture + 1))
                result = result.replacingOccurrences(of: "⟦\(source)⟧", with: value)
            }
            return result
        }
    }

    private let tables: [AppLanguage: [String: String]]
    private let patterns: [AppLanguage: [Pattern]]

    private init() {
        let all: [(AppLanguage, [String: String])] = [
            (.en, LocalizationData.en),
            (.ko, LocalizationData.ko),
            (.ja, LocalizationData.ja),
            (.ru, LocalizationData.ru),
        ]
        var exact: [AppLanguage: [String: String]] = [:]
        var compiled: [AppLanguage: [Pattern]] = [:]
        let marker = try! NSRegularExpression(pattern: "⟦(\\d+)⟧")

        for (language, table) in all {
            var languagePatterns: [Pattern] = []
            for (key, value) in table where key.contains("⟦") {
                let ns = key as NSString
                var regexSource = "^"
                var last = 0
                var indices: [Int] = []
                for match in marker.matches(in: key, range: NSRange(location: 0, length: ns.length)) {
                    let literal = ns.substring(with: NSRange(location: last, length: match.range.location - last))
                    regexSource += NSRegularExpression.escapedPattern(for: literal) + "(.*?)"
                    if let index = Int(ns.substring(with: match.range(at: 1))) { indices.append(index) }
                    last = match.range.location + match.range.length
                }
                regexSource += NSRegularExpression.escapedPattern(for: ns.substring(from: last)) + "$"
                guard let regex = try? NSRegularExpression(pattern: regexSource, options: [.dotMatchesLineSeparators]) else { continue }
                let literalLength = key.replacingOccurrences(of: "⟦.*?⟧", with: "", options: .regularExpression).count
                languagePatterns.append(Pattern(regex: regex, template: value,
                                                sourcePlaceholders: indices, literalLength: literalLength))
            }
            languagePatterns.sort { $0.literalLength > $1.literalLength }
            exact[language] = table
            compiled[language] = languagePatterns
        }
        tables = exact
        patterns = compiled
    }

    func translate(_ text: String) -> String {
        guard language != .zhHans else { return text }
        if let exact = tables[language]?[text] { return exact }
        for pattern in patterns[language] ?? [] {
            if let translated = pattern.translate(text) { return translated }
        }
        return text
    }
}

/// Short alias used at every UI-literal call site.
func L(_ key: String) -> String {
    Localization.shared.translate(key)
}
