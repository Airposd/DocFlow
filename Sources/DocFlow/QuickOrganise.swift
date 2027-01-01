import SwiftUI
import DocFlowCore
import Combine

@MainActor
final class QuickStatus: NSObject, ObservableObject, NSApplicationDelegate, NSPopoverDelegate {
    private lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    fileprivate let popover = NSPopover()
    private var count: AnyCancellable?
    private var content: (() -> NSViewController)?
    @Published var current: UUID?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func connect(_ model: Model, open: @escaping () -> Void, settings: @escaping () -> Void) {
        guard content == nil else { return }
        let button = item.button
        button?.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "DocFlow")
        button?.imagePosition = .imageLeading
        button?.target = self
        button?.action = #selector(toggle)
        popover.behavior = .transient
        popover.delegate = self
        count = model.$library.map { $0.queue.count }.removeDuplicates().sink { [weak button] value in
            button?.title = value == 0 ? "" : " \(value)"
            button?.setAccessibilityLabel(value == 0 ? "DocFlow" : "DocFlow · \(value)")
        }
        content = { [weak self] in
            guard let self else { return NSViewController() }
            let view = QuickOrganise(model: model, status: self, later: { [weak self] id in
                self?.current = id
                self?.popover.performClose(nil)
            }, open: { [weak self] in
                self?.current = nil
                self?.popover.performClose(nil)
                open()
            }, settings: { [weak self] in
                self?.popover.performClose(nil)
                settings()
            })
            return NSHostingController(rootView: view)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
    }

    @objc func toggle() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        popover.appearance = NSApp.effectiveAppearance
        popover.contentViewController = content?()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
}

private struct QuickOrganise: View {
    @ObservedObject var model: Model
    @ObservedObject var status: QuickStatus
    @FocusState private var editingName: Bool
    let later: (UUID?) -> Void
    let open: () -> Void
    let settings: () -> Void

    private var pending: [Review] { model.library.queue.filter { $0.availability == .local } }
    private var item: Review? { pending.first { $0.id == (status.current ?? model.selected) } ?? pending.first }
    private var configured: Bool { model.library.central != nil && !model.library.sources.isEmpty }

    private func show(_ section: SectionID) {
        model.section = section
        if section == .review {
            model.inspectorShown = true
            model.selected = item?.id
        }
        open()
    }

    private func deferItem() {
        let rows = pending
        let index = rows.firstIndex { $0.id == item?.id } ?? 0
        later(rows.isEmpty ? nil : rows[(index + 1) % rows.count].id)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Quick Organise").font(.headline)
                Spacer()
                if model.busy || (model.analysing && item != nil) {
                    ProgressView().controlSize(.small).accessibilityLabel("Checking documents…")
                }
                Button("Settings…", systemImage: "gearshape", action: settings)
                    .labelStyle(.iconOnly).help("Settings…")
                Button("Quit DocFlow", systemImage: "power") { NSApp.terminate(nil) }
                    .labelStyle(.iconOnly).help("Quit DocFlow")
            }.buttonStyle(.borderless).padding(14)
            Divider()
            if model.batchPresented || model.confirmation != nil || model.result != nil {
                Button("Continue in Review", action: open).padding()
            } else if let item, configured {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text").font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: item.url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                        Text(verbatim: item.summary).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if pending.count > 1 {
                        Menu("Choose document", systemImage: "chevron.up.chevron.down") {
                            ForEach(pending) { row in
                                Button(row.url.lastPathComponent) { status.current = row.id }
                            }
                        }
                        .labelStyle(.iconOnly).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .help("Choose document")
                    }
                    Button("Preview", systemImage: "eye") { show(.review) }
                        .help("Preview")
                }.padding(.horizontal, 16).padding(.vertical, 12)
                ReviewInspector(item: item, model: model, draft: model.draft(for: item),
                                quickNameFocus: $editingName, later: deferItem)
                    .id(item.id).disabled(model.busy)
                    .frame(height: min(408, max(208, (NSScreen.main?.visibleFrame.height ?? 700) - 275)))
            } else {
                VStack(spacing: 10) {
                    Image(systemName: configured ? "tray" : "folder.badge.plus").font(.largeTitle).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    if !configured {
                        Text("Choose your folders to get started.")
                        Button("Open Folders") { show(.folders) }
                    } else if model.analysing {
                        ProgressView("Checking documents…").controlSize(.small)
                    } else if !model.library.queue.isEmpty {
                        Button("Cloud files") { show(.online) }
                    } else {
                        Text("No documents to review")
                    }
                }.padding(24)
            }
            Divider()
            if let action = model.actions.first(where: { $0.phase == .moved }) {
                HStack {
                    Button { show(.history) } label: {
                        Label(action.target.lastPathComponent, systemImage: "clock.arrow.circlepath")
                            .lineLimit(1).truncationMode(.middle)
                    }.buttonStyle(.plain).help("History")
                    Spacer()
                    Button("Undo") { model.approve { try $0.undo(action.id) } }
                        .accessibilityLabel("Undo move of \(action.target.lastPathComponent)")
                        .disabled(model.busy || model.batchPresented || model.confirmation != nil || model.destinationOffline)
                }.padding(.horizontal, 14).padding(.top, 10)
            }
            HStack {
                if !model.offline.isEmpty {
                    Button("Reconnect folders") { show(.folders) }.buttonStyle(.link)
                } else if configured {
                    Label("Watching", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Review documents (\(model.library.queue.count))") {
                    show(pending.isEmpty && !model.library.queue.isEmpty ? .online : .review)
                }
            }.padding(14)
        }
        .frame(width: 408)
        .background(.background)
        .environment(\.locale, model.language.locale)
        .onAppear { status.current = item?.id }
        .onReceive(NotificationCenter.default.publisher(for: NSPopover.didShowNotification, object: status.popover)) { _ in
            editingName = item?.version != nil
        }
        .onChange(of: item?.id) { _, id in status.current = id }
        .onChange(of: model.confirmation?.id) { _, id in if id != nil { open() } }
        .onChange(of: model.error) { _, message in if message != nil { open() } }
        .onExitCommand { deferItem() }
    }
}
