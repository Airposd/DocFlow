import Foundation
import Testing
@testable import DocFlowCore

private func batchSample(_ count: Int) throws -> (Sample, Workspace) {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    for n in 1...count {
        let url = f.inbox.appending(path: "draft-\(n).pdf")
        try Fiction.pdf("COMP4128 Laboratory \(n) worksheet").write(to: url)
        try w.add(url)
    }
    return (f, w)
}

@Test func twentyApprovalsAndOneEditedRestore() throws {
    let (s, w) = try batchSample(20)
    let approved = w.library.queue
    #expect(approved.allSatisfy { $0.defaultSelected })
    let conflict = s.output.appending(path: approved.last!.suggestion.relative)
    try s.fm.createDirectory(at: conflict.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("occupied".utf8).write(to: conflict)
    let report = w.approveBatch(approved)
    #expect(report.completed == 19 && report.pending.count == 1)
    #expect(w.library.queue.count == 1)
    let actions = try w.moves.history()
    let changed = try #require(actions.first)
    try Data("latest".utf8).write(to: changed.target)
    let undone = w.undoBatch(actions)
    #expect(undone.completed == 18 && undone.pending.count == 1)
    let request = try w.undo(changed.id)
    #expect(!request.warnings.isEmpty)
    try w.perform(request, confirmed: true)
    #expect(try String(contentsOf: changed.original.url) == "latest")
    #expect(try String(contentsOf: conflict) == "occupied")
    #expect(w.library.queue.count == 1)
}

@Test func manualOptInAndDuplicateTargets() throws {
    let (s, w) = try batchSample(3)
    let uncertain = s.inbox.appending(path: "unclear.pdf")
    try Fiction.pdf("Fictional road trip itinerary").write(to: uncertain)
    try w.add(uncertain)
    let copy = s.inbox.appending(path: "another.pdf")
    try s.fm.copyItem(at: w.library.queue[2].url, to: copy)
    try w.add(copy)
    let duplicate = try #require(w.library.queue.last)
    try w.reject(w.library.queue[2].id)
    var selected = w.library.queue.filter(\.defaultSelected)
    #expect(selected.count == 2)
    selected.append(duplicate)
    #expect(w.approveBatch(selected).completed == 3)
    #expect(w.library.queue.first?.url == uncertain)
    let (other, next) = try batchSample(1)
    let same = other.inbox.appending(path: "second.pdf")
    try Fiction.pdf("COMP4128 Laboratory 1 new text").write(to: same)
    try next.add(same)
    #expect(next.approveBatch(next.library.queue).pending.count == 2)
    #expect(try next.moves.history().isEmpty)
}

@Test func batchCannotSilenceUnknownSharing() throws {
    let f = try Sample(), w = try Workspace(database: f.db, scoped: false, location: { _ in .unknown })
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(f.source)
    let result = w.approveBatch(w.library.queue)
    #expect(result.completed == 0 && result.pending.count == 1)
    #expect(f.fm.fileExists(atPath: f.source.path))
}

@Test func batchPreviewSeparatesConflictsWarningsAndManualChoices() throws {
    let (f, w) = try batchSample(4)
    let occupied = f.output.appending(path: w.library.queue[0].suggestion.relative)
    try f.fm.createDirectory(at: occupied.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("existing".utf8).write(to: occupied)
    let competing = f.inbox.appending(path: "other-name.pdf")
    try Fiction.pdf("COMP4128 Lab 2 additional guide").write(to: competing)
    try w.add(competing)
    let copy = f.inbox.appending(path: "copy.pdf")
    try f.fm.copyItem(at: w.library.queue[2].url, to: copy)
    try w.add(copy)
    try w.reject(w.library.queue[2].id)
    let items = w.library.queue
    let preview = w.previewBatch(items)
    #expect(preview.selected == [items[2].id])
    #expect(Set(preview.issues.keys) == [items[0].id, items[1].id, items[3].id])
    #expect(items[4].duplicate && !preview.selected.contains(items[4].id))
    #expect(w.library.queue == items)
    #expect(try w.moves.history().isEmpty)
    #expect(try String(contentsOf: occupied) == "existing")
    // After preview, the original decision is never sufficient to bypass revalidation.
    let late = f.output.appending(path: items[2].suggestion.relative)
    try Data("late".utf8).write(to: late)
    let selected = items.filter { preview.selected.contains($0.id) }
    #expect(w.approveBatch(selected).completed == 0)
    #expect(try String(contentsOf: late) == "late")
    #expect(try w.moves.history().isEmpty)
}

@Test func batchPreviewLeavesSharingChangesForIndividualConfirmation() throws {
    let f = try Sample()
    let w = try Workspace(database: f.db, scoped: false, location: { _ in .unknown })
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try Fiction.pdf("COMP4128 Laboratory 10 worksheet").write(to: f.source)
    try w.add(f.source)
    let first = try #require(w.library.queue.first)
    #expect(first.defaultSelected)
    let preview = w.previewBatch([first])
    #expect(preview.selected.isEmpty)
    #expect(preview.issues[first.id] == "Confirm this file separately.")
    #expect(f.fm.fileExists(atPath: f.source.path))
    #expect(try w.moves.history().isEmpty)
}

@Test func editedReviewIsNotPreselectedUnderItsOriginalName() throws {
    let (f, w) = try batchSample(2)
    let items = w.library.queue
    let edited = items[0], unchanged = items[1]
    let preview = w.previewBatch(items, edits: [edited.id: DraftEdit(name: "New draft.pdf", folder: "Labs")])
    #expect(preview.selected == [unchanged.id])
    #expect(preview.issues[edited.id] != nil)
    #expect(w.previewBatch(items).selected == [edited.id, unchanged.id])
    #expect(w.library.queue == items)
    #expect(try w.moves.history().isEmpty)
    #expect(try f.fm.contentsOfDirectory(atPath: f.output.path).isEmpty)
}

@Test func batchUsesDisplayedEditsChecksCollisionsAndRestoresBytes() throws {
    let (f, w) = try batchSample(4)
    let items = w.library.queue
    let first = items[0], second = items[1], third = items[2], fourth = items[3]
    var edits = [first.id: DraftEdit(name: "汇总.pdf", folder: "Custom"),
                 second.id: DraftEdit(name: "汇总.pdf", folder: "custom"),
                 third.id: DraftEdit(name: "Changed.pdf", folder: "Course/One")]
    let preview = w.previewBatch(items, edits: edits)
    #expect(preview.selected == [fourth.id])
    #expect(preview.issues[first.id] == preview.issues[second.id])
    #expect(w.approveBatch([first, second], edits: edits).completed == 0)
    edits[second.id] = DraftEdit(name: "wrong/path.pdf", folder: "Custom")
    try Data("unrelated".utf8).write(to: third.url, options: .atomic)
    let report = w.approveBatch(items, edits: edits)
    #expect(report.completed == 2 && report.pending.count == 2)
    let editedPath = f.output.appending(path: "Custom/汇总.pdf")
    #expect(try FileVersion.read(editedPath).hash == first.version?.hash)
    #expect(try String(contentsOf: third.url) == "unrelated")
    #expect(f.fm.fileExists(atPath: second.url.path))
    #expect(!f.fm.fileExists(atPath: f.output.appending(path: first.suggestion.relative).path))
    #expect(w.approveBatch([first], edits: edits).completed == 0)
    #expect(try w.undoBatch(w.moves.history()).completed == 2)
    #expect(try FileVersion.read(first.url) == first.version)
    #expect(try FileVersion.read(fourth.url) == fourth.version)
}

@Test @MainActor func sharedDraftEditsRequireCurrentValidation() throws {
    let (f, w) = try batchSample(2)
    let item = w.library.queue[0], draft = Draft(item)
    draft.name = "Lab Practice.pdf"
    draft.folder = "Practical"
    let stale = draft.edit
    #expect(w.approveBatch([item], edits: [item.id: stale]).completed == 0)
    draft.apply(w.assess(item, name: draft.name, manual: draft.manual), id: draft.checkID)
    #expect(draft.edit != stale)
    let edit = draft.edit
    #expect(edit.relative == "Practical/Lab Practice.pdf")
    #expect(try w.moves.history().isEmpty)
    let plan = try w.propose(item, relative: draft.relative)
    try w.perform(plan)
    #expect(throws: Problem.self) { try w.perform(plan) }
    #expect(try w.moves.history().count == 1)
    #expect(try FileVersion.read(f.output.appending(path: edit.relative)).hash == item.version?.hash)
}

@Test func changedBatchDraftDoesNotBlockOtherSelections() throws {
    let (f, w) = try batchSample(2)
    let items = w.library.queue
    let displayed = [items[0].id: DraftEdit(name: "Shown.pdf", folder: "Custom")]
    let live = [items[0].id: DraftEdit(name: "Changed.pdf", folder: "Custom")]
    let report = w.approveBatch(items, edits: live, displayed: displayed)
    #expect(report.completed == 1 && report.pending.map(\.file) == [items[0].url.lastPathComponent])
    #expect(try FileVersion.read(items[0].url) == items[0].version)
    #expect(try FileVersion.read(f.output.appending(path: items[1].suggestion.relative)).hash == items[1].version?.hash)
}
