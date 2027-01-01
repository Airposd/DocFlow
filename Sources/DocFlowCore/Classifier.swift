import Foundation

package struct Condition: Codable, Hashable, Identifiable, Sendable {
    package enum Field: String, CaseIterable, Codable, Sendable {
        case name = "Filename", ext = "File type", folder = "Source folder", text = "Text"
    }
    package let id: UUID
    package var field: Field
    package var value: String

    package init(_ field: Field, _ value: String) {
        id = UUID()
        self.field = field
        self.value = value
    }

    func matches(_ url: URL, text: String) -> Bool {
        let term = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch field {
        case .name: return url.lastPathComponent.localizedCaseInsensitiveContains(term)
        case .ext: return url.pathExtension.lowercased() == term.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        case .folder: return url.deletingLastPathComponent().path.localizedCaseInsensitiveContains(term)
        case .text: return text.localizedCaseInsensitiveContains(term)
        }
    }
}

package struct Rule: Codable, Equatable, Identifiable, Sendable {
    package let id: UUID
    package var category: String
    package var folder: String
    package var all: Bool
    package var conditions: [Condition]

    package init(category: String = "", folder: String = "", all: Bool = true, conditions: [Condition] = [.init(.name, "")]) {
        id = UUID()
        self.category = category
        self.folder = folder
        self.all = all
        self.conditions = conditions
    }

    package var trimmed: Rule {
        var rule = self
        rule.category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        rule.folder = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        for i in conditions.indices {
            rule.conditions[i].value = conditions[i].value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return rule
    }
}

extension Suggestion {
    // Older queues store the matched fields in the explanation.
    package var ruleFields: String? {
        let prefix = "Matched your \(category) rule on "
        guard reason.hasPrefix(prefix), reason.hasSuffix(".") else { return nil }
        return String(reason.dropFirst(prefix.count).dropLast())
    }

    var trimmedRuleMatch: Suggestion {
        guard let fields = ruleFields else { return self }
        let label = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let path = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, !path.isEmpty else { return self }
        return Suggestion(category: label, name: name, folder: path,
                          reason: "Matched your \(label) rule on \(fields).", uncertain: uncertain)
    }
}

enum Classifier {
    private static let invoicePattern = #"\bINVOICE(?:\h*(?:NUMBER|NO))?\h*[:#]?\h*\d{1,16}\b"#
    private static let academic = #"\b(?:LAB(?:ORATORY)?|LECTURE|SLIDES?|COURSEWORK|(?:(?:MOCK|FINAL) )?EXAM(?:INATION)?)(?:\h*[:#]?\h*\d{1,4})?\b"#

    private static func match(_ source: String, _ pattern: String) -> String? {
        source.range(of: pattern, options: .regularExpression).map { String(source[$0]) }
    }
    private static func normal(_ input: String) -> String {
        input.uppercased().replacingOccurrences(of: #"[-–—_.\h]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"第\h*(\d+)\h*讲"#, with: "LECTURE $1", options: .regularExpression)
            .replacingOccurrences(of: "实验", with: "LAB ").replacingOccurrences(of: "发票", with: "INVOICE ")
            .replacingOccurrences(of: "期末考试", with: "FINAL EXAM ").replacingOccurrences(of: "简历", with: "CV")
    }

    static func numbersDisagree(_ filename: String, _ evidence: String) -> Bool {
        let file = normal(filename)
        if let invoice = match(file, invoicePattern),
           let other = match(normal(String(evidence.prefix(200_000))), invoicePattern) {
            return invoice.filter(\.isNumber) != other.filter(\.isNumber)
        }
        guard let heading = match(file, academic), let number = Int(heading.filter(\.isNumber)),
              let other = match(normal(String(evidence.prefix(200_000))), academic),
              let otherNumber = Int(other.filter(\.isNumber)) else { return false }
        // Slides and lectures share a folder, but their numbers refer to different things.
        return kind(heading) == kind(other) && heading.hasPrefix("SLIDE") == other.hasPrefix("SLIDE") && number != otherNumber
    }

    private static func kind(_ heading: String) -> String {
        heading.hasPrefix("LAB") ? "Lab" : heading.contains("EXAM") ? "Exam" :
            heading.hasPrefix("COURSEWORK") ? "Coursework" : "Lecture"
    }

    static func matches(_ url: URL, text: String, rules: [Rule], textHits: Set<UUID>? = nil) -> [Suggestion] {
        let filename = builtIn(url, text: "")
        var base = text.isEmpty ? filename : builtIn(url, text: text)
        var conflict = false
        if !text.isEmpty && !filename.uncertain {
            let contents = builtIn(url, text: text, contentOnly: true)
            // Don't combine a module from the filename with a different course's heading.
            if !contents.uncertain && contents.folder != filename.folder {
                let original = url.lastPathComponent
                base = Suggestion(category: contents.category, name: Moves.validComponent(original) ? original : filename.name,
                                  folder: contents.folder, reason: contents.reason)
                conflict = true
            }
        }
        var matches = [Suggestion]()
        let checkName = base.uncertain && base.name != url.lastPathComponent
        for rule in rules {
            let hits = rule.conditions.filter { condition in
                if condition.field == .text, let textHits { return textHits.contains(condition.id) }
                return condition.matches(url, text: text)
            }
            guard !hits.isEmpty, !rule.all || hits.count == rule.conditions.count else { continue }
            let fields = hits.map { $0.field.rawValue.lowercased() }.joined(separator: ", ")
            matches.append(Suggestion(category: rule.category, name: base.name, folder: rule.folder,
                                      reason: "Matched your \(rule.category) rule on \(fields).", uncertain: checkName))
        }
        if matches.isEmpty || !base.uncertain { matches.append(base) }
        if conflict { matches.append(filename) }
        return matches
    }

    private static func builtIn(_ url: URL, text: String, contentOnly: Bool = false) -> Suggestion {
        let ext = "." + url.pathExtension
        var stem = contentOnly ? "" : url.deletingPathExtension().lastPathComponent
        while stem.lowercased().hasSuffix(ext.lowercased()) { stem.removeLast(ext.count) }
        let title = String(text.prefix(200_000))
        let lines = title.split(whereSeparator: \.isNewline).prefix(6).map { $0.trimmingCharacters(in: .whitespaces) }
        let file = normal(stem)
        let body = normal(title)
        let input = body + "\n" + file
        let code = #"\b(?!(?:FILE|SCAN|PAGE|COPY|SLIDE|DRAFT|EXAM|LAB) ?\d)[A-Z]{3,5} ?\d{4}\b"#
        let module = (match(body, code) ?? match(file, code))?.replacingOccurrences(of: " ", with: "")
        let version = match(file, #"\bV(?:ERSION)? ?\d{1,4}\b"#).map { "v" + $0.filter(\.isNumber) }
        func suggestion(_ label: String, _ folder: String, _ name: String, _ why: String, uncertain: Bool) -> Suggestion {
            let proposed = name + (version.map { " – " + $0 } ?? "") + ext
            let original = stem + ext
            // Only suggest removing an attached counter if the remaining title agrees with the document.
            if !uncertain, !body.isEmpty, version == nil,
               let tag = match(file, #"\b(?:ATTACHMENT|DOWNLOAD|UPLOAD|EXPORT|FILE|COPY|EXAMPLE|SAMPLE)\d{1,3}$"#) {
                func titleKey(_ text: String) -> String {
                    // Padding is insignificant for lesson numbers, but can be part of an invoice or module ID.
                    text.replacingOccurrences(of: #"\b(LAB|LECTURE|COURSEWORK|EXAM)\h*[:#]?\h*0+(\d{1,3})\b"#,
                                              with: "$1 $2", options: .regularExpression)
                        .filter { $0.isLetter || $0.isNumber }
                }
                let core = titleKey(String(file.dropLast(tag.count)))
                let heading = titleKey(normal(name))
                let content = titleKey(body)
                if core == heading && content.contains(heading) && !content.contains(tag) {
                    return Suggestion(category: label, name: proposed, folder: folder,
                                      reason: "The document matches the shorter name. Check the numbered suffix before filing.",
                                      uncertain: true)
                }
            }
            var tokens = file.replacingOccurrences(of: #"\(\d+\)$"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\b(?:COPY|V(?:ERSION)? ?\d{1,4})\b"#, with: "", options: .regularExpression)
            if label.hasPrefix("University") {
                if let range = tokens.range(of: code, options: .regularExpression),
                   tokens[range].replacingOccurrences(of: " ", with: "") == module { tokens.removeSubrange(range) }
                tokens = tokens.replacingOccurrences(of: academic, with: "", options: .regularExpression)
                    .replacingOccurrences(of: #"\b(?:(?:AUTUMN|SPRING|SUMMER|WINTER)\d{2}|STUDENT)\b"#, with: "", options: .regularExpression)
            } else if label == "Finance / Invoices" {
                tokens = tokens.replacingOccurrences(of: invoicePattern, with: "", options: .regularExpression)
                    .replacingOccurrences(of: #"\bINVOICE\b"#, with: "", options: .regularExpression)
            } else {
                tokens = tokens.replacingOccurrences(of: #"\b(?:FINAL|CV|RESUME|RÉSUMÉ|CURRICULUM|VITAE)\b"#, with: "", options: .regularExpression)
            }
            let generic = match(file, #"^(?:DOWNLOAD|DOCUMENT|UNTITLED|SCAN|FILE|UPLOAD|DRAFT|IMG|SCREENSHOT|下载|未命名)(?: COPY)?(?:[ \d()]+)?$|^[A-F0-9 ]{16,}$"#) != nil ||
                (!uncertain && ["文件", "文档", "未命名文件", "未命名文档"].contains(file))
            let descriptive = match(file, code) != nil || match(file, #"\b(?:INVOICE|CV|RESUME|RÉSUMÉ)\b"#) != nil ||
                (label.hasPrefix("University") && match(file, #"\b(?:LECTURE|LAB|EXAM|COURSEWORK)"#) != nil) ||
                match(stem, #"\p{L}{2,}\s+\p{L}{2,}|[\p{Han}]{2,}"#) != nil
            let informative = match(tokens, #"\b\d{4}\b"#) != nil || (descriptive && tokens.contains { $0.isLetter || $0.isNumber })
            let keep = !generic && (informative || (uncertain && !file.isEmpty)) && Moves.validComponent(original)
            let useOriginal = keep || !Moves.validComponent(proposed)
            return Suggestion(category: label, name: useOriginal ? original : proposed, folder: folder,
                              reason: keep && !uncertain && !body.isEmpty ? "Kept the original name because it is descriptive." : why,
                              uncertain: uncertain)
        }

        let invoice = match(input, invoicePattern)
        let fromFile = match(file, academic)
        let fromBody = match(body, academic)
        let explicitExam = fromFile?.contains("EXAM") == true && match(file, code) != nil
        let heading = !explicitExam && fromBody?.contains(where: \.isNumber) == true ? fromBody : (fromFile ?? fromBody)
        if let heading, module != nil || invoice == nil {
            let kind = kind(heading)
            let label = heading.hasPrefix("MOCK") ? "Mock Exam" : heading.hasPrefix("FINAL") ? "Final Exam" : kind
            let digits = heading.filter(\.isNumber)
            let year = kind == "Exam" ? match(input, #"\b(?:19|20)\d\d\b"#) : nil
            let number = Int(digits).map { " \($0)" } ?? ""
            let group = kind == "Coursework" ? kind : kind + "s"
            let folder = ["University", module, group].compactMap { $0 }.joined(separator: "/")
            var name = (module.map { $0 + " – " } ?? "") + label + number
            if let year, year != digits { name += " " + year }
            if kind == "Lecture", let i = lines.firstIndex(where: { normal($0) == heading }), i + 1 < lines.count {
                let topic = lines[i + 1]
                if match(topic, #"^\p{Lu}[\p{L} ]{2,50}$"#) != nil, match(normal(topic), #"\b(?:SAMPLE|PAGE|COPY)\b"#) == nil,
                   match(normal(topic), academic) == nil { name += " – " + topic }
            }
            return suggestion("University / " + group, folder, name,
                              "Recognised " + name + " in the filename or document.",
                              uncertain: module == nil || (kind != "Exam" && number.isEmpty))
        }
        if invoice != nil || match(input, #"(?m)^\h*(?:(?:TAX|SALES|PRO\h*FORMA)\h+)?INVOICE\b"#) != nil {
            let number = invoice?.filter(\.isNumber) ?? ""
            var name = number.isEmpty ? "Invoice" : "Invoice " + number
            if lines.count >= 3, !number.isEmpty, normal(lines[1]) == invoice,
               match(lines[2], #"^\d{1,2} [A-Za-z]+ \d{4}$"#) != nil,
               let supplier = match(lines[0], #"^\p{Lu}\p{L}{2,25}(?= (?:Print Studio|Studio|Ltd|Limited|Inc|LLC)$)"#) {
                name = supplier + " – " + name
            }
            return suggestion("Finance / Invoices", "Finance/Invoices", name,
                              number.isEmpty ? "Found “invoice” without a number." : "Recognised an invoice number.",
                              uncertain: number.isEmpty)
        }
        if match(input, #"\b(?:CURRICULUM +VITAE|CV|R[ÉE]SUM[ÉE])\b"#) != nil {
            let role = lines.prefix(3).first { match($0, #"^(?:[A-Z][A-Za-z]+ ){1,3}(?:Engineer|Developer|Analyst|Designer|Manager|Scientist)$"#) != nil }
            return suggestion("Career / CVs", "Career/CVs", (role.map { $0 + " – " } ?? "") + "CV",
                              "Found a CV or résumé heading.", uncertain: false)
        }
        return Suggestion(category: "Unclassified", name: stem + ext, folder: "",
                          reason: "No clear match. Choose a name and folder.", uncertain: true)
    }
}

extension Workspace {
    func analyse(_ version: FileVersion, contents: Data? = nil) -> Review {
        let url = version.url
        let reading: Reading
        let issue: String?
        do {
            reading = try Reader.read(contents ?? version.contents(), ext: url.pathExtension)
            issue = reading.warning
        } catch {
            reading = Reading()
            issue = (error as? Problem)?.message ?? "Could not read this document."
        }
        // Keep only the IDs of satisfied text conditions for later filename edits.
        let hits = Set(library.rules.flatMap(\.conditions).filter {
            $0.field == .text && $0.matches(url, text: reading.text)
        }.map(\.id))
        var matches = Classifier.matches(url, text: reading.text, rules: library.rules, textHits: hits)
        for i in matches.indices where matches[i].ruleFields == nil {
            matches[i].folder = preferredFolder(matches[i].folder)
        }
        var item = Review(id: UUID(), url: url, version: version, suggestion: matches[0],
                          issue: issue, alternatives: Array(matches.dropFirst()), textHits: hits)
        item.checkNumbers(against: reading.text)
        return item
    }

    package func setRules(_ rules: [Rule]) throws {
        let rules = rules.map(\.trimmed)
        for rule in rules {
            let parts = rule.folder.components(separatedBy: "/")
            guard !rule.category.isEmpty, rule.category.rangeOfCharacter(from: .controlCharacters) == nil,
                  parts.allSatisfy(Moves.validComponent), !rule.conditions.isEmpty,
                  !rule.conditions.contains(where: { $0.value.isEmpty })
            else { throw Problem("Enter a category, relative folder and at least one complete condition for each rule.") }
        }
        library.rules = rules
        for index in library.queue.indices {
            let old = library.queue[index]
            guard let version = old.version else { continue }
            var next = analyse(version)
            next.duplicate = old.duplicate
            library.queue[index] = next
        }
        try save()
    }
}
