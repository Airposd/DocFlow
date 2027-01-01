import Darwin
import Foundation
import Testing
@testable import DocFlowCore

@Test func independentDepthAndOptionalScan() throws {
    let f = try Sample(), w = try f.workspace()
    let child = f.inbox.appending(path: "Child")
    let other = f.output.appending(path: "Child")
    for folder in [child, other] {
        try f.fm.createDirectory(at: folder, withIntermediateDirectories: false)
        try Data("old".utf8).write(to: folder.appending(path: "old.pdf"))
    }
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: false)
    let first = w.library.sources[0].id
    try w.depth(first, recursive: true)
    try w.poll()
    try w.poll()
    #expect(w.library.queue.isEmpty)
    #expect(w.library.hashes.isEmpty)
    for folder in [child, other] { try Data("arrival".utf8).write(to: folder.appending(path: "new.pdf")) }
    try w.poll()
    try w.poll()
    #expect(w.library.queue.count == 1)
    try w.scan(first)
    #expect(w.library.queue.count == 3)
}

@Test func restartOverlapsDuplicatesAndOwnMoves() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.output, central: true)
    try w.connect(f.dir, central: false)
    try w.depth(w.library.sources[0].id, recursive: true)
    try w.connect(f.inbox, central: false)
    let temp = f.inbox.appending(path: "file.pdf.part")
    try Data("fictional".utf8).write(to: temp)
    try w.poll()
    let dest = f.inbox.appending(path: "copy.pdf")
    try f.fm.moveItem(at: temp, to: dest)
    try w.poll()
    let restored = try f.workspace()
    try Data("fictional lab".utf8).write(to: dest)
    try restored.poll()
    #expect(restored.library.queue.isEmpty)
    try restored.poll()
    let first = try #require(restored.library.queue.first)
    #expect(!first.duplicate)
    #expect(restored.library.hashes.count == 1)
    try restored.scan(restored.library.sources[1].id)
    #expect(restored.library.queue.count == 2)
    #expect(restored.library.queue.allSatisfy { $0.duplicate })
    let ready = try #require(restored.library.queue.first)
    let action = try restored.perform(restored.propose(ready, relative: "Filed.pdf"))
    try restored.poll()
    try restored.poll()
    #expect(restored.library.queue.count == 1)
    try restored.perform(restored.undo(action.id))
    try restored.poll()
    try restored.poll()
    #expect(restored.library.queue.count == 1)
    try Data("distinct".utf8).write(to: f.output.appending(path: "copy.pdf"))
    try restored.poll()
    try restored.poll()
    #expect(restored.library.queue.last?.duplicate == false)
}

@Test func consentGatesAllReadsForEachCloudItem() throws {
    let s = try Sample(), w = try s.workspace()
    try w.connect(s.inbox, central: false)
    try Data("copy".utf8).write(to: s.inbox.appending(path: "second.pdf"))
    var fetched = [URL]()
    w.availability = { _, _ in .unknown }
    w.materialize = { fetched.append($0) }
    try w.scan(w.library.sources[0].id)
    #expect(w.library.queue.count == 2)
    #expect(w.library.queue.allSatisfy { $0.version == nil })
    #expect(w.library.hashes.isEmpty && fetched.isEmpty)
    let chosen = try #require(w.library.queue.first)
    try w.download(chosen)
    #expect(fetched == [chosen.url])
    #expect(w.library.hashes.count == 1)
    #expect(w.library.queue.filter { $0.version == nil }.count == 1)
    #expect(try w.moves.history().isEmpty)
}

@Test func downloadConsentDoesNotFollowEditsOrReplacements() throws {
    for replacement in [false, true] {
        let f = try Sample(), w = try f.workspace()
        try w.connect(f.inbox, central: false)
        w.availability = { _, _ in .unknown }
        try w.add(f.source)
        let item = try #require(w.library.queue.first)
        w.materialize = { url in
            try Data("different document".utf8).write(to: url, options: replacement ? .atomic : [])
        }
        #expect(throws: Problem.self) { try w.download(item) }
        #expect(w.library.hashes.isEmpty)
        #expect(w.library.queue == [item])
        #expect(try w.moves.history().isEmpty)
    }
}

@Test func cloudTimestampRoundingAppliesOnlyDuringDownload() throws {
    let f = try Sample()
    var info = stat()
    try #require(lstat(f.source.path, &info) == 0)
    info.st_flags |= UInt32(SF_DATALESS)
    info.st_birthtimespec.tv_nsec = 907_518_516
    info.st_mtimespec.tv_nsec = 907_571_058
    let online = try FileStamp(info)
    info.st_flags &= ~UInt32(SF_DATALESS)
    let local = try FileStamp(info)
    info.st_birthtimespec.tv_nsec += 109
    info.st_mtimespec.tv_nsec += 19
    let rounded = try FileStamp(info)
    #expect(online.acceptsDownload(rounded))
    #expect(!local.acceptsDownload(rounded))
    #expect(rounded != local)
    info.st_mtimespec.tv_nsec += 1_000
    #expect(try !online.acceptsDownload(FileStamp(info)))
    info.st_mtimespec.tv_nsec -= 1_000
    info.st_ino &+= 1
    #expect(try !online.acceptsDownload(FileStamp(info)))
}

