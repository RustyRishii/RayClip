#!/usr/bin/env swift

import AppKit
import Foundation

private func argument(after key: String) -> String? {
    guard let index = CommandLine.arguments.firstIndex(of: key),
          CommandLine.arguments.indices.contains(index + 1) else {
        return nil
    }
    return CommandLine.arguments[index + 1]
}

private let iconsetPath = argument(after: "--iconset") ?? "Packaging/Rayclip.iconset"
private let backgroundPath = argument(after: "--background") ?? "Packaging/dmg-background.tiff"
private let icnsPath = argument(after: "--icns")

private let fileManager = FileManager.default
try fileManager.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)
try fileManager.createDirectory(
    atPath: URL(fileURLWithPath: backgroundPath).deletingLastPathComponent().path,
    withIntermediateDirectories: true
)

private func bitmap(width: Int, height: Int, logicalSize: NSSize? = nil, draw: (NSRect) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    let drawSize: NSSize
    if let logicalSize {
        rep.size = logicalSize
        drawSize = logicalSize
    } else {
        drawSize = NSSize(width: CGFloat(width), height: CGFloat(height))
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    draw(NSRect(x: 0, y: 0, width: drawSize.width, height: drawSize.height))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

private func writePNG(_ rep: NSBitmapImageRep, to path: String) throws {
    let url = URL(fileURLWithPath: path)
    try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "RayclipPackaging", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    try data.write(to: url, options: .atomic)
}

private func writeTIFF(_ rep: NSBitmapImageRep, to path: String) throws {
    let url = URL(fileURLWithPath: path)
    try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let image = NSImage(size: rep.size)
    image.addRepresentation(rep)
    guard let data = image.tiffRepresentation else {
        throw NSError(domain: "RayclipPackaging", code: 2, userInfo: [NSLocalizedDescriptionKey: "TIFF encoding failed"])
    }
    try data.write(to: url, options: .atomic)
}

private func appendFourCC(_ value: String, to data: inout Data) {
    data.append(contentsOf: value.utf8)
}

private func appendUInt32BE(_ value: Int, to data: inout Data) {
    var encoded = UInt32(value).bigEndian
    withUnsafeBytes(of: &encoded) { data.append(contentsOf: $0) }
}

private func writeICNS(from iconsetPath: String, to path: String) throws {
    let entries: [(type: String, file: String)] = [
        ("icp4", "icon_16x16.png"),
        ("icp5", "icon_32x32.png"),
        ("icp6", "icon_32x32@2x.png"),
        ("ic07", "icon_128x128.png"),
        ("ic08", "icon_256x256.png"),
        ("ic09", "icon_512x512.png"),
        ("ic10", "icon_512x512@2x.png")
    ]

    let chunks = try entries.map { entry -> (type: String, png: Data) in
        let url = URL(fileURLWithPath: iconsetPath).appendingPathComponent(entry.file)
        return (entry.type, try Data(contentsOf: url))
    }

    let totalLength = 8 + chunks.reduce(0) { $0 + 8 + $1.png.count }
    var output = Data()
    appendFourCC("icns", to: &output)
    appendUInt32BE(totalLength, to: &output)

    for chunk in chunks {
        appendFourCC(chunk.type, to: &output)
        appendUInt32BE(8 + chunk.png.count, to: &output)
        output.append(chunk.png)
    }

    let url = URL(fileURLWithPath: path)
    try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try output.write(to: url, options: .atomic)
}

private func drawPaperclip(in rect: NSRect, color: NSColor, lineWidth: CGFloat) {
    NSGraphicsContext.current?.cgContext.saveGState()
    NSGraphicsContext.current?.cgContext.translateBy(x: rect.midX, y: rect.midY)
    NSGraphicsContext.current?.cgContext.rotate(by: -0.62)

    color.setStroke()

    let outer = NSBezierPath(roundedRect: NSRect(
        x: -rect.width * 0.15,
        y: -rect.height * 0.34,
        width: rect.width * 0.30,
        height: rect.height * 0.68
    ), xRadius: rect.width * 0.15, yRadius: rect.width * 0.15)
    outer.lineWidth = lineWidth
    outer.lineCapStyle = .round
    outer.lineJoinStyle = .round
    outer.stroke()

    let inner = NSBezierPath()
    inner.move(to: NSPoint(x: 0, y: rect.height * 0.21))
    inner.line(to: NSPoint(x: 0, y: -rect.height * 0.27))
    inner.lineWidth = lineWidth
    inner.lineCapStyle = .round
    inner.stroke()

    NSGraphicsContext.current?.cgContext.restoreGState()
}

private func drawSymbol(_ name: String, in rect: NSRect, color: NSColor) -> Bool {
    guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: rect.height * 0.86, weight: .semibold)) else {
        return false
    }

    let tinted = NSImage(size: symbol.size)
    tinted.lockFocus()
    color.setFill()
    NSRect(origin: .zero, size: symbol.size).fill()
    symbol.draw(
        in: NSRect(origin: .zero, size: symbol.size),
        from: .zero,
        operation: .destinationIn,
        fraction: 1
    )
    tinted.unlockFocus()

    tinted.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
    return true
}

