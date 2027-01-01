import Foundation
import Testing
import UniformTypeIdentifiers
@testable import DocFlowCore

private struct Label {
    let kind: String
    let title: String
    let expected: String
    let filename: String
    let format: String
    let index: Int

    static func group(_ i: Int) -> [Label] {
        let number = i + 1, module = "COMP\(4100 + i)", invoice = 7800 + i
        let format = ["pdf", "docx", "pptx", "png", "scan", "pdf", "docx", "pptx",
                      "jpeg", "heic", "pdf", "png", "scan", "docx", "pptx"][i]
        let ext = format == "scan" ? "pdf" : format
        let lesson = i == 13 ? "Class notes" : "Lecture"
        let lab = i == 13 ? "Practical" : "Lab"
        let exam = i == 13 ? "Final assessment" : "Exam"
        let bill = i == 13 ? "Bill" : "Invoice"
        let cv = (i == 13 ? "Professional profile" : "Curriculum Vitae") + "   Sample \(number)"
        let other = ["Bus timetable", "Photo album", "Guest invitation", "Order delivered", "Lunch menu",
                     "Shopping list", "Weekly planner", "Travel itinerary", "Swim club", "Ticket 1034",
                     "How to request an invoice", "Boarding pass", "Library hours", "Field trip", "Meeting minutes"][i]
        let titles = ["\(module) \(lesson) \(number)", "\(module) \(lab) \(number)", "\(module) \(exam)",
                      "\(bill) #\(invoice)", cv, other]
        let kinds = ["University / Lectures", "University / Labs", "University / Exams",
                     "Finance / Invoices", "Career / CVs", "Unclassified"]
        let expected = ["University/\(module)/Lectures/\(module) – Lecture \(number)",
                        "University/\(module)/Labs/\(module) – Lab \(number)",
                        "University/\(module)/Exams/\(module) – Exam", "Finance/Invoices/Invoice \(invoice)", "Career/CVs/CV", ""]
        return (0..<6).map { j in
            let stem = i % 3 == 0 && j != 5 ? titles[j].replacingOccurrences(of: " ", with: "-") : "upload-\(i)-\(j)"
            return Label(kind: kinds[j], title: titles[j], expected: expected[j] + "." + ext,
                         filename: stem + "-sample\(i)." + ext, format: format, index: i)
        }
    }

    func make() throws -> Data {
        switch format {
        case "docx", "pptx": return try Fiction.office(title, slides: format == "pptx", pictures: index == 14 ? ["Sample 2401"] : [])
        case "scan": return Fiction.pdf("", scan: title)
        case "png", "jpeg", "heic": return try Fiction.picture(title, type: UTType(filenameExtension: format)!)
        default: return Fiction.pdf(title + "   Sample document")
        }
    }
}

private struct Score {
    var correct = [String: Int]()
    var wrong = 0, missed = 0, falseMatches = 0, unchanged = 0, manual = 0
    var timings = [String: [Double]]()
    var correctPaths = [String: Int]()

    mutating func record(_ sample: Label, item: Review, milliseconds: Double) {
        let first = item.suggestion
        let workload = ["png", "jpeg", "heic", "scan"].contains(sample.format) || sample.index == 14 ? "OCR" : "text"
        timings[sample.format + " " + workload, default: []].append(milliseconds)
        if sample.kind == "Unclassified" {
            if first.category != sample.kind { falseMatches += 1 }
            return
        }
        if first.category == sample.kind { correct[sample.kind, default: 0] += 1 }
        else if first.category == "Unclassified" { missed += 1 }
        else { wrong += 1 }
        if first.relative == sample.expected {
            unchanged += 1
            correctPaths[first.relative.lowercased(), default: 0] += 1
        }
        if !item.defaultSelected { manual += 1 }
    }

    func printResults(_ label: String) {
        print("METRIC \(label) correct \(correct.values.reduce(0, +))/50 | wrong \(wrong) | missed \(missed) | false positives \(falseMatches)/10 | unchanged \(unchanged)/50 | manual \(manual)/50")
        let unique = correctPaths.values.filter { $0 == 1 }.count
        print("METRIC \(label) unchanged without competing targets \(unique)/50")
        for key in correct.keys.sorted() { print("METRIC \(label) \(key) \(correct[key]!)/10") }
        for key in timings.keys.sorted() {
            let t = timings[key]!.sorted(), n = t.count
            let median = (t[(n - 1) / 2] + t[n / 2]) / 2
            let high = t[Int(ceil(Double(n) * 0.95)) - 1]
            print("METRIC \(label) \(key) n=\(n) median/p95 " + String(format: "%.1f/%.1f ms", median, high))
        }
    }
}