@Test func oldFilesAndPausedDownloadsStayOutOfAnalysis() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try Data("edit to preexisting item".utf8).write(to: f.source)
    let arriving = f.inbox.appending(path: "future.pdf")
    let part = f.inbox.appending(path: "future.pdf.part")
    try Data("draft".utf8).write(to: arriving)
    try Data("download".utf8).write(to: part)
    for _ in 0..<3 { try w.poll() }
    #expect(w.library.hashes.isEmpty && w.library.queue.isEmpty)
    try f.fm.removeItem(at: part)
    try Data("complete".utf8).write(to: arriving)
    try w.poll()
    try w.poll()
    #expect(w.library.queue.map(\.url) == [arriving])
    try w.scan(w.library.sources[0].id)
    #expect(w.library.queue.count == 2)
}

@Test func reducingDepthRemovesOnlyUncoveredItems() throws {
    let f = try Sample(), w = try f.workspace()
    let child = f.inbox.appending(path: "Child")
    try f.fm.createDirectory(at: child, withIntermediateDirectories: false)
    try w.connect(f.inbox, central: false)
    let id = w.library.sources[0].id
    try w.depth(id, recursive: true)
    try Data("work".utf8).write(to: child.appending(path: "new.pdf"))
    try w.scan(id)
    #expect(w.library.queue.count == 2)
    try w.depth(id, recursive: false)
    #expect(w.library.queue.map(\.url) == [f.source])
}

@Test func explicitScanReconcilesRenamedAndMissingFilesWithinItsOwnScope() throws {
    let f = try Sample(), w = try f.workspace()
    let removed = f.inbox.appending(path: "removed.pdf")
    let elsewhere = f.output.appending(path: "independent.pdf")
    try Data("unrelated".utf8).write(to: elsewhere)
    try Data("removed".utf8).write(to: removed)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: false)
    let inbox = w.library.sources[0].id
    try w.scan(inbox)
    try w.scan(w.library.sources[1].id)
    let other = try #require(w.library.queue.first { $0.url == elsewhere })
    let newName = f.inbox.appending(path: "renamed.pdf")
    try f.fm.moveItem(at: f.source, to: newName)
    try f.fm.removeItem(at: removed)
    try w.scan(inbox)
    #expect(Set(w.library.queue.map(\.url)) == [newName, elsewhere])
    #expect(w.library.queue.contains(other))
    let reopened = try f.workspace()
    try reopened.poll()
    #expect(Set(reopened.library.queue.map(\.url)) == [newName, elsewhere])
    #expect(try reopened.moves.history().isEmpty)
}

@Test func pendingDownloadStopsRetryAndProviderFetch() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    w.availability = { _, _ in .online }
    var fetched = false
    w.materialize = { _ in fetched = true }
    try w.scan(w.library.sources[0].id)
    let item = try #require(w.library.queue.first)
    try Data("partial".utf8).write(to: f.source.appendingPathExtension("part"))
    #expect(throws: Problem.self) { try w.download(item) }
    #expect(!fetched)
    w.availability = { _, _ in .local }
    #expect(throws: Problem.self) { try w.add(f.source) }
    #expect(w.library.hashes.isEmpty)
    #expect(w.library.queue == [item])
}

@Test func pendingDownloadBlocksPreviewAndRuleReread() throws {
    let f = try Sample(), w = try f.workspace()
    let pdf = Fiction.pdf("Northlyn Print Studio")
    try pdf.write(to: f.source)
    try w.connect(f.inbox, central: false)
    try w.add(f.source)
    let version = try #require(w.library.queue.first?.version)
    let marker = f.source.appendingPathExtension("part")
    try Data("in progress".utf8).write(to: marker)
    #expect(throws: Problem.self) { try version.contents() }
    let rule = Rule(category: "Printing", folder: "Printing", conditions: [.init(.text, "Northlyn")])
    try w.setRules([rule])
    let blocked = try #require(w.library.queue.first)
    #expect(blocked.issue != nil)
    #expect(blocked.suggestion.category != "Printing")
    try f.fm.removeItem(at: marker)
    #expect(try version.contents() == pdf)
    try w.setRules([rule])
    #expect(w.library.queue.first?.suggestion.category == "Printing")
    #expect(try w.moves.history().isEmpty)
}

