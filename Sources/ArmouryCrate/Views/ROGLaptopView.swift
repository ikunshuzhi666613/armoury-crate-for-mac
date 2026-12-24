import SwiftUI

/// A hand-drawn ROG laptop used as the hero illustration on the Home page.
/// Everything is vector SwiftUI (no external artwork), so it stays crisp at any scale.
struct ROGLaptopView: View {
    var accent: AccentTheme

    var body: some View {
        ZStack {
            underglow
            VStack(spacing: 0) {
                lid
                hinge
                deck
            }
        }
        .frame(width: 316, height: 210)
    }

    // MARK: Under-glow

    private var underglow: some View {
        ZStack {
            Ellipse()
                .fill(
                    RadialGradient(colors: [accent.primary.opacity(0.42), accent.primary.opacity(0.0)],
                                   center: .center, startRadius: 2, endRadius: 150)
                )
                .frame(width: 320, height: 140)
                .offset(y: 46)
                .blur(radius: 8)
            Ellipse()
                .fill(Color.black.opacity(0.55))
                .frame(width: 270, height: 18)
                .offset(y: 88)
                .blur(radius: 8)
        }
    }

    // MARK: Screen lid

    private var lid: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(colors: [Color(hex: 0x2A3241), Color(hex: 0x11151E), Color(hex: 0x06080D)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(
                    LinearGradient(colors: [Color(hex: 0x111A28), Color(hex: 0x080B12)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .padding(7)

            screen
                .padding(14)

            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)

            // Screen reflection
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    LinearGradient(colors: [Color.white.opacity(0.09), Color.white.opacity(0.0)],
                                   startPoint: .topLeading, endPoint: .center)
                )
                .padding(8)
                .allowsHitTesting(false)
        }
        .frame(width: 284, height: 148)
        .shadow(color: .black.opacity(0.6), radius: 9, y: 4)
        .overlay(alignment: .top) {
            Circle()
                .fill(Color.white.opacity(0.25))
                .frame(width: 3, height: 3)
                .padding(.top, 3)
        }
    }

    private var screen: some View {
        ZStack {
            // Accent glow in the top-left corner.
            RadialGradient(colors: [accent.primary.opacity(0.34), .clear],
                           center: .topLeading, startRadius: 5, endRadius: 190)

            // Faint diagonal stripe motif.
            Canvas { context, size in
                var path = Path()
                for offset in stride(from: -size.height, to: size.width, by: 22) {
                    path.move(to: CGPoint(x: offset, y: size.height))
                    path.addLine(to: CGPoint(x: offset + size.height, y: 0))
                }
                context.stroke(path, with: .color(.white.opacity(0.028)), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("ROG")
                            .font(.system(size: 43, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(
                                LinearGradient(colors: [Pal.textPrimary, accent.primary],
                                               startPoint: .top, endPoint: .bottom)
                            )
                            .shadow(color: accent.primary.opacity(0.55), radius: 7)
                            .fixedSize()
                        Text("REPUBLIC OF GAMERS")
                            .font(.system(size: 6.3, weight: .bold, design: .monospaced))
                            .tracking(1.35)
                            .foregroundStyle(Pal.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    LogoMark(accent: accent, size: 44)
                        .opacity(0.95)
                }

                Spacer(minLength: 0)

                HStack(spacing: 4) {
                    screenPill("ARMOURY CRATE", tint: accent.primary)
                    screenPill("TURBO", tint: Pal.warning)
                    Spacer(minLength: 0)
                    Text("16\" · 2.5K")
                        .font(.system(size: 6.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Pal.textTertiary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 3.5))
    }

    private func screenPill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 5.8, weight: .heavy, design: .monospaced))
            .tracking(0.6)
            .foregroundStyle(tint)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 2).fill(tint.opacity(0.15)))
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(tint.opacity(0.35), lineWidth: 0.5))
    }

    // MARK: Hinge

    private var hinge: some View {
        Capsule()
            .fill(
                LinearGradient(colors: [Color(hex: 0x3B455A), Color(hex: 0x12161E), Color(hex: 0x272F3D)],
                               startPoint: .leading, endPoint: .trailing)
            )
            .frame(width: 206, height: 4.5)
            .padding(.vertical, 1.2)
            .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
    }

    // MARK: Keyboard deck

    private var deck: some View {
        ZStack(alignment: .top) {
            LaptopDeckShape()
                .fill(
                    LinearGradient(colors: [Color(hex: 0x252D3C), Color(hex: 0x12161F), Color(hex: 0x080B10)],
                                   startPoint: .top, endPoint: .bottom)
                )
            LaptopDeckShape()
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)

            VStack(spacing: 0) {
                LaptopKeyboard(accent: accent)
                    .frame(height: 24)
                    .padding(.horizontal, 30)
                    .padding(.top, 5)

                RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                    .fill(Color.white.opacity(0.045))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6)
                    )
                    .frame(width: 70, height: 9)
                    .padding(.top, 3)
            }

            // Front light bar with underglow.
            Capsule()
                .fill(
                    LinearGradient(colors: [accent.primary.opacity(0.35), accent.primary, accent.secondary, accent.primary.opacity(0.35)],
                                   startPoint: .leading, endPoint: .trailing)
                )
                .frame(width: 242, height: 2.6)
                .shadow(color: accent.primary.opacity(0.9), radius: 5)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 1.4)
        }
        .frame(width: 318, height: 50)
        .shadow(color: .black.opacity(0.55), radius: 7, y: 4)
    }
}

/// Trapezoid with rounded corners — the laptop keyboard deck seen slightly from the front.
struct LaptopDeckShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> LaptopDeckShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let topInset = r.width * 0.065
        let radius: CGFloat = 7
        var p = Path()
        p.move(to: CGPoint(x: r.minX + topInset + radius, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - topInset - radius, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - topInset, y: r.minY + radius),
                       control: CGPoint(x: r.maxX - topInset, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.maxX - radius, y: r.maxY),
                       control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - radius),
                       control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + topInset, y: r.minY + radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + topInset + radius, y: r.minY),
                       control: CGPoint(x: r.minX + topInset, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// Three rows of stylised per-key RGB keycaps drawn with Canvas.
struct LaptopKeyboard: View {
    var accent: AccentTheme

    var body: some View {
        Canvas { context, size in
            let rows = 3
            let cols = 15
            let gap: CGFloat = 1.6
            let keyW = (size.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
            let keyH = (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)

            for row in 0..<rows {
                for col in 0..<cols {
                    let rect = CGRect(x: CGFloat(col) * (keyW + gap),
                                      y: CGFloat(row) * (keyH + gap),
                                      width: keyW, height: keyH)
                    let key = Path(roundedRect: rect, cornerRadius: 1.0)
                    context.fill(key, with: .color(Color(hex: 0x2D3545)))

                    // Subtle Aura-style per-key lighting.
                    let lit = (col * 3 + row * 5) % 11
                    if lit < 4 {
                        let tint = lit < 2 ? accent.primary : accent.secondary
                        context.fill(key, with: .color(tint.opacity(lit == 0 ? 0.72 : 0.42)))
                    } else if lit == 4 {
                        context.fill(key, with: .color(Color.white.opacity(0.10)))
                    }
                }
            }
        }
        .clipped()
    }
}