@Test func fictionalBenchmark() throws {
    let fixtures = try Sample()
    let baseline = try fixtures.workspace()
    let configured = try Workspace(database: fixtures.dir.appending(path: "custom.db"), scoped: false)
    let rules = [("Class notes", "University / Lectures", "University/Lectures"),
                 ("Practical", "University / Labs", "University/Labs"),
                 ("Final assessment", "University / Exams", "University/Exams"),
                 ("Bill #", "Finance / Invoices", "Finance/Invoices"),
                 ("Professional profile", "Career / CVs", "Career/CVs")]
    try configured.setRules(rules.map { Rule(category: $0.1, folder: $0.2, conditions: [.init(.text, $0.0)]) })
    let engines = [baseline, configured]
    for engine in engines { try engine.connect(fixtures.inbox, central: false) }
    var scores = [Score(), Score()]
    for i in 0..<15 {
        for label in Label.group(i) {
            try autoreleasepool {
                let url = fixtures.inbox.appending(path: label.filename)
                try label.make().write(to: url, options: .withoutOverwriting)
                for j in (i.isMultiple(of: 2) ? [0, 1] : [1, 0]) {
                    let start = DispatchTime.now().uptimeNanoseconds
                    try engines[j].add(url)
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
                    let item = try #require(engines[j].library.queue.last)
                    if i >= 5 { scores[j].record(label, item: item, milliseconds: elapsed) }
                }
            }
        }
    }
    for j in 0...1 {
        #expect(engines[j].library.queue.count == 90)
        #expect(Set(engines[j].library.queue.compactMap { $0.version?.hash }).count == 90)
        #expect(scores[j].timings.values.flatMap { $0 }.count == 60)
        #expect(try engines[j].moves.history().isEmpty)
        scores[j].printResults(j == 0 ? "Built-in" : "Configured")
    }
}

