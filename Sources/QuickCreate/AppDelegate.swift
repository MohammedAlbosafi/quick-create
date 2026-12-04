import AppKit
import QuickCreateCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let app = AppModel.shared
    let finder = FinderBridge()
    let hotKeys = HotKeyManager()
    private var statusItem: NSStatusItem!
    private var openItem: NSMenuItem!
    private var panelController: CreatePanelController!
    private var settingsWindow: NSWindow?
    private var finderObserver: NSObjectProtocol?

    private var desktopURL: URL {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panelController = CreatePanelController(app: app, finder: finder)
        panelController.openSettings = { [weak self] in self?.showSettings() }
        setUpStatusItem()

        hotKeys.onPress = { [weak self] in
            Diagnostics.log("hotkey pressed")
            self?.invoke()
        }
        app.onShortcutChanged = { [weak self] in self?.applyShortcut(showAlertOnFailure: false) }
        applyShortcut(showAlertOnFailure: true)

        trackFinderFolder()
        // Ask for Finder automation access early (macOS shows its consent prompt once)
        // and seed the "last Finder folder" if we don't have one yet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.rememberFinderFolder()
        }
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: "Quick Create")
            button.image?.isTemplate = true
            button.toolTip = "Quick Create"
        }
        let menu = NSMenu()
        menu.delegate = self
        openItem = NSMenuItem(title: "New Item…", action: #selector(openFromMenu), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Quick Create", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
        statusItem.menu = menu
        updateMenuShortcut()
    }

    private func updateMenuShortcut() {
        guard let openItem else { return }
        if app.hotKeyError != nil {
            openItem.title = "New Item…  (shortcut unavailable)"
            openItem.keyEquivalent = ""
            openItem.keyEquivalentModifierMask = []
        } else {
            openItem.title = "New Item…"
            let s = app.shortcut
            openItem.keyEquivalent = s.keyLabel.count == 1 ? s.keyLabel.lowercased() : ""
            openItem.keyEquivalentModifierMask = s.flags
        }
    }

    @objc private func openFromMenu() {
        // Menu tracking doesn't change the frontmost app, so context capture works the same.
        invoke()
    }

    @objc private func openSettingsFromMenu() { showSettings() }

    // MARK: Hot key

    private func applyShortcut(showAlertOnFailure: Bool) {
        let s = app.shortcut
        let status = hotKeys.register(s)
        Diagnostics.log("register hotkey \(s.displayString): status=\(status)")
        if status == noErr {
            app.hotKeyError = nil
        } else {
            app.hotKeyError = "Couldn’t register \(s.displayString) (error \(status)). It may be reserved by macOS or another app. Choose a different shortcut."
            if showAlertOnFailure {
                let alert = NSAlert()
                alert.messageText = "Quick Create couldn’t register its shortcut"
                alert.informativeText = app.hotKeyError ?? ""
                alert.addButton(withTitle: "Open Settings")
                alert.addButton(withTitle: "Later")
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn { showSettings() }
            }
        }
        updateMenuShortcut()
    }

    // MARK: Invocation

    /// Captures where the user is *before* the panel appears, then shows it.
    func invoke() {
        if panelController.isVisible {
            panelController.focus()
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        let destination: ResolvedDestination
        if front?.bundleIdentifier == FinderBridge.bundleID {
            switch finder.snapshot() {
            case .success(let snap):
                Diagnostics.log("finder snapshot: insertion=\(snap.insertionLocation?.path ?? "nil") front=\(snap.frontWindowTarget?.path ?? "nil") name=\(snap.frontWindowName ?? "nil") windows=\(snap.windowCount)")
                destination = DestinationResolver.fromFinder(snap, desktop: desktopURL)
                if let url = destination.url, DestinationCheck.problem(for: url) == nil {
                    app.lastFinderFolder = url
                }
            case .failure(let error):
                var fallback = DestinationResolver.fromOtherApp(lastFinderFolder: app.lastFinderFolder)
                fallback.note = error.message
                if fallback.url == nil { destination = fallback } else {
                    destination = ResolvedDestination(url: fallback.url, source: .lastFinderFolder, note: error.message)
                }
            }
        } else {
            destination = DestinationResolver.fromOtherApp(lastFinderFolder: app.lastFinderFolder)
        }
        Diagnostics.log("invoke: front=\(front?.bundleIdentifier ?? "nil") -> source=\(destination.source.rawValue) url=\(destination.url?.path ?? "nil") note=\(destination.note ?? "")")
        panelController.show(destination: destination, previousApp: front)
    }

    // MARK: Finder tracking

    /// Remembers Finder's folder whenever the user leaves Finder, so invoking from
    /// another app can use the last folder they were looking at.
    private func trackFinderFolder() {
        finderObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let running = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  running.bundleIdentifier == FinderBridge.bundleID else { return }
            MainActor.assumeIsolated { self?.rememberFinderFolder() }
        }
    }

    private func rememberFinderFolder() {
        guard case .success(let snap) = finder.snapshot() else { return }
        let resolved = DestinationResolver.fromFinder(snap, desktop: desktopURL)
        if let url = resolved.url, DestinationCheck.problem(for: url) == nil {
            app.lastFinderFolder = url
        }
    }

    private func finderAccessDescription() -> String {
        switch finder.snapshot() {
        case .success: return "✓ Quick Create can read the folder shown in Finder."
        case .failure(let e): return e.message
        }
    }

    // MARK: Settings

    func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(app: app,
                                    onRecordingChanged: { [weak self] recording in
                                        guard let self else { return }
                                        if recording { self.hotKeys.unregister() } else { self.applyShortcut(showAlertOnFailure: false) }
                                    },
                                    finderAccessStatus: { [weak self] in self?.finderAccessDescription() ?? "" })
            let controller = NSHostingController(rootView: view)
            controller.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: controller)
            window.title = "Quick Create Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
