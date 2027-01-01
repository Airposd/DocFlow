import AppKit
import ImageIO
import UniformTypeIdentifiers

// Pair the integration test's results with fixed captures of the fictional app session.
let prefix = "DEMO_TRACE "
var steps = [[String]]()
while let line = readLine() {
    if line.hasPrefix(prefix) {
        steps = try JSONDecoder().decode([[String]].self, from: Data(line.dropFirst(prefix.count).utf8))
    }
}
let scenes = [
    ("Review", "quick", "Check the suggestion", "DocFlow recognises the course code\nand lab number in a new download.", "Suggested name"),
    ("Edit", "quick-edit", "Add a detail", "Type “(Practice)” after the lab number.\nThe PDF stays in Inbox.", "Edited name"),
    ("Approve", "quick-edit", "Confirm the move", "Check the destination, then choose\nConfirm to file the lab.", "Approved subfolder"),
    ("Conflict", "quick-undo", "That name is taken", "Another invoice already has this name.\nBoth files stay where they are.", "Existing file"),
    ("Undo", "quick-undo", "Bring the lab back", "Choose Undo beside the lab. Its original\nname, folder and contents are restored.", "Back in Inbox")
]
guard steps.allSatisfy({ $0.count == 5 }), steps.map({ $0[0] }) == scenes.map({ $0.0 }) else {
    fatalError("No matching demo trace")
}
let url = URL(fileURLWithPath: "dist/DocFlow-demo.gif")
let gif = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, steps.count, nil)!
CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
let ink = NSColor(srgbRed: 0.06, green: 0.16, blue: 0.28, alpha: 1)
let teal = NSColor(srgbRed: 0.02, green: 0.42, blue: 0.39, alpha: 1)
let gray = NSColor(srgbRed: 0.26, green: 0.35, blue: 0.44, alpha: 1)

func draw(_ text: String, y: Int, size: CGFloat, color: NSColor, bold: Bool = false) {
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular),
                                                     .foregroundColor: color]
    precondition((text as NSString).size(withAttributes: attributes).width <= 538, "Caption too wide: \(text)")
    (text as NSString).draw(at: CGPoint(x: 60, y: y), withAttributes: attributes)
}

for (i, scene) in scenes.enumerated() {
    let (step, image, title, caption, label) = scene
    let source = URL(fileURLWithPath: "docs/images/\(image).png")
    guard let png = CGImageSourceCreateWithURL(source as CFURL, nil),
          let panel = CGImageSourceCreateImageAtIndex(png, 0, nil) else { fatalError("Cannot load \(source)") }
    let context = CGContext(data: nil, width: 1120, height: 720, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let accent = step == "Conflict" ? NSColor(srgbRed: 0.69, green: 0.28, blue: 0.04, alpha: 1) : teal
    NSColor(srgbRed: 0.94, green: 0.97, blue: 0.99, alpha: 1).setFill()
    context.fill(CGRect(x: 0, y: 0, width: 1120, height: 720))
    draw("DocFlow   /   Quick Organise", y: 628, size: 24, color: ink, bold: true)
    draw("0\(i + 1)    \(step.uppercased())", y: 493, size: 18, color: accent, bold: true)
    draw(title, y: 418, size: 48, color: ink, bold: true)
    draw(caption, y: 329, size: 25, color: gray)
    draw(label, y: 224, size: 18, color: gray)
    draw(steps[i][3], y: 182, size: 25, color: accent, bold: true)
    for j in steps.indices {
        (j <= i ? accent : gray.withAlphaComponent(0.2)).setFill()
        context.fill(CGRect(x: 60 + j * 96, y: 70, width: 86, height: 5))
    }
    context.interpolationQuality = .high
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -7), blur: 24, color: ink.withAlphaComponent(0.16).cgColor)
    context.draw(panel, in: CGRect(x: 618, y: 360 - panel.height / 4, width: panel.width / 2, height: panel.height / 2))
    context.restoreGState()
    if step == "Approve" || step == "Undo" {
        let button = step == "Approve" ? NSRect(x: 927, y: 138, width: 105, height: 34)
                                       : NSRect(x: 963, y: 108, width: 67, height: 34)
        let outline = NSBezierPath(roundedRect: button, xRadius: 10, yRadius: 10)
        outline.lineWidth = 3
        accent.setStroke()
        outline.stroke()
    }
    CGImageDestinationAddImage(gif, context.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 3.3]] as CFDictionary)
    NSGraphicsContext.current = nil
}
guard CGImageDestinationFinalize(gif) else { fatalError("Could not save walkthrough") }
