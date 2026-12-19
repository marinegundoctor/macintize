import AppKit
import CoreGraphics
import Foundation

// Procedural original macOS app icon generator for macintize.
// Renders a clean sapphire-to-indigo squircle with a stylized layered broom/spark mark.

let outputDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("App/Assets.xcassets/AppIcon.appiconset", isDirectory: true)

try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

let specs: [(name: String, size: Int, scale: Int, idiomSize: String)] = [
    ("icon_16x16.png", 16, 1, "16x16"),
    ("icon_16x16@2x.png", 32, 2, "16x16"),
    ("icon_32x32.png", 32, 1, "32x32"),
    ("icon_32x32@2x.png", 64, 2, "32x32"),
    ("icon_128x128.png", 128, 1, "128x128"),
    ("icon_128x128@2x.png", 256, 2, "128x128"),
    ("icon_256x256.png", 256, 1, "256x256"),
    ("icon_256x256@2x.png", 512, 2, "256x256"),
    ("icon_512x512.png", 512, 1, "512x512"),
    ("icon_512x512@2x.png", 1024, 2, "512x512")
]

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS standard icon inset + continuous rounded rect
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = rect.width * 0.2237
    let squircle = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Outer subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.04, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.07, green: 0.14, blue: 0.31, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient background clipped to squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.11, green: 0.24, blue: 0.56, alpha: 1.0),
        CGColor(red: 0.05, green: 0.42, blue: 0.72, alpha: 1.0),
        CGColor(red: 0.10, green: 0.67, blue: 0.78, alpha: 1.0)
    ] as CFArray
    let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: rect.minX, y: rect.minY),
        end: CGPoint(x: rect.maxX, y: rect.maxY),
        options: []
    )

    // Subtle top specular highlight
    let highlightColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.26),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    let hlGradient = CGGradient(colorsSpace: colorSpace, colors: highlightColors, locations: [0.0, 1.0])!
    ctx.drawRadialGradient(
        hlGradient,
        startCenter: CGPoint(x: s * 0.5, y: s * 0.88),
        startRadius: s * 0.02,
        endCenter: CGPoint(x: s * 0.5, y: s * 0.72),
        endRadius: s * 0.52,
        options: []
    )

    // Stylized geometric "M" / layered clean-slate prism mark
    let strokeWidth = max(1.0, s * 0.068)
    let leftX = s * 0.27
    let rightX = s * 0.73
    let bottomY = s * 0.28
    let topY = s * 0.67
    let midY = s * 0.43

    // Back translucent glass disc
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.12))
    ctx.fillEllipse(in: CGRect(x: s * 0.21, y: s * 0.21, width: s * 0.58, height: s * 0.58))

    // Crisp white M monogram representing macintize
    let mPath = CGMutablePath()
    mPath.move(to: CGPoint(x: leftX, y: bottomY))
    mPath.addLine(to: CGPoint(x: leftX, y: topY))
    mPath.addLine(to: CGPoint(x: s * 0.50, y: midY))
    mPath.addLine(to: CGPoint(x: rightX, y: topY))
    mPath.addLine(to: CGPoint(x: rightX, y: bottomY))

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: CGColor(red: 0.02, green: 0.08, blue: 0.2, alpha: 0.35))
    ctx.addPath(mPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.96))
    ctx.setLineWidth(strokeWidth)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // Four-point sparkle accent at top right
    let cx = s * 0.74
    let cy = s * 0.76
    let rOuter = s * 0.082
    let rInner = s * 0.022
    let spark = CGMutablePath()
    for i in 0..<8 {
        let angle = CGFloat(i) * (.pi / 4.0)
        let r = (i % 2 == 0) ? rOuter : rInner
        let pt = CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r)
        if i == 0 { spark.move(to: pt) } else { spark.addLine(to: pt) }
    }
    spark.closeSubpath()
    ctx.addPath(spark)
    ctx.setFillColor(CGColor(red: 0.93, green: 0.99, blue: 1.0, alpha: 0.95))
    ctx.fillPath()

    ctx.restoreGState()

    // Crisp glass inner rim
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.24))
    ctx.setLineWidth(max(1.0, s * 0.01))
    ctx.strokePath()

    let cgImage = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])!
}

var imagesJSON: [[String: String]] = []
for spec in specs {
    let data = renderIcon(size: spec.size)
    let fileURL = outputDir.appendingPathComponent(spec.name)
    try data.write(to: fileURL)
    imagesJSON.append([
        "filename": spec.name,
        "idiom": "mac",
        "scale": "\(spec.scale)x",
        "size": spec.idiomSize
    ])
}

let contents: [String: Any] = [
    "images": imagesJSON,
    "info": [
        "author": "xcode",
        "version": 1
    ]
]
let jsonData = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try jsonData.write(to: outputDir.appendingPathComponent("Contents.json"))

// Root Assets.xcassets Contents.json
let rootContents: [String: Any] = ["info": ["author": "xcode", "version": 1]]
let rootData = try JSONSerialization.data(withJSONObject: rootContents, options: [.prettyPrinted, .sortedKeys])
try rootData.write(to: outputDir.deletingLastPathComponent().appendingPathComponent("Contents.json"))

print("Generated macintize AppIcon set (\(specs.count) PNGs).")
