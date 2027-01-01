import AppKit
import CoreText
import ImageIO
import PDFKit
import UniformTypeIdentifiers

enum Fiction {
    static let box = CGRect(x: 0, y: 0, width: 1250, height: 760)

    static func draw(_ text: String, _ c: CGContext, size: CGFloat = 55, at y: CGFloat = 510) {
        c.textPosition = CGPoint(x: 64, y: y)
        let line = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium)])
        CTLineDraw(CTLineCreateWithAttributedString(line), c)
    }

    static func image(_ text: String) -> CGImage {
        let c = CGContext(data: nil, width: 1250, height: 760, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.fill(box)
        draw(text, c)
        draw("Fictional sample", c, size: 28, at: 140)
        return c.makeImage()!
    }

    static func picture(_ text: String, type: UTType = .png) throws -> Data {
        let bytes = NSMutableData()
        guard let out = CGImageDestinationCreateWithData(bytes, type.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(out, image(text), nil)
        guard CGImageDestinationFinalize(out) else { throw CocoaError(.fileWriteUnknown) }
        return bytes as Data
    }

    static func pdf(_ text: String, scan: String? = nil, footer: String? = nil, locked: Bool = false) -> Data {
        let bytes = NSMutableData()
        var rect = box
        let context = CGContext(consumer: CGDataConsumer(data: bytes)!, mediaBox: &rect, locked ? [kCGPDFContextUserPassword: "fiction", kCGPDFContextOwnerPassword: "test"] as CFDictionary : nil)!
        if !text.isEmpty || scan == nil {
            context.beginPDFPage(nil)
            if !text.isEmpty { draw(text, context, size: 40) }
            context.endPDFPage()
        }
        if let scan {
            context.beginPDFPage(nil)
            context.draw(image(scan), in: box)
            if let footer { draw(footer, context, size: 24, at: 30) }
            context.endPDFPage()
        }
        context.closePDF()
        return bytes as Data
    }

    // Create disposable Open XML test parts. The app never launches this tool.
    static func office(_ text: String, slides: Bool, pictures: [String] = []) throws -> Data {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        func part(_ path: String, _ data: Data) throws {
            let url = dir.appending(path: path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
        let prefix = slides ? "ppt" : "word"
        let path = slides ? "ppt/slides/slide1.xml" : "word/document.xml"
        let ns = "http://schemas.openxmlformats.org/"
        let office = ns + "officeDocument/2006/relationships"
        func relationships(_ entries: [(String, String)]) -> Data {
            let elements = entries.enumerated().map { i, pair in
                "<Relationship Id=\"rId\(i + 1)\" Type=\"\(office)/\(pair.0)\" Target=\"\(pair.1)\"/>"
            }.joined()
            return Data("<Relationships xmlns=\"\(ns)package/2006/relationships\">\(elements)</Relationships>".utf8)
        }
        let main = slides ? "ppt/presentation.xml" : path
        let mime = "application/vnd.openxmlformats-officedocument."
        let kind = slides ? "presentationml.presentation" : "wordprocessingml.document"
        var types = "<Types xmlns=\"\(ns)package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"png\" ContentType=\"image/png\"/><Override PartName=\"/\(main)\" ContentType=\"\(mime)\(kind).main+xml\"/>"
        try part("_rels/.rels", relationships([("officeDocument", main)]))
        let namespaces = "xmlns:p=\"\(ns)presentationml/2006/main\" xmlns:w=\"\(ns)wordprocessingml/2006/main\" xmlns:a=\"\(ns)drawingml/2006/main\" xmlns:r=\"\(office)\" xmlns:pic=\"\(ns)drawingml/2006/picture\" xmlns:wp=\"\(ns)drawingml/2006/wordprocessingDrawing\""
        if slides {
            types += "<Override PartName=\"/\(path)\" ContentType=\"\(mime)presentationml.slide+xml\"/>"
            try part(main, Data("<p:presentation \(namespaces)><p:sldIdLst><p:sldId id=\"256\" r:id=\"rId1\"/></p:sldIdLst></p:presentation>".utf8))
            try part("ppt/_rels/presentation.xml.rels", relationships([("slide", "slides/slide1.xml")]))
        }
        try part("[Content_Types].xml", Data((types + "</Types>").utf8))
        var images = ""
        var links = [(String, String)]()
        for (i, label) in pictures.enumerated() {
            let media = "media/image\(i).png"
            try part(prefix + "/" + media, picture(label))
            links.append(("image", (slides ? "../" : "") + media))
            // Crop off the top 70%, including the code drawn near the top.
            let tag = slides ? "p" : "pic"
            let nonVisual = slides ? "<p:nvPr/>" : ""
            let pic = """
            <\(tag):pic><\(tag):nvPicPr><\(tag):cNvPr id="\(i + 3)" name="Sample \(i)"/><\(tag):cNvPicPr/>\(nonVisual)</\(tag):nvPicPr>
            <\(tag):blipFill><a:blip r:embed="rId\(i + 1)"/><a:srcRect t="70000"/><a:stretch><a:fillRect/></a:stretch></\(tag):blipFill>
            <\(tag):spPr><a:xfrm><a:off x="0" y="\(900000 * (i + 1))"/><a:ext cx="3200000" cy="590000"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></\(tag):spPr></\(tag):pic>
            """
            images += slides ? pic : """
            <w:p><w:r><w:drawing><wp:inline><wp:extent cx="3200000" cy="590000"/><wp:docPr id="\(i + 1)" name="Image"/>
            <a:graphic><a:graphicData uri="\(ns)drawingml/2006/picture">\(pic)</a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>
            """
        }
        if !links.isEmpty {
            try part(slides ? "ppt/slides/_rels/slide1.xml.rels" : "word/_rels/document.xml.rels", relationships(links))
        }
        let xml = slides ? """
        <p:sld \(namespaces)><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>
        <p:sp><p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr/><p:txBody><a:bodyPr/><a:p><a:r><a:t>\(text)</a:t></a:r></a:p></p:txBody></p:sp>
        \(images)</p:spTree></p:cSld></p:sld>
        """ : """
        <w:document \(namespaces)><w:body><w:p><w:r><w:t>\(text)</w:t></w:r></w:p>\(images)</w:body></w:document>
        """
        try part(path, Data(xml.utf8))
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.arguments = ["-qr", "fixture.zip", prefix, "_rels", "[Content_Types].xml"]
        zip.currentDirectoryURL = dir
        try zip.run()
        zip.waitUntilExit()
        return try Data(contentsOf: dir.appending(path: "fixture.zip"))
    }
}
