import Darwin
import Foundation

extension FileStamp {
    func acceptsDownload(_ current: FileStamp) -> Bool {
        if self == current { return true }
        // iCloud can round sub-microsecond dates when a placeholder becomes local.
        // Only this transition gets a tolerance. Move and undo still compare exact stamps.
        return cloudOnly && !current.cloudOnly && id.device == current.id.device &&
            id.inode == current.id.inode && size == current.size &&
            id.created == current.id.created && abs(id.nanos - current.id.nanos) < 1_000 &&
            modified == current.modified && abs(nanos - current.nanos) < 1_000
    }
}

package enum Availability: String, Codable, Sendable {
    case local, online, unknown

    static func detect(_ url: URL, _ stamp: FileStamp) -> Self {
        if stamp.cloudOnly { return .online }
        if FileManager.default.isUbiquitousItem(at: url) || url.path.contains("/Library/Mobile Documents/") {
            let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
            switch values?.ubiquitousItemDownloadingStatus {
            case .current, .downloaded: return .local
            case .notDownloaded: return .online
            default: return .unknown
            }
        }
        if Location.providerManaged(url) { return .unknown }
        guard let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey]), values.volumeIsLocal == true
        else { return .unknown }
        return .local
    }

    // This is the only content read allowed to materialize an online document.
    static func fetch(_ url: URL) throws {
        if FileManager.default.isUbiquitousItem(at: url) {
            try FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw systemError("Could not download. Retry when the provider is available") }
        defer { close(fd) }
        var byte: UInt8 = 0
        guard read(fd, &byte, 1) >= 0 else { throw systemError("Download incomplete. Try again") }
    }
}

struct Inventory: Codable, Equatable {
    var seen = [String: FileStamp]()
    var settling = [String: FileStamp]()
    var excluded: Set<FileID>?

    init(_ folder: Folder, baseline: Bool = false) throws {
        try localOnly {
            var paths = [folder.url]
            let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey]
            while let dir = paths.popLast() {
                guard try directoryID(dir).device == folder.identity.device else { continue }
                let children = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys),
                                                                          options: [.skipsHiddenFiles])
                let partial = Set(children.compactMap { file -> String? in
                    guard DownloadMarker.extensions.contains(file.pathExtension.lowercased()) else { return nil }
                    return file.deletingPathExtension().path
                })
                for child in children {
                    guard let info = try? child.resourceValues(forKeys: keys), info.isSymbolicLink == false else { continue }
                    if info.isDirectory == true {
                        if folder.recursive && info.isPackage == false &&
                            !DownloadMarker.extensions.contains(child.pathExtension.lowercased()) { paths.append(child) }
                    } else if !partial.contains(child.path), Self.supported(child),
                              let stamp = try? FileStamp.inspect(child), stamp.size > 0 || stamp.cloudOnly {
                        seen[child.path] = stamp
                    }
                }
            }
        }
        if baseline { excluded = Set(seen.values.map(\.id)) }
    }

    static func supported(_ file: URL) -> Bool {
        ["pdf", "png", "jpg", "jpeg", "heic", "heif", "docx", "pptx"].contains(file.pathExtension.lowercased())
            && !file.lastPathComponent.hasPrefix("~$")
    }
}

extension Library {
    package var settling: Bool { inventories.values.contains { !$0.settling.isEmpty } }
}

extension Workspace {
    package func depth(_ id: UUID, recursive: Bool) throws {
        guard let index = library.sources.firstIndex(where: { $0.id == id }) else { return }
        try poll()
        var source = library.sources[index]
        try check(source)
        source.recursive = recursive
        var fresh = try Inventory(source, baseline: true)
        if let previous = library.inventories[id] {
            for old in previous.seen.values where previous.excluded?.contains(old.id) != true {
                fresh.excluded?.remove(old.id)
            }
            fresh.settling = previous.settling.filter { fresh.seen[$0.key] != nil }
        }
        library.inventories[id] = fresh
        library.sources[index] = source
        let sources = library.sources
        library.queue.removeAll { item in !sources.contains { $0.covers(item.url) } }
        try save()
    }

    func markSeen(_ url: URL, stamp: FileStamp) {
        for folder in library.sources where folder.covers(url) {
            library.inventories[folder.id]?.seen[url.path] = stamp
            library.inventories[folder.id]?.excluded?.remove(stamp.id)
            library.inventories[folder.id]?.settling[url.path] = nil
        }
    }

    package func scan(_ id: UUID) throws {
        guard let folder = library.sources.first(where: { $0.id == id }) else { return }
        try check(folder)
        let current = try Inventory(folder)
        let before = library
        // A renamed file may retain its stamp. Retire stale paths before matching it again.
        library.queue.removeAll { item in
            folder.covers(item.url) && current.seen[item.url.path] != item.stamp
        }
        try enqueue(current.seen)
        library.inventories[id] = current
        if before != library { try save() }
    }

