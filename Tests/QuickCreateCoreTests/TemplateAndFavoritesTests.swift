import Foundation
import Testing
@testable import QuickCreateCore

@Suite("Templates")
struct TemplateTests {
    @Test func privateCopySurvivesMovingOriginalAndCopiesBytesExactly() throws {
        let work = TempDir()
        let storeDir = work.file("Store")
        let original = work.file("Invoice Template.numbers.xlsx")
        var bytes = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
        bytes.append(contentsOf: [0, 0, 255])
        try bytes.write(to: original)

        let store = TemplateStore(directory: storeDir)
        let t = try store.add(from: original)
        #expect(t.fileExtension == "xlsx")
        #expect(t.name == "Invoice Template.numbers")

        // Move the original away — the template must still work.
        try FileManager.default.moveItem(at: original, to: work.file("moved.bin"))
        try FileManager.default.removeItem(at: work.file("moved.bin"))

        let dest = work.file("Out")
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let item = CreatableItem.template(t)
        let final = try FileNaming.resolve("March", fileExtension: item.fileExtension, isFolder: false).get()
        #expect(final == "March.xlsx")
        let url = try ItemCreator(templateStore: store).create(item, finalName: final, in: dest)
        #expect(try Data(contentsOf: url) == bytes)

        // A second copy is a fresh file, and collisions are refused.
        #expect(throws: CreationError.alreadyExists("March.xlsx")) {
            try ItemCreator(templateStore: store).create(item, finalName: final, in: dest)
        }
        try ItemCreator(templateStore: store).create(item, finalName: "April.xlsx", in: dest)
        #expect(try Data(contentsOf: dest.appendingPathComponent("April.xlsx")) == bytes)
    }

    @Test func persistsRenameAndRemove() throws {
        let work = TempDir()
        let storeDir = work.file("Store")
        let src = work.file("Letterhead.docx")
        try OfficeDocuments.docx().write(to: src)

        let store = TemplateStore(directory: storeDir)
        let t = try store.add(from: src)
        try store.rename(t.id, to: "  Company Letter  ")
        #expect(throws: TemplateError.emptyName) { try store.rename(t.id, to: "   ") }

        let reloaded = TemplateStore(directory: storeDir)
        #expect(reloaded.templates.count == 1)
        #expect(reloaded.templates[0].name == "Company Letter")
        #expect(FileManager.default.fileExists(atPath: reloaded.storedURL(for: reloaded.templates[0]).path))

        let stored = reloaded.storedURL(for: reloaded.templates[0])
        try reloaded.remove(t.id)
        #expect(reloaded.templates.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: stored.path))
        #expect(TemplateStore(directory: storeDir).templates.isEmpty)
    }

    @Test func templateWithoutExtension() throws {
        let work = TempDir()
        let src = work.file("Makefile")
        try Data("all:\n\techo hi\n".utf8).write(to: src)
        let store = TemplateStore(directory: work.file("Store"))
        let t = try store.add(from: src)
        let item = CreatableItem.template(t)
        #expect(item.fileExtension == nil)
        let final = try FileNaming.resolve("Makefile.local", fileExtension: item.fileExtension, isFolder: false).get()
        let url = try ItemCreator(templateStore: store).create(item, finalName: final, in: work.url)
        #expect(try Data(contentsOf: url) == Data(contentsOf: store.storedURL(for: t)))
    }

    @Test func rejectsFoldersAndMissingFiles() throws {
        let work = TempDir()
        let store = TemplateStore(directory: work.file("Store"))
        let folder = work.file("Folder")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(throws: TemplateError.notARegularFile("Folder")) { try store.add(from: folder) }
        #expect(throws: TemplateError.unreadable("nope.txt")) { try store.add(from: work.file("nope.txt")) }
        #expect(store.templates.isEmpty)
    }

    @Test func missingStoredCopyIsReported() throws {
        let work = TempDir()
        let src = work.file("a.txt")
        try Data("x".utf8).write(to: src)
        let store = TemplateStore(directory: work.file("Store"))
        let t = try store.add(from: src)
        try FileManager.default.removeItem(at: store.storedURL(for: t))
        #expect(throws: CreationError.templateMissing("a")) {
            try ItemCreator(templateStore: store).create(.template(t), finalName: "b.txt", in: work.url)
        }
        #expect(!FileManager.default.fileExists(atPath: work.file("b.txt").path), "no partial file left behind")
    }
}

