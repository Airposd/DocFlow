import Foundation

package struct Folder: Identifiable, Codable, Equatable, Sendable {
    package let id: UUID
    package let url: URL
    let identity: FileID
    var bookmark: Data?
    package var recursive = false

    func covers(_ file: URL) -> Bool {
        let parent = file.deletingLastPathComponent().path
        return parent == url.path || (recursive && parent.hasPrefix(url.path + "/"))
    }
}

package struct Suggestion: Codable, Hashable, Sendable {
    package let category: String
    package let name: String
    package let folder: String
    package let reason: String
    package var uncertain = false
    package var relative: String { folder.isEmpty ? name : folder + "/" + name }
}

package struct DestinationIssue: Sendable {
    package let message: String
    package var suggestedName: String?
    package var requiresEdit = false
}

package struct Review: Codable, Identifiable, Equatable, Sendable {
    package let id: UUID
    package let url: URL
    package let version: FileVersion?
    package var suggestion: Suggestion
    package var issue: String?
    package var alternatives = [Suggestion]()
    package var duplicate = false
    package var availability = Availability.local
    var pending: FileStamp?
    var stamp: FileStamp? { version?.stamp ?? pending }
}

package struct Library: Codable, Equatable, Sendable {
    package var central: Folder?
    package var sources: [Folder] = []
    package var queue: [Review] = []
    package var rules: [Rule] = []
    var hashes = [FileID: String]()
    var inventories = [UUID: Inventory]()
    package init() {}
}

