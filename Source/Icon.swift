import AppKit

// Reproducible, resolution-independent Jarvis mark. No external fonts or assets.
@MainActor func makeJarvisIconSet(_ directory: URL) throws {
    let fm = FileManager.default
    try fm.createDirectory(at: directory, withIntermediateDirectories: false)
    for logical in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let px = logical * scale
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0),
                let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
                throw NSError(domain: "JarvisIcon", code: 1)
            }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            let factor = CGFloat(px) / 1024
            let transform = AffineTransform(scale: factor)
            (transform as NSAffineTransform).concat()
            NSColor.clear.setFill()
            NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 70, y: 70, width: 884, height: 884),
                xRadius: 205, yRadius: 205).fill()
            // Bold monoline J, optically centered, with rounded ends.
            NSColor.white.setStroke()
            let glyph = NSBezierPath()
            glyph.lineWidth = 110
            glyph.lineCapStyle = .round
            glyph.lineJoinStyle = .round
            glyph.move(to: NSPoint(x: 435, y: 727))
            glyph.line(to: NSPoint(x: 668, y: 727))
            glyph.line(to: NSPoint(x: 668, y: 454))
            glyph.curve(to: NSPoint(x: 488, y: 287), controlPoint1: NSPoint(x: 668, y: 342),
                controlPoint2: NSPoint(x: 602, y: 287))
            glyph.curve(to: NSPoint(x: 343, y: 385), controlPoint1: NSPoint(x: 422, y: 287),
                controlPoint2: NSPoint(x: 372, y: 321))
            glyph.stroke()
            NSGraphicsContext.restoreGraphicsState()
            guard let png = bitmap.representation(using: .png, properties: [:]) else {
                throw NSError(domain: "JarvisIcon", code: 2)
            }
            let name = "icon_\(logical)x\(logical)\(scale == 2 ? "@2x" : "").png"
            try png.write(to: directory.appendingPathComponent(name), options: Data.WritingOptions.withoutOverwriting)
        }
    }
}
