import SwiftUI
import AppKit

// MARK: - Accent themes

enum AccentTheme: String, CaseIterable, Identifiable, Codable {
    case crimson
    case cyan
    case volt
    case ultraviolet
    case anniversary

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .crimson: return "ROG"
        case .cyan: return "ASUS PRIME"
        case .volt: return "TUF GAMING"
        case .ultraviolet: return "ProArt"
        case .anniversary: return "20th Anniversary"
        }
    }

    var chineseName: String {
        switch self {
        case .crimson: return "ROG"
        case .cyan: return "ASUS PRIME"
        case .volt: return "TUF GAMING"
        case .ultraviolet: return "ProArt"
        case .anniversary: return "20 周年"
        }
    }

    var primary: Color {
        switch self {
        case .crimson: return Color(hex: 0xFF0033)
        case .cyan: return Color(hex: 0x00C9B7)
        case .volt: return Color(hex: 0xE4B05F)
        case .ultraviolet: return Color(hex: 0xC88A55)
        case .anniversary: return Color(hex: 0xCDB270)
        }
    }

    var secondary: Color {
        switch self {
        case .crimson: return Color(hex: 0xFF5A70)
        case .cyan: return Color(hex: 0x51E3CF)
        case .volt: return Color(hex: 0xF2D397)
        case .ultraviolet: return Color(hex: 0xE3AE7A)
        case .anniversary: return Color(hex: 0xE2D098)
        }
    }

    var nsColor: NSColor {
        switch self {
        case .crimson: return NSColor(hex: 0xFF0033)
        case .cyan: return NSColor(hex: 0x00C9B7)
        case .volt: return NSColor(hex: 0xE4B05F)
        case .ultraviolet: return NSColor(hex: 0xC88A55)
        case .anniversary: return NSColor(hex: 0xCDB270)
        }
    }
}

// MARK: - Palette

enum Pal {
    static let bg0 = Color(hex: 0x0A0A0A)
    static let bg1 = Color(hex: 0x0D0D0D)
    static let sidebar = Color(hex: 0x0A0A0A)
    static let panel = Color(hex: 0x121212)
    static let panelRaised = Color(hex: 0x161616)
    static let panelHover = Color(hex: 0x1C1C1C)
    static let border = Color.white.opacity(0.075)
    static let borderStrong = Color.white.opacity(0.16)
    static let textPrimary = Color(hex: 0xF4F4F4)
    static let textSecondary = Color(hex: 0xB4B4B4)
    static let textTertiary = Color(hex: 0x7C7C7C)
    static let success = Color(hex: 0x3BE88B)
    static let warning = Color(hex: 0xFFC24B)
    static let danger = Color(hex: 0xFF4D6D)
    static let info = Color(hex: 0x4DA3FF)

    static let mono = Font.system(size: 12, weight: .medium, design: .monospaced)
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
