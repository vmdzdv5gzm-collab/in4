import AppKit
import Foundation

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: make_icon.swift <output-dir>\n", stderr)
    exit(1)
}

let outDir = URL(fileURLWithPath: args[1], isDirectory: true)

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: s, height: s)

    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx

    let inset = s * 0.09
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = s * 0.22
    let bgPath = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)

    // Deep graphite-indigo gradient
    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.09, green: 0.11, blue: 0.18, alpha: 1.0),
        NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.10, alpha: 1.0)
    ])!
    grad.draw(in: bgPath, angle: -90)

    // Subtle glass rim
    NSColor(calibratedWhite: 1.0, alpha: 0.16).setStroke()
    bgPath.lineWidth = max(1, s * 0.015)
    bgPath.stroke()

    // Inner ambient glow
    let glowRect = NSRect(x: s * 0.18, y: s * 0.45, width: s * 0.64, height: s * 0.38)
    let glowPath = NSBezierPath(ovalIn: glowRect)
    let glowGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.28),
        NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.0)
    ])!
    glowGrad.draw(in: glowPath, relativeCenterPosition: .zero)

    // Crisp 4-bar pulse motif representing "in4"
    let barColors: [NSColor] = [
        NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 1.0),
        NSColor(calibratedRed: 0.49, green: 0.47, blue: 0.99, alpha: 1.0),
        NSColor(calibratedRed: 0.20, green: 0.83, blue: 0.60, alpha: 1.0),
        NSColor(calibratedRed: 0.98, green: 0.75, blue: 0.14, alpha: 1.0)
    ]
    let barHeights: [CGFloat] = [0.22, 0.38, 0.30, 0.46]
    let barWidth = s * 0.085
    let gap = s * 0.045
    let totalW = barWidth * 4 + gap * 3
    let startX = (s - totalW) / 2
    let baseY = s * 0.24

    for i in 0..<4 {
        let h = s * barHeights[i]
        let x = startX + CGFloat(i) * (barWidth + gap)
        let barRect = NSRect(x: x, y: baseY, width: barWidth, height: h)
        let path = NSBezierPath(roundedRect: barRect, xRadius: barWidth * 0.45, yRadius: barWidth * 0.45)
        barColors[i].setFill()
        path.fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

// Pure-Swift ICNS writer (embeds PNG payloads directly using standard Apple OSTypes)
let icnsEntries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var body = Data()
var cache: [Int: Data] = [:]

for (tag, size) in icnsEntries {
    let pngData: Data?
    if let cached = cache[size] {
        pngData = cached
    } else if let rendered = renderIcon(size: size) {
        cache[size] = rendered
        pngData = rendered
    } else {
        pngData = nil
    }
    guard let data = pngData else { continue }
    body.append(contentsOf: tag.utf8.prefix(4))
    var chunkLen = UInt32(8 + data.count).bigEndian
    withUnsafeBytes(of: &chunkLen) { body.append(contentsOf: $0) }
    body.append(data)
}

var icnsData = Data()
icnsData.append(contentsOf: "icns".utf8)
var totalLen = UInt32(8 + body.count).bigEndian
withUnsafeBytes(of: &totalLen) { icnsData.append(contentsOf: $0) }
icnsData.append(body)

let icnsURL = outDir.appendingPathComponent("AppIcon.icns")
try icnsData.write(to: icnsURL, options: .atomic)
print("Generated \(icnsURL.path) (\(icnsData.count) bytes)")
