import DocFlowCore
import PDFKit
import SwiftUI

struct ReviewInspector: View {
    let item: Review
    @ObservedObject var model: Model
    @ObservedObject var draft: Draft
    var quickNameFocus: FocusState<Bool>.Binding?
    var later: (() -> Void)?
    private var quick: Bool { later != nil }
    private var sourceOffline: Bool { model.sourceOffline(item) }
    private var unavailable: Bool { sourceOffline || (item.version != nil && model.destinationOffline) }

    var body: some View {
        VStack(spacing: 0) {
            if !quick { HStack {
                Text(item.version == nil ? "File details" : "Suggestion").font(.headline)
                Spacer()
                if item.version != nil && !draft.selected.uncertain {
                    Text(model.language.string(draft.selected.ruleFields == nil ? "Built-in" : "Your rule"))
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16) }
            ScrollView {
                VStack(alignment: .leading, spacing: quick ? 8 : 16) {
                    if item.version != nil {
                        if !quick { suggestion; Divider() }
                        edits
                        if quick { suggestion }
                    } else if item.availability != .local {
                        Label(model.language.string(item.availability == .online ? "Online only" : "Availability unknown"),
                              systemImage: "icloud").font(.headline)
                        Text("This may fetch a copy from your provider. You’ll still review the move separately.")
                    } else if let issue = item.issue {
                        warning(model.language.message(issue))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(quick ? 14 : 18)
            }
            Divider()
            if unavailable {
                VStack(alignment: .leading, spacing: 6) {
                    Label(sourceOffline ? "Source folder unavailable" : "Destination unavailable",
                          systemImage: "exclamationmark.triangle")
                        .font(.headline)
                    if !quick {
                        Button("Reconnect folders") { model.section = .folders }.buttonStyle(.link)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.top, 12)
            }
            actions
        }
    }

    @ViewBuilder private var suggestion: some View {
        if item.duplicate {
            VStack(alignment: .leading, spacing: 5) {
                warning(model.language.string("Exact duplicate of a processed file"), icon: "doc.on.doc")
                Text("Reject leaves this copy in its current folder.").font(.callout).foregroundStyle(.secondary)
            }
        }
        if let issue = item.issue { warning(model.language.message(issue)) }
        VStack(alignment: .leading, spacing: 8) {
            if draft.assessment.conflict && draft.manual == nil {
                warning(model.language.string("The filename and other evidence disagree. Choose a folder to confirm."))
            }
            Label {
                Text(model.language.category(draft.selected))
            } icon: {
                Image(systemName: "tag").foregroundStyle(.tint)
            }.font(.title3.weight(.semibold))
            Text(model.language.reason(draft.selected)).foregroundStyle(.secondary)
            if draft.assessment.choices.count > 1 {
                Menu("Other matches") {
                    ForEach(draft.assessment.choices, id: \.self) { choice in
                        Button { draft.manual = choice.folder } label: {
                            Text(verbatim: model.language.category(choice) + " → " + choice.folder)
                        }
                    }
                }
            }
        }
    }

    private func warning(_ message: String, icon: String = "exclamationmark.triangle") -> some View {
        Label {
            Text(message).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icon).foregroundStyle(.orange)
        }
        .font(.callout.weight(.medium))
    }

    private func field(_ title: LocalizedStringKey, prompt: LocalizedStringKey, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            TextField(title, text: value, prompt: Text(prompt), axis: .vertical)
                .labelsHidden()
                .accessibilityLabel(Text(title))
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
                .controlSize(.large)
        }
    }

    @ViewBuilder private var edits: some View {
        if let quickNameFocus {
            Text("Filename").font(.headline)
            TextField("Filename", text: $draft.quickName)
                .focused(quickNameFocus)
                .textFieldStyle(.roundedBorder).controlSize(.large)
                .accessibilityLabel("Filename")
                .accessibilityHint("The destination shows the full name with the original extension.")
                .onSubmit { confirm() }
        } else {
            field("Filename", prompt: "Filename", value: $draft.name)
        }
        HStack {
            Text(draft.manual == nil ? "Automatic folder" : "Manual folder").font(.callout).foregroundStyle(.secondary)
            Spacer()
            Menu {
                Button("Central folder") { draft.manual = "" }
                if !draft.folder.isEmpty {
                    let parent = (draft.folder as NSString).deletingLastPathComponent
                    if !parent.isEmpty && !draft.folders.contains(parent) { Button(parent) { draft.manual = parent } }
                }
                ForEach(draft.folders, id: \.self) { path in Button(path) { draft.manual = path } }
            } label: { Label("Choose subfolder", systemImage: "folder") }
                .labelStyle(.iconOnly).fixedSize().help("Choose subfolder")
            if draft.manual != nil {
                Button("Use automatic") { draft.manual = nil }.buttonStyle(.link)
            }
        }
        field("Subfolder", prompt: "Central folder", value: $draft.folder)
            .onChange(of: draft.checkID, initial: true) {
                guard !unavailable else { return }
                draft.scheduleCheck { [model, draft, item] id in
                    let name = draft.name
                    if model.analysing && draft.checking {
                        // An unrelated scan can occupy the file worker. This pass only uses saved evidence.
                        let proposal = await Task.detached(priority: .userInitiated) { [rules = model.library.rules] in
                            item.recommendations(name: name, rules: rules)
                        }.value
                        guard !Task.isCancelled else { return }
                        draft.apply(proposal, id: id, provisional: true)
                    }
                    let result = await model.preview { [manual = draft.manual, edits = model.edits] in
                        $0.assess(item, name: name, manual: manual, edits: edits)
                    }
                    guard let result, !Task.isCancelled else { return }
                    draft.apply(result, id: id)
                    let folder = draft.folder
                    let options = await model.preview { w in
                        let children = folder.isEmpty ? [] : w.subfolders(in: folder).map { folder + "/" + $0 }
                        return children + w.subfolders(in: "")
                    }
                    if !Task.isCancelled { draft.folders = options ?? [] }
                }
            }
        if !draft.checking, let issue = draft.assessment.issue {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    warning(model.language.message(issue.message))
                    if !issue.requiresEdit {
                        Spacer(minLength: 0)
                        Button("Check again", systemImage: "arrow.clockwise") { draft.invalidate() }
                            .labelStyle(.iconOnly).help("Check again")
                    }
                }
                if let name = issue.suggestedName {
                    Button("Use “\(name)”") { draft.name = name }
                        .help("Change the proposed filename. The file stays in place until you approve.")
                }
            }
        }
        if let root = model.library.central {
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Label("Destination", systemImage: "folder").font(.headline)
                Text(verbatim: root.url.lastPathComponent + "/" + draft.relative)
                    .textSelection(.enabled)
                if draft.checking && model.analysing && !unavailable {
                    Text("Checking destinations…").font(.callout).foregroundStyle(.secondary)
                }
                if !quick { MovePaths(source: item.url, destination: root.url.path + "/" + draft.relative) }
            }
        }
    }

    private func confirm() {
        guard !unavailable, draft.canApprove, !model.busy, model.confirmation == nil,
              (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() != true else { return }
        let path = draft.relative, edits = model.edits
        model.approve { try $0.propose(item, relative: path, edits: edits) }
    }

    private var actions: some View {
        HStack {
            Button("Reject") { model.run { w in try w.reject(item.id); return "Original left in place" } }
                .help("Leave this file in its current folder.")
            Spacer()
            if item.version != nil {
                if let later {
                    Button("Keep original") { draft.name = item.url.lastPathComponent }
                        .help("Restore the original filename without moving the file.")
                    Button("Later", action: later).keyboardShortcut(.cancelAction)
                }
                Button(quick ? "Confirm" : "Approve", systemImage: "checkmark", action: confirm)
                .buttonStyle(.borderedProminent)
                .disabled(unavailable || !draft.canApprove)
            } else if item.availability != .local {
                Button("Download and analyse") {
                    model.run { w in try w.download(item); return "Ready in Review" }
                }.buttonStyle(.borderedProminent).disabled(sourceOffline)
            } else {
                Button("Retry") { model.run { w in try w.add(item.url); return "Rechecked" } }
                    .disabled(sourceOffline)
            }
        }
        .controlSize(quick ? .regular : .large)
        .padding(quick ? 12 : 16)
    }

}

