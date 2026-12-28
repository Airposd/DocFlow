import Foundation
import Testing
@testable import DocFlowCore

@Test func builtinFilingLabels() throws {
    let file = URL(fileURLWithPath: "/Examples/abc.pdf")
    for (text, expected) in [
        ("COMP4128 Lecture 04", "University/COMP4128/Lectures/COMP4128 – Lecture 4.pdf"),
        ("COMP4127 Lab 8", "University/COMP4127/Labs/COMP4127 – Lab 8.pdf"),
        ("COMP4129 Mock Exam", "University/COMP4129/Exams/COMP4129 – Mock Exam.pdf"),
        ("Invoice #71234", "Finance/Invoices/Invoice 71234.pdf"),
        ("Curriculum Vitae", "Career/CVs/CV.pdf")
    ] {
        let first = Classifier.matches(file, text: text, rules: [])[0]
        #expect(first.relative == expected)
        #expect(!first.reason.isEmpty && !first.uncertain)
    }
    #expect(Classifier.matches(file, text: "Picnic invitation", rules: [])[0].uncertain)
}

@Test func priorityConditionsAndPrivateText() throws {
    let s = try Sample(), w = try s.workspace()
    try Fiction.pdf("Build an invoice table. PrivateExampleToken").write(to: s.source)
    let module = Rule(category: "University / Databases", folder: "University/COMP4128/Labs", all: true,
                      conditions: [.init(.name, "comp4128"), .init(.ext, "pdf"), .init(.folder, "inbox")])
    let invoices = Rule(category: "Billing", folder: "Invoices", all: false,
                        conditions: [.init(.ext, "pptx"), .init(.text, "invoice")])
    try w.connect(s.inbox, central: false)
    try w.setRules([module, invoices])
    try w.add(s.source)
    let first = try #require(w.library.queue.first)
    #expect(first.suggestion.category == module.category)
    #expect(first.alternatives.first?.category == invoices.category)
    try w.setRules([invoices, module])
    let next = try #require(w.library.queue.first)
    #expect(next.suggestion.category == invoices.category)
    #expect(next.alternatives.first?.category == module.category)
    #expect(next.id != first.id)
    #expect(try Data(contentsOf: s.db).range(of: Data("PrivateExampleToken".utf8)) == nil)
    #expect(try w.moves.history().isEmpty)
}

@Test func pendingTextRuleWaitsForPermission() throws {
    let f = try Sample(), w = try f.workspace()
    try Fiction.pdf("Database design workshop").write(to: f.source)
    try w.connect(f.inbox, central: false)
    w.availability = { _, _ in .online }
    w.materialize = { _ in }
    try w.setRules([Rule(category: "Reading", folder: "Reading", all: true, conditions: [.init(.text,"database")])])
    try w.add(f.source)
    let item = try #require(w.library.queue.first)
    #expect(item.suggestion.category == "Pending")
    try w.download(item)
    #expect(w.library.queue.first?.suggestion.category == "Reading")
    #expect(f.fm.fileExists(atPath: f.source.path))
}

@Test func pastedRuleWhitespaceDoesNotChangeTheDestination() throws {
    let s = try Sample(), w = try s.workspace()
    let url = s.inbox.appending(path: "download copy.pdf")
    try Fiction.pdf("Northlyn Print Studio  Invoice #3401").write(to: url)
    try w.connect(s.inbox, central: false)
    try w.connect(s.output, central: true)
    let rule = Rule(category: "\tFinance / Printing ", folder: "\tFinance/Printing\n",
                    conditions: [.init(.text, " Northlyn Print Studio ")])
    try w.setRules([rule])
    try w.add(url)
    let item = try #require(w.library.queue.first)
    #expect(w.library.rules[0].id == rule.id)
    #expect(w.library.rules[0].category == "Finance / Printing")
    #expect(w.library.rules[0].folder == "Finance/Printing")
    #expect(item.suggestion.category == "Finance / Printing")
    #expect(item.suggestion.relative == "Finance/Printing/Invoice 3401.pdf")
    #expect(item.alternatives.first?.relative == "Finance/Invoices/Invoice 3401.pdf")
    let plan = try w.propose(item, relative: item.suggestion.relative)
    #expect(plan.target == s.output.appending(path: "Finance/Printing/Invoice 3401.pdf"))
    #expect(s.fm.fileExists(atPath: url.path))
    #expect(try s.fm.contentsOfDirectory(atPath: s.output.path).isEmpty)
    for folder in ["\t ", " \t../Private", "Finance/\tPrinting", "\t/Finance"] {
        var bad = rule
        bad.folder = folder
        #expect(throws: Problem.self) { try w.setRules([bad]) }
    }
}

