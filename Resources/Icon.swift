import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        let background = NSBezierPath(
            roundedRect: CGRect(x: 80, y: 80, width: 864, height: 864), xRadius: 195, yRadius: 195)
        NSGradient(
            starting: NSColor(srgbRed: 0.05, green: 0.23, blue: 0.44, alpha: 1),
            ending: NSColor(srgbRed: 0.06, green: 0.65, blue: 0.71, alpha: 1))!.draw(in: background, angle: 70)
        let branch = NSBezierPath()
        branch.lineWidth = 55
        branch.lineJoinStyle = .round
        branch.move(to: NSPoint(x: 512, y: 705))
        branch.line(to: NSPoint(x: 512, y: 316))
        branch.move(to: NSPoint(x: 265, y: 316))
        branch.line(to: NSPoint(x: 265, y: 502))
        branch.line(to: NSPoint(x: 759, y: 502))
        branch.line(to: NSPoint(x: 759, y: 316))
        NSColor.white.setStroke()
        branch.stroke()
        for x in [265, 512, 759] {
            NSColor.white.setFill()
            NSBezierPath(
                roundedRect: NSRect(x: CGFloat(x) - 82, y: 231, width: 164, height: 164), xRadius: 47, yRadius: 47
            ).fill()
        }
        NSColor(srgbRed: 0.54, green: 1, blue: 0.85, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 400, y: 604, width: 224, height: 207), xRadius: 60, yRadius: 60).fill()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
