import Foundation
import Testing
@testable import DocFlowCore

final class Sample {
    let fm = FileManager.default
    let dir = try! canonicalFolder(FileManager.default.temporaryDirectory)
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    var inbox: URL { dir.appending(path: "Inbox") }
    var output: URL { dir.appending(path: "Filed") }
    var source: URL { inbox.appending(path: "comp4128-autumn26-lab10-student.pdf") }
    var db: URL { dir.appending(path: "history.sqlite") }
    let target = "University/COMP4128/Labs/COMP4128 – Lab 10.pdf"

    init() throws {
        try fm.createDirectory(at: inbox, withIntermediateDirectories: true)
        try fm.createDirectory(at: output, withIntermediateDirectories: true)
        try Data("fictional lab".utf8).write(to: source)
    }

    deinit { try? fm.removeItem(at: dir) }

    func engine() throws -> Moves { try Moves(store: Store(url: db)) }
    func plan(_ moves: Moves, _ relative: String? = nil) throws -> MoveRequest {
        try moves.prepare(file: FileVersion.read(source), root: output, relative: relative ?? target)
    }
}

@Test func previewMoveAndPersistentUndo() throws {
    let f = try Sample(), moves = try f.engine()
    let original = try Data(contentsOf: f.source)
    _ = try f.plan(moves, "Changed.pdf")
    let plan = try f.plan(moves)
    #expect(try f.fm.contentsOfDirectory(atPath: f.output.path).isEmpty)
    let done = try moves.execute(plan, confirmed: true)
    #expect(!f.fm.fileExists(atPath: f.source.path))
    #expect(try Data(contentsOf: plan.target) == original)
    let reopened = try f.engine()
    let undo = try reopened.prepareUndo(done.id)
    try reopened.execute(undo, confirmed: true)
    #expect(try Data(contentsOf: f.source) == original)
    #expect(throws: Error.self) { try reopened.prepareUndo(done.id) }
}

@Test(arguments: [" COMP4128 Lab 10.pdf", "收据:3401.pdf", "Notes 👩‍💻.pdf"])
func undoRestoresOriginalSpellingAfterReopen(_ name: String) throws {
    let f = try Sample(), w = try f.workspace()
    let original = f.inbox.appending(path: name)
    let bytes = Fiction.pdf("Northlyn Print Studio  Invoice #3401")
    try bytes.write(to: original)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(original)
    let item = try #require(w.library.queue.first)
    let action = try w.perform(w.propose(item, relative: item.suggestion.relative))
    let reopened = try f.workspace()
    let undo = try reopened.undo(action.id)
    #expect(undo.target.path.utf8.elementsEqual(original.path.utf8))
    try Data("another file".utf8).write(to: original, options: .withoutOverwriting)
    #expect(throws: Problem.self) { try reopened.perform(undo) }
    #expect(try String(contentsOf: original) == "another file")
    try f.fm.removeItem(at: original)
    try reopened.perform(undo)
    #expect(try Data(contentsOf: original) == bytes)
    #expect(!f.fm.fileExists(atPath: action.target.path))
}

@Test func undoOnlyAllowsTheRecordedFileAndDestination() throws {
    let f = try Sample(), e = try f.engine()
    let action = try e.execute(f.plan(e), confirmed: true)
    let filed = try FileVersion.read(action.target)
    #expect(throws: Problem.self) {
        try e.prepare(file: filed, root: f.inbox, relative: "Different.pdf", undo: action)
    }
    #expect(throws: Problem.self) {
        try e.prepare(file: filed, root: f.dir, relative: f.source.lastPathComponent, undo: action)
    }
    let other = f.output.appending(path: "Unrelated.pdf")
    try f.fm.copyItem(at: action.target, to: other)
    #expect(throws: Problem.self) {
        try e.prepare(file: FileVersion.read(other), root: f.inbox, relative: f.source.lastPathComponent, undo: action)
    }
    #expect(try FileVersion.read(action.target) == filed)
}

@Test func rejectsUnsafePathsAndLinks() throws {
    let f = try Sample(), e = try f.engine()
    for value in ["", "../a.pdf", "a/../b.pdf", "/tmp/x.pdf", "a//b.pdf", "./c.pdf", "a.txt", "a\u{0000}x.pdf",
                  " new.pdf", "Invoice:1.pdf"] {
        #expect(throws: Error.self) { try f.plan(e, value) }
    }
    let plan = try f.plan(e, "Link/new.pdf")
    try f.fm.createSymbolicLink(at: f.output.appending(path: "Link"), withDestinationURL: f.inbox)
    #expect(throws: Error.self) { try e.execute(plan, confirmed: true) }
    #expect(!f.fm.fileExists(atPath: f.inbox.appending(path:"new.pdf").path))
    #expect(f.fm.fileExists(atPath: f.source.path))
}

@Test func changedSourceAndLateCollision() throws {
    let f = try Sample(), e = try f.engine()
    let p = try f.plan(e, "Lab.pdf")
    try Data("occupied".utf8).write(to: p.target)
    #expect(throws: Error.self) { try e.execute(p, confirmed: true) }
    #expect(try String(contentsOf: p.target) == "occupied")
    let next = try f.plan(e, "New.pdf")
    try Data("edited".utf8).write(to: f.source)
    #expect(throws: Error.self) { try e.execute(next, confirmed: true) }
    #expect(!f.fm.fileExists(atPath: next.target.path))
}