@Test func savedRuleAndQueuedAlternativesLosePastedTabsOnReopen() throws {
    let s = try Sample(), w = try s.workspace()
    try w.connect(s.inbox, central: false)
    try w.add(s.source)
    let rule = Rule(category: "\tFinance / Printing", folder: "\tFinance/Printing",
                    conditions: [.init(.ext, "pdf")])
    let legacy = Suggestion(category: rule.category, name: "Invoice 3401.pdf", folder: rule.folder,
                            reason: "Matched your \(rule.category) rule on file type.")
    w.library.rules = [rule]
    w.library.queue[0].suggestion = legacy
    w.library.queue[0].alternatives.append(legacy)
    w.library.queue[0].duplicate = true
    try w.save()
    let reopened = try s.workspace()
    let item = try #require(reopened.library.queue.first)
    #expect(reopened.library.rules[0].category == "Finance / Printing")
    #expect(reopened.library.rules[0].folder == "Finance/Printing")
    #expect(item.id == w.library.queue[0].id && item.duplicate)
    #expect(item.suggestion.relative == "Finance/Printing/Invoice 3401.pdf")
    #expect(item.suggestion.reason == "Matched your Finance / Printing rule on file type.")
    #expect(item.alternatives.last?.category == "Finance / Printing")
    #expect(item.alternatives.last?.folder == "Finance/Printing")
    #expect(try reopened.moves.history().isEmpty)
}

@Test func numberedHeadingsOutweighGenericFilenames() {
    for (name, text, expected) in [
        ("invoice.pdf", "Northlyn Print Studio\nInvoice No. 004217", "Finance/Invoices/Invoice 004217.pdf"),
        ("invoice.pdf", "Invoice details\nInvoice number: 7812", "Finance/Invoices/Invoice 7812.pdf"),
        ("slides.pptx", "COMP4128\nLecture 08", "University/COMP4128/Lectures/COMP4128 – Lecture 8.pptx"),
        ("lab.docx", "COMP4127 Laboratory #5", "University/COMP4127/Labs/COMP4127 – Lab 5.docx"),
        ("lab-supplies.pdf", "Invoice #0294\nLaboratory supplies", "Finance/Invoices/Invoice 0294.pdf"),
        ("COMP4128-mock-exam.pdf", "Revision including lecture 4", "University/COMP4128/Exams/COMP4128 – Mock Exam.pdf")
    ] {
        let match = Classifier.matches(URL(fileURLWithPath: "/Examples/" + name), text: text, rules: [])[0]
        #expect(match.relative == expected)
        #expect(!match.uncertain)
    }
}

@Test func incidentalInvoiceReferencesRemainUnclassified() {
    let file = URL(fileURLWithPath: "/Examples/document.pdf")
    for text in ["How to request an invoice", "Please send an invoice after the event.", "We discussed invoice processing."] {
        let match = Classifier.matches(file, text: text, rules: [])[0]
        #expect(match.category == "Unclassified" && match.uncertain)
    }
    let heading = Classifier.matches(file, text: "TAX INVOICE\nNorthlyn Print Studio", rules: [])[0]
    #expect(heading.category == "Finance / Invoices" && heading.uncertain)
}
