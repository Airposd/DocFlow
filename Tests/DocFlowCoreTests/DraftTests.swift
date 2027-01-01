import Foundation
import Testing
@testable import DocFlowCore

@Test @MainActor func typingNeverReplacesAManualFolderOrAppliesOlderResults() throws {
    let f = try Sample(), w = try f.workspace()
    try Fiction.pdf("Fictional picnic notes").write(to: f.source)
    let url = f.inbox.appending(path: "download.pdf")
    try f.fm.moveItem(at: f.source, to: url)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(url)
    let item = try #require(w.library.queue.first)
    let draft = Draft(item)
    let stale = draft.checkID
    for (name, folder) in [("COMP4128 Lab 10.pdf", "University/COMP4128/Labs"),
                           ("COMP4128 Mock Exam 2026.pdf", "University/COMP4128/Exams"),
                           ("COMP4129 Lecture 8.pdf", "University/COMP4129/Lectures")] {
        draft.name = name
        #expect(draft.checking)
        draft.apply(w.assess(item, name: name, manual: nil), id: draft.checkID)
        #expect(draft.folder == folder && draft.name == name && draft.canApprove)
        #expect(draft.assessment.choices.map(\.folder) == [folder])
    }
    let delayed = w.assess(item, name: "Invoice 4554.pdf", manual: nil)
    draft.apply(delayed, id: stale)
    #expect(draft.folder == "University/COMP4129/Lectures")
    let previous = draft.checkID
    draft.folder = "Custom/实践"
    draft.apply(delayed, id: previous)
    draft.name = "COMP4128 Lab 4.pdf"
    draft.apply(w.assess(item, name: draft.name, manual: draft.manual), id: draft.checkID)
    #expect(draft.folder == "Custom/实践")
    draft.manual = nil
    draft.apply(w.assess(item, name: draft.name, manual: nil), id: draft.checkID)
    #expect(draft.folder == "University/COMP4128/Labs")
    draft.name = url.lastPathComponent
    #expect(try w.moves.history().isEmpty)
    #expect(try f.fm.contentsOfDirectory(atPath: f.output.path).isEmpty)
}

@Test func editingUsesSavedEvidenceWithoutReadingContentAgain() throws {
    let f = try Sample(), w = try f.workspace()
    let url = f.inbox.appending(path: "download.pdf")
    try Fiction.pdf("Invoice #7990   Northlyn PrivateMarker").write(to: url)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.setRules([Rule(category: "Special", folder: "Custom/One",
                         conditions: [.init(.name, "COMP4129"), .init(.text, "Northlyn")]),
                    Rule(category: "Billing", folder: "Custom/Two", conditions: [.init(.text, "Northlyn")])])
    try w.add(url)
    let restored = try f.workspace()
    let item = try #require(restored.library.queue.first)
    try f.fm.removeItem(at: url)
    let options = restored.assess(item, name: "COMP4129 Lecture 2.pdf", manual: nil)
    #expect(options.choices.map(\.folder) == ["Custom/One", "Custom/Two", "University/COMP4129/Lectures", "Finance/Invoices"])
    #expect(options.conflict)
    #expect(options.issue != nil)
    #expect(try Data(contentsOf: f.db).range(of: Data("PrivateMarker".utf8)) == nil)
}

@Test func onlyUnambiguousExistingFoldersAreReused() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.output, central: true)
    try w.connect(f.inbox, central: false)
    let folder = f.output.appending(path: "finance/Invoice")
    try f.fm.createDirectory(at: folder, withIntermediateDirectories: true)
    try f.fm.createSymbolicLink(at: f.output.appending(path: "Unsafe"), withDestinationURL: f.inbox)
    try w.add(f.source)
    let item = try #require(w.library.queue.first)
    let result = w.assess(item, name: "Invoice 7654.pdf", manual: nil)
    #expect(result.choices.first?.folder == "finance/Invoice")
    #expect(result.conflict)
    #expect(w.subfolders(in: "") == ["finance"])
    #expect(w.subfolders(in: "Unsafe").isEmpty)
    #expect(w.subfolders(in: "../Inbox").isEmpty)
    #expect(try f.fm.contentsOfDirectory(atPath: folder.path).isEmpty)
}

@Test @MainActor func conflictingHeadersNeverCombineTwoDifferentModules() throws {
    let f = try Sample(), w = try f.workspace()
    let file = f.inbox.appending(path: "COMP4128 Lab 4.pdf")
    try Fiction.pdf("COMP4129 Lecture 5").write(to: file)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(file)
    let item = try #require(w.library.queue.first)
    let draft = Draft(item)
    draft.apply(w.assess(item, name: draft.name, manual: nil), id: draft.checkID)
    #expect(draft.name == file.lastPathComponent)
    #expect(draft.assessment.choices.map(\.folder) == ["University/COMP4129/Lectures", "University/COMP4128/Labs"])
    #expect(draft.assessment.conflict && !draft.canApprove)
    #expect(w.previewBatch([item]).selected.isEmpty)
    #expect(w.approveBatch([item]).completed == 0)
    // SwiftUI writes the displayed value back when the field receives focus.
    let displayed = draft.folder
    draft.folder = displayed
    draft.apply(w.assess(item, name: draft.name, manual: draft.manual), id: draft.checkID)
    #expect(draft.manual == nil && !draft.canApprove && !draft.edit.ready)
    draft.manual = displayed
    draft.apply(w.assess(item, name: draft.name, manual: draft.manual), id: draft.checkID)
    #expect(draft.canApprove && draft.edit.ready)
    draft.folder = "Personal/Check"
    draft.apply(w.assess(item, name: draft.name, manual: draft.manual), id: draft.checkID)
    #expect(draft.canApprove)
    #expect(w.approveBatch([item], edits: [item.id: draft.edit]).completed == 1)
    #expect(try FileVersion.read(f.output.appending(path: draft.relative)).hash == item.version?.hash)
}