@Test func undoEditsRequireConfirmation() throws {
    let f = try Sample(), e = try f.engine()
    let action = try e.execute(f.plan(e), confirmed: true)
    try Data("latest".utf8).write(to: action.target)
    let undo = try e.prepareUndo(action.id)
    #expect(!undo.warnings.isEmpty)
    #expect(throws: Error.self) { try e.execute(undo) }
    try e.execute(undo, confirmed: true)
    #expect(try String(contentsOf: f.source) == "latest")
}

@Test func undoRefusesReplacementAndReusedPath() throws {
    let f = try Sample(), e = try f.engine()
    let action = try e.execute(f.plan(e), confirmed: true)
    try Data("other".utf8).write(to: f.source)
    #expect {
        try e.prepareUndo(action.id)
    } throws: { error in
        guard let problem = error as? Problem else { return false }
        return problem.nameConflict && problem.message.contains("Finder") && problem.message.contains("Undo")
    }
    #expect(try String(contentsOf: f.source) == "other")
    #expect(try String(contentsOf: action.target) == "fictional lab")
    try f.fm.removeItem(at: f.source)
    try f.fm.removeItem(at: action.target)
    try Data("different".utf8).write(to: action.target)
    #expect(throws: Error.self) { try e.prepareUndo(action.id) }
}

@Test func interruptedMoveReconcilesWithoutRetry() throws {
    for stage in ["before", "after", "ambiguous", "undo"] {
        let f = try Sample(), engine = try f.engine()
        let p = try f.plan(engine, "Target.pdf")
        var action = Action(id: UUID(), batch: UUID(), date: Date(), original: p.file, target: p.target,
                            phase: .pending, expected: p.file)
        if stage == "after" { try f.fm.moveItem(at: f.source, to: p.target) }
        if stage == "ambiguous" { try Data("different".utf8).write(to: p.target) }
        if stage == "undo" {
            action.phase = .undoing
            action.expected = FileVersion(url: p.target, stamp: p.file.stamp, hash: p.file.hash)
        }
        try engine.record(action)
        let restarted = try f.engine()
        try restarted.recover()
        let phase = try restarted.history().first?.phase
        #expect(phase == ["before": .failed, "after": .moved, "ambiguous": .attention, "undo": .undone][stage])
        #expect(f.fm.fileExists(atPath: f.source.path) == (stage != "after"))
    }
}

@Test func sharingWarningsCannotBeBypassed() throws {
    let f = try Sample()
    var location: Location = .local
    let e = try Moves(store: Store(url: f.db), location: { _ in location })
    let p = try f.plan(e)
    location = .shared
    #expect(throws: Error.self) { try e.execute(p, confirmed: true) }
    let shared = try f.plan(e)
    #expect(throws: Error.self) { try e.execute(shared) }
    #expect(f.fm.fileExists(atPath: f.source.path))
    let a = try e.execute(shared, confirmed: true)
    location = .unknown
    let undo = try e.prepareUndo(a.id)
    #expect(throws: Error.self) { try e.execute(undo) }
    #expect(f.fm.fileExists(atPath: p.target.path))
    try e.execute(undo, confirmed: true)
}

@Test func pendingDownloadAtSourceStopsConfirmedMove() throws {
    let f = try Sample(), e = try f.engine()
    let plan = try f.plan(e, "Lab.pdf")
    let partial = f.source.appendingPathExtension("part")
    try Data("partial".utf8).write(to: partial)
    #expect(throws: Problem.self) { try e.execute(plan, confirmed: true) }
    #expect(try e.history().isEmpty)
    #expect(!f.fm.fileExists(atPath: plan.target.path))
    #expect(try String(contentsOf: partial) == "partial")
    #expect(try String(contentsOf: f.source) == "fictional lab")
}

@Test func pendingDownloadInInboxStopsUndoUntilCleared() throws {
    let f = try Sample(), e = try f.engine()
    let action = try e.execute(f.plan(e), confirmed: true)
    let undo = try e.prepareUndo(action.id)
    let partial = f.source.appendingPathExtension("download")
    try f.fm.createDirectory(at: partial, withIntermediateDirectories: false)
    #expect(throws: Problem.self) { try e.execute(undo, confirmed: true) }
    #expect(try e.history().first?.phase == .moved)
    #expect(!f.fm.fileExists(atPath: f.source.path))
    #expect(try String(contentsOf: action.target) == "fictional lab")
    try f.fm.removeItem(at: partial)
    try e.execute(e.prepareUndo(action.id), confirmed: true)
    #expect(try String(contentsOf: f.source) == "fictional lab")
}

@Test func pendingDownloadAfterFolderCreationStopsFinalRename() throws {
    let f = try Sample()
    let partial = f.output.appending(path: "Labs/Lab.pdf.crdownload")
    let e = try Moves(store: Store(url: f.db), location: { url in
        // This folder first exists during the last location check, after the journal entry.
        if url.lastPathComponent == "Labs" { try? Data("partial".utf8).write(to: partial) }
        return .local
    })
    let plan = try f.plan(e, "Labs/Lab.pdf")
    #expect(throws: Problem.self) { try e.execute(plan, confirmed: true) }
    #expect(try e.history().first?.phase == .failed)
    #expect(!f.fm.fileExists(atPath: plan.target.path))
    #expect(try String(contentsOf: partial) == "partial")
    #expect(try String(contentsOf: f.source) == "fictional lab")
}

@Test func pendingDownloadChecksAllowFullLengthNames() throws {
    let f = try Sample(), e = try f.engine()
    let name = String(repeating: "a", count: 251) + ".pdf"
    let action = try e.execute(f.plan(e, name), confirmed: true)
    #expect(try String(contentsOf: action.target) == "fictional lab")
    try e.execute(e.prepareUndo(action.id), confirmed: true)
    #expect(try String(contentsOf: f.source) == "fictional lab")
}
