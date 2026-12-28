import SwiftUI
import DocFlowCore

@main
struct DocFlow: App {
    @StateObject private var model = Model()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("DocFlow", id: "review") {
            Dashboard(model: model)
                .environment(\.locale, model.language.locale)
                .frame(minWidth: 950, minHeight: 620)
                .onAppear { NSApp.activate() }
        }
        .defaultSize(width: 1200, height: 760)
        .commands { SidebarCommands() }
        Settings {
            Preferences(model: model)
                .environment(\.locale, model.language.locale)
        }
        MenuBarExtra {
            Button(String(format: model.language.string("Review documents (%lld)"), model.library.queue.count)) {
                openWindow(id: "review")
                NSApp.activate()
            }
            Divider()
            SettingsLink { Text(model.language.string("Settings…")) }
                .keyboardShortcut(",")
            Button(model.language.string("Quit DocFlow")) { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "doc.on.doc")
            if !model.library.queue.isEmpty { Text("\(model.library.queue.count)") }
        }
    }
}

struct LanguagePicker: View {
    @Binding var language: InterfaceLanguage

    var body: some View {
        Picker("Language", selection: $language) {
            ForEach(InterfaceLanguage.allCases, id: \.self) { choice in
                Text(verbatim: choice.name).tag(choice)
            }
        }
        .pickerStyle(.menu)
    }
}

private struct Preferences: View {
    @ObservedObject var model: Model

    var body: some View {
        Form {
            Section {
                LanguagePicker(language: $model.language)
            } footer: {
                Text("Changing the language keeps your filenames, folders and custom rules as they are.")
                    .multilineTextAlignment(.leading)
            }
            Section {
                Label("Local processing", systemImage: "lock.shield")
                Text("DocFlow processes documents on this Mac. Office analysis reads entire embedded images, including cropped areas.")
                    .foregroundStyle(.secondary)
                Text("Files stay in place until you approve a move.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 300)
        .navigationTitle(model.language.string("DocFlow Settings"))
    }
}

enum SectionID: String {
    case review = "Review", online = "Cloud files", history = "History", folders = "Folders", rules = "Rules"
    var icon: String {
        switch self {
        case .review: "tray"
        case .online: "icloud"
        case .history: "clock.arrow.circlepath"
        case .folders: "folder"
        case .rules: "list.bullet.indent"
        }
    }
}

struct Confirmation: Identifiable {
    let id = UUID()
    let plan: MoveRequest
}

extension Action {
    var completionStatus: LocalizedStringKey {
        if phase == .undone { return "Restored \(original.url.lastPathComponent)" }
        return "Moved to \(target.lastPathComponent)"
    }
}

@MainActor
final class Model: ObservableObject {
    @Published var library = Library()
    @Published var actions = [Action]()
    @Published var offline = Set<UUID>()
    @Published var section = SectionID.review
    @Published var selected: UUID? {
        didSet {
            if let selected, drafts[selected] == nil, let item = library.queue.first(where: { $0.id == selected }) {
                drafts[selected] = Draft(item.suggestion)
            }
        }
    }
    private var drafts = [UUID: Draft]()
    var draft: Draft? { selected.flatMap { drafts[$0] } }
    lazy var ruleEdits = RuleEdits(library.rules)

    var editedItems: Set<UUID> {
        Set(library.queue.compactMap { item in
            guard let draft = drafts[item.id] else { return nil }
            return draft.name != item.suggestion.name || draft.folder != item.suggestion.folder ? item.id : nil
        })
    }
    @Published var inspectorShown = true
    @Published var busy = false
    @Published private(set) var loading = true
    @Published var batchPresented = false
    @Published var result: ResultNotice?
    @Published var error: String?
    @Published var confirmation: Confirmation?
    @Published var status: LocalizedStringKey = "On this Mac"
    @Published var language = InterfaceLanguage.saved {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "interfaceLanguage") }
    }

    private let queue = DispatchQueue(label: "DocFlow.worker", qos: .userInitiated)
    private let worker = Worker()

    private final class Worker: @unchecked Sendable {
        var workspace: Workspace?
        func get() throws -> Workspace {
            if let workspace { return workspace }
            let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
            let folder = base.appending(path: "DocFlow", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let w = try Workspace(database: folder.appending(path: "docflow.sqlite"))
            workspace = w
            return w
        }
    }

    private var polling = false
    var items: [Review] { library.queue.filter { ($0.availability == .local) == (section != .online) } }

    func restoreSelection() {
        guard section == .review || section == .online else { return }
        let rows = items
        if !rows.contains(where: { $0.id == selected }), selected != rows.first?.id {
            selected = rows.first?.id
        }
    }

    init() {
        run { w in try w.poll(); return nil }
        Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        guard !polling, !busy, !library.sources.isEmpty, confirmation == nil else { return }
        polling = true
        run(background: true) { w in try w.poll(); return nil }
    }

    func run(background: Bool = false, _ work: @escaping (Workspace) throws -> LocalizedStringKey?) {
        guard !busy else { return }
        if !background { busy = true }
        queue.async { [worker] in
            do {
                let w = try worker.get()
                let result = Result { try work(w) }
                let library = w.library, offline = w.offline
                let actions = background ? [] : try w.moves.history()
                DispatchQueue.main.async {
                    if self.library != library {
                        self.library = library
                        let pending = Set(library.queue.map(\.id))
                        self.drafts = self.drafts.filter { pending.contains($0.key) }
                    }
                    if self.loading { self.loading = false }
                    if !background { self.actions = actions; self.busy = false }
                    else { self.polling = false }
                    if self.offline != offline { self.offline = offline }
                    self.restoreSelection()
                    do { if let message = try result.get() { self.status = message } }
                    catch { self.error = error.localizedDescription }
                }
            } catch {
                DispatchQueue.main.async {
                    if self.loading { self.loading = false }
                    if background { self.polling = false } else { self.busy = false }
                    self.error = error.localizedDescription
                }
            }
        }
    }

    func choose(central: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = language.string(central ? "Use as destination" : "Watch folder")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        run { w in
            try w.connect(url, central: central)
            return "Connected \(url.lastPathComponent)"
        }
    }

    func scan(_ folder: Folder) {
        section = .review
        run { w in try w.scan(folder.id); return "Scanned \(folder.url.lastPathComponent)" }
    }

    func preview<Value: Sendable>(_ check: @escaping @Sendable (Workspace) -> Value?) async -> Value? {
        await withCheckedContinuation { continuation in
            queue.async { [worker] in
                continuation.resume(returning: worker.workspace.flatMap(check))
            }
        }
    }

    func batch(_ items: [Review]) {
        batchPresented = false
        run { w in self.report(w.approveBatch(items), undo: false) }
    }

    func restore(_ items: [Action]) {
        run { w in self.report(w.undoBatch(items), undo: true) }
    }

    private nonisolated func report(_ report: BatchReport, undo: Bool) -> LocalizedStringKey {
        let notice = ResultNotice(report: report, undo: undo)
        DispatchQueue.main.async { self.result = notice }
        return notice.title
    }

    func approve(_ prepare: @escaping (Workspace) throws -> MoveRequest) {
        run { w in
            let plan = try prepare(w)
            if !plan.warnings.isEmpty {
                DispatchQueue.main.async { self.confirmation = Confirmation(plan: plan) }
                return nil
            }
            return try w.perform(plan).completionStatus
        }
    }
}
