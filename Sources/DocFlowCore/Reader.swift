import Foundation
import ImageIO
import PDFKit
import Vision

package struct Reading {
    package internal(set) var text = ""
    var ocrCount = 0
    var unreadable = 0

    package var warning: String? {
        if unreadable > 0 { return "Could not read \(unreadable) image(s) or page(s). Check the original." }
        if !text.contains(where: \.isLetter) { return "No useful text found. Check the suggestion manually." }
        return nil
    }
}

package enum Reader {
    package static func read(_ data: Data, ext: String) throws -> Reading {
        switch ext.lowercased() {
        case "pdf":
            guard data.starts(with: Data("%PDF-".utf8)), let doc = PDFDocument(data: data) else {
                throw Problem("The PDF could not be opened.")
            }
            guard !doc.isLocked, doc.allowsCopying else { throw Problem("Locked or restricted PDF. Check it in Preview.") }
            guard doc.pageCount <= 500 else { throw Problem("More than 500 pages. Review manually.") }
            var result = Reading()
            for index in 0..<doc.pageCount {
                autoreleasepool {
                    guard let page = doc.page(at: index) else { result.unreadable += 1; return }
                    let text = page.string ?? ""
                    result.text += "\n" + text
                    if needsOCR(page, text: text) {
                        result.ocrCount += 1
                        do {
                            let image = page.thumbnail(of: CGSize(width: 2000, height: 2000), for: .cropBox)
                            guard let pixels = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                                throw Problem("Cannot render page.")
                            }
                            result.text += "\n" + (try recognize(pixels))
                        } catch { result.unreadable += 1 }
                    }
                }
            }
            return result
        case "docx", "pptx": return try Office.read(data, slides: ext.lowercased() == "pptx")
        case "png", "jpg", "jpeg", "heic", "heif": return Reading(text: try imageText(data), ocrCount: 1)
        default: throw Problem("Unsupported file format.")
        }
    }

    private static func needsOCR(_ page: PDFPage, text: String) -> Bool {
        let letters = text.lazy.filter(\.isLetter).prefix(12).count
        if letters == 0 { return true }
        // Short digital headings can be complete. Keep OCR for short overlays on scans.
        var resources, objects: CGPDFDictionaryRef?
        guard let dictionary = page.pageRef?.dictionary,
              CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources else { return letters < 12 }
        let embedded = CGPDFDictionaryGetDictionary(resources, "XObject", &objects)
        if embedded && letters < 12 { return true }
        if !embedded && letters >= 12 { return false }
        let box = page.bounds(for: .cropBox)
        let body = box.insetBy(dx: 0, dy: box.height * 0.1)
        return page.selection(for: body)?.string?.contains(where: \.isLetter) != true
    }

    static func imageText(_ data: Data) throws -> String {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 3500]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let pixels = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Problem("Could not decode this image.")
        }
        return try recognize(pixels)
    }

    private static func recognize(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
