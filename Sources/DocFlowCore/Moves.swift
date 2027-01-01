import Darwin
import Foundation

package struct Action: Identifiable, Codable, Sendable {
    package enum Phase: String, Codable, Sendable {
        case pending, moved, undoing, undone, failed, attention
    }
    package let id: UUID
    package let batch: UUID
    package let date: Date
    package let original: FileVersion
    package let target: URL
    package var phase: Phase
    // The version expected at either end of an interrupted transition.
    var expected: FileVersion
    package var note: String?
    var originalParent: FileID?
}

package struct MoveRequest: Sendable {
    package let file: FileVersion
    package let target: URL
    package let warnings: [String]
    let root: URL
    let rootID: FileID
    let sourceParent: FileID
    let existingSubfolders: [FileID]
    let components: [String]
    let undo: UUID?
    let locations: [Location]
    var review: Review?
    var edits = [UUID: DraftEdit]()
}

func directoryID(_ url: URL) throws -> FileID {
    let fd = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
    guard fd >= 0 else { throw systemError("Reconnect \(url.lastPathComponent) or check its permissions") }
    defer { close(fd) }
    return try identity(fd)
}

private func identity(_ fd: Int32) throws -> FileID {
    var info = stat()
    guard fstat(fd, &info) == 0 else { throw systemError("Cannot identify folder") }
    return FileID(info)
}

