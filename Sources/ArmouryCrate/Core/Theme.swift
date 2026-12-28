import SwiftUI
import AppKit

// MARK: - Accent themes

enum AccentTheme: String, CaseIterable, Identifiable, Codable {
    case crimson
    case cyan
    case volt
    case ultraviolet
    case anniversary
    case custom

    var id: String { rawValue }

    // The custom background theme carries a free-form accent colour, not one
    // of the five built-in presets. Stored as an RGB hex string so pure black
    // is distinguishable from "unset".
    static let customAccentDefaultsKey = "customAccentHex"
    static let defaultCustomAccentHex: UInt32 = 0x8E6BFF

    static var customAccentHex: UInt32 {
        guard let text = UserDefaults.standard.string(forKey: customAccentDefaultsKey),
              let value = UInt32(text, radix: 16) else { return defaultCustomAccentHex }
        return value
    }

    static func hex(for color: Color) -> UInt32 {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return defaultCustomAccentHex }
        let r = UInt32(max(0, min(255, Int((c.redComponent * 255).rounded()))))
        let g = UInt32(max(0, min(255, Int((c.greenComponent * 255).rounded()))))
        let b = UInt32(max(0, min(255, Int((c.blueComponent * 255).rounded()))))
        return (r << 16) | (g << 8) | b
    }

    static func storeCustomAccent(_ color: Color) {
        UserDefaults.standard.set(String(format: "%06X", hex(for: color)), forKey: customAccentDefaultsKey)
    }

    var displayName: String {
        switch self {
        case .crimson: return "ROG"
        case .cyan: return "ASUS PRIME"
        case .volt: return "TUF GAMING"
        case .ultraviolet: return "ProArt"
        case .anniversary: return "20th Anniversary"
        case .custom: return "Custom Background"
        }
    }

    var chineseName: String {
        switch self {
        case .crimson: return "ROG"
        case .cyan: return "ASUS PRIME"
        case .volt: return "TUF GAMING"
        case .ultraviolet: return "ProArt"
        case .anniversary: return L("20 周年")
        case .custom: return L("自定义背景")
        }
    }

    var primary: Color {
        switch self {
        case .crimson: return Color(hex: 0xFF0033)
        case .cyan: return Color(hex: 0x00C9B7)
        case .volt: return Color(hex: 0xE4B05F)
        case .ultraviolet: return Color(hex: 0xC88A55)
        case .anniversary: return Color(hex: 0xCDB270)
        case .custom: return Color(hex: Self.customAccentHex)
        }
    }

    var secondary: Color {
        switch self {
        case .crimson: return Color(hex: 0xFF5A70)
        case .cyan: return Color(hex: 0x51E3CF)
        case .volt: return Color(hex: 0xF2D397)
        case .ultraviolet: return Color(hex: 0xE3AE7A)
        case .anniversary: return Color(hex: 0xE2D098)
        case .custom:
            let hex = Self.customAccentHex
            let r = Double((hex >> 16) & 0xFF)
            let g = Double((hex >> 8) & 0xFF)
            let b = Double(hex & 0xFF)
            return Color(.sRGB, red: (r + (255 - r) * 0.28) / 255,
                         green: (g + (255 - g) * 0.28) / 255,
                         blue: (b + (255 - b) * 0.28) / 255)
        }
    }

    var nsColor: NSColor {
        switch self {
        case .crimson: return NSColor(hex: 0xFF0033)
        case .cyan: return NSColor(hex: 0x00C9B7)
        case .volt: return NSColor(hex: 0xE4B05F)
        case .ultraviolet: return NSColor(hex: 0xC88A55)
        case .anniversary: return NSColor(hex: 0xCDB270)
        case .custom: return NSColor(hex: Self.customAccentHex)
        }
    }
}

// MARK: - Palette

