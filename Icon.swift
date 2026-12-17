import AppKit

// Generate a standard macOS iconset from a single 1024-point drawing.
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = graphics
    let ctx = graphics.cgContext
    let scale = CGFloat(pixels) / 1024
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: 512, y: 512)

    let tile = NSBezierPath()
    tile.move(to: .init(x: -126, y: 412))
    for _ in 0..<4 {
        tile.line(to: .init(x: 126, y: 412))
        tile.curve(to: .init(x: 412, y: 126), controlPoint1: .init(x: 356, y: 412),
                   controlPoint2: .init(x: 412, y: 356))
        tile.transform(using: AffineTransform(rotationByDegrees: 90))
    }
    tile.close()
    ctx.saveGState()
    ctx.setShadow(offset: .init(width: 0, height: -14 * scale), blur: 20 * scale,
                  color: NSColor.black.withAlphaComponent(0.26).cgColor)
    NSColor(calibratedRed: 0.04, green: 0.26, blue: 0.37, alpha: 1).setFill()
    tile.fill()
    ctx.restoreGState()
    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.03, green: 0.82, blue: 0.68, alpha: 1),
        NSColor(srgbRed: 0.01, green: 0.49, blue: 0.53, alpha: 1),
        NSColor(srgbRed: 0.03, green: 0.17, blue: 0.35, alpha: 1)
    ])!
    gradient.draw(in: tile, angle: -65)
    tile.lineWidth = 5
    NSColor.white.withAlphaComponent(0.2).setStroke()
    tile.stroke()

    let shield = NSBezierPath()
    shield.move(to: .init(x: -245, y: 167))
    shield.curve(to: .init(x: -218, y: 204), controlPoint1: .init(x: -245, y: 184),
                 controlPoint2: .init(x: -236, y: 198))
    shield.line(to: .init(x: -27, y: 276))
    shield.curve(to: .init(x: 27, y: 276), controlPoint1: .init(x: -8, y: 283),
                 controlPoint2: .init(x: 8, y: 283))
    shield.line(to: .init(x: 218, y: 204))
    shield.curve(to: .init(x: 245, y: 167), controlPoint1: .init(x: 236, y: 198),
                 controlPoint2: .init(x: 245, y: 184))
    shield.line(to: .init(x: 245, y: 28))
    shield.curve(to: .init(x: 0, y: -281), controlPoint1: .init(x: 245, y: -119),
                 controlPoint2: .init(x: 132, y: -237))
    shield.curve(to: .init(x: -245, y: 28), controlPoint1: .init(x: -132, y: -237),
                 controlPoint2: .init(x: -245, y: -119))
    shield.close()
    NSColor.white.setFill()
    shield.fill()

    ctx.translateBy(x: 0, y: 19)
    ctx.setLineWidth(pixels <= 32 ? 60 : 52)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for ink in [NSColor(srgbRed: 0.01, green: 0.45, blue: 0.48, alpha: 1),
                NSColor(srgbRed: 0.02, green: 0.29, blue: 0.41, alpha: 1)] {
        ctx.setStrokeColor(ink.cgColor)
        ctx.move(to: .init(x: -115, y: 72))
        ctx.addLine(to: .init(x: 115, y: 72))
        ctx.move(to: .init(x: 51, y: 136))
        ctx.addLine(to: .init(x: 115, y: 72))
        ctx.addLine(to: .init(x: 51, y: 8))
        ctx.strokePath()
        ctx.rotate(by: .pi)
    }
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    for density in [1, 2] {
        let name = "icon_\(size)x\(size)\(density == 2 ? "@2x" : "").png"
        try draw(size * density).write(to: folder.appendingPathComponent(name))
    }
}