@Test func bulkScanAndUnchangedRescan() throws {
    let sample = try Sample(), w = try sample.workspace()
    let count = 600
    try sample.fm.removeItem(at: sample.source)
    // Pairs share bytes but have separate file identities. Each pair has a distinct invoice number.
    for i in 0..<(count / 2) {
        let bytes = Fiction.pdf("Fictional vendor   Invoice #\(9000 + i)")
        for copy in 0...1 {
            try bytes.write(to: sample.inbox.appending(path: "invoice-\(i)-\(copy).pdf"))
        }
    }
    try w.connect(sample.output, central: true)
    try w.connect(sample.inbox, central: false)
    let id = w.library.sources[0].id
    let start = DispatchTime.now().uptimeNanoseconds
    try w.scan(id)
    let first = DispatchTime.now().uptimeNanoseconds
    let original = w.library.queue
    try w.scan(id)
    let last = DispatchTime.now().uptimeNanoseconds
    let preview = w.previewBatch(original)
    let checked = DispatchTime.now().uptimeNanoseconds
    print("METRIC \(count) files, scan / unchanged rescan " +
          String(format: "%.1f / %.1f ms", Double(first - start) / 1e6, Double(last - first) / 1e6))
    print("METRIC batch conflict review " + String(format: "%.1f ms", Double(checked - last) / 1e6))
    #expect(preview.selected.isEmpty && preview.issues.count == count)
    // The filename indices differ from the real invoice numbers. Keep both originals for review.
    #expect(original.allSatisfy { $0.suggestion.name == $0.url.lastPathComponent && $0.issue != nil && preview.issues[$0.id] == $0.issue })
    // Give each identical pair a common edited path to exercise all 300 destination conflicts too.
    let edits = try Dictionary(uniqueKeysWithValues: original.map { item in
        (item.id, DraftEdit(name: try #require(item.version).hash + ".pdf", folder: "Invoices"))
    })
    let competing = w.previewBatch(original, edits: edits)
    #expect(competing.selected.isEmpty && competing.issues.count == count)
    #expect(competing.issues.values.allSatisfy { $0.contains("same destination") })
    #expect(original.count == count)
    #expect(original.allSatisfy { $0.duplicate && !$0.defaultSelected })
    #expect(Set(original.compactMap { $0.version?.hash }).count == count / 2)
    #expect(w.library.queue == original)
    #expect(try w.moves.history().isEmpty)
}

@Test func quickOrganiseStages() throws {
    let sample = try Sample(), w = try sample.workspace()
    try w.connect(sample.inbox, central: false)
    try w.connect(sample.output, central: true)
    var durations = [String: [Double]]()
    for n in 1...11 {
        let url = sample.inbox.appending(path: "download-\(n).pdf")
        try Fiction.pdf("COMP4128 Lecture \(n)").write(to: url)
        var start = DispatchTime.now().uptimeNanoseconds
        func measure(_ stage: String) {
            let now = DispatchTime.now().uptimeNanoseconds
            if n > 1 { durations[stage, default: []].append(Double(now - start) / 1e6) }
            start = now
        }
        let stamp = try FileStamp.inspect(url)
        measure("metadata")
        let loaded = try FileVersion.load(url, expected: stamp, retainingContents: true)
        measure("hash and read")
        let reading = try Reader.read(#require(loaded.contents), ext: "pdf")
        measure("PDF extraction")
        let suggestion = Classifier.matches(url, text: reading.text, rules: [])[0]
        measure("classification and naming")
        try w.poll()
        measure("first inventory")
        try w.poll()
        measure("stable inventory including analysis")
        let item = try #require(w.library.queue.first)
        #expect(item.suggestion == suggestion)
        let edit = "COMP4129 Lab \(n).pdf"
        measure("queue assertion")
        let result = w.assess(item, name: edit, manual: nil)
        measure("edit and validation")
        #expect(result.conflict)
        let folder = "University/COMP4129/Labs"
        let plan = try w.propose(item, relative: folder + "/" + edit)
        measure("prepare")
        let action = try w.perform(plan)
        measure("approved move and journal")
        try w.perform(w.undo(action.id))
        #expect(try FileVersion.read(url) == loaded.version)
    }
    for key in durations.keys.sorted() where key != "queue assertion" {
        let t = durations[key]!.sorted()
        print("METRIC quick \(key) n=10 median/max " + String(format: "%.3f / %.3f ms", (t[4]+t[5])/2, t[9]))
    }
}

@Test func heldOutNamingAudit() {
    // Freeze these labels before the naming pass. Each first choice includes its folder.
    let cases = [
        ("MATH3021_Lecture_14_copy7.pdf", "MATH3021 Lecture 14", "University/MATH3021/Lectures/MATH3021 – Lecture 14.pdf"),
        ("ECON3092-Lab-02-export36.pdf", "ECON3092 Lab 2", "University/ECON3092/Labs/ECON3092 – Lab 2.pdf"),
        ("Invoice-#00880-download2.pdf", "Invoice #00880", "Finance/Invoices/Invoice 00880.pdf"),
        ("HIST7001-Exam-file19.docx", "HIST7001 Exam", "University/HIST7001/Exams/HIST7001 – Exam.docx"),
        ("STAT1150_Lecture_7_annotated.pdf", "STAT1150 Lecture 7", "University/STAT1150/Lectures/STAT1150_Lecture_7_annotated.pdf"),
        ("BIOL2003-Lab-9-sample42.pdf", "BIOL2003 Lab 9\nSpecimen sample42", "University/BIOL2003/Labs/BIOL2003-Lab-9-sample42.pdf"),
        ("COMP4040-Lab-7-group12.pdf", "COMP4040 Lab 7", "University/COMP4040/Labs/COMP4040-Lab-7-group12.pdf"),
        ("CHEM8042-Lab-8-B.pdf", "CHEM8042 Lab 8", "University/CHEM8042/Labs/CHEM8042-Lab-8-B.pdf"),
        ("ECON5120-Lecture-2-v8.pptx", "ECON5120 Lecture 2", "University/ECON5120/Lectures/ECON5120 – Lecture 2 – v8.pptx"),
        ("Invoice-11500-PO7788.pdf", "Invoice 11500", "Finance/Invoices/Invoice-11500-PO7788.pdf"),
        ("Mira_Lin_CV_v2.docx", "Curriculum Vitae", "Career/CVs/Mira_Lin_CV_v2.docx"),
        ("Download.pdf", "COMP3120\nLecture 14\nDecision Trees", "University/COMP3120/Lectures/COMP3120 – Lecture 14 – Decision Trees.pdf"),
        ("invoice 0098 final.pdf", "Invoice #0098", "Finance/Invoices/invoice 0098 final.pdf"),
        ("文件.pdf", "COMP5139 实验7", "University/COMP5139/Labs/COMP5139 – Lab 7.pdf"),
        ("发票 - 运输 - 8921.pdf", "Invoice #8921", "Finance/Invoices/发票 - 运输 - 8921.pdf"),
        ("document.docx", "Professional notes on networking", "document.docx"),
        ("booklet.pdf", "When to ask for an invoice", "booklet.pdf"),
        ("download.pdf", "CHEM2031 Mock Exam 2025", "University/CHEM2031/Exams/CHEM2031 – Mock Exam 2025.pdf"),
        ("scan_050.pdf", "Invoice #00071", "Finance/Invoices/Invoice 00071.pdf"),
        ("INVOICE-4412-2025-11-21.pdf", "Invoice 4412", "Finance/Invoices/INVOICE-4412-2025-11-21.pdf")
    ]
    var correct = 0
    for (name, body, wanted) in cases {
        let got = Classifier.matches(URL(fileURLWithPath: "/Fiction/" + name), text: body, rules: [])[0].relative
        if got == wanted { correct += 1 }
        else { print("AUDIT mismatch", name, "=>", got) }
    }
    print("AUDIT exact", correct, "/", cases.count)
    #expect(correct >= 18)
}
