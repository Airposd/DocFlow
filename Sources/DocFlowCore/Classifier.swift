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
    static func matches(_ url: URL, text: String, rules: [Rule]) -> [Suggestion] {
        let base = builtIn(url, text: text)
        var matches = [Suggestion]()
        for rule in rules {
            let hits = rule.conditions.filter { $0.matches(url, text: text) }
            guard !hits.isEmpty, !rule.all || hits.count == rule.conditions.count else { continue }
            let fields = hits.map { $0.field.rawValue.lowercased() }.joined(separator: ", ")
            matches.append(Suggestion(category: rule.category, name: base.name, folder: rule.folder,
                                      reason: "Matched your \(rule.category) rule on \(fields)."))
        }
        if matches.isEmpty || !base.uncertain { matches.append(base) }
        return matches
    }

    private static func builtIn(_ url: URL, text: String) -> Suggestion {
        let filename = url.deletingPathExtension().lastPathComponent
        let input = (filename + "\n" + String(text.prefix(200_000))).uppercased()
            .replacingOccurrences(of: #"[-_.]+"#, with: " ", options: .regularExpression)
        let ext = "." + url.pathExtension
        func match(_ pattern: String) -> String? {
            guard let range = input.range(of: pattern, options: .regularExpression) else { return nil }
            return String(input[range])
        }
        let module = match(#"\b[A-Z]{3,5} ?\d{4}\b"#)?.replacingOccurrences(of: " ", with: "")
        let invoice = match(#"\bINVOICE(?:\h*(?:NUMBER|NO))?\h*[:#]?\h*\d{1,16}\b"#)
        let academic = match(#"\b(?:LAB(?:ORATORY)?|LECTURE|SLIDES|MOCK\h+EXAM|EXAM(?:INATION)?)(?:\h*[:#]?\h*\d{1,3})?\b"#)
        if let academic, module != nil || invoice == nil {
            let kind = academic.hasPrefix("LAB") ? "Lab" : academic.contains("EXAM") ? "Exam" : "Lecture"
            let label = academic.hasPrefix("MOCK") ? "Mock Exam" : kind
            // A file called slides.pptx can still have a numbered lecture heading.
            var digits = academic.filter(\.isNumber)
            if digits.isEmpty, kind != "Exam" {
                let topic = kind == "Lab" ? "LAB(?:ORATORY)?" : "(?:LECTURE|SLIDES)"
                digits = match(#"\b"# + topic + #"\h*[:#]?\h*\d{1,3}\b"#)?.filter(\.isNumber) ?? ""
            }
            let number = Int(digits).map { " \($0)" } ?? ""
            let folder = ["University", module, kind + "s"].compactMap { $0 }.joined(separator: "/")
            let name = (module.map { $0 + " – " } ?? "") + label + number
            return Suggestion(category: "University / " + kind + "s", name: name + ext, folder: folder,
                              reason: "Recognised " + name + " in the filename or document.",
                              uncertain: module == nil || (kind != "Exam" && number.isEmpty))
        }
        if invoice != nil || match(#"(?m)^\h*(?:(?:TAX|SALES|PRO\h*FORMA)\h+)?INVOICE\b"#) != nil {
            let number = invoice?.filter(\.isNumber) ?? ""
            let title = number.isEmpty ? "Invoice" : "Invoice " + number
            return Suggestion(category: "Finance / Invoices", name: title + ext, folder: "Finance/Invoices",
                              reason: number.isEmpty ? "Found “invoice” without a number." : "Recognised an invoice number.",
                              uncertain: number.isEmpty)
        }
        if match(#"\b(?:CURRICULUM +VITAE|CV|R[ÉE]SUM[ÉE])\b"#) != nil {
            return Suggestion(category: "Career / CVs", name: "CV" + ext, folder: "Career/CVs",
                              reason: "Found a CV or résumé heading.")
        }
        return Suggestion(category: "Unclassified", name: url.lastPathComponent, folder: "",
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
        let matches = Classifier.matches(url, text: reading.text, rules: library.rules)
        return Review(id: UUID(), url: url, version: version, suggestion: matches[0],
                      issue: issue, alternatives: Array(matches.dropFirst()))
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
