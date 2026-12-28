import AppKit
import ImageIO
import UniformTypeIdentifiers

// Render only the sanitised rows from the integration test. No screen or audio capture.
let prefix = "DEMO_TRACE "
var steps = [[String]]()
while let line = readLine() {
    if line.hasPrefix(prefix) {
        steps = try JSONDecoder().decode([[String]].self, from: Data(line.dropFirst(prefix.count).utf8))
    }
}
guard steps.count == 5, steps.allSatisfy({ $0.count == 5 }) else { fatalError("No verified demo trace") }
let url = URL(fileURLWithPath: "dist/DocFlow-demo.gif")
let gif = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, steps.count, nil)!
CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
let ink = NSColor(srgbRed: 0.07, green: 0.16, blue: 0.22, alpha: 1)
let green = NSColor(srgbRed: 0.03, green: 0.44, blue: 0.37, alpha: 1)
let gray = NSColor(srgbRed: 0.32, green: 0.39, blue: 0.45, alpha: 1)

func draw(_ text: String, x: Int, y: Int, size: CGFloat, color: NSColor, bold: Bool = false) {
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular),
                                                     .foregroundColor: color]
    (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: attributes)
}

for (i, row) in steps.enumerated() {
    let context = CGContext(data: nil, width: 960, height: 560, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let accent = i == 3 ? NSColor(srgbRed: 0.77, green: 0.31, blue: 0.06, alpha: 1) : green
    NSColor(srgbRed: 0.94, green: 0.96, blue: 0.97, alpha: 1).setFill()
    context.fill(CGRect(x: 0, y: 0, width: 960, height: 560))
    draw("DocFlow", x: 54, y: 478, size: 28, color: ink, bold: true)
    draw("FICTIONAL FILES    /    LOCAL TEST", x: 642, y: 486, size: 15, color: gray, bold: true)
    for (j, step) in steps.enumerated() {
        let color = i == j ? accent : gray
        draw("0\(j + 1)   " + step[0], x: 56 + j * 175, y: 416, size: 18, color: color, bold: i == j)
        (i == j ? accent : gray.withAlphaComponent(0.2)).setFill()
        context.fill(CGRect(x: 56 + j * 175, y: 400, width: 148, height: 4))
    }
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: 54, y: 60, width: 852, height: 305), xRadius: 22, yRadius: 22).fill()
    draw(row[1], x: 92, y: 283, size: 36, color: ink, bold: true)
    draw(row[2], x: 94, y: 222, size: 23, color: gray)
    draw(i == 3 ? "!" : "→", x: 93, y: 165, size: 28, color: accent, bold: true)
    draw(row[3], x: 138, y: 167, size: 24, color: accent, bold: true)
    draw(row[4], x: 94, y: 98, size: 19, color: gray)
    CGImageDestinationAddImage(gif, context.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 3.3]] as CFDictionary)
    NSGraphicsContext.current = nil
}
guard CGImageDestinationFinalize(gif) else { fatalError("Could not save walkthrough") }
