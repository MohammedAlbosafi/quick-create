import AppKit
import QuickCreateCore

enum FinderQueryError: Error {
    case notPermitted
    case notRunning
    case failed(String)

    var message: String {
        switch self {
        case .notPermitted:
            return "Quick Create isn’t allowed to read Finder’s location. Allow it in System Settings › Privacy & Security › Automation, or choose a folder."
        case .notRunning:
            return "Finder isn’t running. Choose a folder."
        case .failed(let m):
            return "Couldn’t read Finder’s location (\(m)). Choose a folder."
        }
    }
}

/// Talks to Finder through Apple Events (AppleScript), the documented way to ask
/// Finder which folder a window shows. Requires the one-time Automation permission.
@MainActor
final class FinderBridge {
    nonisolated static let bundleID = "com.apple.finder"

    private lazy var snapshotScript: NSAppleScript? = {
        let source = """
        with timeout of 3 seconds
            tell application "Finder"
                set il to ""
                try
                    set il to POSIX path of (insertion location as alias)
                end try
                set n to count of Finder windows
                set t to ""
                set nm to ""
                if n > 0 then
                    try
                        set nm to name of front Finder window
                    end try
                    try
                        set t to POSIX path of (target of front Finder window as alias)
                    end try
                end if
                return {il, n, t, nm}
            end tell
        end timeout
        """
        let s = NSAppleScript(source: source)
        s?.compileAndReturnError(nil)
        return s
    }()

    var isFinderRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
    }

    func snapshot() -> Result<FinderSnapshot, FinderQueryError> {
        guard isFinderRunning else { return .failure(.notRunning) }
        guard let script = snapshotScript else { return .failure(.failed("script unavailable")) }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if let error {
            let code = (error[NSAppleScript.errorNumber] as? Int) ?? 0
            if code == -1743 { return .failure(.notPermitted) }
            if code == -600 { return .failure(.notRunning) }
            return .failure(.failed((error[NSAppleScript.errorMessage] as? String) ?? "error \(code)"))
        }
        guard result.numberOfItems >= 4 else { return .failure(.failed("unexpected reply")) }
        func url(_ s: String?) -> URL? {
            guard let s, !s.isEmpty else { return nil }
            return URL(fileURLWithPath: s, isDirectory: true)
        }
        let snap = FinderSnapshot(
            insertionLocation: url(result.atIndex(1)?.stringValue),
            frontWindowTarget: url(result.atIndex(3)?.stringValue),
            frontWindowName: result.atIndex(4)?.stringValue.flatMap { $0.isEmpty ? nil : $0 },
            windowCount: Int(result.atIndex(2)?.int32Value ?? 0))
        return .success(snap)
    }

    /// Reveals and selects `url` in Finder. Falls back to NSWorkspace if scripting fails.
    func reveal(_ url: URL, onDesktop: Bool) {
        let path = url.path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        // On the Desktop, selecting the icon is enough; elsewhere `reveal` brings the
        // folder's window forward (reusing the front window when it already shows it).
        let source = """
        with timeout of 5 seconds
            set theItem to (POSIX file "\(path)") as alias
            tell application "Finder"
                \(onDesktop ? "" : "reveal theItem")
                select theItem
                activate
            end tell
        end timeout
        """
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if error != nil {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }
}
