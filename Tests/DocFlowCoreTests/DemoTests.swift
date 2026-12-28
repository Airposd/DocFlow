import Foundation
import Testing
@testable import DocFlowCore

// Only synthetic basenames and verified outcomes go into the shareable walkthrough.
@Test func shortDemo() throws {
    let f = try Sample()
    let w = try Workspace(database: f.db, scoped: false)
    let invoice = f.inbox.appending(path: "download.pdf")
    let existing = f.output.appending(path: "Finance/Invoices/Invoice 3401.pdf")
    try f.fm.createDirectory(at: existing.deletingLastPathComponent(), withIntermediateDirectories: true)
    let original = Fiction.pdf("COMP4128 Lab 10 Practice")
    let protected = Fiction.pdf("Already filed")
    try original.write(to: f.source)
    try Fiction.pdf("Invoice #3401 Northlyn Print Studio").write(to: invoice)
    try protected.write(to: existing)
    try w.connect(f.inbox, central: false)
    try w.connect(f.output, central: true)
    try w.scan(w.library.sources[0].id)
    let item = try #require(w.library.queue.first { $0.url == f.source })
    let bill = try #require(w.library.queue.first { $0.url == invoice })
    let correction = "COMP4128 – Lab 10 (Practice).pdf"
    let plan = try w.propose(item, relative: item.suggestion.folder + "/" + correction)
    try #require(try Data(contentsOf: f.source) == original)
    try #require(!f.fm.fileExists(atPath: plan.target.path))
    let action = try w.perform(plan)
    try #require(try Data(contentsOf: plan.target) == original)
    let conflict = w.approveBatch([bill])
    try #require(conflict.completed == 0 && conflict.pending.count == 1)
    try #require(try Data(contentsOf: existing) == protected)
    try #require(f.fm.fileExists(atPath: invoice.path))
    let reopened = try Workspace(database: f.db, scoped: false)
    let restored = try reopened.perform(reopened.undo(action.id))
    try #require(restored.phase == .undone)
    try #require(try Data(contentsOf: f.source) == original)
    let steps = [
        ["Review", "Two files ready for review", item.url.lastPathComponent, item.suggestion.name, item.suggestion.reason],
        ["Edit", "A clearer name", item.suggestion.name, correction, "The original stays in Inbox until approval."],
        ["Approve", "Lab filed", correction, item.suggestion.folder, "The approved destination contains the original bytes."],
        ["Conflict", "Invoice held for review", invoice.lastPathComponent, bill.suggestion.relative, "Name already taken. Both invoices are unchanged."],
        ["Undo", "Original restored", action.target.lastPathComponent, restored.original.url.lastPathComponent, "After relaunch, Undo restores the original name, path and contents."]
    ]
    print("DEMO_TRACE " + String(decoding: try JSONEncoder().encode(steps), as: UTF8.self))
}