enum Pal {
    // Every palette entry is a dynamic NSColor, so the whole app follows the
    // selected appearance without rewriting the views.
    static let bg0 = adaptive(light: 0xF2F2EE, dark: 0x0A0A0A)
    static let bg1 = adaptive(light: 0xEAEAE5, dark: 0x0D0D0D)
    static let sidebar = adaptive(light: 0xF7F7F4, dark: 0x0A0A0A)
    static let panel = adaptive(light: 0xFFFFFF, dark: 0x121212)
    static let panelRaised = adaptive(light: 0xFFFFFF, dark: 0x161616)
    static let panelHover = adaptive(light: 0xEDEDE9, dark: 0x1C1C1C)
    static let border = overlay(0.075)
    static let borderStrong = overlay(0.16)
    static let textPrimary = adaptive(light: 0x1C1C1E, dark: 0xF4F4F4)
    static let textSecondary = adaptive(light: 0x58585C, dark: 0xB4B4B4)
    static let textTertiary = adaptive(light: 0x8D8D93, dark: 0x7C7C7C)
    static let success = adaptive(light: 0x158C50, dark: 0x3BE88B)
    static let warning = adaptive(light: 0xC28314, dark: 0xFFC24B)
    static let danger = adaptive(light: 0xD12C46, dark: 0xFF4D6D)
    static let info = adaptive(light: 0x2B6FD6, dark: 0x4DA3FF)

    static let mono = Font.system(size: 12, weight: .medium, design: .monospaced)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }

    /// Translucent separators / fills: white in dark mode, ink-black in light mode.
    static func overlay(_ opacity: Double) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return (isDark ? NSColor.white : NSColor.black).withAlphaComponent(opacity)
        })
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case dark
    case light
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return L("深色模式")
        case .light: return L("浅色模式")
        case .system: return L("根据系统设置")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    var windowAppearance: NSAppearance? {
        switch self {
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        case .system: return nil
        }
    }
}

// MARK: - Environment accent (injected from AppState so all subviews react)

private struct AccentKey: EnvironmentKey {
    static let defaultValue: AccentTheme = .crimson
}

extension EnvironmentValues {
    var accent: AccentTheme {
        get { self[AccentKey.self] }
        set { self[AccentKey.self] = newValue }
    }
}

// MARK: - Reusable styling

struct PanelModifier: ViewModifier {
    var radius: CGFloat = 16
    var raised: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(raised ? Pal.panelRaised : Pal.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Pal.border, lineWidth: 1)
            )
    }
}

extension View {
    func panel(radius: CGFloat = 16, raised: Bool = false) -> some View {
        modifier(PanelModifier(radius: radius, raised: raised))
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var accent: AccentTheme = .crimson
    var trailing: AnyView? = nil

    init(_ title: String, subtitle: String? = nil, accent: AccentTheme = .crimson) {
        self.title = title
        self.subtitle = subtitle
        self.accent = accent
        self.trailing = nil
    }

    init<A: View>(_ title: String, subtitle: String? = nil, accent: AccentTheme = .crimson,
                  @ViewBuilder trailing: () -> A) {
        self.title = title
        self.subtitle = subtitle
        self.accent = accent
        self.trailing = AnyView(trailing())
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 24, weight: .heavy, design: .default))
                    .foregroundStyle(Pal.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                }
            }
            Spacer()
            if let trailing { trailing }
        }
    }
}

// MARK: - Small components

struct Tag: View {
    let text: String
    var color: Color = Pal.textSecondary

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .tracking(1.1)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(color.opacity(0.11))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(color.opacity(0.28), lineWidth: 1)
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

struct StatusDot: View {
    var color: Color
    var pulsing: Bool = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(color: color.opacity(pulsing ? 0.9 : 0.4), radius: pulsing ? 5 : 2)
    }
}

/// A slim labeled progress bar with optional gradient fill.
struct MeterBar: View {
    let value: Double          // 0...1
    var tint: Color
    var height: CGFloat = 4
    var track: Color = Color.white.opacity(0.06)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(LinearGradient(colors: [tint, tint.opacity(0.65)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, min(1, value)) * geo.size.width)
                    .shadow(color: tint.opacity(0.55), radius: 3, y: 0)
            }
        }
        .frame(height: height)
    }
}

/// ROG-style key-value row.
struct SpecRow: View {
    let label: String
    let value: String
    var mono: Bool = true

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Pal.textTertiary)
            Spacer(minLength: 12)
            Text(value)
                .font(mono ? Pal.mono : .system(size: 12, weight: .semibold))
                .foregroundStyle(Pal.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }
}

// MARK: - Buttons

struct GhostButtonStyle: ButtonStyle {
    var accent: Color = Pal.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(accent)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.11 : 0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .bold))
            .foregroundStyle(Color.black.opacity(0.92))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.78 : 1))
            )
            .shadow(color: tint.opacity(0.35), radius: 10, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
