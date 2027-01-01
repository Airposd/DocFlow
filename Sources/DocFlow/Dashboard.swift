import DocFlowCore
import SwiftUI

struct Dashboard: View {
    @ObservedObject var model: Model

    var body: some View {
        NavigationSplitView {
            List(selection: $model.section) {
                Section("Documents") {
                    navigationItem(.review)
                    navigationItem(.online)
                    navigationItem(.history)
                }
                Section("Organise") {
                    navigationItem(.folders)
                    navigationItem(.rules)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 152, ideal: 178, max: 248)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    Image(systemName: "globe").foregroundStyle(.secondary).accessibilityHidden(true)
                    LanguagePicker(language: $model.language)
                        .labelsHidden()
                        .help("Language")
                    SettingsLink { Label("Settings…", systemImage: "gearshape") }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .keyboardShortcut(",")
                        .help("Settings…")
                }
                .padding(14)
            }
        } detail: {
            VStack(spacing: 0) {
                Group {
                    if model.loading {
                        ProgressView("Loading documents…")
                    } else {
                        switch model.section {
                        case .folders: Folders(model: model)
                        case .rules: Rules(model: model)
                        case .history: History(model: model)
                        case .review, .online: review
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                footer
            }
            .navigationTitle(model.language.string(model.section.rawValue))
            .navigationSubtitle(subtitle)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if let progress = model.progress, !model.loading {
                        ProgressView().controlSize(.small).accessibilityLabel(Text(progress))
                    }
                    if model.section == .review, !model.items.isEmpty, model.library.central != nil {
                        scanMenu
                        Button("Review batch", systemImage: "checklist") { model.batchPresented = true }
                            .labelStyle(.titleAndIcon)
                            .help("Review batch")
                            .disabled(model.destinationOffline)
                    }
                    if selectedItem != nil {
                        Button {
                            model.inspectorShown.toggle()
                        } label: {
                            Label(model.inspectorShown ? "Hide inspector" : "Show inspector", systemImage: "sidebar.trailing")
                        }
                        .keyboardShortcut("i", modifiers: [.command, .option])
                        .help(model.inspectorShown ? "Hide inspector" : "Show inspector")
                    }
                }
            }
        }
        .inspector(isPresented: Binding(
            get: { selectedItem != nil && model.inspectorShown },
            set: { if selectedItem != nil { model.inspectorShown = $0 } }
        )) {
            if let item = selectedItem, let draft = model.draft {
                ReviewInspector(item: item, model: model, draft: draft)
                    .id(item.id)
                    .inspectorColumnWidth(min: 278, ideal: 304, max: 420)
                    .disabled(model.busy)
            }
        }
        .onChange(of: model.section) { _, _ in model.restoreSelection() }
        .disabled(model.busy)
        .sheet(isPresented: $model.batchPresented) {
            BatchSelection(model: model).environment(\.locale, model.language.locale)
        }
        .sheet(item: $model.result) { report in
            VStack(alignment: .leading, spacing: 14) {
                Text(report.title).font(.title2.bold())
                if !report.issues.isEmpty {
                    if report.undo {
                        Text("Check each skipped file in History. Use its Undo button to review any warnings.")
                    } else {
                        Text("Open each skipped file in Review to resolve conflicts or confirm sharing changes.")
                    }
                    ScrollView {
                        ForEach(report.issues.indices, id: \.self) { i in
                            let issue = report.issues[i]
                            Text(issue.file + " — " + model.language.message(issue.message))
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8)
                        }
                    }.frame(maxHeight: 300)
                }
                HStack { Spacer(); Button("Done") { model.result = nil }.keyboardShortcut(.defaultAction) }
            }.padding(24).frame(width: 510)
                .environment(\.locale, model.language.locale)
        }
        .alert("Check this action", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: { Text(model.language.message(model.error ?? "")) }
        .alert(item: $model.confirmation) { notice in
            let p = notice.plan
            return Alert(title: Text("Confirm this move"),
                         message: Text((p.warnings.map(model.language.message) + [p.file.url.path, "→ " + p.target.path]).joined(separator: "\n\n")),
                         primaryButton: .default(Text("Move this file")) {
                             model.run { w in try w.perform(p, confirmed: true).completionStatus }
                         }, secondaryButton: .cancel(Text("Cancel")))
        }
    }

    private var selectedItem: Review? {
        guard model.section == .review || model.section == .online,
              model.library.central != nil, !model.library.sources.isEmpty else { return nil }
        return model.items.first { $0.id == model.selected }
    }