@Test @MainActor func aBusyReaderCannotBlockSuggestionsOrEnableAnUncheckedMove() async throws {
    let f = try Sample(), w = try f.workspace()
    let url = f.inbox.appending(path: "download.pdf")
    try Fiction.pdf("Fictional bookshop notes").write(to: url)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(url)
    let item = try #require(w.library.queue.first)
    let draft = Draft(item)
    draft.name = "COMP4128 Lecture 5.pdf"
    let id = draft.checkID
    var checks = 0
    for _ in 0..<2 { // Both Review and the popover are showing the same file.
        draft.scheduleCheck { current in
            checks += 1
            draft.apply(item.recommendations(name: draft.name, rules: []), id: current, provisional: true)
        }
    }
    await draft.pending?.value
    #expect(checks == 1 && draft.folder == "University/COMP4128/Lectures")
    #expect(draft.checking && !draft.canApprove)
    #expect(w.approveBatch([item], edits: [item.id: draft.edit]).completed == 0)
    let delayed = w.assess(item, name: draft.name, manual: nil)
    draft.manual = "My notes"
    draft.apply(delayed, id: id)
    #expect(draft.folder == "My notes" && !draft.canApprove)
    draft.apply(w.assess(item, name: draft.name, manual: draft.manual), id: draft.checkID)
    #expect(draft.canApprove && draft.folder == "My notes")
    #expect(try w.moves.history().isEmpty)
}

@Test @MainActor func quickFilenameAcceptsPastedNamesAndPreservesTheSourceExtension() throws {
    let f = try Sample(), w = try f.workspace()
    let url = f.inbox.appending(path: "download.PDF")
    try Fiction.pdf("Fictional training notes").write(to: url)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(url)
    let item = try #require(w.library.queue.first)
    let draft = Draft(item)
    for invalid in ["", "Untitled", "Sample invoice.docx", "Repeat.pdf.pdf"] {
        draft.name = invalid
        let displayed = draft.quickName
        draft.quickName = displayed
        draft.apply(w.assess(item, name: draft.name, manual: nil), id: draft.checkID)
        #expect(draft.name == invalid && !draft.canApprove)
    }
    for input in ["COMP4228 Lecture 8", "COMP4228 Lecture 8.pdf", "COMP4228 Lecture 8.PDF"] {
        draft.quickName = input
        #expect(draft.name == "COMP4228 Lecture 8.PDF")
        #expect(draft.quickName == "COMP4228 Lecture 8")
        draft.apply(w.assess(item, name: draft.name, manual: nil), id: draft.checkID)
        #expect(draft.canApprove && draft.relative == "University/COMP4228/Lectures/COMP4228 Lecture 8.PDF")
    }
    draft.quickName = "invoice.pdf.pdf"
    #expect(draft.quickName == draft.name)
    #expect(w.destinationIssue(item, name: draft.name, folder: "")?.message == "Remove the repeated file extension.")
    draft.quickName = "invoice.pdf"
    #expect(draft.name == "invoice.PDF")
    draft.quickName = "Notes.2026"
    #expect(draft.name == "Notes.2026.PDF")
    draft.quickName = String(repeating: "图", count: 84)
    #expect(w.destinationIssue(item, name: draft.name, folder: "")?.message == "The filename is too long. Shorten it and try again.")
    draft.quickName = String(repeating: "图", count: 83)
    #expect(w.destinationIssue(item, name: draft.name, folder: "") == nil)
    #expect(try w.moves.history().isEmpty)
}

@Test @MainActor func quickEditingRoundTripsOtherExtensions() {
    for ext in ["docx", "PPTX", "png", "HEIC", "jpg", "jpeg"] {
        let url = URL(fileURLWithPath: "/Fiction/Source." + ext)
        let review = Review(id: UUID(), url: url, version: nil,
                            suggestion: Suggestion(category: "", name: url.lastPathComponent, folder: "", reason: ""))
        let draft = Draft(review)
        draft.quickName = "设计.v2." + ext.lowercased()
        #expect(draft.name == "设计.v2." + ext)
        #expect(draft.quickName == "设计.v2")
        draft.quickName += " (Final)"
        #expect(draft.name == "设计.v2 (Final)." + ext)
        draft.name = "Revised." + ext
        #expect(draft.quickName == "Revised")
    }
}
