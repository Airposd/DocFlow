import Foundation

extension Review {
    var conflictingEvidence: Bool {
        ([suggestion] + alternatives).filter { $0.ruleFields == nil && !$0.uncertain }.count > 1
    }

    fileprivate func batchPath(_ edits: [UUID: DraftEdit]) throws -> String {
        if let edit = edits[id] { return try edit.validated() }
        guard !conflictingEvidence else { throw Problem("The filename and other evidence disagree. Choose a folder to confirm.") }
        return suggestion.relative
    }

    package func path(using edits: [UUID: DraftEdit]) -> String {
        edits[id]?.relative ?? suggestion.relative
    }

    package var defaultSelected: Bool {
        version != nil && !duplicate && !suggestion.uncertain && issue == nil && !conflictingEvidence
    }
}

package struct BatchReport {
    package var completed = 0
    package var pending = [(file: String, message: String)]()
}

package struct BatchPreview: Sendable {
    package var selected = Set<UUID>()
    package var issues = [UUID: String]()
}

private func destinationKey(_ relative: String) -> String {
    relative.precomposedStringWithCanonicalMapping.lowercased()
}

private let competingName = Problem("Another proposal uses the same destination. Change one name first.", nameConflict: true)

extension Workspace {
    func checkDestination(_ item: Review, relative: String, edits: [UUID: DraftEdit]) throws {
        let key = destinationKey(relative)
        if library.queue.contains(where: {
            $0.id != item.id && $0.version != nil && destinationKey($0.path(using: edits)) == key
        }) {
            throw competingName
        }
    }

    package func previewBatch(_ items: [Review], edits: [UUID: DraftEdit] = [:]) -> BatchPreview {
        // Build the index once per preview. Individual approvals still check the live queue.
        var current = [UUID: Review]()
        var counts = [String: Int]()
        for item in library.queue where item.version != nil {
            current[item.id] = item
            counts[destinationKey(item.path(using: edits)), default: 0] += 1
        }
        var preview = BatchPreview()
        for item in items {
            guard let file = item.version else { continue }
            do {
                guard current[item.id] == item else { throw Problem("Review the updated file first.") }
                let relative = try item.batchPath(edits)
                guard counts[destinationKey(relative)] == 1 else { throw competingName }
                let plan = try localOnly { try prepareDestination(file, relative: relative) }
                if !plan.warnings.isEmpty {
                    preview.issues[item.id] = "Confirm this file separately."
                } else if edits[item.id] != nil {
                    preview.issues[item.id] = "Edited in Review. Select to use the path shown."
                } else if let issue = item.issue {
                    preview.issues[item.id] = issue
                } else if item.defaultSelected {
                    preview.selected.insert(item.id)
                }
            } catch { preview.issues[item.id] = error.localizedDescription }
        }
        return preview
    }

    package func approveBatch(_ selected: [Review], edits: [UUID: DraftEdit] = [:],
                              displayed: [UUID: DraftEdit]? = nil) -> BatchReport {
        let batch = UUID()
        var report = BatchReport()
        for item in selected {
            do {
                if let displayed, displayed[item.id] != edits[item.id] {
                    throw Problem("Check this edit in Review before approving.")
                }
                let relative = try item.batchPath(edits)
                let request = try propose(item, relative: relative, edits: edits)
                try perform(request, batch: batch)
                report.completed += 1
            } catch { report.pending.append((item.url.lastPathComponent, error.localizedDescription)) }
        }
        return report
    }

    package func undoBatch(_ actions: [Action]) -> BatchReport {
        var report = BatchReport()
        for action in actions where action.phase == .moved {
            do {
                let request = try undo(action.id)
                try perform(request)
                report.completed += 1
            } catch { report.pending.append((action.target.lastPathComponent, error.localizedDescription)) }
        }
        return report
    }
}