    private func navigationItem(_ section: SectionID) -> some View {
        let count = switch section {
        case .review: model.library.queue.filter { $0.availability == .local }.count
        case .online: model.library.queue.filter { $0.availability != .local }.count
        default: 0
        }
        return Label(model.language.string(section.rawValue), systemImage: section.icon)
            .badge(count)
            .tag(section)
    }

    private var subtitle: Text {
        guard model.section == .review || model.section == .online else { return Text("") }
        let count = model.items.count
        guard count > 0 else { return Text("") }
        let label = count == 1 ? model.language.string("1 document")
            : String(format: model.language.string("%lld documents"), count)
        return Text(verbatim: label)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if !model.offline.isEmpty {
                Button("Reconnect folders", systemImage: "exclamationmark.triangle") { model.section = .folders }
            }
            if model.analysing && model.library.settling && !model.busy &&
                (model.section != .review || !model.items.isEmpty) {
                ProgressView("Checking documents…").controlSize(.small)
            } else {
                Label(model.progress ?? model.status, systemImage: "lock.shield").lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if let central = model.library.central {
                Label(central.url.lastPathComponent, systemImage: "folder")
                    .lineLimit(1).truncationMode(.middle).help(central.url.path)
            }
        }
        .foregroundStyle(.secondary)
        .font(.caption)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(.bar)
    }

    private var scanMenu: some View {
        Menu("Scan existing files", systemImage: "doc.text.magnifyingglass") {
            ForEach(model.library.sources) { folder in
                Button(folder.url.path) { model.scan(folder) }
                    .disabled(model.offline.contains(folder.id))
            }
        }
        .accessibilityLabel("Scan existing files")
        .help("Scan existing files")
    }

