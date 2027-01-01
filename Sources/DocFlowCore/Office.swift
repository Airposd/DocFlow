import CArchive
import CryptoKit
import Foundation

// Only read text parts and embedded image bytes. Never expand to disk or follow relationships.
enum Office {
    static func read(_ data: Data, slides: Bool) throws -> Reading {
        let damaged = Problem("Damaged, encrypted or unsupported Office document.")
        let limit = Problem("Office document exceeds the safe reading limits.")
        let prefix = slides ? "ppt/" : "word/"
        var result = Reading()
        var mediaCount = 0
        var recognised = [SHA256.Digest: String]()
        var foundBody = false
        try data.withUnsafeBytes { bytes in
            guard let archive = archive_read_new() else { throw damaged }
            defer { archive_read_free(archive) }
            guard archive_read_support_format_zip(archive) == 0,
                  archive_read_open_memory(archive, bytes.baseAddress, bytes.count) == 0 else { throw damaged }
            var entry: OpaquePointer?
            var total = 0
            var count = 0
            var buffer = [UInt8](repeating: 0, count: 64 * 1024)
            while true {
                let status = archive_read_next_header(archive, &entry)
                if status == 1 { break } // ARCHIVE_EOF
                guard status == 0, let entry, let name = archive_entry_pathname(entry) else { throw damaged }
                count += 1
                guard count <= 10_000 else { throw limit }
                let path = String(cString: name).lowercased()
                let body = slides ? path.hasPrefix("ppt/slides/slide") : path == "word/document.xml"
                let xml = (body || path.hasPrefix("word/header") || path.hasPrefix("word/footer")
                           || path.hasPrefix("ppt/notesslides/notes")) && path.hasSuffix(".xml")
                let media = path.hasPrefix(prefix + "media/") && !path.hasSuffix("/")
                guard xml || media else { continue }
                var part = Data()
                while true {
                    let n = archive_read_data(archive, &buffer, 65536)
                    guard n >= 0 else { throw damaged }
                    if n == 0 { break }
                    total += n
                    guard total <= 200_000_000, part.count + n <= (xml ? 8_000_000 : 32_000_000) else { throw limit }
                    part.append(contentsOf: buffer.prefix(n))
                }
                if xml {
                    let text = try TextParts.extract(part)
                    result.text += "\n" + text
                    if body { foundBody = true }
                } else {
                    try autoreleasepool {
                        mediaCount += 1
                        guard mediaCount <= 256 else { throw limit }
                        // Preserve every occurrence, but only recognise identical bytes once per document.
                        let digest = SHA256.hash(data: part)
                        if let text = recognised[digest] {
                            result.text += "\n" + text
                            return
                        }
                        result.ocrCount += 1
                        do {
                            let text = try Reader.imageText(part)
                            recognised[digest] = text
                            result.text += "\n" + text
                        } catch { result.unreadable += 1 }
                    }
                }
            }
        }
        guard foundBody else { throw damaged }
        return result
    }
}

private final class TextParts: NSObject, XMLParserDelegate {
    private var text = ""
    private var reading = false

    static func extract(_ data: Data) throws -> String {
        guard let xml = String(data: data, encoding: .utf8), !xml.contains("<!DOCTYPE"),
              !xml.contains("<!ENTITY") else { throw Problem("Unsupported Office XML.") }
        let sink = TextParts()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = sink
        guard parser.parse() else { throw Problem("Could not read Office text.") }
        return sink.text
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        if name == "t" { reading = true }
        if ["p", "br", "tab"].contains(name) { text += " " }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "t" { reading = false }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if reading { text += string }
    }
}
