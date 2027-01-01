import Combine
import Foundation

package struct Assessment: Sendable {
    package let choices: [Suggestion]
    package let conflict: Bool
    package let issue: DestinationIssue?
}

package struct DraftEdit: Equatable, Sendable {
    package let name: String
    package let folder: String
    var ready = true
    package var relative: String { folder.isEmpty ? name : folder + "/" + name }

    func validated() throws -> String {
        guard ready, !name.contains("/"), Moves.validComponent(name) else {
            throw Problem("Check this edit in Review before approving.")
        }
        return relative
    }
}

@MainActor
package final class Draft: ObservableObject {
    private(set) var pending: Task<Void, Never>?
    private let originalExtension: String
    @Published package var folders = [String]()
    @Published package var name: String { didSet { if oldValue != name { invalidate() } } }
    @Published package var manual: String? { didSet { if oldValue != manual { invalidate() } } }
    @Published package private(set) var assessment: Assessment
    @Published package private(set) var checkID = UUID()
    @Published package private(set) var checking = true

    package init(_ item: Review) {
        originalExtension = item.url.pathExtension
        name = item.suggestion.name
        assessment = Assessment(choices: [item.suggestion] + item.alternatives, conflict: item.conflictingEvidence, issue: nil)
    }

    package var quickName: String {
        get {
            // Keep invalid extensions visible so the user can correct them.
            guard Moves.validExtension(name, original: originalExtension) else { return name }
            return String(name.dropLast(originalExtension.count + 1))
        }
        set {
            guard newValue != quickName else { return }
            let suffix = "." + originalExtension
            let hasSuffix = newValue.lowercased().hasSuffix(suffix.lowercased())
            name = (hasSuffix ? String(newValue.dropLast(suffix.count)) : newValue) + suffix
        }
    }

    package var selected: Suggestion { assessment.choices.first { $0.folder == manual } ?? assessment.choices[0] }
    package var folder: String {
        get { manual ?? assessment.choices[0].folder }
        // A text field can write back its current value on focus. Only an edit pins the folder.
        set { if newValue != folder { manual = newValue } }
    }
    package var edit: DraftEdit {
        DraftEdit(name: name, folder: folder, ready: !checking && (!assessment.conflict || manual != nil))
    }
    package var relative: String { edit.relative }
    package var canApprove: Bool {
        !checking && assessment.issue == nil && (!assessment.conflict || manual != nil)
    }

    package func invalidate() {
        pending?.cancel()
        checking = true
        checkID = UUID()
    }

    // The inspector and popover can observe the same edit simultaneously.
    package func scheduleCheck(_ check: @escaping @MainActor (UUID) async -> Void) {
        pending?.cancel()
        pending = Task { [checkID] in
            do { try await Task.sleep(for: .milliseconds(175)) } catch { return }
            await check(checkID)
        }
    }

    package func apply(_ result: Assessment, id: UUID, provisional: Bool = false) {
        guard checkID == id, !provisional || checking else { return }
        assessment = result
        if !provisional { checking = false }
    }
}

extension Workspace {
    package func subfolders(in relative: String) -> [String] {
        (try? localOnly { () -> [String] in
            let root = try centralFolder()
            var folder = root.url
            for component in relative.isEmpty ? [] : relative.components(separatedBy: "/") {
                guard Moves.validComponent(component) else { return [] }
                folder.append(path: component, directoryHint: .isDirectory)
                guard try directoryID(folder).device == root.identity.device else { return [] }
            }
            let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey]
            let entries = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
            return entries.compactMap { url -> String? in
                guard let v = try? url.resourceValues(forKeys: keys), v.isDirectory == true,
                      v.isPackage == false, v.isSymbolicLink == false, Moves.validComponent(url.lastPathComponent),
                      (try? directoryID(url))?.device == root.identity.device else { return nil }
                return url.lastPathComponent
            }.sorted()
        }) ?? []
    }

    func preferredFolder(_ path: String) -> String {
        guard !path.isEmpty, library.central != nil else { return path }
        var parts = path.components(separatedBy: "/")
        for i in parts.indices {
            let name = parts[i]
            let options = subfolders(in: parts[..<i].joined(separator: "/"))
            if options.contains(name) { continue }
            let singular = i == parts.count - 1 && name.hasSuffix("s") ? String(name.dropLast()) : name
            let matches = options.filter { $0.caseInsensitiveCompare(name) == .orderedSame ||
                                            $0.caseInsensitiveCompare(singular) == .orderedSame }
            guard matches.count == 1 else { break }
            parts[i] = matches[0]
        }
        return parts.joined(separator: "/")
    }

    package func assess(_ item: Review, name: String, manual: String?, edits: [UUID: DraftEdit] = [:]) -> Assessment {
        let proposal = item.recommendations(name: name, rules: library.rules, preferredFolder: preferredFolder)
        let issue = destinationIssue(item, name: name, folder: manual ?? proposal.choices[0].folder, edits: edits)
        return Assessment(choices: proposal.choices, conflict: proposal.conflict, issue: issue)
    }
}

extension Review {
    package func recommendations(name: String, rules: [Rule], preferredFolder: (String) -> String = { $0 }) -> Assessment {
        let saved = [suggestion] + alternatives
        var choices = saved
        var conflict = conflictingEvidence
        if name != suggestion.name && name != url.lastPathComponent,
           !name.contains("/"), Moves.validComponent(name), Moves.validExtension(name, original: url.pathExtension) {
            let proposed = url.deletingLastPathComponent().appending(path: name, directoryHint: .notDirectory)
            let edited = Classifier.matches(proposed, text: "", rules: rules, textHits: textHits ?? [])
            choices = rules.compactMap { rule in
                (edited + saved).first { $0.ruleFields != nil && $0.category == rule.category && $0.folder == rule.folder }
            }
            let prior = saved.first { $0.ruleFields == nil && !$0.folder.isEmpty }
            if var inferred = edited.first(where: { $0.ruleFields == nil && !$0.folder.isEmpty }),
               !inferred.uncertain || prior == nil {
                inferred.folder = preferredFolder(inferred.folder)
                conflict = conflict || !inferred.uncertain && [choices.first, prior].compactMap { $0 }.contains {
                    !$0.uncertain && $0.folder != inferred.folder
                }
                choices.append(inferred)
            }
            for choice in saved where !choices.contains(where: { $0.folder == choice.folder }) {
                if choice.folder.isEmpty && !choices.isEmpty { continue }
                choices.append(choice)
            }
        }
        return Assessment(choices: choices, conflict: conflict, issue: nil)
    }
}
