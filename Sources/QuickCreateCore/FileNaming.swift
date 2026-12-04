import Foundation
import UniformTypeIdentifiers

/// Why a typed name cannot be used.
public enum NameIssue: Error, Equatable, Sendable {
    case empty
    case containsSlash
    case containsColon
    case controlCharacters
    case dotOnly
    case leadingDot
    case tooLong
    /// The user typed an extension that doesn't match the selected type.
    case conflictingExtension(typed: String, expected: String?)

    public var message: String {
        switch self {
        case .empty:
            return "Enter a name."
        case .containsSlash:
            return "Names can’t contain “/”."
        case .containsColon:
            return "Names can’t contain “:” (Finder shows it as “/”)."
        case .controlCharacters:
            return "Names can’t contain control characters or line breaks."
        case .dotOnly:
            return "“.” and “..” are reserved names."
        case .leadingDot:
            return "Names starting with “.” are hidden in Finder. Remove the leading dot."
        case .tooLong:
            return "That name is too long (the limit is 255 bytes)."
        case .conflictingExtension(let typed, let expected):
            if let expected {
                return "The name ends in “.\(typed)”, but this type is “.\(expected)”. Remove “.\(typed)” or pick a matching type."
            }
            return "Folders named “.\(typed)” would look like a file to Finder. Remove “.\(typed)”."
        }
    }
}

public enum FileNaming {
    /// Turns what the user typed into the final on-disk name for the item, or explains why it can't be used.
    ///
    /// - The selected extension is appended automatically; if it was already typed (any capitalization) it isn't doubled.
    /// - A different, recognized extension is reported as a conflict rather than producing e.g. `Budget.xlsx.docx`.
    public static func resolve(_ input: String, fileExtension: String?, isFolder: Bool) -> Result<String, NameIssue> {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .failure(.empty) }
        if trimmed.contains("/") { return .failure(.containsSlash) }
        if trimmed.contains(":") { return .failure(.containsColon) }
        if trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || $0.value == 0 }) {
            return .failure(.controlCharacters)
        }
        if trimmed == "." || trimmed == ".." { return .failure(.dotOnly) }
        if trimmed.hasPrefix(".") { return .failure(.leadingDot) }

        var final: String
        if let ext = fileExtension, !ext.isEmpty {
            var base = trimmed
            let suffix = "." + ext
            if let r = base.range(of: suffix, options: [.caseInsensitive, .anchored, .backwards]) {
                base = String(base[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                if base.isEmpty { return .failure(.empty) }
                if base.hasPrefix(".") { return .failure(.leadingDot) }
            } else if let typed = recognizedExtension(of: base), typed.lowercased() != ext.lowercased() {
                return .failure(.conflictingExtension(typed: typed, expected: ext))
            }
            final = base + suffix
        } else if isFolder {
            if let typed = recognizedExtension(of: trimmed),
               declaredTypes(forExtension: typed).contains(where: { $0.conforms(to: .package) }) {
                return .failure(.conflictingExtension(typed: typed, expected: nil))
            }
            final = trimmed
        } else {
            final = trimmed
        }
        if final.utf8.count > 255 { return .failure(.tooLong) }
        return .success(final)
    }

    /// Returns the trailing extension if it looks like a real, system-recognized file extension
    /// (e.g. "xlsx", "pdf"), and nil for things like "v1.2", "Dr. Smith" or "Notes.final".
    public static func recognizedExtension(of name: String) -> String? {
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty, ext.count <= 10,
              ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              ext.contains(where: { $0.isLetter }) else { return nil }
        let stem = String(name.dropLast(ext.count + 1))
        guard !stem.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        guard !declaredTypes(forExtension: ext).isEmpty else { return nil }
        return ext
    }

    /// System-declared (non-dynamic) types for an extension, including bundle/package types.
    static func declaredTypes(forExtension ext: String) -> [UTType] {
        UTType.types(tag: ext, tagClass: .filenameExtension, conformingTo: nil).filter { !$0.isDynamic }
    }

    /// Splits a final name into (base, ".ext") using the known extension of the selected item.
    public static func split(_ finalName: String, fileExtension: String?) -> (base: String, suffix: String) {
        if let ext = fileExtension, !ext.isEmpty, finalName.lowercased().hasSuffix("." + ext.lowercased()) {
            let base = String(finalName.dropLast(ext.count + 1))
            return (base, String(finalName.suffix(ext.count + 1)))
        }
        return (finalName, "")
    }

    /// The next free name in the style Finder uses: "Meeting Notes 2.docx", "Meeting Notes 3.docx", …
    /// `exists` decides whether a candidate is taken (so tests can inject it).
    public static func nextAvailableName(after finalName: String, fileExtension: String?, exists: (String) -> Bool) -> String {
        let (base, suffix) = split(finalName, fileExtension: fileExtension)
        var stem = base
        var number = 2
        // "Notes 2" → continue with "Notes 3" rather than "Notes 2 2".
        if let space = base.lastIndex(of: " "),
           let n = Int(base[base.index(after: space)...]), n >= 1, n < 100_000,
           base[base.index(after: space)...].allSatisfy(\.isASCII) {
            stem = String(base[..<space])
            number = n + 1
        }
        while true {
            let candidate = "\(stem) \(number)\(suffix)"
            if !exists(candidate) { return candidate }
            number += 1
        }
    }

    /// True if anything (file, folder, or even a dangling symlink) already has this name in `directory`.
    /// Uses lstat so it follows the volume's own case-sensitivity and doesn't follow symlinks.
    public static func itemExists(named name: String, in directory: URL) -> Bool {
        var st = stat()
        return lstat(directory.appendingPathComponent(name).path, &st) == 0
    }
}
