import Foundation

/// Problems with the folder an item would be created in.
public enum DestinationProblem: Equatable, Sendable {
    case missing
    case notDirectory
    case readOnly
    case notWritable
    case permissionDenied

    public func message(for url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        switch self {
        case .missing: return "“\(name)” no longer exists. Choose another folder."
        case .notDirectory: return "“\(name)” isn’t a folder. Choose another folder."
        case .readOnly: return "“\(name)” is on a read-only volume. Choose another folder."
        case .notWritable: return "You don’t have permission to add items to “\(name)”. Choose another folder."
        case .permissionDenied: return "macOS blocked Quick Create from writing to “\(name)”. Choose the folder with the picker to grant access, or allow it in System Settings › Privacy & Security › Files and Folders."
        }
    }
}

public enum CreationError: Error, Equatable, Sendable {
    case destination(DestinationProblem, URL)
    case alreadyExists(String)
    case invalidName(NameIssue)
    case templateMissing(String)
    case io(String)

    public var message: String {
        switch self {
        case .destination(let p, let url): return p.message(for: url)
        case .alreadyExists(let n): return "“\(n)” already exists."
        case .invalidName(let issue): return issue.message
        case .templateMissing(let n): return "The saved copy of template “\(n)” is missing. Remove it in Settings and add it again."
        case .io(let m): return m
        }
    }
}

public enum DestinationCheck {
    /// Returns nil when `url` is an existing, writable directory.
    public static func problem(for url: URL) -> DestinationProblem? {
        var st = stat()
        guard stat(url.path, &st) == 0 else {
            return (errno == EACCES || errno == EPERM) ? .permissionDenied : .missing
        }
        guard (st.st_mode & S_IFMT) == S_IFDIR else { return .notDirectory }
        if access(url.path, W_OK) != 0 {
            return errno == EROFS ? .readOnly : .notWritable
        }
        if let ro = try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly, ro {
            return .readOnly
        }
        return nil
    }
}

/// Creates items without ever replacing an existing one: files are opened with
/// O_CREAT|O_EXCL and folders with mkdir, so a name taken by another process
/// between the check and the write is reported as `.alreadyExists`.
public struct ItemCreator {
    public var templateStore: TemplateStore?
    public var paper: ContentGenerator.PaperSize

    public init(templateStore: TemplateStore? = nil, paper: ContentGenerator.PaperSize = .current) {
        self.templateStore = templateStore
        self.paper = paper
    }

    @discardableResult
    public func create(_ item: CreatableItem, finalName: String, in directory: URL) throws -> URL {
        if finalName.isEmpty || finalName.contains("/") || finalName == "." || finalName == ".." {
            throw CreationError.invalidName(.containsSlash)
        }
        if let p = DestinationCheck.problem(for: directory) { throw CreationError.destination(p, directory) }
        let target = directory.appendingPathComponent(finalName, isDirectory: item.isFolder)

        switch item {
        case .builtIn(.folder):
            if mkdir(target.path, 0o777) != 0 { throw Self.map(errno: errno, name: finalName, directory: directory) }
        case .builtIn(let type):
            let base = FileNaming.split(finalName, fileExtension: type.fileExtension).base
            let data = ContentGenerator.data(for: type, title: base, paper: paper) ?? Data()
            try Self.writeExclusively(data, to: target, name: finalName, directory: directory)
        case .template(let t):
            guard let store = templateStore else { throw CreationError.templateMissing(t.name) }
            let source = store.storedURL(for: t)
            try Self.copyExclusively(from: source, to: target, name: finalName, directory: directory, templateName: t.name)
        }
        return target
    }

    static func openExclusive(_ target: URL, name: String, directory: URL) throws -> Int32 {
        let fd = open(target.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o666)
        if fd < 0 { throw map(errno: errno, name: name, directory: directory) }
        return fd
    }

    static func writeAll(_ fd: Int32, _ bytes: UnsafeRawBufferPointer) -> Bool {
        var offset = 0
        while offset < bytes.count {
            let n = write(fd, bytes.baseAddress! + offset, bytes.count - offset)
            if n < 0 { if errno == EINTR { continue }; return false }
            offset += n
        }
        return true
    }

    public static func writeExclusively(_ data: Data, to target: URL, name: String, directory: URL) throws {
        let fd = try openExclusive(target, name: name, directory: directory)
        let ok = data.isEmpty ? true : data.withUnsafeBytes { writeAll(fd, $0) }
        let err = errno
        close(fd)
        if !ok {
            unlink(target.path)
            throw CreationError.io("Couldn’t write “\(name)”: \(String(cString: strerror(err))).")
        }
    }

    public static func copyExclusively(from source: URL, to target: URL, name: String, directory: URL, templateName: String) throws {
        let src = open(source.path, O_RDONLY | O_CLOEXEC)
        guard src >= 0 else { throw CreationError.templateMissing(templateName) }
        defer { close(src) }
        let dst = try openExclusive(target, name: name, directory: directory)
        var buffer = [UInt8](repeating: 0, count: 256 * 1024)
        var failure: String?
        while true {
            let n = buffer.withUnsafeMutableBytes { read(src, $0.baseAddress!, $0.count) }
            if n == 0 { break }
            if n < 0 {
                if errno == EINTR { continue }
                failure = String(cString: strerror(errno)); break
            }
            let ok = buffer.withUnsafeBytes { writeAll(dst, UnsafeRawBufferPointer(rebasing: $0[0..<n])) }
            if !ok { failure = String(cString: strerror(errno)); break }
        }
        close(dst)
        if let failure {
            unlink(target.path)
            throw CreationError.io("Couldn’t copy template into “\(name)”: \(failure).")
        }
    }

    static func map(errno code: Int32, name: String, directory: URL) -> CreationError {
        switch code {
        case EEXIST: return .alreadyExists(name)
        case ENOENT, ENOTDIR: return .destination(.missing, directory)
        case EROFS: return .destination(.readOnly, directory)
        case EACCES: return .destination(.notWritable, directory)
        case EPERM: return .destination(.permissionDenied, directory)
        case ENAMETOOLONG: return .invalidName(.tooLong)
        case EILSEQ, EINVAL: return .io("“\(name)” isn’t a valid name on this volume.")
        case ENOSPC, EDQUOT: return .io("There isn’t enough space to create “\(name)”.")
        default: return .io("Couldn’t create “\(name)”: \(String(cString: strerror(code))).")
        }
    }
}
