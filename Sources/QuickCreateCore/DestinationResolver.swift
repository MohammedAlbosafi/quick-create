import Foundation

/// What Finder reported at the moment the shortcut was pressed.
public struct FinderSnapshot: Equatable, Sendable {
    /// Finder's `insertion location` (where File › New Folder would go). Nil when Finder
    /// can't name one — e.g. a Recents or Search window is in front.
    public var insertionLocation: URL?
    /// Target folder of the front Finder window (its selected tab); nil for non-folder views.
    public var frontWindowTarget: URL?
    public var frontWindowName: String?
    public var windowCount: Int

    public init(insertionLocation: URL?, frontWindowTarget: URL?, frontWindowName: String?, windowCount: Int) {
        self.insertionLocation = insertionLocation
        self.frontWindowTarget = frontWindowTarget
        self.frontWindowName = frontWindowName
        self.windowCount = windowCount
    }
}

public enum DestinationSource: String, Equatable, Sendable {
    case finderWindow, desktop, lastFinderFolder, chosen, none
}

public struct ResolvedDestination: Equatable, Sendable {
    public var url: URL?
    public var source: DestinationSource
    /// Explanation shown when no folder could be resolved automatically.
    public var note: String?

    public init(url: URL?, source: DestinationSource, note: String? = nil) {
        self.url = url
        self.source = source
        self.note = note
    }
}

public enum DestinationResolver {
    static func samePath(_ a: URL, _ b: URL) -> Bool {
        a.standardizedFileURL.resolvingSymlinksInPath().path == b.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Resolution when Finder (a window or the Desktop) was frontmost.
    public static func fromFinder(_ s: FinderSnapshot, desktop: URL) -> ResolvedDestination {
        guard let il = s.insertionLocation else {
            let what = s.frontWindowName.map { name in
                name.contains("“") || name.contains("\"") ? name : "“\(name)”"
            } ?? "The front Finder window"
            return ResolvedDestination(url: nil, source: .none,
                                       note: "\(what) isn’t a folder you can add items to. Choose a folder.")
        }
        // When the Desktop has focus, Finder's insertion location is the Desktop even if
        // a Finder window is open behind it.
        if samePath(il, desktop) {
            return ResolvedDestination(url: desktop, source: .desktop)
        }
        // Otherwise use the folder the front window (selected tab) is showing.
        if let target = s.frontWindowTarget {
            return ResolvedDestination(url: target, source: .finderWindow)
        }
        return ResolvedDestination(url: il, source: .finderWindow)
    }

    /// Resolution when another app was frontmost.
    public static func fromOtherApp(lastFinderFolder: URL?) -> ResolvedDestination {
        if let last = lastFinderFolder, DestinationCheck.problem(for: last) == nil {
            return ResolvedDestination(url: last, source: .lastFinderFolder)
        }
        return ResolvedDestination(url: nil, source: .none,
                                   note: lastFinderFolder == nil
                                       ? "No recent Finder folder is known yet. Choose a folder."
                                       : "The last Finder folder is no longer available. Choose a folder.")
    }
}
