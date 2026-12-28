import AppKit
import CoreText
import Foundation

let fm = FileManager.default
let root = fm.temporaryDirectory.appending(path: "DocFlow-Samples-" + UUID().uuidString.prefix(8))
let inbox = root.appending(path: "Inbox")
let filed = root.appending(path: "Organised")
for dir in [inbox, filed] { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }

func sample(_ path: URL, _ title: String, _ details: String) throws {
    let data = NSMutableData()
    var rect = CGRect(x: 0, y: 0, width: 612, height: 792)
    let pdf = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &rect, nil)!
    pdf.beginPDFPage(nil)
    pdf.setFillColor(red: 0.1, green: 0.35, blue: 0.5, alpha: 1)
    pdf.fill(CGRect(x: 45, y: 705, width: 522, height: 6))
    for (text, y, size) in [("NORTHLYN   /   FICTIONAL SAMPLE", 740, 13), (title, 635, 33),
                            (details, 570, 18), ("For local testing only", 64, 12)] {
        pdf.textPosition = CGPoint(x: 45, y: y)
        let line = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: CGFloat(size))])
        CTLineDraw(CTLineCreateWithAttributedString(line), pdf)
    }
    pdf.endPDFPage()
    pdf.closePDF()
    try (data as Data).write(to: path, options: .withoutOverwriting)
}
try sample(inbox.appending(path: "comp4128-autumn26-lab10-student.pdf"), "COMP4128   Lab 10", "Create a database for a fictional bookshop.")
try sample(inbox.appending(path: "download.pdf"), "Invoice #3401", "Northlyn Print Studio    /    Stationery order")
let conflict = filed.appending(path: "Finance/Invoices/Invoice 3401.pdf")
try fm.createDirectory(at: conflict.deletingLastPathComponent(), withIntermediateDirectories: true)
try sample(conflict, "Already filed", "This file should never be overwritten.")
print(root.path)
