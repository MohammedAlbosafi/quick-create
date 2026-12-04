import Foundation
import Testing
@testable import QuickCreateCore

@Suite("Filename handling")
struct FileNamingTests {
    func ok(_ input: String, _ ext: String?, folder: Bool = false) -> String? {
        if case .success(let n) = FileNaming.resolve(input, fileExtension: ext, isFolder: folder) { return n }
        return nil
    }

    func issue(_ input: String, _ ext: String?, folder: Bool = false) -> NameIssue? {
        if case .failure(let i) = FileNaming.resolve(input, fileExtension: ext, isFolder: folder) { return i }
        return nil
    }

    @Test func appendsExtension() {
        #expect(ok("Meeting Notes", "docx") == "Meeting Notes.docx")
        #expect(ok("Budget", "xlsx") == "Budget.xlsx")
        #expect(ok("Analysis", "ipynb") == "Analysis.ipynb")
    }

    @Test func doesNotDuplicateTypedExtension() {
        #expect(ok("Report.docx", "docx") == "Report.docx")
        #expect(ok("Report.DOCX", "docx") == "Report.docx")
        #expect(ok("Report.DocX", "docx") == "Report.docx")
        #expect(ok("notes.md", "md") == "notes.md")
        #expect(ok("  Spaced Out  .pdf ", "pdf") == "Spaced Out.pdf")
    }

    @Test func conflictingExtensionIsReported() {
        #expect(issue("Budget.xlsx", "docx") == .conflictingExtension(typed: "xlsx", expected: "docx"))
        #expect(issue("Slides.pdf", "pptx") == .conflictingExtension(typed: "pdf", expected: "pptx"))
        #expect(issue("data.txt", "csv") == .conflictingExtension(typed: "txt", expected: "csv"))
        let message = NameIssue.conflictingExtension(typed: "xlsx", expected: "docx").message
        #expect(message.contains(".xlsx") && message.contains(".docx"))
    }

    @Test func dotsThatAreNotExtensionsAreKept() {
        #expect(ok("Version 1.2", "docx") == "Version 1.2.docx")
        #expect(ok("Dr. Smith notes", "txt") == "Dr. Smith notes.txt")
        #expect(ok("Plan.final", "md") == "Plan.final.md")
        #expect(ok("v2.0 Release", "pptx") == "v2.0 Release.pptx")
    }

    @Test func unicodeAndSpaces() {
        #expect(ok("Café résumé", "docx") == "Café résumé.docx")
        #expect(ok("会议记录", "md") == "会议记录.md")
        #expect(ok("ملاحظات الاجتماع", "txt") == "ملاحظات الاجتماع.txt")
        #expect(ok("Plan 🚀 2027", "pptx") == "Plan 🚀 2027.pptx")
        #expect(ok("  New   Folder  ", nil, folder: true) == "New   Folder")
    }

    @Test func rejectsUnsafeNames() {
        #expect(issue("", "docx") == .empty)
        #expect(issue("   ", "docx") == .empty)
        #expect(issue(".docx", "docx") == .leadingDot)
        #expect(issue("a/b", "txt") == .containsSlash)
        #expect(issue("../escape", "txt") == .containsSlash)
        #expect(issue("a:b", "txt") == .containsColon)
        #expect(issue("line\nbreak", "txt") == .controlCharacters)
        #expect(issue("tab\there", "txt") == .controlCharacters)
        #expect(issue("nul\u{0}", "txt") == .controlCharacters)
        #expect(issue(".", nil, folder: true) == .dotOnly)
        #expect(issue("..", nil, folder: true) == .dotOnly)
        #expect(issue(".hidden", "txt") == .leadingDot)
        #expect(issue(String(repeating: "a", count: 251), "docx") == .tooLong)
        #expect(ok(String(repeating: "a", count: 250), "docx") != nil)
        // 255-byte limit is in UTF-8 bytes, not characters.
        #expect(issue(String(repeating: "é", count: 126), "txt") == .tooLong)
    }

    @Test func foldersRejectPackageExtensionsOnly() {
        #expect(ok("Photos 2024", nil, folder: true) == "Photos 2024")
        #expect(ok("archive.v2", nil, folder: true) == "archive.v2")
        #expect(issue("Tool.app", nil, folder: true) == .conflictingExtension(typed: "app", expected: nil))
    }

    @Test func templatesWithoutExtension() {
        #expect(ok("Makefile copy", nil) == "Makefile copy")
    }

    @Test func nextAvailableNameStyle() {
        var taken: Set<String> = ["Meeting Notes.docx"]
        #expect(FileNaming.nextAvailableName(after: "Meeting Notes.docx", fileExtension: "docx") { taken.contains($0) }
                == "Meeting Notes 2.docx")
        taken.insert("Meeting Notes 2.docx")
        #expect(FileNaming.nextAvailableName(after: "Meeting Notes.docx", fileExtension: "docx") { taken.contains($0) }
                == "Meeting Notes 3.docx")
        // Continues an existing number instead of "Notes 2 2".
        #expect(FileNaming.nextAvailableName(after: "Notes 2.md", fileExtension: "md") { $0 == "Notes 3.md" }
                == "Notes 4.md")
        #expect(FileNaming.nextAvailableName(after: "Project", fileExtension: nil) { _ in false } == "Project 2")
        #expect(FileNaming.nextAvailableName(after: "v1.2.txt", fileExtension: "txt") { _ in false } == "v1.2 2.txt")
    }

    @Test func itemExistsIsCaseInsensitiveOnDefaultVolumes() throws {
        let dir = TempDir()
        FileManager.default.createFile(atPath: dir.file("Report.docx").path, contents: Data())
        #expect(FileNaming.itemExists(named: "Report.docx", in: dir.url))
        // APFS default (case-insensitive) — the same name in different case is taken too.
        #expect(FileNaming.itemExists(named: "report.DOCX", in: dir.url))
        // Dangling symlinks also count as taken.
        try FileManager.default.createSymbolicLink(atPath: dir.file("Link.txt").path, withDestinationPath: "/nonexistent/x")
        #expect(FileNaming.itemExists(named: "Link.txt", in: dir.url))
    }
}
