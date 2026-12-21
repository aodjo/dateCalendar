// SPDX-License-Identifier: GPL-3.0-only
import AppKit

// Render the app bundle icon at each native size, including the small drag preview.
let destination = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = context
        let factor = CGFloat(pixels) / 100
        context.cgContext.scaleBy(x: factor, y: factor)
        let tile = NSBezierPath(roundedRect: NSRect(x: 9, y: 9, width: 82, height: 82), xRadius: 19, yRadius: 19)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.2)
        shadow.shadowBlurRadius = 3 * factor
        shadow.shadowOffset = NSSize(width: 0, height: -2 * factor)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.white.setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        tile.addClip()
        NSGradient(starting: .white, ending: NSColor(white: 0.91, alpha: 1))!.draw(in: tile, angle: -90)
        NSGradient(starting: NSColor(srgbRed: 1, green: 0.38, blue: 0.31, alpha: 1),
                   ending: NSColor(srgbRed: 0.93, green: 0.12, blue: 0.24, alpha: 1))!
            .draw(in: NSRect(x: 9, y: 65, width: 82, height: 26), angle: -90)
        NSColor.white.setFill()
        for x in [30, 70] {
            NSBezierPath(roundedRect: NSRect(x: x - 3, y: 73, width: 6, height: 11), xRadius: 3, yRadius: 3).fill()
        }
        for i in 0..<9 {
            let color = i == 4 ? NSColor(srgbRed: 1, green: 0.2, blue: 0.25, alpha: 1)
                : NSColor(srgbRed: 0.13, green: 0.19, blue: 0.28, alpha: 1)
            color.setFill()
            let radius = i == 4 ? 7 : 4
            NSBezierPath(ovalIn: NSRect(x: 30 + (i % 3) * 20 - radius, y: 21 + (i / 3) * 16 - radius,
                                        width: radius * 2, height: radius * 2)).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let url = destination.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        try rep.representation(using: .png, properties: [:])!.write(to: url)
    }
}
