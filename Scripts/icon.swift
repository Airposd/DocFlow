import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let width = size * scale
        let context = CGContext(data: nil, width: width, height: width, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let factor = CGFloat(width) / 1024
        context.scaleBy(x: factor, y: factor)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let tile = NSBezierPath(roundedRect: NSRect(x: 94, y: 94, width: 836, height: 836), xRadius: 194, yRadius: 194)
        let deep = NSColor(srgbRed: 0.02, green: 0.28, blue: 0.36, alpha: 1)
        let teal = NSColor(srgbRed: 0.07, green: 0.73, blue: 0.64, alpha: 1)
        NSGradient(starting: deep, ending: teal)!.draw(in: tile, angle: 70)
        for (i, offset) in [68, 0].enumerated() {
            NSColor.white.withAlphaComponent(i == 0 ? 0.52 : 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: 283 + offset, y: 237 + offset, width: 390, height: 486),
                         xRadius: 56, yRadius: 56).fill()
        }
        let check = NSBezierPath()
        check.move(to: NSPoint(x: 370, y: 482))
        check.line(to: NSPoint(x: 455, y: 397))
        check.line(to: NSPoint(x: 600, y: 556))
        check.lineWidth = 50
        check.lineCapStyle = .round
        check.lineJoinStyle = .round
        deep.setStroke()
        check.stroke()
        let rep = NSBitmapImageRep(cgImage: context.makeImage()!)
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: directory.appending(path: name))
        NSGraphicsContext.current = nil
    }
}
