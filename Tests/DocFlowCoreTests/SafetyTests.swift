import Darwin
import Foundation
import Testing
@testable import DocFlowCore

@Test func confirmationInvalidAfterRuleChange() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(f.source)
    let plan = try w.propose(w.library.queue[0], relative: f.target)
    try w.setRules([Rule(category: "Teaching", folder: "Teaching", conditions: [.init(.ext, "pdf")])])
    #expect(throws: Error.self) { try w.perform(plan, confirmed: true) }
    #expect(f.fm.fileExists(atPath: f.source.path))
}

@Test func changedSubfolderBlocksRestore() throws {
    let f = try Sample(), moves = try f.engine()
    let action = try moves.execute(f.plan(moves), confirmed: true)
    try f.fm.moveItem(at: f.inbox, to: f.dir.appending(path: "Prior"))
    try f.fm.createDirectory(at: f.inbox, withIntermediateDirectories: false)
    #expect(throws: Error.self) { try moves.prepareUndo(action.id) }
    #expect(f.fm.fileExists(atPath: action.target.path))
}

@Test func differentVolumeRefusedBeforeCreation() throws {
    let f = try Sample(), moves = try f.engine()
    var fake = stat()
    #expect(lstat(f.source.path, &fake) == 0)
    fake.st_dev = fake.st_dev &+ 1
    let file = try FileVersion(url: f.source, stamp: FileStamp(fake), hash: "simulated")
    #expect(throws: Error.self) { try moves.prepare(file: file, root: f.output, relative: f.target) }
    #expect(try f.fm.contentsOfDirectory(atPath: f.output.path).isEmpty)
    #expect(f.fm.fileExists(atPath: f.source.path))
}

@Test func missingWatchDoesNotBlockHealthyOne() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: false)
    try f.fm.moveItem(at: f.inbox, to: f.dir.appending(path: "Elsewhere"))
    try Data("file".utf8).write(to: f.output.appending(path: "new.pdf"))
    try w.poll()
    try w.poll()
    #expect(w.offline == Set([w.library.sources[0].id]))
    #expect(w.library.queue.count == 1)
}

@Test(.enabled(if: geteuid() != 0))
func lostFolderAccessBlocksApprovalWhileOtherWatchContinues() throws {
    let f = try Sample(), w = try f.workspace()
    let other = f.dir.appending(path: "Other")
    try f.fm.createDirectory(at: other, withIntermediateDirectories: false)
    try w.connect(f.inbox, central: false)
    try w.connect(other, central: false)
    try w.connect(f.output, central: true)
    try w.add(f.source)
    let plan = try w.propose(#require(w.library.queue.first), relative: f.target)
    let first = w.library.sources[0].id
    let arrival = other.appending(path: "New.pdf")
    let permissions = try #require(f.fm.attributesOfItem(atPath: f.inbox.path)[.posixPermissions] as? NSNumber)
    try f.fm.setAttributes([.posixPermissions: 0], ofItemAtPath: f.inbox.path)
    defer { try? f.fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: f.inbox.path) }
    try Fiction.pdf("Invoice #3100").write(to: arrival)
    try w.poll()
    try w.poll()
    #expect(w.offline == [first])
    #expect(w.library.queue.contains { $0.url == arrival && $0.version != nil })
    #expect(throws: Problem.self) { try w.perform(plan, confirmed: true) }
    #expect(try w.moves.history().isEmpty)
    #expect(try f.fm.contentsOfDirectory(atPath: f.output.path).isEmpty)
    try f.fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: f.inbox.path)
    try w.poll()
    #expect(w.offline.isEmpty)
    #expect(try Data(contentsOf: f.source) == Data("fictional lab".utf8))
}

@Test func staleGrantAndCloudConsentFailClosed() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    w.availability = { _, _ in .online }
    w.materialize = { _ in Issue.record("Stale consent triggered a download") }
    try w.add(f.source)
    let item = w.library.queue[0]
    try Data("replacement".utf8).write(to: f.source, options: .atomic)
    #expect(throws: Error.self) { try w.download(item) }
    try w.disconnect(w.library.sources[0].id)
    #expect(throws: Error.self) { try w.add(f.source) }
    #expect(w.library.hashes.isEmpty)
}

@Test func rescanReplacesStaleVersionAndMissingUndoStaysPending() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    let source = w.library.sources[0].id
    try w.scan(source)
    let item = w.library.queue[0]
    try Data("changed in place".utf8).write(to: f.source)
    try w.scan(source)
    let next = try #require(w.library.queue.first)
    #expect(next.version?.hash != item.version?.hash)
    let action = try w.perform(w.propose(next, relative: f.target))
    try f.fm.moveItem(at: action.target, to: f.dir.appending(path: "Other.pdf"))
    #expect(w.undoBatch([action]).pending.count == 1)
    #expect(try w.moves.history()[0].phase == .moved)
}