struct MovePaths: View {
    let source: URL
    let destination: String

    var body: some View {
        DisclosureGroup("Full paths") {
            VStack(alignment: .leading, spacing: 6) {
                Label(source.path, systemImage: "doc")
                Label(destination, systemImage: "arrow.right")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
            .padding(.top, 4)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

extension Review {
    var summary: String { url.deletingLastPathComponent().lastPathComponent + "  ·  " + metadata }
    var metadata: String {
        var parts = [url.pathExtension.uppercased()]
        if let size = version?.stamp.size {
            parts.append(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
        }
        return parts.joined(separator: "  ·  ")
    }

}

struct DocumentPreview: View {
    let item: Review
    @StateObject private var preview = Preview()

    private final class Preview: ObservableObject {
        enum Content { case loading, pdf(PDFView), image(NSImage), text(String), unavailable }
        @Published var content = Content.loading
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.url.lastPathComponent).font(.headline).lineLimit(2).truncationMode(.middle)
                    ViewThatFits(in: .horizontal) {
                        Text(item.summary)
                            .fixedSize()
                        Text(item.metadata)
                    }
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .textSelection(.enabled)
                .help(item.url.path)
                Spacer(minLength: 0)
                if case .pdf(let pdf) = preview.content {
                    HStack(spacing: 12) {
                        Button("Zoom out", systemImage: "minus.magnifyingglass") { pdf.zoomOut(nil) }
                            .keyboardShortcut("-")
                            .labelStyle(.iconOnly).help("Zoom out")
                        Button("Fit") { pdf.autoScales = true }
                            .keyboardShortcut("0").help(pdf.displayMode == .singlePage ? "Fit page" : "Fit width")
                        Button("Zoom in", systemImage: "plus.magnifyingglass") { pdf.zoomIn(nil) }
                            .keyboardShortcut("+")
                            .labelStyle(.iconOnly).help("Zoom in")
                    }.buttonStyle(.borderless).fixedSize()
                }
            }
            .padding(.horizontal, 15).padding(.vertical, 10)
            Divider()
            Group {
                if item.availability != .local {
                    ContentUnavailableView("Preview after download", systemImage: "icloud.and.arrow.down")
                } else {
                    switch preview.content {
                    case .loading: ProgressView("Loading preview…")
                    case .pdf(let pdf): PDFPreview(view: pdf)
                    case .image(let image): Image(nsImage: image).resizable().scaledToFit().padding()
                    case .text(let text):
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                Label("Extracted text · Includes original images and cropped areas", systemImage: "text.viewfinder")
                                    .font(.callout).foregroundStyle(.secondary)
                                Divider()
                                Text(text).textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(22)
                        }
                        .background(Color(nsColor: .textBackgroundColor))
                    case .unavailable: ContentUnavailableView("No preview", systemImage: "doc")
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .underPageBackgroundColor))
        }
        .frame(minWidth: 200, maxWidth: .infinity, maxHeight: .infinity)
        .task { await load() }
    }

    @MainActor private func load() async {
        guard let version = item.version else { preview.content = .unavailable; return }
        let ext = item.url.pathExtension.lowercased()
        if ext == "docx" || ext == "pptx" {
            let contents = await Task.detached {
                try? String(Reader.read(version.contents(), ext: ext).text.prefix(30_000))
            }.value
            if let contents, !contents.isEmpty, !Task.isCancelled {
                preview.content = .text(contents)
                return
            }
        } else if let data = await Task.detached(operation: { try? version.contents() }).value, !Task.isCancelled {
            if ext == "pdf", let document = PDFDocument(data: data), !document.isLocked, document.pageCount > 0 {
                let view = PDFView()
                view.backgroundColor = .underPageBackgroundColor
                view.pageBreakMargins = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
                if document.pageCount == 1 { view.displayMode = .singlePage }
                view.autoScales = true
                view.document = document
                preview.content = .pdf(view)
                return
            } else if ext != "pdf", let image = NSImage(data: data) {
                preview.content = .image(image)
                return
            }
        }
        if !Task.isCancelled { preview.content = .unavailable }
    }
}

private struct PDFPreview: NSViewRepresentable {
    let view: PDFView
    func makeNSView(context: Context) -> PDFView { view }
    func updateNSView(_ view: PDFView, context: Context) {}
}
