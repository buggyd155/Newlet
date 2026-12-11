import AppKit

enum BrandMark {
    static func image(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            let bounds = NSRect(x: size * 0.24, y: size * 0.15, width: size * 0.52, height: size * 0.71)
            let radius = bounds.width * 0.48
            let shell = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
            NSColor(srgbRed: 0.98, green: 0.99, blue: 1, alpha: 1).setFill()
            shell.fill()

            NSGraphicsContext.saveGraphicsState()
            shell.addClip()
            NSColor(srgbRed: 0.15, green: 0.50, blue: 0.97, alpha: 1).setFill()
            NSBezierPath(rect: NSRect(
                x: bounds.midX, y: bounds.minY, width: bounds.width / 2, height: bounds.height * 0.45
            )).fill()
            NSGraphicsContext.restoreGraphicsState()

            NSColor(srgbRed: 0.16, green: 0.23, blue: 0.31, alpha: 1).setStroke()
            shell.lineWidth = max(1, size * 0.024)
            shell.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}