@Test func privateLocalFoldersPermitOrdinaryApproval() throws {
    let f = try Sample(), moves = try f.engine()
    let request = try f.plan(moves)
    #expect(request.warnings.isEmpty)
    try moves.execute(request)
}

@Test func approvalBindsExistingSubfoldersAndMissingComponents() throws {
    for change in ["replace", "remove", "appear"] {
        let f = try Sample()
        let moves = try Moves(store: Store(url: f.db), location: { _ in .shared })
        let subfolder = f.output.appending(path: "Finance")
        if change != "appear" { try f.fm.createDirectory(at: subfolder, withIntermediateDirectories: false) }
        let request = try f.plan(moves, "Finance/Printing/Invoice 3401.pdf")
        #expect(!request.warnings.isEmpty)
        if change != "appear" { try f.fm.moveItem(at: subfolder, to: f.dir.appending(path: "Previous")) }
        if change != "remove" { try f.fm.createDirectory(at: subfolder, withIntermediateDirectories: false) }
        #expect(throws: Problem.self) { try moves.execute(request, confirmed: true) }
        #expect(f.fm.fileExists(atPath: f.source.path))
        #expect(!f.fm.fileExists(atPath: request.target.path))
        #expect(try moves.history().isEmpty)
    }
}

@Test func interruptedFilingWaitsForAccessAndNeverReplays() throws {
    for undo in [false, true] {
        for afterRename in [false, true] {
            let f = try Sample(), w = try f.workspace()
            try w.connect(f.inbox, central: false)
            try w.connect(f.output, central: true)
            try w.add(f.source)
            let plan = try w.propose(w.library.queue[0], relative: "Lab.pdf")
            var action = Action(id: UUID(), batch: UUID(), date: Date(), original: plan.file, target: plan.target,
                                phase: .pending, expected: plan.file, originalParent: plan.sourceParent)
            if undo {
                action = try w.perform(plan)
                action.phase = .undoing
                action.expected = try FileVersion.read(plan.target)
            }
            try w.moves.record(action)
            if afterRename {
                try f.fm.moveItem(at: action.expected.url, to: undo ? f.source : plan.target)
            }

            let away = f.dir.appending(path: "Offline")
            try f.fm.moveItem(at: f.inbox, to: away)
            let restarted = try f.workspace()
            try restarted.poll()
            #expect(try restarted.moves.history()[0].phase == action.phase)
            try f.fm.moveItem(at: away, to: f.inbox)
            try restarted.poll()
            try restarted.poll()
            let phase: Action.Phase = undo ? (afterRename ? .undone : .moved) : (afterRename ? .moved : .failed)
            #expect(try restarted.moves.history().map(\.phase) == [phase])
            #expect(restarted.library.queue.count == (phase == .failed ? 1 : 0))
            let inInbox = undo == afterRename
            #expect(try Data(contentsOf: inInbox ? f.source : plan.target) == Data("fictional lab".utf8))
            #expect(!f.fm.fileExists(atPath: (inInbox ? plan.target : f.source).path))
            if phase == .moved { _ = try restarted.undo(action.id) }
        }
    }
}

@Test func interruptedMoveRechecksBothPathsOnExplicitReconnect() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    let plan = try f.plan(w.moves, "Lab.pdf")
    try w.moves.record(Action(id: UUID(), batch: UUID(), date: Date(), original: plan.file, target: plan.target,
                              phase: .pending, expected: plan.file, originalParent: plan.sourceParent))
    let away = f.dir.appending(path: "Offline")
    try f.fm.moveItem(at: f.output, to: away)
    let restarted = try f.workspace()
    #expect(try restarted.moves.history()[0].phase == .pending)
    try f.fm.moveItem(at: away, to: f.output)
    try Data("other".utf8).write(to: plan.target)
    try restarted.connect(f.output, central: true)
    #expect(try restarted.moves.history()[0].phase == .attention)
    #expect(try Data(contentsOf: plan.target) == Data("other".utf8))
    #expect(try Data(contentsOf: f.source) == Data("fictional lab".utf8))
}

@Test func inaccessibleDestinationExplainsHowToReconnectAndClearsOnReturn() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.add(f.source)
    let item = try #require(w.library.queue.first)
    let away = f.dir.appending(path: "Offline")
    try f.fm.moveItem(at: f.output, to: away)
    try w.poll()
    let issue = try #require(w.destinationIssue(item, name: "Lab.pdf", folder: ""))
    #expect(issue.message.contains("Filed") && issue.message.contains("Folders"))
    #expect(w.previewBatch([item]).selected.isEmpty)
    #expect(throws: Problem.self) { try w.propose(item, relative: "Lab.pdf") }
    try f.fm.moveItem(at: away, to: f.output)
    try w.poll()
    #expect(w.destinationIssue(item, name: "Lab.pdf", folder: "") == nil)
    #expect(w.library.queue == [item])
    #expect(try w.moves.history().isEmpty)
}
