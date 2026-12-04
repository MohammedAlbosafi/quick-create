import Foundation

/// The built-in kinds of item Quick Create can make.
public enum BuiltInType: String, CaseIterable, Codable, Sendable {
    case word, excel, powerpoint, pdf, plainText, markdown, csv, notebook, todo, folder

    public var displayName: String {
        switch self {
        case .word: return "Word Document"
        case .excel: return "Excel Workbook"
        case .powerpoint: return "PowerPoint Presentation"
        case .pdf: return "PDF Document"
        case .plainText: return "Plain Text"
        case .markdown: return "Markdown"
        case .csv: return "CSV Spreadsheet"
        case .notebook: return "Jupyter Notebook"
        case .todo: return "To-do List"
        case .folder: return "Folder"
        }
    }

    /// File extension without the leading dot; `nil` for folders.
    public var fileExtension: String? {
        switch self {
        case .word: return "docx"
        case .excel: return "xlsx"
        case .powerpoint: return "pptx"
        case .pdf: return "pdf"
        case .plainText: return "txt"
        case .markdown: return "md"
        case .csv: return "csv"
        case .notebook: return "ipynb"
        case .todo: return "md"
        case .folder: return nil
        }
    }
}

/// A user-supplied template whose bytes are kept in Quick Create's private store.
public struct CustomTemplate: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// Extension without the dot; empty when the original file had none.
    public var fileExtension: String
    public var storedFileName: String
    public var originalFileName: String
    public var dateAdded: Date

    public init(id: UUID, name: String, fileExtension: String, storedFileName: String, originalFileName: String, dateAdded: Date) {
        self.id = id
        self.name = name
        self.fileExtension = fileExtension
        self.storedFileName = storedFileName
        self.originalFileName = originalFileName
        self.dateAdded = dateAdded
    }
}

/// Anything that can be chosen in the creation panel.
public enum CreatableItem: Hashable, Identifiable, Sendable {
    case builtIn(BuiltInType)
    case template(CustomTemplate)

    public var id: String {
        switch self {
        case .builtIn(let t): return "builtin.\(t.rawValue)"
        case .template(let t): return "template.\(t.id.uuidString)"
        }
    }

    public var displayName: String {
        switch self {
        case .builtIn(let t): return t.displayName
        case .template(let t): return t.name
        }
    }

    /// Extension without the dot, or nil when the item gets none.
    public var fileExtension: String? {
        switch self {
        case .builtIn(let t): return t.fileExtension
        case .template(let t): return t.fileExtension.isEmpty ? nil : t.fileExtension
        }
    }

    public var isFolder: Bool {
        if case .builtIn(.folder) = self { return true }
        return false
    }

    public var isTemplate: Bool {
        if case .template = self { return true }
        return false
    }
}