// All calls are serialised by the app's worker queue.
package final class Workspace {
    package let moves: Moves
    package internal(set) var library: Library
    package internal(set) var offline = Set<UUID>()
    var availability: (URL, FileStamp) -> Availability = Availability.detect
    var materialize: (URL) throws -> Void = Availability.fetch
    private let scoped: Bool
    private var grants = [UUID: URL]()

    package init(database: URL, scoped: Bool = true, location: @escaping (URL) -> Location = Location.detect) throws {
        let store = try Store(url: database)
        moves = Moves(store: store, location: location)
        library = try store.load(Library.self, kind: "library") ?? Library()
        // Repair pasted whitespace in existing proposals without re-reading files or changing history.
        library.rules = library.rules.map { rule in
            let clean = rule.trimmed
            return clean.folder.isEmpty ? rule : clean
        }
        for i in library.queue.indices {
            library.queue[i].suggestion = library.queue[i].suggestion.trimmedRuleMatch
            library.queue[i].alternatives = library.queue[i].alternatives.map(\.trimmedRuleMatch)
        }
        self.scoped = scoped
        for folder in library.sources + [library.central].compactMap({ $0 }) {
            do {
                if scoped {
                    var stale = false
                    guard let data = folder.bookmark else { throw Problem("Missing folder permission.") }
                    let url = try URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                      relativeTo: nil, bookmarkDataIsStale: &stale)
                    guard !stale, url.startAccessingSecurityScopedResource() else { throw Problem("Reconnect this folder.") }
                    grants[folder.id] = url
                }
                try check(folder)
            } catch { offline.insert(folder.id) }
        }
        try moves.recover()
    }

    deinit { for url in grants.values { url.stopAccessingSecurityScopedResource() } }

    func save() throws { try moves.store.save(library, kind: "library") }

    func check(_ folder: Folder) throws {
        guard (!scoped || grants[folder.id] != nil), try directoryID(folder.url) == folder.identity else {
            throw Problem("Reconnect \(folder.url.lastPathComponent) in Folders.")
        }
    }

    func checkSource(_ url: URL) throws {
        guard library.sources.contains(where: { $0.covers(url) && (try? check($0)) != nil }) else {
            throw Problem("Choose or reconnect the folder containing this document.")
        }
    }

    package func connect(_ selected: URL, central: Bool) throws {
        let url = try canonicalFolder(selected)
        let prior = central ? library.central : library.sources.first { $0.url.path == url.path }
        let id = prior?.id ?? UUID()
        let bookmark = scoped ? try selected.bookmarkData(options: .withSecurityScope,
                                                           includingResourceValuesForKeys: nil, relativeTo: nil) : nil
        let folder = Folder(id: id, url: url, identity: try directoryID(url), bookmark: bookmark,
                            recursive: prior?.recursive ?? false)
        if !central, prior?.identity != folder.identity {
            library.inventories[id] = try Inventory(folder, baseline: true)
        }
        if scoped {
            var stale = false
            let grant = try URL(resolvingBookmarkData: bookmark!, options: [.withSecurityScope, .withoutUI],
                                relativeTo: nil, bookmarkDataIsStale: &stale)
            guard grant.startAccessingSecurityScopedResource() else { throw Problem("Select the folder again to connect.") }
            grants.updateValue(grant, forKey: id)?.stopAccessingSecurityScopedResource()
        }
        offline.remove(id)
        if central { library.central = folder }
        else {
            library.sources.removeAll { $0.id == id }
            library.sources.append(folder)
        }
        try save()
    }

    package func disconnect(_ id: UUID) throws {
        if library.central?.id == id { library.central = nil }
        library.sources.removeAll { $0.id == id }
        let sources = library.sources
        library.queue.removeAll { item in !sources.contains { $0.covers(item.url) } }
        library.inventories.removeValue(forKey: id)
        grants.removeValue(forKey: id)?.stopAccessingSecurityScopedResource()
        offline.remove(id)
        try save()
    }

    package func add(_ file: URL) throws {
        let url = try canonicalFolder(file.deletingLastPathComponent()).appending(path: file.lastPathComponent)
        try checkSource(url)
        let item = try process(url)
        merge([item])
        if let stamp = item.stamp { markSeen(url, stamp: stamp) }
        try save()
    }

    package func reject(_ id: UUID) throws {
        library.queue.removeAll { $0.id == id }
        try save()
    }

    func centralFolder() throws -> Folder {
        guard let root = library.central else { throw Problem("Choose a central folder first.") }
        try check(root)
        return root
    }

    // Preview only. Approving a draft always prepares a new request and rechecks the destination.
    package func destinationIssue(_ item: Review, name: String, folder: String) -> DestinationIssue? {
        guard !name.contains("/"), Moves.validComponent(name) else {
            return DestinationIssue(message: "Enter a valid filename without a slash.", requiresEdit: true)
        }
        guard (name as NSString).pathExtension.lowercased() == item.url.pathExtension.lowercased() else {
            return DestinationIssue(message: "Keep the original file extension.", requiresEdit: true)
        }
        guard folder.isEmpty || folder.components(separatedBy: "/").allSatisfy(Moves.validComponent) else {
            return DestinationIssue(message: "Enter a subfolder like Finance/Invoices, or leave it empty.", requiresEdit: true)
        }
        func path(_ candidate: String) -> String { folder.isEmpty ? candidate : folder + "/" + candidate }
        do {
            return try localOnly {
                do {
                    _ = try propose(item, relative: path(name))
                    return nil
                } catch let conflict as Problem where conflict.nameConflict {
                    let stem = (name as NSString).deletingPathExtension
                    let ext = (name as NSString).pathExtension
                    for number in 2...100 {
                        let candidate = "\(stem) (\(number)).\(ext)"
                        guard Moves.validComponent(candidate) else { break }
                        do {
                            _ = try propose(item, relative: path(candidate))
                            return DestinationIssue(message: conflict.message, suggestedName: candidate)
                        } catch let next as Problem where next.nameConflict { continue }
                    }
                    return DestinationIssue(message: conflict.message)
                }
            }
        } catch { return DestinationIssue(message: error.localizedDescription) }
    }

    func prepareDestination(_ file: FileVersion, relative: String) throws -> MoveRequest {
        try checkSource(file.url)
        return try moves.prepare(file: file, root: centralFolder().url, relative: relative)
    }

    package func propose(_ item: Review, relative: String) throws -> MoveRequest {
        guard library.queue.contains(item), let file = item.version else { throw Problem("Review the updated file first.") }
        try checkDestination(item, relative: relative)
        var request = try prepareDestination(file, relative: relative)
        request.review = item
        return request
    }

    package func undo(_ id: UUID) throws -> MoveRequest {
        try checkSource(moves.completed(id).original.url)
        return try moves.prepareUndo(id)
    }

    @discardableResult
    package func perform(_ plan: MoveRequest, confirmed: Bool = false, batch: UUID = UUID()) throws -> Action {
        if plan.undo == nil {
            guard try centralFolder().identity == plan.rootID,
                  let review = plan.review, library.queue.contains(review), review.version == plan.file
            else { throw Problem("Review this file again.") }
            try checkDestination(review, relative: plan.components.joined(separator: "/"))
            try checkSource(plan.file.url)
        } else { try checkSource(plan.target) }
        let action = try moves.execute(plan, confirmed: confirmed, batch: batch)
        library.queue.removeAll { $0.version == plan.file }
        markSeen(plan.target, stamp: action.expected.stamp)
        try save()
        return action
    }
}