private func drawInstallArrow(scale: CGFloat) {
    let stroke = NSColor(calibratedWhite: 0.02, alpha: 1)
    let start = NSPoint(x: 372 * scale, y: 288 * scale)
    let control1 = NSPoint(x: 420 * scale, y: 318 * scale)
    let control2 = NSPoint(x: 486 * scale, y: 318 * scale)
    let end = NSPoint(x: 540 * scale, y: 292 * scale)

    let body = NSBezierPath()
    body.move(to: start)
    body.curve(to: end, controlPoint1: control1, controlPoint2: control2)
    body.lineWidth = 4.25 * scale
    body.lineCapStyle = .round
    body.lineJoinStyle = .round
    stroke.setStroke()
    body.stroke()

    let tangent = atan2(end.y - control2.y, end.x - control2.x)
    let headLength: CGFloat = 29 * scale
    let headSpread: CGFloat = 0.62
    let head = NSBezierPath()
    for angle in [tangent + .pi - headSpread, tangent + .pi + headSpread] {
        head.move(to: end)
        head.line(to: NSPoint(
            x: end.x + cos(angle) * headLength,
            y: end.y + sin(angle) * headLength
        ))
    }
    head.lineWidth = 4.25 * scale
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.stroke()
}

private func renderIcon(size: Int) -> NSBitmapImageRep {
    bitmap(width: size, height: size) { rect in
        NSColor.clear.setFill()
        rect.fill()

        let inset = rect.width * 0.07
        let iconRect = rect.insetBy(dx: inset, dy: inset)
        let radius = rect.width * 0.23

        NSShadow().apply {
            $0.shadowColor = NSColor.black.withAlphaComponent(0.28)
            $0.shadowBlurRadius = rect.width * 0.07
            $0.shadowOffset = NSSize(width: 0, height: -rect.width * 0.025)
        }

        let background = NSBezierPath(roundedRect: iconRect, xRadius: radius, yRadius: radius)
        NSGradient(colors: [
            NSColor(calibratedWhite: 0.03, alpha: 1),
            NSColor(calibratedWhite: 0.15, alpha: 1)
        ])?.draw(in: background, angle: 90)

        NSShadow().set()
        let symbolRect = iconRect.insetBy(dx: rect.width * 0.22, dy: rect.height * 0.19)
        if !drawSymbol("paperclip", in: symbolRect, color: .white) {
            drawPaperclip(
                in: symbolRect,
                color: .white,
                lineWidth: rect.width * 0.065
            )
        }
    }
}

private func renderBackground() -> NSBitmapImageRep {
    let logicalWidth: CGFloat = 900
    let logicalHeight: CGFloat = 560
    let pixelScale: CGFloat = 2
    let width = Int(logicalWidth * pixelScale)
    let height = Int(logicalHeight * pixelScale)
    return bitmap(width: width, height: height, logicalSize: NSSize(width: logicalWidth, height: logicalHeight)) { rect in
        NSColor.white.setFill()
        rect.fill()

        drawInstallArrow(scale: 1)
    }
}

extension NSShadow {
    func apply(_ configure: (NSShadow) -> Void) {
        configure(self)
        set()
    }
}

let iconOutputs: [(name: String, pixels: Int)] = [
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

for output in iconOutputs {
    try writePNG(renderIcon(size: output.pixels), to: "\(iconsetPath)/\(output.name)")
}

let background = renderBackground()
if backgroundPath.lowercased().hasSuffix(".tiff") || backgroundPath.lowercased().hasSuffix(".tif") {
    try writeTIFF(background, to: backgroundPath)
} else {
    try writePNG(background, to: backgroundPath)
}

if let icnsPath {
    try writeICNS(from: iconsetPath, to: icnsPath)
}
