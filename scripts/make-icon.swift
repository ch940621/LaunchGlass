import AppKit
import CoreGraphics
import Foundation

// Generates a crisp macOS Tahoe Liquid Glass style app icon (1024×1024 PNG) for LaunchGlass.
let args = CommandLine.arguments
let outputPath = args.count > 1 ? args[1] : "LaunchGlassIcon.png"
let size: CGFloat = 1024
let px = Int(size)

guard let cs = CGColorSpace(name: CGColorSpace.displayP3),
      let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: px * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

// Continuous macOS app icon squircle inset
let inset: CGFloat = 100
let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let radius: CGFloat = rect.width * 0.225

func roundedRectPath(_ r: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// Soft outer drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -26), blur: 52, color: CGColor(colorSpace: cs, components: [0, 0, 0, 0.36])!)
ctx.addPath(roundedRectPath(rect, radius: radius))
ctx.setFillColor(CGColor(colorSpace: cs, components: [0.08, 0.14, 0.30, 1.0])!)
ctx.fillPath()
ctx.restoreGState()

// Clip to squircle for rich layered Liquid Glass background
ctx.saveGState()
ctx.addPath(roundedRectPath(rect, radius: radius))
ctx.clip()

// Deep iridescent sapphire-violet-cyan glass gradient
let bgColors = [
    CGColor(colorSpace: cs, components: [0.10, 0.18, 0.42, 1.0])!,
    CGColor(colorSpace: cs, components: [0.16, 0.34, 0.72, 1.0])!,
    CGColor(colorSpace: cs, components: [0.22, 0.58, 0.88, 1.0])!,
    CGColor(colorSpace: cs, components: [0.40, 0.76, 0.96, 1.0])!,
] as CFArray
let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.38, 0.72, 1.0])!
ctx.drawLinearGradient(
    bgGrad,
    start: CGPoint(x: rect.minX, y: rect.minY),
    end: CGPoint(x: rect.maxX, y: rect.maxY),
    options: []
)

// Radial luminous glass aura top-left
let glowColors = [
    CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.42])!,
    CGColor(colorSpace: cs, components: [0.65, 0.88, 1.0, 0.12])!,
    CGColor(colorSpace: cs, components: [0.65, 0.88, 1.0, 0.0])!,
] as CFArray
let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 0.55, 1.0])!
ctx.drawRadialGradient(
    glowGrad,
    startCenter: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.maxY - rect.height * 0.18),
    startRadius: 10,
    endCenter: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.maxY - rect.height * 0.18),
    endRadius: rect.width * 0.72,
    options: []
)

// Subtle bottom violet refraction glow
let bottomGlowColors = [
    CGColor(colorSpace: cs, components: [0.58, 0.32, 0.96, 0.38])!,
    CGColor(colorSpace: cs, components: [0.58, 0.32, 0.96, 0.0])!,
] as CFArray
let bottomGlow = CGGradient(colorsSpace: cs, colors: bottomGlowColors, locations: [0.0, 1.0])!
ctx.drawRadialGradient(
    bottomGlow,
    startCenter: CGPoint(x: rect.maxX - rect.width * 0.22, y: rect.minY + rect.height * 0.18),
    startRadius: 10,
    endCenter: CGPoint(x: rect.maxX - rect.width * 0.22, y: rect.minY + rect.height * 0.18),
    endRadius: rect.width * 0.55,
    options: []
)

// 3×3 frosted Liquid Glass app tiles inside
let gridInset: CGFloat = 138
let gridArea = rect.insetBy(dx: gridInset, dy: gridInset)
let gap: CGFloat = 46
let tileSize = (gridArea.width - gap * 2) / 3.0
let tileRadius = tileSize * 0.28

let tileTints: [[CGFloat]] = [
    [1.00, 1.00, 1.00, 0.92], [0.80, 0.94, 1.00, 0.88], [0.68, 0.96, 0.92, 0.88],
    [0.88, 0.84, 1.00, 0.88], [1.00, 1.00, 1.00, 0.96], [0.76, 0.88, 1.00, 0.88],
    [0.74, 0.92, 1.00, 0.86], [0.96, 0.82, 0.96, 0.88], [1.00, 0.96, 0.82, 0.90],
]

for row in 0..<3 {
    for col in 0..<3 {
        let idx = row * 3 + col
        let x = gridArea.minX + CGFloat(col) * (tileSize + gap)
        let y = gridArea.maxY - tileSize - CGFloat(row) * (tileSize + gap)
        let tileRect = CGRect(x: x, y: y, width: tileSize, height: tileSize)
        let tilePath = roundedRectPath(tileRect, radius: tileRadius)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: CGColor(colorSpace: cs, components: [0.03, 0.08, 0.20, 0.28])!)
        ctx.addPath(tilePath)
        let c = tileTints[idx]
        ctx.setFillColor(CGColor(colorSpace: cs, components: [c[0], c[1], c[2], c[3]])!)
        ctx.fillPath()
        ctx.restoreGState()

        // Specular top highlight rim on each tile
        ctx.saveGState()
        ctx.addPath(tilePath)
        ctx.setLineWidth(3.0)
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.65])!)
        ctx.strokePath()
        ctx.restoreGState()
    }
}

// Outer specular glass inner rim
ctx.addPath(roundedRectPath(rect.insetBy(dx: 3, dy: 3), radius: radius - 3))
ctx.setLineWidth(6)
ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.50])!)
ctx.strokePath()
ctx.restoreGState()

guard let cgImage = ctx.makeImage() else {
    fputs("Failed to make CGImage\n", stderr)
    exit(1)
}
let rep = NSBitmapImageRep(cgImage: cgImage)
guard let data = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}
try data.write(to: URL(fileURLWithPath: outputPath))
print("Generated icon at \(outputPath)")