    @ViewBuilder private var review: some View {
        if model.library.central == nil || model.library.sources.isEmpty {
            VStack(spacing: 16) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 52)).symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tint).accessibilityHidden(true)
                Text("Set up DocFlow").font(.largeTitle.bold())
                Text("Review each suggested name and location.\nFiles stay where they are until you approve a move.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 10) {
                    setup("Choose a central folder", detail: "Where approved files go",
                          folder: model.library.central, central: true)
                    setup("Choose a folder to watch", detail: "Where new files arrive",
                          folder: model.library.sources.first, central: false)
                }
                .controlSize(.large)
                .frame(width: 350)
                .padding(.top, 8)
            }
        } else if model.items.isEmpty, let progress = model.progress {
            ProgressView(progress)
        } else if model.items.isEmpty && model.library.sources.allSatisfy({ model.offline.contains($0.id) }) {
            ContentUnavailableView {
                Label("Watching paused", systemImage: "folder.badge.questionmark")
            } description: {
                Text("Reconnect a watched folder to check for new documents.")
            } actions: {
                Button("Open Folders") { model.section = .folders }
            }
        } else if model.items.isEmpty && model.section == .online {
            ContentUnavailableView {
                Label("No pending downloads", systemImage: "icloud")
            } description: {
                Text("Cloud files appear here for your permission before downloading.")
            }
        } else if model.items.isEmpty && model.analysing && model.library.settling {
            ProgressView("Checking documents…")
        } else if model.items.isEmpty {
            ContentUnavailableView {
                Label("No documents to review", systemImage: "tray")
            } description: {
                Text("New documents appear here automatically. To include existing files, choose a folder to scan.")
            } actions: {
                scanMenu.fixedSize()
            }
        } else {
            let items = model.items
            HSplitView {
                List(items, selection: $model.selected) { item in
                    DocumentRow(item: item, language: model.language)
                }
                .accessibilityLabel(model.section == .online ? "Cloud files" : "Documents to review")
                .listStyle(.inset)
                .frame(minWidth: 180, idealWidth: 232, maxWidth: 250)
                if let item = selectedItem, model.sourceOffline(item) {
                    ContentUnavailableView("Source folder unavailable", systemImage: "folder.badge.questionmark")
                } else if let item = selectedItem {
                    DocumentPreview(item: item).id(item.id)
                } else {
                    ContentUnavailableView("Select a document", systemImage: "doc")
                }
            }
        }
    }

    private func setup(_ title: LocalizedStringKey, detail: LocalizedStringKey, folder: Folder?, central: Bool) -> some View {
        Button { model.choose(central: central) } label: {
            HStack(spacing: 12) {
                Image(systemName: folder == nil ? (central ? "folder" : "eye") : "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(folder == nil ? Color.accentColor : .green)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Group {
                        if let folder {
                            Text(folder.url.lastPathComponent).lineLimit(1)
                        } else {
                            Text(detail)
                        }
                    }.font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}

private struct DocumentRow: View {
    let item: Review
    let language: InterfaceLanguage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.url.lastPathComponent)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                    .truncationMode(.middle)
                Group {
                    if item.duplicate {
                        Label("Exact duplicate", systemImage: "doc.on.doc")
                    } else if item.availability != .local {
                        Text(language.string(item.availability == .online ? "Online only" : "Availability unknown"))
                    } else if item.issue != nil || item.suggestion.uncertain {
                        Label("Needs review", systemImage: "exclamationmark.triangle")
                    } else {
                        Text(language.category(item.suggestion))
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 7)
        .help(item.url.path)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        if item.availability != .local { return "icloud" }
        switch item.url.pathExtension.lowercased() {
        case "pdf": return "doc.richtext"
        case "docx": return "doc.text"
        case "pptx": return "rectangle.on.rectangle"
        default: return "photo"
        }
    }
}

private struct Folders: View {
    @ObservedObject var model: Model

    var body: some View {
        Form {
            Section {
                if let root = model.library.central {
                    HStack(spacing: 14) {
                        folder(root)
                        Button("Disconnect") { model.run { w in try w.disconnect(root.id); return "Destination disconnected" } }
                    }
                }
                Button("Choose destination…", systemImage: "folder") { model.choose(central: true) }
            } header: {
                Text("Central folder")
            } footer: {
                Text("Approved files go into this folder or a subfolder you choose.")
            }
            Section {
                ForEach(model.library.sources) { source in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 14) {
                            folder(source)
                            Button("Remove") { model.run { w in try w.disconnect(source.id); return "Folder removed" } }
                        }
                        HStack {
                            Toggle("Include subfolders", isOn: Binding(
                                get: { source.recursive }, set: { value in
                                    model.run { w in try w.depth(source.id, recursive: value); return "Watch updated" }
                                }))
                            .toggleStyle(.checkbox)
                            Spacer()
                            Button("Scan existing files") { model.scan(source) }
                                .disabled(model.offline.contains(source.id))
                        }
                    }
                    .padding(.vertical, 4)
                }
                Button("Add folder…", systemImage: "plus") { model.choose(central: false) }
            } header: {
                Text("Watched folders")
            } footer: {
                Text("New documents appear in Review. Scan a folder to include files already there.")
            }
            Section("Local processing") {
                Text("DocFlow processes documents on this Mac. Office analysis reads entire embedded images, including cropped areas.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func folder(_ folder: Folder) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill").font(.title2).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(folder.url.lastPathComponent).font(.headline)
                Text(folder.url.path).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                if model.offline.contains(folder.id) {
                    Label("Reconnect by selecting this folder again.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct History: View {
    @ObservedObject var model: Model

    var body: some View {
        if model.actions.isEmpty {
            ContentUnavailableView {
                Label("No moves yet", systemImage: "clock.arrow.circlepath")
            } description: {
                Text("When you approve a move, you can review it and undo it here.")
            }
        } else {
            let groups = Dictionary(grouping: model.actions.filter { $0.phase == .moved }, by: \.batch)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.actions) { action in
                        historyRow(action, group: groups[action.batch] ?? [])
                        Divider()
                    }
                }
                .padding(.horizontal, 20)
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private func historyRow(_ action: Action, group: [Action]) -> some View {
        let restored = action.phase == .undone
        let source = restored ? action.target : action.original.url
        let target = restored ? action.original.url : action.target
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: restored ? "arrow.uturn.backward.circle" : "doc")
                .font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(target.lastPathComponent).font(.headline).textSelection(.enabled)
                Text(model.language.string(action.phase.rawValue.capitalized) + "  ·  " +
                     action.date.formatted(.dateTime.locale(model.language.locale)))
                    .foregroundStyle(.secondary)
                Text(source.lastPathComponent + "  →  " + target.deletingLastPathComponent().lastPathComponent)
                    .font(.callout).textSelection(.enabled)
                MovePaths(source: source, destination: target.path)
                if action.phase == .pending || action.phase == .undoing {
                    Label("Reconnect the folders to check this interrupted action. DocFlow won’t repeat it.",
                          systemImage: "exclamationmark.triangle")
                        .font(.callout)
                } else if let note = action.note {
                    Label(model.language.message(note), systemImage: "info.circle")
                        .font(.callout)
                }
            }
            Spacer()
            if action.phase == .moved {
                if group.count > 1, action.id == group.first?.id {
                    Button("Undo batch (\(group.count))") { model.restore(group) }
                }
                Button("Undo", systemImage: "arrow.uturn.backward") { model.approve { try $0.undo(action.id) } }
                    .accessibilityLabel("Undo move of \(action.target.lastPathComponent)")
                    .help(action.target.lastPathComponent)
            }
        }
        .padding(.vertical, 14)
        .buttonStyle(.bordered)
        .accessibilityElement(children: .contain)
    }
}
