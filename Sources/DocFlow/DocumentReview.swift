import DocFlowCore
import PDFKit
import SwiftUI

final class Draft: ObservableObject {
    @Published var selected: Suggestion
    @Published var name: String
    @Published var folder: String
    @Published var destinationIssue: DestinationIssue?
    @Published var checking = true
    @Published var checkID = UUID()

    init(_ suggestion: Suggestion) {
        selected = suggestion
        name = suggestion.name
        folder = suggestion.folder
    }
}

struct ReviewInspector: View {
    let item: Review
    @ObservedObject var model: Model
    @ObservedObject var draft: Draft

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(item.version == nil ? "File details" : "Suggestion").font(.headline)
                Spacer()
                if item.version != nil && !draft.selected.uncertain {
                    Text(model.language.string(draft.selected.ruleFields == nil ? "Built-in" : "Your rule"))
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if item.version != nil {
                        suggestion
                        Divider()
                        edits
                    } else if item.availability != .local {
                        Label(model.language.string(item.availability == .online ? "Online only" : "Availability unknown"),
                              systemImage: "icloud").font(.headline)
                        Text("This may fetch a copy from your provider. You’ll still review the move separately.")
                    } else if let issue = item.issue {
                        warning(model.language.message(issue))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
            }
            Divider()
            actions
        }
    }

    @ViewBuilder private var suggestion: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(model.language.category(draft.selected), systemImage: "tag")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.tint)
            Text(model.language.reason(draft.selected)).foregroundStyle(.secondary)
            if !item.alternatives.isEmpty {
                Menu("Other matches") {
                    Picker("Other matches", selection: Binding(get: { draft.selected }, set: { choice in
                        if draft.name == draft.selected.name { draft.name = choice.name }
                        draft.selected = choice
                        draft.folder = choice.folder
                    })) {
                        ForEach([item.suggestion] + item.alternatives, id: \.self) { choice in
                            let source = model.language.string(choice.ruleFields == nil ? "Built-in" : "Your rule")
                            Text(model.language.category(choice) + " → " + choice.folder + "  ·  " + source).tag(choice)
                        }
                    }.labelsHidden().pickerStyle(.inline)
                }
            }
        }
        if let issue = item.issue { warning(model.language.message(issue)) }
        if item.duplicate {
            VStack(alignment: .leading, spacing: 5) {
                warning(model.language.string("Exact duplicate of a processed file"), icon: "doc.on.doc")
                Text("Reject leaves this copy in its current folder.").font(.callout).foregroundStyle(.secondary)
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
        field("Filename", prompt: "Filename", value: $draft.name)
        field("Subfolder", prompt: "Central folder", value: $draft.folder)
            .task(id: [draft.name, draft.folder, draft.checkID.uuidString]) {
                draft.checking = true
                draft.destinationIssue = nil
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                let issue = await model.preview { [item, name = draft.name, folder = draft.folder] in
                    $0.destinationIssue(item, name: name, folder: folder)
                }
                guard !Task.isCancelled else { return }
                draft.destinationIssue = issue
                draft.checking = false
            }
        if let issue = draft.destinationIssue {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    warning(model.language.message(issue.message))
                    if !issue.requiresEdit {
                        Spacer(minLength: 0)
                        Button("Check again", systemImage: "arrow.clockwise") { draft.checkID = UUID() }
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
                Text(verbatim: root.url.lastPathComponent + "/" + relative)
                    .textSelection(.enabled)
                MovePaths(source: item.url, destination: root.url.path + "/" + relative)
            }
        }
    }

    private var actions: some View {
        HStack {
            Button("Reject") { model.run { w in try w.reject(item.id); return "Original left in place" } }
                .help("Leave this file in its current folder.")
            Spacer()
            if item.version != nil {
                Button("Approve", systemImage: "checkmark") {
                    let path = relative
                    model.approve { try $0.propose(item, relative: path) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(draft.checking || draft.destinationIssue != nil || draft.name.isEmpty || draft.name.contains("/"))
            } else if item.availability != .local {
                Button("Download and analyse") {
                    model.run { w in try w.download(item); return "Ready in Review" }
                }.buttonStyle(.borderedProminent)
            } else {
                Button("Retry") { model.run { w in try w.add(item.url); return "Rechecked" } }
            }
        }
        .controlSize(.large)
        .padding(16)
    }

    private var relative: String { draft.folder.isEmpty ? draft.name : draft.folder + "/" + draft.name }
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
                        Text(item.url.deletingLastPathComponent().lastPathComponent + "  ·  " + metadata)
                            .fixedSize()
                        Text(metadata)
                    }
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .textSelection(.enabled)
                .help(item.url.path)
                Spacer(minLength: 0)
                if case .pdf(let pdf) = preview.content {
                    HStack(spacing: 12) {
                        Button("Zoom out", systemImage: "minus.magnifyingglass") { pdf.zoomOut(nil) }
                            .labelStyle(.iconOnly).help("Zoom out")
                        Button("Fit") { pdf.autoScales = true }.help("Fit page")
                        Button("Zoom in", systemImage: "plus.magnifyingglass") { pdf.zoomIn(nil) }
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

    private var metadata: String {
        var parts = [item.url.pathExtension.uppercased()]
        if let size = item.version?.stamp.size {
            parts.append(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
        }
        return parts.joined(separator: "  ·  ")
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
