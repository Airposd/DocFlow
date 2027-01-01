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

@Test func smartNamesUseOnlySupportedDetails() {
    for (file, text, expected) in [
        ("lecture_05.pdf", "COMP4128\nLecture 5\nDatabase Normalisation", "COMP4128 – Lecture 5 – Database Normalisation.pdf"),
        ("exam.pdf", "COMP4129 Mock Examination 2026", "COMP4129 – Mock Exam 2026.pdf"),
        ("file12345.pdf", "COMP4127 Final Exam 2 2025", "COMP4127 – Final Exam 2 2025.pdf"),
        ("document.pdf", "COMP4128 Coursework 3", "COMP4128 – Coursework 3.pdf"),
        ("download.pdf", "Northlyn Print Studio\nInvoice #3401\n12 December 2026", "Northlyn – Invoice 3401.pdf"),
        ("resume_final_v3.docx", "Curriculum Vitae\nSoftware Engineer", "Software Engineer – CV – v3.docx"),
        ("scan_0043.PDF", "COMP4128 Laboratory 02", "COMP4128 – Lab 2.PDF"),
        ("Lecture_Lecture__05 (1).pdf.pdf", "COMP4128 Lecture 5", "COMP4128 – Lecture 5.pdf"),
        ("下载.pdf", "COMP4128 第5讲", "COMP4128 – Lecture 5.pdf"),
        ("63BC5DB3-101B-49E2-8409-4DB58325D66B.pdf", "Invoice 00504", "Invoice 00504.pdf")
    ] {
        let match = Classifier.matches(URL(fileURLWithPath: "/Examples/" + file), text: text, rules: [])[0]
        #expect(match.name == expected)
        #expect(!match.uncertain && !match.reason.isEmpty)
    }
}

