import Foundation

public enum TemplateError: Error, Equatable {
    case notARegularFile(String)
    case unreadable(String)
    case emptyName
    case notFound

    public var message: String {
        switch self {
        case .notARegularFile(let n): return "“\(n)” is a folder or package. Choose a single file to use as a template."
        case .unreadable(let n): return "Couldn’t read “\(n)”."
        case .emptyName: return "Template names can’t be empty."
        case .notFound: return "That template no longer exists."
        }
    }
}

/// Keeps private copies of user templates under Application Support so moving
/// or deleting the original doesn't break them.
public final class TemplateStore {
    public let directory: URL
    public private(set) var templates: [CustomTemplate] = []
    private var indexURL: URL { directory.appendingPathComponent("templates.json") }

    public static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Quick Create/Templates", isDirectory: true)
    }

    public init(directory: URL = TemplateStore.defaultDirectory) {
        self.directory = directory
        load()
    }

    public func storedURL(for t: CustomTemplate) -> URL {
        directory.appendingPathComponent(t.storedFileName)
    }

    public func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder.iso.decode([CustomTemplate].self, from: data) else {
            templates = []
            return
        }
        templates = list
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder.iso.encode(templates)
        try data.write(to: indexURL, options: .atomic)
    }

    @discardableResult
    public func add(from source: URL, name: String? = nil) throws -> CustomTemplate {
        let fileName = source.lastPathComponent
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: source.path, isDirectory: &isDir) else { throw TemplateError.unreadable(fileName) }
        if isDir.boolValue { throw TemplateError.notARegularFile(fileName) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let id = UUID()
        let ext = source.pathExtension
        let stored = ext.isEmpty ? id.uuidString : "\(id.uuidString).\(ext)"
        let dest = directory.appendingPathComponent(stored)
        do {
            // Read the bytes and write our own copy (no clone/link back to the original).
            let data = try Data(contentsOf: source, options: .mappedIfSafe)
            try data.write(to: dest, options: .withoutOverwriting)
        } catch {
            throw TemplateError.unreadable(fileName)
        }
        let displayName = (name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? (ext.isEmpty ? fileName : String(fileName.dropLast(ext.count + 1)))
        let t = CustomTemplate(id: id, name: displayName, fileExtension: ext, storedFileName: stored,
                               originalFileName: fileName, dateAdded: Date())
        templates.append(t)
        do { try save() } catch {
            templates.removeLast()
            try? FileManager.default.removeItem(at: dest)
            throw error
        }
        return t
    }

    public func rename(_ id: UUID, to newName: String) throws {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TemplateError.emptyName }
        guard let i = templates.firstIndex(where: { $0.id == id }) else { throw TemplateError.notFound }
        templates[i].name = trimmed
        try save()
    }

    public func remove(_ id: UUID) throws {
        guard let i = templates.firstIndex(where: { $0.id == id }) else { throw TemplateError.notFound }
        let t = templates.remove(at: i)
        try? FileManager.default.removeItem(at: storedURL(for: t))
        try save()
    }
}

extension JSONEncoder {
    static var iso: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
}

extension JSONDecoder {
    static var iso: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