@Suite("Favorites")
struct FavoritesTests {
    @Test func favoritesComeFirstAndPersist() throws {
        let suite = "QuickCreateTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let items = BuiltInType.allCases.map(CreatableItem.builtIn)
        let favs = FavoritesStore(defaults: defaults)
        favs.toggle(CreatableItem.builtIn(.notebook).id)
        favs.toggle(CreatableItem.builtIn(.pdf).id)
        let ordered = favs.ordered(items)
        #expect(ordered.prefix(2).map(\.id) == ["builtin.notebook", "builtin.pdf"])
        #expect(ordered.count == items.count)
        #expect(ordered.dropFirst(2).first?.id == "builtin.word")

        let reloaded = FavoritesStore(defaults: defaults)
        #expect(reloaded.isFavorite("builtin.notebook"))
        reloaded.toggle("builtin.notebook")
        #expect(!FavoritesStore(defaults: defaults).isFavorite("builtin.notebook"))
    }

    @Test func staleFavoriteIDsAreIgnored() throws {
        let suite = "QuickCreateTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let favs = FavoritesStore(defaults: defaults)
        favs.toggle("template.DELETED")
        let items = BuiltInType.allCases.map(CreatableItem.builtIn)
        #expect(favs.ordered(items).map(\.id) == items.map(\.id))
    }
}

@Suite("Destination resolution")
struct DestinationTests {
    let desktop = URL(fileURLWithPath: NSHomeDirectory() + "/Desktop", isDirectory: true)
    let docs = URL(fileURLWithPath: NSHomeDirectory() + "/Documents", isDirectory: true)

    @Test func frontFinderWindowWins() {
        let s = FinderSnapshot(insertionLocation: docs, frontWindowTarget: docs, frontWindowName: "Documents", windowCount: 2)
        #expect(DestinationResolver.fromFinder(s, desktop: desktop) == ResolvedDestination(url: docs, source: .finderWindow))
    }

    @Test func desktopFocusedWithWindowBehind() {
        let s = FinderSnapshot(insertionLocation: desktop, frontWindowTarget: docs, frontWindowName: "Documents", windowCount: 1)
        #expect(DestinationResolver.fromFinder(s, desktop: desktop) == ResolvedDestination(url: desktop, source: .desktop))
    }

    @Test func listViewSubfolderSelectionUsesWindowFolder() {
        let sub = docs.appendingPathComponent("Sub", isDirectory: true)
        let s = FinderSnapshot(insertionLocation: sub, frontWindowTarget: docs, frontWindowName: "Documents", windowCount: 1)
        #expect(DestinationResolver.fromFinder(s, desktop: desktop).url == docs)
    }

    @Test func recentsOrSearchNeedsPicker() {
        let s = FinderSnapshot(insertionLocation: nil, frontWindowTarget: nil, frontWindowName: "Recents", windowCount: 1)
        let r = DestinationResolver.fromFinder(s, desktop: desktop)
        #expect(r.url == nil)
        #expect(r.note?.contains("Recents") == true)
    }

    @Test func otherAppUsesLastValidFinderFolder() {
        let tmp = TempDir()
        #expect(DestinationResolver.fromOtherApp(lastFinderFolder: tmp.url) == ResolvedDestination(url: tmp.url, source: .lastFinderFolder))
        let none = DestinationResolver.fromOtherApp(lastFinderFolder: nil)
        #expect(none.url == nil && none.note != nil)
        let gone = DestinationResolver.fromOtherApp(lastFinderFolder: tmp.file("deleted"))
        #expect(gone.url == nil && gone.note?.contains("no longer") == true)
    }
}
