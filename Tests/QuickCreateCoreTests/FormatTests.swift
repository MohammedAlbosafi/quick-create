import Foundation
import PDFKit
import Testing
@testable import QuickCreateCore

@Suite("File format validity")
struct FormatTests {
    // MARK: Office Open XML

    /// Checks a package the way Office does at a structural level: the ZIP is intact,
    /// every XML part is well-formed, every content-type override points at a real part,
    /// and every relationship target resolves.
    func validatePackage(_ data: Data, main: String, mainContentType: String) throws -> [String] {
        let dir = TempDir()
        let url = dir.file("pkg.zip")
        try data.write(to: url)

        let test = run("/usr/bin/unzip", ["-t", url.path])
        #expect(test.status == 0, "unzip -t failed: \(test.output)")
        let entries = zipEntries(url)
        #expect(entries.first == "[Content_Types].xml")
        #expect(entries.contains("_rels/.rels"))
        #expect(entries.contains(main))

        for e in entries where e.hasSuffix(".xml") || e.hasSuffix(".rels") {
            let xml = zipEntry(url, e)
            #expect(throws: Never.self, "\(e) is not well-formed XML") { _ = try XMLDocument(data: xml) }
        }

        // Content types
        let ct = try XMLDocument(data: zipEntry(url, "[Content_Types].xml"))
        let overrides = try ct.nodes(forXPath: "//*[local-name()='Override']").compactMap { $0 as? XMLElement }
        var types: [String: String] = [:]
        for o in overrides {
            let part = o.attribute(forName: "PartName")!.stringValue!
            types[part] = o.attribute(forName: "ContentType")!.stringValue!
            #expect(entries.contains(String(part.dropFirst())), "Override for missing part \(part)")
        }
        #expect(types["/" + main] == mainContentType)

        // Relationships resolve
        for relsPath in entries where relsPath.hasSuffix(".rels") {
            let doc = try XMLDocument(data: zipEntry(url, relsPath))
            let base: String = {
                // "word/_rels/document.xml.rels" → "word/"
                let comps = relsPath.components(separatedBy: "/")
                return comps.dropLast(2).joined(separator: "/")
            }()
            for case let rel as XMLElement in try doc.nodes(forXPath: "//*[local-name()='Relationship']") {
                if rel.attribute(forName: "TargetMode")?.stringValue == "External" { continue }
                let target = rel.attribute(forName: "Target")!.stringValue!
                let resolved = URL(fileURLWithPath: "/" + (base.isEmpty ? "" : base + "/") + target)
                    .standardizedFileURL.path.dropFirst()
                #expect(entries.contains(String(resolved)), "\(relsPath) → \(target) does not exist")
            }
        }
        return entries
    }

    @Test func docxStructure() throws {
        let data = OfficeDocuments.docx()
        let entries = try validatePackage(data, main: "word/document.xml",
                                          mainContentType: "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml")
        #expect(entries.contains("word/styles.xml"))
        #expect(entries.contains("word/settings.xml"))
        let dir = TempDir()
        let url = dir.file("a.docx")
        try data.write(to: url)
        let doc = try XMLDocument(data: zipEntry(url, "word/document.xml"))
        #expect(try doc.nodes(forXPath: "//*[local-name()='body']").count == 1)
        #expect(try doc.nodes(forXPath: "//*[local-name()='t']").isEmpty, "blank document has no text")
        let settings = try XMLDocument(data: zipEntry(url, "word/settings.xml"))
        let compat = try settings.nodes(forXPath: "//*[local-name()='compatSetting']").first as? XMLElement
        #expect(compat?.attribute(forName: "w:val")?.stringValue == "15", "opens without Compatibility Mode")
    }

