#!/usr/bin/env swift
import AppKit

// Renders the app icon (1024×1024) using the ROG eye emblem.
// Usage: swift scripts/make_icon.swift <output.png>   (run from the project root)

func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255
    let g = CGFloat((hex >> 8) & 0xFF) / 255
    let b = CGFloat(hex & 0xFF) / 255
    return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
}

let canvas = 1024
let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "appicon_1024.png"
let logoURL = URL(fileURLWithPath: "Resources/ROGEye.svg")
guard let logo = NSImage(contentsOf: logoURL) else { fatalError("Missing \(logoURL.path) — run from the project root") }

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: canvas, pixelsHigh: canvas,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else { fatalError("Could not create bitmap") }
rep.size = NSSize(width: canvas, height: canvas)
guard let context = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("No context") }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high
let cg = context.cgContext

NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: canvas, height: canvas).fill()

// macOS-style rounded square.
let inset: CGFloat = 82
let bgRect = NSRect(x: inset, y: inset, width: CGFloat(canvas) - inset * 2, height: CGFloat(canvas) - inset * 2)
let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: 186, yRadius: 186)
NSGradient(colors: [color(0x1D2434), color(0x0C0E15), color(0x05060A)])!.draw(in: bgPath, angle: -70)

cg.saveGState()
bgPath.addClip()

// Crimson glow behind the emblem.
let glowColors = [color(0xFF0033, alpha: 0.48).cgColor, color(0xFF0033, alpha: 0.0).cgColor] as CFArray
if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0, 1]) {
    cg.drawRadialGradient(glow,
                          startCenter: CGPoint(x: 512, y: 500), startRadius: 10,
                          endCenter: CGPoint(x: 512, y: 500), endRadius: 500,
                          options: [])
}

// Fine technical grid.
cg.setStrokeColor(color(0xFFFFFF, alpha: 0.025).cgColor)
cg.setLineWidth(2)
let grid = CGMutablePath()
for x in stride(from: 0, through: 1024, by: 64) {
    grid.move(to: CGPoint(x: x, y: 82)); grid.addLine(to: CGPoint(x: x, y: 942))
}
for y in stride(from: 0, through: 1024, by: 64) {
    grid.move(to: CGPoint(x: 82, y: y)); grid.addLine(to: CGPoint(x: 942, y: y))
}
cg.addPath(grid); cg.strokePath()
cg.restoreGState()

// ROG eye emblem, centred and wide.
let logoRect = NSRect(x: 152, y: 154, width: 720, height: 720)
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: -20), blur: 85,
             color: color(0xFF0033, alpha: 0.7).cgColor)
logo.draw(in: logoRect, from: .zero, operation: .sourceOver, fraction: 1.0,
          respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
cg.restoreGState()
logo.draw(in: logoRect, from: .zero, operation: .sourceOver, fraction: 1.0,
          respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])

// Thin border.
color(0xFFFFFF, alpha: 0.10).setStroke()
let border = NSBezierPath(roundedRect: bgRect.insetBy(dx: 2, dy: 2), xRadius: 184, yRadius: 184)
border.lineWidth = 3
border.stroke()

NSGraphicsContext.restoreGraphicsState()
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("No PNG data") }
try png.write(to: URL(fileURLWithPath: outputPath))
print("wrote \(outputPath)")
