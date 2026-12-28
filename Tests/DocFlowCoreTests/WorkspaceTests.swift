import Foundation
import Testing
@testable import DocFlowCore

extension Sample {
    func workspace() throws -> Workspace {
        try Workspace(database: db, scoped: false, location: { _ in .local })
    }
}

@Test func localReviewLifecycle() throws {
    let s = try Sample(), w = try s.workspace()
    try w.connect(s.output, central: true)
    try w.connect(s.inbox, central: false)
    try w.add(s.source)
    let item = try #require(w.library.queue.first)
    #expect(item.suggestion.relative == s.target)
    try w.reject(item.id)
    #expect(w.library.queue.isEmpty)
    #expect(try s.fm.contentsOfDirectory(atPath: s.output.path).isEmpty)
    try w.add(s.source)
    let fresh = try #require(w.library.queue.first)
    let request = try w.propose(fresh, relative: "Edited/Lab.pdf")
    let action = try w.perform(request)
    let reopened = try s.workspace()
    #expect(reopened.library.queue.isEmpty)
    #expect(try reopened.moves.history().first?.id == action.id)
    try reopened.perform(reopened.undo(action.id))
    #expect(try Data(contentsOf: s.source) == Data("fictional lab".utf8))
}

@Test func replacedCentralFolderStopsApproval() throws {
    let s = try Sample(), w = try s.workspace()
    try w.connect(s.output, central: true)
    try w.connect(s.inbox, central: false)
    try w.add(s.source)
    let old = try #require(w.library.queue.first)
    try s.fm.moveItem(at: s.output, to: s.dir.appending(path: "Old"))
    try s.fm.createDirectory(at: s.output, withIntermediateDirectories: false)
    #expect(throws: Error.self) { try w.propose(old, relative: s.target) }
    #expect(s.fm.fileExists(atPath: s.source.path))
}

@Test func checkConflictOffersOnlyAnUnusedNameAndNeverMoves() throws {
    let f = try Sample(), w = try f.workspace()
    let url = f.inbox.appending(path: "download.pdf")
    try Fiction.pdf("Northlyn Print Studio  Invoice #3401").write(to: url)
    try w.connect(f.output, central: true)
    try w.connect(f.inbox, central: false)
    try w.add(url)
    let item = try #require(w.library.queue.first)
    let proposal = item.suggestion
    let directory = f.output.appending(path: proposal.folder)
    #expect(w.destinationIssue(item, name: proposal.name, folder: proposal.folder) == nil)
    #expect(!f.fm.fileExists(atPath: directory.path))
    try f.fm.createDirectory(at: directory, withIntermediateDirectories: true)
    let first = directory.appending(path: proposal.name)
    try Data("existing invoice".utf8).write(to: first)
    try Data("earlier copy".utf8).write(to: directory.appending(path: "Invoice 3401 (2).pdf"))
    let issue = try #require(w.destinationIssue(item, name: proposal.name, folder: proposal.folder))
    #expect(issue.suggestedName == "Invoice 3401 (3).pdf")
    let name = try #require(issue.suggestedName)
    #expect(w.destinationIssue(item, name: name, folder: proposal.folder) == nil)
    #expect(w.library.queue.first == item)
    #expect(f.fm.fileExists(atPath: url.path))
    #expect(try w.moves.history().isEmpty)
    // A different writer can take the suggestion after the preview.
    let late = directory.appending(path: name)
    try Data("late arrival".utf8).write(to: late)
    #expect(throws: Problem.self) { try w.propose(item, relative: proposal.folder + "/" + name) }
    #expect(try String(contentsOf: first) == "existing invoice")
    #expect(try String(contentsOf: late) == "late arrival")
}

@Test func checkConflictRespectsPendingNamesAndInvalidPaths() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.output, central: true)
    try w.connect(f.inbox, central: false)
    try w.add(f.source)
    let second = f.inbox.appending(path: "second.pdf")
    try Fiction.pdf("COMP4128 Lab 10 practice").write(to: second)
    try w.add(second)
    let item = try #require(w.library.queue.first)
    let issue = try #require(w.destinationIssue(item, name: item.suggestion.name, folder: item.suggestion.folder))
    #expect(issue.suggestedName == "COMP4128 – Lab 10 (2).pdf")
    #expect(!issue.requiresEdit)
    for (name, folder) in [("a.txt", ""), ("x.pdf", "../escape"), ("hidden/sub.pdf", "Finance")] {
        let invalid = try #require(w.destinationIssue(item, name: name, folder: folder))
        #expect(invalid.suggestedName == nil)
        #expect(invalid.requiresEdit)
    }
    let extensionIssue = w.destinationIssue(item, name: "Practice Lab.txt", folder: "")
    #expect(extensionIssue?.message == "Keep the original file extension.")
    let folderIssue = w.destinationIssue(item, name: "Practice Lab.pdf", folder: "../escape")
    #expect(folderIssue?.message == "Enter a subfolder like Finance/Invoices, or leave it empty.")
    #expect(w.destinationIssue(item, name: "Practice Lab.PDF", folder: "") == nil)
    #expect(try f.fm.contentsOfDirectory(atPath: f.output.path).isEmpty)
    #expect(try w.moves.history().isEmpty)
}

@Test func pendingDownloadReservesNamesInReviewAndBatch() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.output, central: true)
    try w.connect(f.inbox, central: false)
    try w.add(f.source)
    let item = try #require(w.library.queue.first)
    let folder = f.output.appending(path: item.suggestion.folder)
    try f.fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let target = folder.appending(path: item.suggestion.name)
    try Data("partial".utf8).write(to: target.appendingPathExtension("crdownload"))
    try f.fm.createSymbolicLink(at: folder.appending(path: "COMP4128 – Lab 10 (2).pdf.part"),
                                withDestinationURL: f.dir.appending(path: "absent"))
    let issue = w.destinationIssue(item, name: item.suggestion.name, folder: item.suggestion.folder)
    #expect(issue?.suggestedName == "COMP4128 – Lab 10 (3).pdf")
    #expect(w.previewBatch([item]).issues[item.id] != nil)
    #expect(w.approveBatch([item]).pending.count == 1)
    #expect(w.library.queue == [item])
    #expect(try w.moves.history().isEmpty)
    #expect(!f.fm.fileExists(atPath: target.path))
}
