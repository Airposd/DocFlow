import SwiftUI
import DocFlowCore

final class RuleEdits: ObservableObject {
    @Published var rules: [Rule]
    init(_ rules: [Rule]) { self.rules = rules }
}

private extension Condition.Field {
    var label: String { self == .text ? "Document text" : rawValue }

    var example: LocalizedStringKey {
        switch self {
        case .name: "e.g. COMP4128"
        case .ext: "e.g. pdf"
        case .folder: "e.g. Downloads"
        case .text: "e.g. Northlyn Print Studio"
        }
    }
}

struct Rules: View {
    @ObservedObject var model: Model
    @ObservedObject private var edits: RuleEdits

    init(model: Model) {
        self.model = model
        edits = model.ruleEdits
    }

    private var hasChanges: Bool { edits.rules != model.library.rules }

    private func input(_ title: LocalizedStringKey, _ value: Binding<String>, example: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            TextField(title, text: value, prompt: Text(example))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.leading)
                .controlSize(.large)
                .frame(height: 30)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        Group {
            if edits.rules.isEmpty && !hasChanges {
                ContentUnavailableView {
                    Label("No custom rules", systemImage: "list.bullet.indent")
                } description: {
                    Text("Built-in suggestions cover lectures, labs, exams, invoices and CVs.")
                } actions: {
                    Button("Add rule", systemImage: "plus") { edits.rules.append(Rule()) }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                editor
            }
        }
    }

    private var editor: some View {
        Form {
            Section {
                Text("The first matching rule wins. Other matches stay available in Review. Saving checks all pending local documents again.")
                    .foregroundStyle(.secondary)
            } header: {
                Text("Priority")
            }
            ForEach($edits.rules) { $rule in
                Section {
                    Picker("Match", selection: $rule.all) {
                        Text("All conditions").tag(true)
                        Text("Any condition").tag(false)
                    }.pickerStyle(.segmented)
                    ForEach($rule.conditions) { $condition in
                        HStack(alignment: .bottom, spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Where to look").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                                Picker("Where to look", selection: $condition.field) {
                                    ForEach(Condition.Field.allCases, id: \.self) { field in
                                        Text(model.language.string(field.label)).tag(field)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .fixedSize()
                                .frame(width: 154, height: 30, alignment: .leading)
                            }
                            Text(model.language.string(condition.field == .ext ? "is" : "contains"))
                                .foregroundStyle(.secondary).frame(width: 60, height: 30)
                            input(condition.field == .ext ? "File extension" : "What to find",
                                  $condition.value, example: condition.field.example)
                            Button("Remove condition", systemImage: "minus.circle") {
                                let id = condition.id
                                rule.conditions.removeAll { $0.id == id }
                            }
                            .labelStyle(.iconOnly).help("Remove condition")
                            .frame(height: 30).disabled(rule.conditions.count == 1)
                        }
                    }
                    Button("Add condition", systemImage: "plus") { rule.conditions.append(Condition(.text, "")) }
                    HStack(spacing: 16) {
                        input("Category", $rule.category, example: "e.g. Finance / Printing")
                        input("Destination subfolder", $rule.folder, example: "e.g. Finance/Printing")
                    }
                    .padding(.vertical, 4)
                } header: {
                    if let index = edits.rules.firstIndex(where: { $0.id == rule.id }) {
                        HStack {
                            Text("Rule \(index + 1)")
                            Spacer()
                            ControlGroup {
                                Button("Move up", systemImage: "arrow.up") { edits.rules.swapAt(index, index - 1) }
                                    .disabled(index == 0).help("Move up")
                                Button("Move down", systemImage: "arrow.down") { edits.rules.swapAt(index, index + 1) }
                                    .disabled(index + 1 == edits.rules.count).help("Move down")
                            }
                            .labelStyle(.iconOnly)
                            .fixedSize()
                            Button("Remove rule") { edits.rules.remove(at: index) }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("Add rule", systemImage: "plus") { edits.rules.append(Rule()) }
                Spacer()
                if hasChanges {
                    Text("Unsaved changes").foregroundStyle(.secondary)
                } else {
                    Label("Rules saved", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                Button("Revert") { edits.rules = model.library.rules }.disabled(!hasChanges)
                Button("Save rules") {
                    let rules = edits.rules.map(\.trimmed)
                    edits.rules = rules
                    model.run { w in
                        try w.setRules(rules)
                        return w.library.queue.contains { $0.version != nil }
                            ? "Suggestions updated in Review."
                            : "No local documents waiting for review."
                    }
                }
                .keyboardShortcut("s")
                .buttonStyle(.borderedProminent)
                .disabled(!hasChanges)
            }.padding().background(.bar)
        }
    }
}
