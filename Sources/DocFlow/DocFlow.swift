import SwiftUI
import Combine
import DocFlowCore

@main
struct DocFlow: App {
    @StateObject private var model = Model()
    @NSApplicationDelegateAdaptor(QuickStatus.self) private var quick
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("DocFlow", id: "review") {
            Dashboard(model: model)
                .environment(\.locale, model.language.locale)
                .frame(minWidth: 950, minHeight: 620)
                .onAppear {
                    quick.connect(model, open: {
                        openWindow(id: "review")
                        NSApp.activate()
                    }, settings: {
                        openSettings()
                        NSApp.activate()
                    })
                    NSApp.activate()
                }
        }
        .defaultSize(width: 1200, height: 760)
        .commands {
            SidebarCommands()
            CommandGroup(after: .sidebar) {
                Button(model.language.string("Quick Organise")) { quick.toggle() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }
        Settings {
            Preferences(model: model)
                .environment(\.locale, model.language.locale)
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
                drafts[selected] = Draft(item)
            }
        }
    }
    private var drafts = [UUID: Draft]()
    var draft: Draft? { selected.flatMap { drafts[$0] } }
    func draft(for item: Review) -> Draft {
        if let existing = drafts[item.id] { return existing }
        let draft = Draft(item)
        drafts[item.id] = draft
        return draft
    }

    lazy var ruleEdits = RuleEdits(library.rules)

    var edits: [UUID: DraftEdit] {
        var paths = [UUID: DraftEdit]()
        for item in library.queue {
            guard let draft = drafts[item.id] else { continue }
            if draft.manual != nil || draft.name != item.suggestion.name || draft.folder != item.suggestion.folder {
                paths[item.id] = draft.edit
            }
        }
        return paths
    }
    @Published var inspectorShown = true
    @Published private(set) var progress: LocalizedStringKey?
    var busy: Bool { progress != nil }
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

    @Published private(set) var analysing = false
    var items: [Review] { library.queue.filter { ($0.availability == .local) == (section != .online) } }
    var destinationOffline: Bool { library.central.map { offline.contains($0.id) } ?? false }

    func sourceOffline(_ item: Review) -> Bool {
        !library.sources.contains { $0.covers(item.url) && !offline.contains($0.id) }
    }

    func restoreSelection() {
        guard section == .review || section == .online else { return }
        let rows = items
        if !rows.contains(where: { $0.id == selected }), selected != rows.first?.id {
            selected = rows.first?.id
        }
    }

    private var events: FolderEvents?
    private var timer: Timer?
    private var wake: AnyCancellable?
    private var scheduled: Task<Void, Never>?
    private var dirty = false
    private var retries = 0

    init() {
        wake = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in
                Task { @MainActor in self?.monitor() }
            }
        run { w in try w.poll(); return nil }
    }

    private func monitor() {
        timer?.invalidate()
        let folders = library.sources + [library.central].compactMap { $0 }
        let paths = folders.filter { !offline.contains($0.id) }.map { $0.url.path }
        events = FolderEvents(paths: paths) { [weak self] in self?.schedule() }
        guard !folders.isEmpty else { return }
        let interval: TimeInterval = events == nil || !offline.isEmpty ? 4 : 30
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.schedule() }
        }
        schedule()
    }

    private func schedule(retry: Bool = false) {
        if !retry { retries = 0 }
        guard scheduled == nil else { return }
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(retry || self?.library.settling == true ? 650 : 160))
            guard let self else { return }
            scheduled = nil
            guard !busy, !analysing, confirmation == nil else { dirty = true; return }
            dirty = false
            analysing = true
            run(background: true) { w in try w.poll(); return nil }
        }
    }

    func run(background: Bool = false, progress: LocalizedStringKey = "Working…",
             _ work: @escaping (Workspace) throws -> LocalizedStringKey?) {
        guard !busy else { return }
        if !background { self.progress = progress }
        let previouslyOffline = offline
        queue.async { [worker] in
            do {
                let w = try worker.get()
                let result = Result { try work(w) }
                let library = w.library, offline = w.offline
                let reconnected = !previouslyOffline.isSubset(of: offline)
                let actions = !background || reconnected ? try w.moves.history() : nil
                DispatchQueue.main.async {
                    let changed = self.loading || self.library.sources != library.sources ||
                        self.library.central != library.central || self.offline != offline
                    if self.library != library {
                        self.library = library
                        let pending = Set(library.queue.map(\.id))
                        self.drafts = self.drafts.filter { pending.contains($0.key) }
                    }
                    if self.loading { self.loading = false }
                    if let actions { self.actions = actions }
                    if !background { self.progress = nil }
                    else { self.analysing = false }
                    if self.offline != offline { self.offline = offline }
                    if changed {
                        for draft in self.drafts.values { draft.invalidate() }
                        self.monitor()
                    }
                    else if self.dirty { self.schedule() }
                    else if library.settling && self.retries < 4 {
                        self.retries += 1
                        self.schedule(retry: true)
                    }
                    self.restoreSelection()
                    do { if let message = try result.get() { self.status = message } }
                    catch { self.error = error.localizedDescription }
                }
            } catch {
                DispatchQueue.main.async {
                    if self.loading { self.loading = false }
                    if background { self.analysing = false } else { self.progress = nil }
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
            return central ? "Destination connected" : "Connected \(url.lastPathComponent)"
        }
    }

    func scan(_ folder: Folder) {
        section = .review
        run(progress: "Scanning \(folder.url.lastPathComponent)…") { w in
            let existing = Set(w.library.queue.map(\.id))
            try w.scan(folder.id)
            let added = w.library.queue.filter { !existing.contains($0.id) }.count
            if added == 0 { return "No new documents in \(folder.url.lastPathComponent)" }
            return added == 1 ? "Added 1 document from \(folder.url.lastPathComponent)"
                              : "Added \(added) documents from \(folder.url.lastPathComponent)"
        }
    }

    func preview<Value: Sendable>(_ check: @escaping @Sendable (Workspace) -> Value?) async -> Value? {
        await withCheckedContinuation { continuation in
            queue.async { [worker] in
                continuation.resume(returning: worker.workspace.flatMap(check))
            }
        }
    }

    func batch(_ items: [Review], edits: [UUID: DraftEdit]) {
        batchPresented = false
        let live = self.edits
        run { w in self.report(w.approveBatch(items, edits: live, displayed: edits), undo: false) }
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