@Test func descriptiveFilenamesSurviveAndAmbiguousContentStaysUncertain() {
    for (name, text) in [
        ("COMP4128 – Lecture 5 – Normalisation.pdf", "COMP4128 Lecture 5"),
        ("Apple MacBook Invoice 3401.pdf", "Invoice #3401"),
        ("Software Engineer CV – December 2026.pdf", "Curriculum Vitae"),
        ("数据库设计 – COMP4129 Lab 4 v2.pdf", "COMP4129 Lab 4"),
        ("COMP4128 Lecture 5 Revision 2026.pdf", "COMP4128 Lecture 5"),
        ("Project 2026-12-05.pdf", "Invoice #3000"),
        ("download.pdf", "Insufficient evidence")
    ] {
        let item = Classifier.matches(URL(fileURLWithPath: "/Examples/" + name), text: text, rules: [])[0]
        #expect(item.name == name)
        if name == "download.pdf" { #expect(item.uncertain && item.folder.isEmpty) }
    }
}

@Test func doubleExtensionBlockedBeforeApprovalButUndoKeepsOriginal() throws {
    let f = try Sample(), w = try f.workspace()
    let file = f.inbox.appending(path: "invoice.pdf.pdf")
    try Fiction.pdf("Invoice 4401").write(to: file)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(file)
    let item = try #require(w.library.queue.first)
    #expect(w.destinationIssue(item, name: "Invoice.pdf.PDF", folder: "")?.requiresEdit == true)
    #expect(throws: Problem.self) { try w.propose(item, relative: "Invoice.pdf.pdf") }
    let act = try w.perform(w.propose(item, relative: item.suggestion.relative))
    try w.perform(w.undo(act.id))
    #expect(try FileVersion.read(file) == item.version)
}

@Test func numberedDeliveryTagsNeedCorroboration() {
    for (name, body, expected) in [
        ("ENG2091-Lab-3-copy19.pdf", "ENG2091 Lab 3", "ENG2091 – Lab 3.pdf"),
        ("ACCT4127_Exam_export8.docx", "ACCT4127 Exam", "ACCT4127 – Exam.docx"),
        ("Invoice-#4184-download17.pdf", "Invoice #4184", "Invoice 4184.pdf"),
        ("STAT4250-Lecture-6-sample32.pdf", "STAT4250 Lecture 6", "STAT4250 – Lecture 6.pdf"),
        ("STAT4250-Lecture-6-sample32.pdf", "STAT4250 Lecture 6\nSample 32", "STAT4250-Lecture-6-sample32.pdf"),
        ("MATH2022-Lab-1-group5.pdf", "MATH2022 Lab 1", "MATH2022-Lab-1-group5.pdf"),
        ("MATH2022-Lab-1-B.pdf", "MATH2022 Lab 1", "MATH2022-Lab-1-B.pdf"),
        ("ENG2091-Lab-3-export7.pdf", "Notes", "ENG2091-Lab-3-export7.pdf"),
        ("ENG2091-Lab-3-copy2025.pdf", "ENG2091 Lab 3", "ENG2091-Lab-3-copy2025.pdf"),
        ("ENG2091-Lab-3-copy8-v3.pdf", "ENG2091 Lab 3", "ENG2091-Lab-3-copy8-v3.pdf"),
        ("ENG2091-Lab-3-REF5540.pdf", "ENG2091 Lab 3", "ENG2091-Lab-3-REF5540.pdf"),
        ("Invoice-1205-REF1904.pdf", "Invoice #1205", "Invoice-1205-REF1904.pdf"),
        ("Invoice-1205-FINAL.pdf", "Invoice #1205", "Invoice-1205-FINAL.pdf"),
        ("Invoice-9950-DUE.pdf", "Invoice 9950", "Invoice-9950-DUE.pdf")
    ] {
        let first = Classifier.matches(URL(fileURLWithPath: "/Fiction/" + name), text: body, rules: [])[0]
        #expect(first.name == expected, "Input was \(name), body \(body)")
    }
}

@Test func mismatchedNumbersInTheSameFolderStayOutOfAutomaticSelection() throws {
    let s = try Sample(), w = try s.workspace()
    try w.connect(s.inbox, central: false)
    try w.connect(s.output, central: true)
    try w.setRules([Rule(category: "Tuition", folder: "Fees", conditions: [.init(.text, "Tuition")])])
    for (file, body) in [
        ("COMP3187 Lab 2.pdf", "COMP3187 Lab 3"),
        ("Invoice-#4567.pdf", "Tuition  Invoice 4587"),
        ("STAT7041 Lecture 5.pdf", "STAT7041 Lecture 15")
    ] {
        let url = s.inbox.appending(path: file)
        try Fiction.pdf(body).write(to: url)
        try w.add(url)
        let item = try #require(w.library.queue.last)
        #expect(item.suggestion.name == file)
        #expect(item.issue != nil)
        #expect(!item.defaultSelected)
    }
    let ok = s.inbox.appending(path: "COMP3187 Lab 05.pdf")
    try Fiction.pdf("COMP3187 Lab 5").write(to: ok)
    try w.add(ok)
    let last = try #require(w.library.queue.last)
    #expect(last.issue == nil)
    #expect(w.previewBatch(w.library.queue).selected == [last.id])
    #expect(try w.moves.history().isEmpty)
}

@Test func distinguishSlideNumbersFromLecturesAndCheckInvoiceCounters() {
    #expect(!Classifier.numbersDisagree("slide37.pdf", "COMP7342 Lecture 9"))
    #expect(Classifier.numbersDisagree("COMP7342 Slide 7.pdf", "COMP7342 Slide 9"))
    let file = URL(fileURLWithPath: "/Fiction/Invoice-38012-23.pdf")
    for text in ["Invoice #38012", "Invoice #38012-23", "Invoice 38012 / 23", "Delivery note", ""] {
        #expect(Classifier.matches(file, text: text, rules: [])[0].name == file.lastPathComponent)
    }
    let edited = URL(fileURLWithPath: "/Fiction/COMP8221 Lecture 3 – 草稿.v3.DOCX")
    #expect(Classifier.matches(edited, text: "", rules: [])[0].reason.contains("Lecture 3"))
}

@Test func legacyNumberConflictIsFlaggedOnReopenWithoutReadingAFile() throws {
    let s = try Sample(), w = try s.workspace()
    try w.connect(s.inbox, central: false)
    let url = s.inbox.appending(path: "Invoice 00123.pdf")
    try Fiction.pdf("Invoice 00123").write(to: url)
    try w.add(url)
    w.library.queue[0].suggestion = Suggestion(category: "Finance / Invoices", name: "Invoice 00127.pdf",
                                              folder: "Finance/Invoices", reason: "Recognised an invoice number.")
    try w.save()
    try s.fm.removeItem(at: url)
    let old = try #require(try s.workspace().library.queue.first)
    #expect(old.issue != nil && !old.defaultSelected && old.suggestion.name == url.lastPathComponent)
}

@Test func aFolderRuleDoesNotApproveDroppingANumberedSuffix() throws {
    let s = try Sample(), w = try s.workspace()
    try w.connect(s.inbox, central: false)
    try w.connect(s.output, central: true)
    try w.setRules([Rule(category: "Lab notes", folder: "Research", conditions: [.init(.ext, "pdf")])])
    let url = s.inbox.appending(path: "BIO5218-Lab-5-example7.pdf")
    try Fiction.pdf("BIO5218 Lab 5").write(to: url)
    try w.add(url)
    let item = try #require(w.library.queue.first)
    #expect(item.suggestion.relative == "Research/BIO5218 – Lab 5.pdf")
    #expect(!item.defaultSelected)
    #expect(w.previewBatch([item]).selected.isEmpty)
}

@Test func academicPaddingOnlyAffectsCorroboratedHeadings() {
    for (name, body, expected) in [
        ("HIST3120_Lecture_007_copy5.pptx", "HIST3120 Lecture 7", "HIST3120 – Lecture 7.pptx"),
        ("BIO5032-Lab-7-export4.pdf", "BIO5032 Lab 07", "BIO5032 – Lab 7.pdf"),
        ("LAW3001-Coursework-003-file2.docx", "LAW3001 Coursework 003", "LAW3001 – Coursework 3.docx")
    ] {
        let url = URL(fileURLWithPath: "/Fiction/" + name)
        let result = Classifier.matches(url, text: body, rules: [])[0]
        #expect(result.name == expected && result.uncertain)
        #expect(Classifier.matches(url, text: "", rules: [])[0].name == name)
        #expect(Classifier.matches(url, text: body, rules: [Rule(category: "School", folder: "School", conditions: [.init(.name, name)])])[0].uncertain)
    }
    for (file, text) in [
        ("Invoice-00083-export4.pdf", "Invoice 83"),
        ("BIO5032-Lab-07-export4.pdf", "BIO5032 Lab 7\nExport 4"),
        ("BIO5032-Lab-07-group2.pdf", "BIO5032 Lab 7"),
        ("BIO5032-Lab-07-copy4.pdf", "BIO5032 Lab 70")
    ] {
        #expect(Classifier.matches(URL(fileURLWithPath: "/Fiction/" + file), text: text, rules: [])[0].name == file)
    }
}

@Test func genericChineseNamesRequireClearEvidenceAndNoDescriptiveSuffix() {
    let placeholders = ["文件", "文档", "未命名文档", "未命名文件"]
    for name in placeholders + ["文件 (3)", "文档_12", "项目文件", "文档 2026", "文件-草稿", "文件编号017"] {
        let url = URL(fileURLWithPath: "/Fiction/" + name + ".pdf")
        let result = Classifier.matches(url, text: "BIO5032 实验7", rules: [])[0]
        #expect(result.name == (placeholders.contains(name) ? "BIO5032 – Lab 7.pdf" : url.lastPathComponent))
        let weak = Classifier.matches(url, text: "Lab", rules: [])[0]
        #expect(weak.name == url.lastPathComponent && weak.uncertain)
    }
}