@Test func replacementWatchRetiresStaleSuggestionsUntilOptInScan() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: false)
    try w.add(f.source)
    let other = f.output.appending(path: "other.pdf")
    try Data("independent".utf8).write(to: other)
    try w.add(other)
    let untouched = try #require(w.library.queue.last)
    let id = w.library.sources[0].id
    let old = f.dir.appending(path: "Old")
    try f.fm.moveItem(at: f.inbox, to: old)
    try f.fm.createDirectory(at: f.inbox, withIntermediateDirectories: false)
    try Data("replacement".utf8).write(to: f.source)
    try w.poll()
    #expect(w.offline == [id])
    try w.connect(f.inbox, central: false)
    try w.poll()
    try w.poll()
    #expect(w.library.queue == [untouched])
    #expect(w.library.hashes.count == 2)
    try w.scan(id)
    let replacement = try #require(w.library.queue.last)
    #expect(replacement.version == (try FileVersion.read(f.source)))
    #expect(try Data(contentsOf: old.appending(path: f.source.lastPathComponent)) == Data("fictional lab".utf8))
}

@Test func atomicSavesToExistingAndDismissedDocumentsStayQuiet() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    let saved = f.inbox.appending(path: "Notes.pdf")
    try Fiction.pdf("COMP4129 Lecture 12").write(to: saved)
    try w.poll()
    try w.poll()
    try w.reject(#require(w.library.queue.first).id)
    for file in [f.source, saved] {
        try Fiction.pdf("COMP4129 Lecture 13").write(to: file, options: .atomic)
        try w.poll()
        try w.poll()
    }
    #expect(w.library.queue.isEmpty)
    try w.scan(w.library.sources[0].id)
    #expect(w.library.queue.count == 2)
}

@Test func rapidArrivalsEditsRenamesAndRemovalSettleOnlyOnce() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    let scratch = f.inbox.appending(path: "Saving.pdf")
    try Data().write(to: scratch)
    try w.poll()
    try Data("partial".utf8).write(to: scratch)
    try w.poll()
    try f.fm.removeItem(at: scratch)
    let staged = f.output.appending(path: "temp.pdf")
    for i in 1...20 {
        try Fiction.pdf("COMP4128 Lecture \(i)").write(to: staged)
        try f.fm.moveItem(at: staged, to: f.inbox.appending(path: "slide\(i).pdf"))
    }
    try w.poll()
    let last = f.inbox.appending(path: "slide20.pdf")
    try Fiction.pdf("COMP4128 Lecture 21").write(to: last, options: .atomic)
    try w.poll()
    #expect(w.library.queue.count == 19)
    let restarted = try f.workspace()
    try restarted.poll()
    let batch = restarted.library.queue
    #expect(batch.count == 20)
    #expect(batch.last?.suggestion.name == "COMP4128 – Lecture 21.pdf")
    for _ in 0..<4 { try restarted.poll() }
    #expect(restarted.library.queue == batch)
    #expect(try restarted.moves.history().isEmpty)
}

@Test func temporaryDownloadBundlesNeverExposeNestedFiles() throws {
    let f = try Sample(), w = try f.workspace()
    try w.connect(f.inbox, central: false)
    try w.depth(w.library.sources[0].id, recursive: true)
    let partial = f.inbox.appending(path: "Lecture.pdf.download")
    try f.fm.createDirectory(at: partial, withIntermediateDirectories: false)
    let inside = partial.appending(path: "Lecture.pdf")
    try Fiction.pdf("COMP4128 Lecture 5").write(to: inside)
    try Data("editing".utf8).write(to: f.inbox.appending(path: "~$draft.docx"))
    try w.poll()
    try w.poll()
    #expect(w.library.queue.isEmpty)
    try f.fm.moveItem(at: inside, to: f.inbox.appending(path: "Finished.pdf"))
    try w.poll()
    try w.poll()
    #expect(w.library.queue.map { $0.url.lastPathComponent } == ["Finished.pdf"])
}

@Test func aMixedBurstPublishesSmallPDFsBeforeOCRAndRechecksDeferredFiles() throws {
    let s = try Sample(), w = try s.workspace()
    try w.connect(s.inbox, central: false)
    try w.connect(s.output, central: true)
    let scan = s.inbox.appending(path: "a-scan.png")
    let note = s.inbox.appending(path: "z-note.pdf")
    try Fiction.picture("Invoice 8824").write(to: scan)
    try Fiction.pdf("COMP5108 Lecture 6").write(to: note)
    try w.poll()
    #expect(w.library.queue.isEmpty)
    try w.poll()
    #expect(w.library.queue.map(\.url) == [note])
    #expect(w.library.settling)
    let resumed = try s.workspace()
    try resumed.poll()
    #expect(resumed.library.queue.map(\.url) == [note, scan])
    #expect(!resumed.library.settling)
    let gone = s.inbox.appending(path: "gone.jpg")
    try Data([1, 2, 3]).write(to: gone)
    try Fiction.pdf("Invoice 78912").write(to: s.inbox.appending(path: "receipt.pdf"))
    try resumed.poll()
    try resumed.poll()
    try s.fm.removeItem(at: gone)
    try resumed.poll()
    #expect(resumed.library.queue.count == 3 && !resumed.library.queue.contains { $0.url == gone })
    #expect(try resumed.moves.history().isEmpty)
}
