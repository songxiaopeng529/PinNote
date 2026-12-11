import AppKit
import Foundation

let iconsetPath = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data? {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(pixelSize)
    let pad = s * 0.095
    let rect = NSRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let radius = rect.width * 0.225
    let bgPath = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.16, green: 0.45, blue: 0.98, alpha: 1.0),
        NSColor(calibratedRed: 0.44, green: 0.27, blue: 0.95, alpha: 1.0)
    ])!
    gradient.draw(in: bgPath, angle: -55)

    // Note card inside
    let cardW = rect.width * 0.56
    let cardH = rect.height * 0.60
    let cardRect = NSRect(
        x: rect.midX - cardW / 2,
        y: rect.midY - cardH / 2 - s * 0.01,
        width: cardW,
        height: cardH
    )
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: cardW * 0.16, yRadius: cardW * 0.16)
    NSColor(calibratedWhite: 1.0, alpha: 0.95).setFill()
    cardPath.fill()

    // Accent lines on note card
    let lineColor = NSColor(calibratedRed: 0.25, green: 0.42, blue: 0.96, alpha: 0.85)
    lineColor.setFill()
    let lineH = cardH * 0.085
    let lineX = cardRect.minX + cardW * 0.16
    for i in 0..<3 {
        let wFactor: CGFloat = (i == 2) ? 0.45 : 0.68
        let y = cardRect.maxY - cardH * (0.30 + CGFloat(i) * 0.20)
        let lRect = NSRect(x: lineX, y: y, width: cardW * wFactor, height: lineH)
        NSBezierPath(roundedRect: lRect, xRadius: lineH / 2, yRadius: lineH / 2).fill()
    }

    // Orange pin badge dot at top-right of card
    let dotR = cardW * 0.13
    let dotRect = NSRect(
        x: cardRect.maxX - dotR * 1.1,
        y: cardRect.maxY - dotR * 1.1,
        width: dotR * 2,
        height: dotR * 2
    )
    NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.12, alpha: 1.0).setFill()
    NSBezierPath(ovalIn: dotRect).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    if let data = renderIcon(pixelSize: px) {
        let url = URL(fileURLWithPath: iconsetPath).appendingPathComponent(name)
        try? data.write(to: url)
    }
}
