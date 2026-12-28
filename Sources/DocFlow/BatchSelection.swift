import SwiftUI
import DocFlowCore

struct ResultNotice: Identifiable {
    let id = UUID()
    let report: BatchReport
    let undo: Bool
    var issues: [(file: String, message: String)] { report.pending }
    var title: LocalizedStringKey {
        if issues.isEmpty {
            return undo ? "\(report.completed) restored" : "\(report.completed) moved"
        }
        return undo ? "\(report.completed) restored, \(issues.count) skipped"
                    : "\(report.completed) moved, \(issues.count) skipped"
    }
}

private final class Selection: ObservableObject {
    let items: [Review]
    @Published var selected = Set<UUID>()
    @Published var issues: [UUID: String]?

    init(_ items: [Review]) { self.items = items }
}

struct BatchSelection: View {
    @ObservedObject var model: Model
    @StateObject private var selection: Selection

    init(model: Model) {
        self.model = model
        _selection = StateObject(wrappedValue: Selection(model.items))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Review batch").font(.title2.bold())
            Text("Only the names below will be used. Approve individual edits in Review. Confirm sharing changes separately.")
                .foregroundStyle(.secondary)
            if let root = model.library.central {
                Label(root.url.path, systemImage: "folder")
                    .font(.callout).textSelection(.enabled)
            }
            List(selection.items) { item in
                Toggle(isOn: Binding(get: { selection.selected.contains(item.id) }, set: { value in
                    if value { selection.selected.insert(item.id) } else { selection.selected.remove(item.id) }
                })) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.url.lastPathComponent).font(.headline)
                        Label(item.suggestion.relative, systemImage: "arrow.right")
                            .foregroundStyle(.secondary)
                        if item.duplicate {
                            Label {
                                Text("Exact duplicate").fontWeight(.medium)
                            } icon: {
                                Image(systemName: "doc.on.doc").foregroundStyle(.orange)
                            }
                        }
                        if let issue = item.issue {
                            Label(model.language.message(issue), systemImage: "exclamationmark.triangle")
                        } else if item.suggestion.uncertain {
                            Label("Uncertain suggestion", systemImage: "questionmark.circle")
                        }
                        if let issue = selection.issues?[item.id] {
                            Label(model.language.message(issue), systemImage: "exclamationmark.triangle")
                        }
                    }
                    .font(.callout)
                    .padding(.vertical, 6)
                }
                .toggleStyle(.checkbox)
                .disabled(item.version == nil || selection.issues == nil)
            }.listStyle(.bordered)
            HStack {
                if selection.issues == nil {
                    ProgressView().controlSize(.small)
                    Text("Checking destinations…")
                } else {
                    Text("\(selection.selected.count) of \(selection.items.count) selected")
                }
                Spacer()
                Button("Cancel") { model.batchPresented = false }.keyboardShortcut(.cancelAction)
                Button("Approve \(selection.selected.count)") {
                    model.batch(selection.items.filter { selection.selected.contains($0.id) })
                }.disabled(selection.selected.isEmpty).buttonStyle(.borderedProminent)
            }
        }.padding(22).frame(width: 650, height: 525)
            .task {
                guard selection.issues == nil else { return }
                let preview = await model.preview { [items = selection.items, edited = model.editedItems] in
                    $0.previewBatch(items, edited: edited)
                }
                guard !Task.isCancelled else { return }
                selection.selected = preview?.selected ?? []
                selection.issues = preview?.issues ?? [:]
            }
    }
}