    @Test func xlsxHasExactlyOneBlankSheet() throws {
        let data = OfficeDocuments.xlsx()
        _ = try validatePackage(data, main: "xl/workbook.xml",
                                mainContentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
        let dir = TempDir()
        let url = dir.file("a.xlsx")
        try data.write(to: url)
        let wb = try XMLDocument(data: zipEntry(url, "xl/workbook.xml"))
        #expect(try wb.nodes(forXPath: "//*[local-name()='sheet']").count == 1)
        let sheet = try XMLDocument(data: zipEntry(url, "xl/worksheets/sheet1.xml"))
        #expect(try sheet.nodes(forXPath: "//*[local-name()='c']").isEmpty, "sheet has no cells")
    }

    @Test func pptxHasExactlyOneBlankSlide() throws {
        let data = OfficeDocuments.pptx()
        let entries = try validatePackage(data, main: "ppt/presentation.xml",
                                          mainContentType: "application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml")
        #expect(entries.filter { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }.count == 1)
        for part in ["ppt/slideMasters/slideMaster1.xml", "ppt/slideLayouts/slideLayout1.xml", "ppt/theme/theme1.xml"] {
            #expect(entries.contains(part))
        }
        let dir = TempDir()
        let url = dir.file("a.pptx")
        try data.write(to: url)
        let pres = try XMLDocument(data: zipEntry(url, "ppt/presentation.xml"))
        #expect(try pres.nodes(forXPath: "//*[local-name()='sldId']").count == 1)
        let slide = try XMLDocument(data: zipEntry(url, "ppt/slides/slide1.xml"))
        #expect(try slide.nodes(forXPath: "//*[local-name()='sp']").isEmpty, "slide is blank")
        // Theme lists must each have at least 3 entries (schema requirement PowerPoint enforces).
        let theme = try XMLDocument(data: zipEntry(url, "ppt/theme/theme1.xml"))
        for list in ["fillStyleLst", "lnStyleLst", "effectStyleLst", "bgFillStyleLst"] {
            let n = try theme.nodes(forXPath: "//*[local-name()='\(list)']/*").count
            #expect(n >= 3, "\(list) has \(n) entries")
        }
    }

    @Test func crc32KnownValue() {
        #expect(CRC32.checksum(Data("123456789".utf8)) == 0xCBF43926)
    }

    // MARK: PDF

    @Test(arguments: [ContentGenerator.PaperSize.letter, .a4])
    func pdfParsesWithOneBlankPage(_ paper: ContentGenerator.PaperSize) throws {
        let data = ContentGenerator.blankPDF(paper: paper)
        #expect(data.starts(with: Data("%PDF-".utf8)))
        let doc = try #require(PDFDocument(data: data))
        #expect(doc.pageCount == 1)
        let page = try #require(doc.page(at: 0))
        let box = page.bounds(for: .mediaBox)
        if paper == .letter { #expect(box.width == 612 && box.height == 792) }
        else { #expect(abs(box.width - 595.28) < 1 && abs(box.height - 841.89) < 1) }
        #expect((page.string ?? "").isEmpty)
        // Also parse with Core Graphics' independent parser.
        let cg = try #require(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        #expect(cg.numberOfPages == 1)
    }

    // MARK: Notebook

    @Test func notebookConformsToNbformat45() throws {
        let data = ContentGenerator.notebook()
        let nb = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(nb.keys) == ["cells", "metadata", "nbformat", "nbformat_minor"])
        #expect(nb["nbformat"] as? Int == 4)
        #expect(nb["nbformat_minor"] as? Int == 5)
        let meta = try #require(nb["metadata"] as? [String: Any])
        let kernel = try #require(meta["kernelspec"] as? [String: Any])
        #expect(kernel["name"] as? String == "python3")
        #expect(kernel["language"] as? String == "python")
        #expect(kernel["display_name"] is String)
        #expect((meta["language_info"] as? [String: Any])?["name"] as? String == "python")

        let cells = try #require(nb["cells"] as? [[String: Any]])
        #expect(cells.count == 1)
        let cell = cells[0]
        #expect(Set(cell.keys) == ["cell_type", "execution_count", "id", "metadata", "outputs", "source"])
        #expect(cell["cell_type"] as? String == "code")
        #expect(cell["execution_count"] is NSNull)
        #expect((cell["outputs"] as? [Any])?.isEmpty == true)
        #expect((cell["source"] as? [Any])?.isEmpty == true)
        let id = try #require(cell["id"] as? String)
        #expect((1...64).contains(id.count))
        #expect(id.range(of: "^[a-zA-Z0-9-_]+$", options: .regularExpression) != nil)
    }

    @Test func notebookCellIDsAreUnique() throws {
        func id() throws -> String {
            let nb = try JSONSerialization.jsonObject(with: ContentGenerator.notebook()) as! [String: Any]
            return ((nb["cells"] as! [[String: Any]])[0]["id"] as! String)
        }
        #expect(try id() != id())
    }
}