package final class Moves {
    let store: Store
    private let location: (URL) -> Location

    package init(store: Store, location: @escaping (URL) -> Location = Location.detect) {
        self.store = store
        self.location = location
    }

    package func history() throws -> [Action] {
        try store.all(Action.self, kind: "action").sorted { $0.date > $1.date }
    }

    func record(_ action: Action) throws {
        try store.save(action, kind: "action", id: action.id.uuidString)
    }

    func completed(_ id: UUID) throws -> Action {
        guard let a = try store.load(Action.self, kind: "action", id: id.uuidString), a.phase == .moved
        else { throw Problem("That move is no longer available to undo.") }
        return a
    }

    package func prepareUndo(_ id: UUID) throws -> MoveRequest {
        let action = try completed(id)
        guard let originalParent = action.originalParent,
              try directoryID(action.original.url.deletingLastPathComponent()) == originalParent else {
            throw Problem("The original folder was replaced or cannot be verified. Check both locations in Finder.")
        }
        let stamp = try FileStamp.inspect(action.target)
        guard stamp.id == action.original.stamp.id else {
            throw Problem("The organised file was replaced. Check it in Finder.")
        }
        try DownloadMarker.check(action.target.path)
        let current = try FileVersion.read(action.target, expected: stamp)
        return try prepare(file: current, root: action.original.url.deletingLastPathComponent(),
                           relative: action.original.url.lastPathComponent, undo: action)
    }

    static func validComponent(_ part: String) -> Bool {
        !part.isEmpty && !part.hasPrefix(".") && !part.contains(":") && part.utf8.count <= NAME_MAX &&
        part.rangeOfCharacter(from: .controlCharacters) == nil && part == part.trimmingCharacters(in: .whitespaces)
    }

    static func validExtension(_ name: String, original: String) -> Bool {
        let ext = "." + original.lowercased()
        return name.lowercased().hasSuffix(ext) && !name.lowercased().hasSuffix(ext + ext)
    }

    package func prepare(file: FileVersion, root: URL, relative: String, undo: Action? = nil) throws -> MoveRequest {
        let parts = relative.components(separatedBy: "/")
        let validPath: Bool
        if let undo {
            // An existing name can contain characters we disallow for new suggestions.
            validPath = file.url == undo.target && file.stamp.id == undo.original.stamp.id &&
                root == undo.original.url.deletingLastPathComponent() && parts.count == 1 &&
                !relative.isEmpty && !relative.hasPrefix(".") && !relative.utf8.contains(0) &&
                relative.utf8.elementsEqual(undo.original.url.lastPathComponent.utf8)
        } else {
            validPath = parts.allSatisfy(Self.validComponent)
        }
        guard root.isFileURL, file.url.isFileURL, validPath, let name = parts.last,
              undo != nil || Self.validExtension(name, original: file.url.pathExtension) else {
            throw Problem("Use a relative path and keep the file extension. Avoid empty, hidden or invalid names.")
        }
        let rootID = try directoryID(root)
        if let undo, undo.originalParent != rootID {
            throw Problem("The original folder was replaced or cannot be verified. Check both locations in Finder.")
        }
        guard rootID.device == file.stamp.id.device else { throw Problem("Choose a folder on the same storage volume.") }
        let parent = try directoryID(file.url.deletingLastPathComponent())
        try DownloadMarker.check(file.url.path)
        var nearest = root
        var existingSubfolders = [FileID]()
        for part in parts.dropLast() {
            let folder = nearest.appending(path: part, directoryHint: .isDirectory)
            var info = stat()
            if lstat(folder.path, &info) != 0 {
                guard errno == ENOENT else { throw systemError("Cannot inspect the proposed folder") }
                break
            }
            let id = try directoryID(folder)
            guard id.device == rootID.device else { throw Problem("The subfolder is on another volume.") }
            existingSubfolders.append(id)
            nearest = folder
        }
        let target = root.appending(path: relative, directoryHint: .notDirectory)
        var info = stat()
        if lstat(target.path, &info) == 0 {
            if undo != nil {
                throw Problem("The original name is in use. Check the original folder in Finder, then retry Undo when the name is free.", nameConflict: true)
            }
            throw Problem("That name is taken or unavailable. Choose another name.", nameConflict: true)
        }
        guard errno == ENOENT else { throw Problem("Cannot check this destination. Check folder access.") }
        if existingSubfolders.count == parts.count - 1 {
            try DownloadMarker.check(target.path, destination: true)
        }
        let locations = [location(file.url), location(file.url.deletingLastPathComponent()), location(nearest)]
        var warnings = [String]()
        if locations.contains(.unknown) {
            warnings.append("Sharing or sync status is unknown. Other people may gain or lose access.")
        }
        if locations.contains(.shared) || locations.contains(.iCloud) {
            warnings.append("This may change sharing, sync the file or remove it from other devices.")
        }
        if let undo, file.hash != undo.original.hash || file.stamp != undo.original.stamp {
            warnings.append("This file was edited. Restore its current contents to the original location?")
        }
        return MoveRequest(file: file, target: target, warnings: warnings, root: root, rootID: rootID,
                           sourceParent: parent, existingSubfolders: existingSubfolders,
                           components: parts, undo: undo?.id, locations: locations)
    }

    // Only called for an explicit approval. A stale confirmation cannot authorise a new plan.
    @discardableResult
    package func execute(_ plan: MoveRequest, confirmed: Bool = false, batch: UUID = UUID()) throws -> Action {
        try localOnly {
            guard confirmed || plan.warnings.isEmpty else {
                throw Problem(plan.warnings.joined(separator: " ") + " Confirm this file separately.")
            }
            let file = plan.file
            let previous = try plan.undo.map(completed)
            let current = try prepare(file: file, root: plan.root, relative: plan.components.joined(separator: "/"), undo: previous)
            guard plan.rootID == current.rootID, plan.sourceParent == current.sourceParent,
                  plan.existingSubfolders == current.existingSubfolders,
                  plan.locations == current.locations, current.warnings == plan.warnings,
                  try FileVersion.read(file.url, expected: file.stamp) == file else { throw Problem("The file or folders changed. Review again.") }

            var action = previous ?? Action(id: UUID(), batch: batch, date: Date(), original: file,
                                             target: plan.target, phase: .pending, expected: file,
                                             originalParent: plan.sourceParent)
            if previous != nil { action.phase = .undoing }
            action.expected = file
            action.note = nil
            try record(action)
            do {
                try rename(plan)
            } catch {
                action.phase = previous == nil ? .failed : .moved
                action.note = error.localizedDescription
                try record(action)
                throw error
            }
            action.phase = previous == nil ? .moved : .undone
            if !matches(plan.target, file) {
                action.phase = .attention
                action.note = "The file changed during filing. Inspect both locations."
            }
            try record(action)
            guard action.phase != .attention else { throw Problem(action.note!) }
            return action
        }
    }

    private func rename(_ plan: MoveRequest) throws {
        let source = plan.file.url
        let flags = O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY
        let from = open(source.deletingLastPathComponent().path, flags)
        guard from >= 0 else { throw systemError("Cannot open source folder") }
        defer { close(from) }
        var to = open(plan.root.path, flags)
        guard to >= 0 else { throw systemError("Cannot open destination folder") }
        defer { close(to) }
        guard try identity(from) == plan.sourceParent, try identity(to) == plan.rootID else {
            throw Problem("A folder was replaced. Review again.")
        }
        for (index, part) in plan.components.dropLast().enumerated() {
            let existed = index < plan.existingSubfolders.count
            if !existed && mkdirat(to, part, 0o755) != 0 { throw systemError("Cannot create \(part)") }
            let next = openat(to, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard next >= 0 else { throw systemError("Cannot use \(part) as a folder") }
            close(to)
            to = next
            let id = try identity(to)
            guard id.device == plan.rootID.device else { throw Problem("Cannot move between volumes.") }
            guard !existed || id == plan.existingSubfolders[index] else {
                throw Problem("A folder was replaced. Review again.")
            }
        }
        let destination = plan.target.deletingLastPathComponent()
        guard try directoryID(destination) == identity(to),
              [location(source), location(source.deletingLastPathComponent()), location(destination)] == plan.locations
        else { throw Problem("The file or destination changed. Review again.") }
        try DownloadMarker.check(source.lastPathComponent, in: from)
        try DownloadMarker.check(plan.target.lastPathComponent, in: to, destination: true)
        var info = stat()
        guard fstatat(from, source.lastPathComponent, &info, AT_SYMLINK_NOFOLLOW) == 0,
              try FileStamp(info) == plan.file.stamp else { throw Problem("The file or folders changed. Review again.") }

        // No copy-and-delete fallback, even on a volume without exclusive rename support.
        guard renameatx_np(from, source.lastPathComponent, to, plan.target.lastPathComponent, UInt32(RENAME_EXCL)) == 0
        else { throw systemError("Move stopped") }
    }

    private func matches(_ url: URL, _ file: FileVersion) -> Bool {
        (try? FileVersion.read(url, expected: file.stamp))?.hash == file.hash
    }

    package func recover(whenAccessible: (Action) -> Bool = { _ in true }) throws {
        for var action in try history() where [.pending, .undoing].contains(action.phase) {
            // An unmounted folder also reports ENOENT. It cannot prove a file is absent.
            guard whenAccessible(action) else { continue }
            let undo = action.phase == .undoing
            let source = action.expected.url
            let target = undo ? action.original.url : action.target
            var info = stat()
            func absent(_ url: URL) -> Bool { lstat(url.path, &info) != 0 && errno == ENOENT }
            if let parent = action.originalParent,
               (try? directoryID(action.original.url.deletingLastPathComponent())) != parent {
                action.phase = .attention
            } else if matches(target, action.expected), absent(source) {
                action.phase = undo ? .undone : .moved
            } else if matches(source, action.expected), absent(target) {
                action.phase = undo ? .moved : .failed
            } else {
                action.phase = .attention
            }
            action.note = action.phase == .attention ? "Interrupted. Check both paths in Finder." : "Recovered after interruption."
            try record(action)
        }
    }
}
