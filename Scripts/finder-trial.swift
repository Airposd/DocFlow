import AppKit
import CoreText

// Run from Terminal. Each method gets a separate copy of the same PDFs.
let fm = FileManager.default
let root = fm.temporaryDirectory.appending(path: "DocFlow-Trial-" + UUID().uuidString)
try fm.createDirectory(at: root, withIntermediateDirectories: false)
let methods = ["Finder", "DocFlow"]
let order = [(0, 0), (0, 1), (1, 1), (1, 0)]
let sets = [[5401, 5402, 5403], [6701, 6702, 6703]]
var expected = [String: Data]()

func inputName(_ index: Int, _ number: Int) -> String {
    let prefix = ["scan", "download", "copy"][index]
    return "\(prefix)-\(number)\(index == 0 ? "-paid" : "").pdf"
}

// Check every round so advance filing, extra copies or changes to an earlier result invalidate the time.
func matchesTrial() throws -> Bool {
    var count = 0
    for path in try fm.subpathsOfDirectory(atPath: root.path) {
        let file = root.appending(path: path)
        if file.lastPathComponent == ".DS_Store" { continue }
        let attributes = try fm.attributesOfItem(atPath: file.path)
        if attributes[.type] as? FileAttributeType == .typeDirectory { continue }
        guard let bytes = expected[path], attributes[.type] as? FileAttributeType == .typeRegular,
              attributes[.size] as? Int == bytes.count, try Data(contentsOf: file) == bytes else { return false }
        count += 1
    }
    return count == expected.count
}

func invoice(_ number: Int, paid: Bool) -> Data {
    let data = NSMutableData()
    var page = CGRect(x: 0, y: 0, width: 612, height: 792)
    let pdf = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &page, nil)!
    pdf.beginPDFPage(nil)
    for (text, y, size) in [("NORTHLYN / FICTIONAL SAMPLE", 725, 14), ("Invoice #\(number)", 618, 32),
                            (paid ? "Paid" : "Payment pending", 540, 22)] {
        pdf.textPosition = CGPoint(x: 42, y: y)
        let line = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: CGFloat(size))])
        CTLineDraw(CTLineCreateWithAttributedString(line), pdf)
    }
    pdf.endPDFPage()
    pdf.closePDF()
    return data as Data
}

for (index, numbers) in sets.enumerated() {
    for (i, number) in numbers.enumerated() {
        let data = invoice(number, paid: i == 0)
        for method in methods {
            let base = root.appending(path: method)
            let inbox = base.appending(path: "Inbox-\(index + 1)")
            try fm.createDirectory(at: inbox, withIntermediateDirectories: true)
            try fm.createDirectory(at: base.appending(path: "Organised/Finance/Invoices"), withIntermediateDirectories: true)
            let name = inputName(i, number)
            try data.write(to: inbox.appending(path: name), options: .withoutOverwriting)
            expected["\(method)/Inbox-\(index + 1)/\(name)"] = data
        }
    }
}

print("Trial folder\n\(root.path)")
print("Use an empty DocFlow setup. Connect only its own Organised folder and both of its inboxes. Wait to scan.")
print("For each round, review all three names and file them in the corresponding Organised/Finance/Invoices.")
print("Use Invoice 5401 (Paid).pdf for the first paid invoice and Invoice 5402.pdf for an unpaid one.")
print("Apply the same pattern to both sets. Start from the folder list and include scanning and edits.")
var totals = [0.0, 0.0]
for (index, method) in order {
    let base = methods[method]
    print("\n\(base) · Inbox-\(index + 1) · Press Return to start.")
    guard readLine() != nil else { exit(0) }
    guard try matchesTrial() else {
        print("The trial files changed before the round began. Start a new trial.")
        exit(1)
    }
    for (i, number) in sets[index].enumerated() {
        let original = "\(base)/Inbox-\(index + 1)/\(inputName(i, number))"
        let name = "Invoice \(number)\(i == 0 ? " (Paid)" : "").pdf"
        expected["\(base)/Organised/Finance/Invoices/\(name)"] = expected.removeValue(forKey: original)
    }
    let start = ProcessInfo.processInfo.systemUptime
    repeat {
        print("Press Return when finished. The clock runs until all paths and contents match.")
        guard readLine() != nil else { exit(0) }
        if try matchesTrial() { break }
        print("Check the inboxes, names, file contents and extra copies in the trial folder.")
    } while true
    let time = ProcessInfo.processInfo.systemUptime - start
    totals[method] += time
    print(String(format: "Verified in %.2f seconds.", time))
}
print(String(format: "Finder %.2f s, DocFlow %.2f s. Time saved %.1f%%.",
             totals[0], totals[1], 100 * (totals[0] - totals[1]) / totals[0]))
print("Disconnect both test folders and the destination in DocFlow. The trial folder is yours to remove.")
