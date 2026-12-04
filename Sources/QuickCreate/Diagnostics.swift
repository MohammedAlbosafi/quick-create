import AppKit

/// Opt-in diagnostics used for verification and troubleshooting. Off by default.
/// Enable:  defaults write local.quickcreate.QuickCreate DiagnosticsEnabled -bool YES
/// Output:  ~/Library/Logs/Quick Create/diagnostics.log and panel-*.png snapshots.
enum Diagnostics {
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "DiagnosticsEnabled") }

    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Quick Create", isDirectory: true)
    }

    static func log(_ message: @autoclosure () -> String) {
        guard enabled else { return }
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message())\n"
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("diagnostics.log")
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    /// Renders the window's own content (no screen-recording permission needed).
    @MainActor
    static func snapshot(_ window: NSWindow, name: String) {
        guard enabled, let view = window.contentView else { return }
        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        view.cacheDisplay(in: bounds, to: rep)
        // Paint an opaque window-colored backdrop so the PNG is readable without the blur.
        let image = NSImage(size: bounds.size)
        image.lockFocus()
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        rep.draw(in: bounds)
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let out = NSBitmapImageRep(data: tiff),
              let png = out.representation(using: .png, properties: [:]) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? png.write(to: directory.appendingPathComponent("panel-\(name).png"))
    }
}
