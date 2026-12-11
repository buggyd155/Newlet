import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let suppliedIcon: NSImage?
if CommandLine.arguments.count == 3 {
    guard let image = NSImage(contentsOfFile: CommandLine.arguments[2]),
          image.size.width > 0, image.size.width == image.size.height else {
        fputs("AppIcon.png 必须是可读取的正方形图片。\n", stderr)
        exit(2)
    }
    suppliedIcon = image
} else {
    suppliedIcon = nil
}
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else {
            fatalError("无法绘制 Newlet 图标")
        }
        let canvas = NSRect(x: 0, y: 0, width: pixels, height: pixels)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        let icon = suppliedIcon ?? BrandMark.image(size: CGFloat(pixels))
        icon.draw(in: canvas)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            fatalError("无法编码 Newlet 图标")
        }
        let suffix = scale == 2 ? "@2x" : ""
        try png.write(to: directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
