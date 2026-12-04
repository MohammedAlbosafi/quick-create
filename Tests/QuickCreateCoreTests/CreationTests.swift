import Foundation
import PDFKit
import Testing
@testable import QuickCreateCore

@Suite("Creating items")
struct CreationTests {
    let creator = ItemCreator(paper: .letter)

    @Test(arguments: BuiltInType.allCases)
    func createsEveryBuiltInType(_ type: BuiltInType) throws {
        let dir = TempDir()
        let name = try FileNaming.resolve("Test Item", fileExtension: type.fileExtension, isFolder: type == .folder).get()
        let url = try creator.create(.builtIn(type), finalName: name, in: dir.url)
        var isDir: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir))
        #expect(isDir.boolValue == (type == .folder))
        #expect(url.lastPathComponent == name)
    }

    @Test func emptyTextTypesAreEmpty() throws {
        let dir = TempDir()
        for type in [BuiltInType.plainText, .markdown, .csv] {
            let url = try creator.create(.builtIn(type), finalName: "Empty.\(type.fileExtension!)", in: dir.url)
            #expect(try Data(contentsOf: url).isEmpty)
        }
    }

    @Test func todoHasHeadingAndOneUncheckedItem() throws {
        let dir = TempDir()
        let url = try creator.create(.builtIn(.todo), finalName: "Groceries.md", in: dir.url)
        let text = try String(contentsOf: url, encoding: .utf8)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        #expect(lines.first == "# Groceries")
        #expect(lines.filter { $0.hasPrefix("- [ ]") }.count == 1)
        #expect(!text.contains("- [x]"))
    }

    @Test func folderCreation() throws {
        let dir = TempDir()
        let url = try creator.create(.builtIn(.folder), finalName: "New Project", in: dir.url)
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.path).isEmpty)
        #expect(throws: CreationError.alreadyExists("New Project")) {
            try creator.create(.builtIn(.folder), finalName: "New Project", in: dir.url)
        }
    }

    @Test func neverOverwritesExistingFile() throws {
        let dir = TempDir()
        let existing = dir.file("Notes.txt")
        try Data("keep me".utf8).write(to: existing)
        #expect(throws: CreationError.alreadyExists("Notes.txt")) {
            try creator.create(.builtIn(.plainText), finalName: "Notes.txt", in: dir.url)
        }
        #expect(try String(contentsOf: existing, encoding: .utf8) == "keep me")
    }

    @Test func raceBetweenCheckAndWriteIsDetected() throws {
        // The panel checked that "Report.docx" was free; then another process created it.
        let dir = TempDir()
        let final = try FileNaming.resolve("Report", fileExtension: "docx", isFolder: false).get()
        #expect(!FileNaming.itemExists(named: final, in: dir.url))
        try Data("other process".utf8).write(to: dir.file(final))
        #expect(throws: CreationError.alreadyExists(final)) {
            try creator.create(.builtIn(.word), finalName: final, in: dir.url)
        }
        #expect(try String(contentsOf: dir.file(final), encoding: .utf8) == "other process")
        let suggestion = FileNaming.nextAvailableName(after: final, fileExtension: "docx") {
            FileNaming.itemExists(named: $0, in: dir.url)
        }
        #expect(suggestion == "Report 2.docx")
        try creator.create(.builtIn(.word), finalName: suggestion, in: dir.url)
    }

    @Test func concurrentCreatorsNeverShareAName() async throws {
        let dir = TempDir()
        let creator = self.creator
        let url = dir.url
        let results = await withTaskGroup(of: Bool.self, returning: [Bool].self) { group in
            for _ in 0..<16 {
                group.addTask {
                    (try? creator.create(.builtIn(.plainText), finalName: "Race.txt", in: url)) != nil
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(results.filter { $0 }.count == 1)
    }

    @Test func caseInsensitiveCollisionIsDetected() throws {
        let dir = TempDir()
        try creator.create(.builtIn(.markdown), finalName: "Readme.md", in: dir.url)
        #expect(throws: CreationError.alreadyExists("README.md")) {
            try creator.create(.builtIn(.markdown), finalName: "README.md", in: dir.url)
        }
    }

    @Test func unicodeFileNamesRoundTrip() throws {
        let dir = TempDir()
        let url = try creator.create(.builtIn(.markdown), finalName: "Café 会议 🚀.md", in: dir.url)
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.url.path).count == 1)
    }
}

@Suite("Failure handling")
struct FailureTests {
    let creator = ItemCreator(paper: .letter)

    @Test func missingDestination() {
        let dir = TempDir()
        let gone = dir.file("Gone")
        #expect(DestinationCheck.problem(for: gone) == .missing)
        #expect(throws: CreationError.destination(.missing, gone)) {
            try creator.create(.builtIn(.plainText), finalName: "a.txt", in: gone)
        }
    }

    @Test func destinationIsAFile() throws {
        let dir = TempDir()
        let file = dir.file("file.txt")
        try Data().write(to: file)
        #expect(DestinationCheck.problem(for: file) == .notDirectory)
        #expect(throws: CreationError.destination(.notDirectory, file)) {
            try creator.create(.builtIn(.folder), finalName: "x", in: file)
        }
    }

    @Test func readOnlyDestinationLeavesNothingBehind() throws {
        let dir = TempDir()
        let locked = dir.file("Locked")
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        #expect(DestinationCheck.problem(for: locked) == .notWritable)
        #expect(throws: CreationError.destination(.notWritable, locked)) {
            try creator.create(.builtIn(.word), finalName: "a.docx", in: locked)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: locked.path).isEmpty)
    }

    @Test func readOnlyVolume() {
        // The sealed system volume is read-only.
        let p = DestinationCheck.problem(for: URL(fileURLWithPath: "/System/Library", isDirectory: true))
        #expect(p == .readOnly || p == .notWritable)
    }

    @Test func destinationDeletedAfterPanelOpened() throws {
        let dir = TempDir()
        let folder = dir.file("Temp")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        #expect(DestinationCheck.problem(for: folder) == nil)
        try FileManager.default.removeItem(at: folder)
        #expect(throws: CreationError.destination(.missing, folder)) {
            try creator.create(.builtIn(.markdown), finalName: "a.md", in: folder)
        }
    }

    @Test func errorMessagesAreHumanReadable() {
        let url = URL(fileURLWithPath: "/tmp/Some Folder")
        for p in [DestinationProblem.missing, .notDirectory, .readOnly, .notWritable, .permissionDenied] {
            let m = p.message(for: url)
            #expect(m.contains("Some Folder"))
            #expect(m.contains("Choose") || m.contains("choose"))
        }
        #expect(CreationError.alreadyExists("A.txt").message == "“A.txt” already exists.")
    }

    @Test func refusesPathTraversalNames() {
        let dir = TempDir()
        #expect(throws: CreationError.self) {
            try creator.create(.builtIn(.plainText), finalName: "../evil.txt", in: dir.url)
        }
        #expect(throws: CreationError.self) {
            try creator.create(.builtIn(.folder), finalName: "..", in: dir.url)
        }
    }
}
