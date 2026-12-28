import Foundation

extension Review {
    package var defaultSelected: Bool {
        version != nil && !duplicate && !suggestion.uncertain && issue == nil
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
    func checkDestination(_ item: Review, relative: String) throws {
        let key = destinationKey(relative)
        if library.queue.contains(where: {
            $0.id != item.id && $0.version != nil && destinationKey($0.suggestion.relative) == key
        }) {
            throw competingName
        }
    }

    package func previewBatch(_ items: [Review], edited: Set<UUID> = []) -> BatchPreview {
        // Build the index once per preview. Individual approvals still check the live queue.
        var current = [UUID: Review]()
        var counts = [String: Int]()
        for item in library.queue where item.version != nil {
            current[item.id] = item
            counts[destinationKey(item.suggestion.relative), default: 0] += 1
        }
        var preview = BatchPreview()
        for item in items {
            guard let file = item.version else { continue }
            do {
                guard current[item.id] == item else { throw Problem("Review the updated file first.") }
                let relative = item.suggestion.relative
                guard counts[destinationKey(relative)] == 1 else { throw competingName }
                let plan = try localOnly { try prepareDestination(file, relative: relative) }
                if !plan.warnings.isEmpty {
                    preview.issues[item.id] = "Confirm this file separately."
                } else if edited.contains(item.id) {
                    preview.issues[item.id] = "Edited in Review. Selecting this file uses the original suggestion."
                } else if item.defaultSelected {
                    preview.selected.insert(item.id)
                }
            } catch { preview.issues[item.id] = error.localizedDescription }
        }
        return preview
    }

    package func approveBatch(_ selected: [Review]) -> BatchReport {
        let batch = UUID()
        var report = BatchReport()
        for item in selected {
            do {
                let request = try propose(item, relative: item.suggestion.relative)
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
