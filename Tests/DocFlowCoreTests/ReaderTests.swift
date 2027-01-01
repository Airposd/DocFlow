import Foundation
import Testing
import UniformTypeIdentifiers
@testable import DocFlowCore

@Test func readsMixedPDFAndScannedInvoice() throws {
    let doc = Fiction.pdf("Lecture 5 on relational databases", scan: "INVOICE 9124", footer: "2")
    let result = try Reader.read(doc, ext: "pdf")
    #expect(result.text.contains("databases"))
    #expect(result.text.uppercased().contains("INVOICE"))
    #expect(result.ocrCount == 1)
    let invoice = try Reader.read(Fiction.pdf("", scan: "Invoice #9124"), ext: "pdf")
    #expect(invoice.text.contains("9124"))
}

@Test func scannerFooterDoesNotHideAnInvoice() throws {
    let data = Fiction.pdf("", scan: "INVOICE 5732", footer: "Northlyn archive copy")
    let reading = try Reader.read(data, ext: "pdf")
    #expect(reading.text.contains("Northlyn archive copy"))
    #expect(reading.text.contains("5732"))
    #expect(reading.ocrCount == 1)
    let digital = try Reader.read(Fiction.pdf("Fictional invoice 5732"), ext: "pdf")
    #expect(digital.ocrCount == 0)
}

@Test func repeatedOfficeImagesKeepEveryOccurrenceWithOneRecognitionPerImage() throws {
    for slides in [false, true] {
        let sample = try Fiction.office("Fictional materials", slides: slides,
                                        pictures: ["INVOICE 5134", "LAB 6391", "INVOICE 5134"])
        let reading = try Reader.read(sample, ext: slides ? "pptx" : "docx")
        #expect(reading.text.components(separatedBy: "5134").count == 3)
        #expect(reading.text.contains("6391"))
        #expect(reading.ocrCount == 2)
        #expect(reading.warning == nil)
    }
}

@Test func standalonePictures() throws {
    for (type, ext) in [(UTType.png, "png"), (.jpeg, "jpeg"), (.heic, "heic"), (.heic, "heif")] {
        let result = try Reader.read(Fiction.picture("LECTURE 12", type: type), ext: ext)
        #expect(result.text.uppercased().contains("LECTURE"))
    }
}

@Test func bothOfficeTypesReadAllOriginalImages() throws {
    for slides in [false, true] {
        let sample = try Fiction.office(slides ? "Lecture about transactions" : "Curriculum Vitae",
                                        slides: slides, pictures: ["COMP4128", "EXAM 6391"])
        let result = try Reader.read(sample, ext: slides ? "pptx" : "docx")
        #expect(result.text.contains(slides ? "transactions" : "Vitae"))
        #expect(result.text.contains("4128"))
        #expect(result.text.contains("6391"))
        #expect(result.ocrCount == 2)
    }
}

@Test func handlesLockedBlankAndBrokenFiles() throws {
    #expect(throws: Error.self) { try Reader.read(Fiction.pdf("Confidential", locked: true), ext: "pdf") }
    #expect(throws: Error.self) { try Reader.read(Data("broken".utf8), ext: "docx") }
    #expect(try Reader.read(Fiction.pdf(""), ext: "pdf").warning != nil)
}

@Test func intakeSharesExactlyTheBytesThatWereHashed() throws {
    let f = try Sample()
    var bytes = Data(repeating: 17, count: 2 * 1024 * 1024 + 5)
    bytes[1024 * 1024] = 97
    try bytes.write(to: f.source)
    let stamp = try FileStamp.inspect(f.source)
    let intake = try FileVersion.load(f.source, expected: stamp, retainingContents: true)
    #expect(intake.contents == bytes)
    #expect(intake.version == (try FileVersion.read(f.source)))
    #expect(try intake.version.contents() == bytes)
    #expect(try FileVersion.load(f.source, expected: stamp, retainingContents: false).contents == nil)
    try bytes.write(to: f.source, options: .atomic)
    #expect(throws: Problem.self) { try FileVersion.load(f.source, expected: stamp, retainingContents: true) }
    #expect(throws: Problem.self) { try intake.version.contents() }
}

@Test func oversizedFilesCanBeHashedWithoutCapturingOrPreviewingContents() throws {
    let f = try Sample()
    let handle = try FileHandle(forWritingTo: f.source)
    try handle.truncate(atOffset: 100 * 1024 * 1024 + 1)
    try handle.close()
    let stamp = try FileStamp.inspect(f.source)
    let intake = try FileVersion.load(f.source, expected: stamp, retainingContents: true)
    #expect(intake.version.hash.count == 64)
    #expect(intake.contents == nil)
    #expect(throws: Problem.self) { try intake.version.contents() }
}

@Test func shortDigitalHeadingSkipsOCRButShortOverlayDoesNot() throws {
    for title in ["COMP4128 Lecture 5", "Invoice #3401", "COMP4129 Lab 4", "CV"] {
        let ordinary = try Reader.read(Fiction.pdf(title), ext: "pdf")
        #expect(ordinary.ocrCount == 0 && ordinary.text.contains(title))
    }
    let scan = try Reader.read(Fiction.pdf("", scan: "INVOICE 2234", footer: "Copy 1"), ext: "pdf")
    #expect(scan.ocrCount == 1 && scan.text.contains("2234"))
}