    // Persist both observations so a restart during a download doesn't lose its final version.
    package func poll() throws {
        let before = library
        let unavailable = offline
        var ready = [String: FileStamp]()
        if let root = library.central { updateAccess(root) }
        for folder in library.sources {
            updateAccess(folder)
            guard !offline.contains(folder.id) else { continue }
            var next: Inventory
            do { next = try Inventory(folder) }
            catch { offline.insert(folder.id); continue }
            if let old = library.inventories[folder.id] {
                if let excluded = old.excluded {
                    next.excluded = excluded.intersection(next.seen.values.map(\.id))
                    // An editor can atomically replace a baseline or dismissed document at the same path.
                    for (path, oldStamp) in old.seen where excluded.contains(oldStamp.id) {
                        if let newStamp = next.seen[path] { next.excluded?.insert(newStamp.id) }
                    }
                }
                for (path, stamp) in next.seen {
                    if next.excluded?.contains(stamp.id) == true { continue }
                    if old.seen[path] != stamp {
                        next.settling[path] = stamp
                        library.queue.removeAll { $0.url.path == path && $0.stamp != stamp }
                    } else if old.settling[path] == stamp { ready[path] = stamp }
                }
                let removed = Set(old.seen.keys).subtracting(next.seen.keys)
                library.queue.removeAll { removed.contains($0.url.path) }
            }
            library.inventories[folder.id] = next
        }
        if !unavailable.isSubset(of: offline) { try recoverInterruptedActions() }
        // Give small PDFs one turn before a scan can occupy the serial reader.
        if !deferredBatch && ready.count > 1 {
            let small = ready.filter { $0.value.size <= 256 * 1024 && $0.key.lowercased().hasSuffix(".pdf") }
            if !small.isEmpty && small.count < ready.count {
                for id in library.sources.map(\.id) {
                    for (path, stamp) in ready where small[path] == nil && library.inventories[id]?.seen[path] == stamp {
                        library.inventories[id]?.settling[path] = stamp
                    }
                }
                ready = small
                deferredBatch = true
            }
        } else {
            deferredBatch = false
        }
        if !ready.isEmpty { try enqueue(ready) }
        if before != library { try save() }
    }

    private func updateAccess(_ folder: Folder) {
        do { try check(folder); offline.remove(folder.id) }
        catch { offline.insert(folder.id) }
    }

    private func enqueue(_ files: [String: FileStamp]) throws {
        var queued = Set(library.queue.compactMap(\.stamp))
        let newFiles = files.filter { !queued.contains($0.value) }
        guard !newFiles.isEmpty else { return }
        var filed = [FileStamp: Set<String>]()
        for action in try moves.history() {
            if action.phase == .moved { filed[action.expected.stamp, default: []].insert(action.target.path) }
            if action.phase == .undone { filed[action.expected.stamp, default: []].insert(action.original.url.path) }
        }
        var incoming = [Review]()
        for (path, stamp) in newFiles.sorted(by: { $0.key < $1.key }) {
            let url = URL(fileURLWithPath: path, isDirectory: false)
            guard filed[stamp]?.contains(path) != true, (try? FileStamp.inspect(url)) == stamp,
                  queued.insert(stamp).inserted else { continue }
            do { incoming.append(try autoreleasepool { try process(url) }) }
            catch {
                incoming.append(Review(id: UUID(), url: url, version: nil,
                                       suggestion: Classifier.matches(url, text: "", rules: [])[0],
                                       issue: error.localizedDescription, pending: stamp))
            }
        }
        merge(incoming)
    }

    func process(_ url: URL, consent: FileStamp? = nil) throws -> Review {
        let stamp = try FileStamp.inspect(url)
        if let consent, !consent.acceptsDownload(stamp) { throw Problem("The selected document changed. Review again.") }
        try DownloadMarker.check(url.path)
        let status = availability(url, stamp)
        if status != .local && consent == nil {
            let pending = Suggestion(category: "Pending", name: url.lastPathComponent, folder: "",
                                     reason: "Download and analyse this document before deciding where it belongs.", uncertain: true)
            return Review(id: UUID(), url: url, version: nil, suggestion: pending, availability: status, pending: stamp)
        }
        let loaded = try FileVersion.load(url, expected: stamp, retainingContents: true)
        return analyse(loaded.version, contents: loaded.contents)
    }

    func merge(_ incoming: [Review]) {
        guard !incoming.isEmpty else { return }
        let paths = Set(incoming.map { $0.url.path })
        let identities = Set(incoming.compactMap { $0.stamp?.id })
        library.queue.removeAll { paths.contains($0.url.path) || $0.stamp.map { identities.contains($0.id) } == true }
        library.queue.append(contentsOf: incoming)
        for item in incoming {
            if let file = item.version { library.hashes[file.stamp.id] = file.hash }
        }
        var counts = [String: Int]()
        for hash in library.hashes.values { counts[hash, default: 0] += 1 }
        for i in library.queue.indices {
            guard let hash = library.queue[i].version?.hash else { continue }
            library.queue[i].duplicate = counts[hash, default: 0] > 1
        }
    }

    package func download(_ item: Review) throws {
        try checkSource(item.url)
        guard item.availability != .local, library.queue.contains(item),
              let stamp = item.pending, try FileStamp.inspect(item.url) == stamp else {
            throw Problem("This download request is out of date.")
        }
        try DownloadMarker.check(item.url.path)
        // Hold the selected inode so it cannot be reused during a provider fetch.
        let fd = open(item.url.path, O_EVTONLY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw systemError("Cannot inspect \(item.url.lastPathComponent)") }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, try FileStamp(info) == stamp else {
            throw Problem("This download request is out of date.")
        }
        try materialize(item.url)
        let downloaded = try process(item.url, consent: stamp)
        merge([downloaded])
        if let stamp = downloaded.stamp { markSeen(item.url, stamp: stamp) }
        try save()
    }
}
