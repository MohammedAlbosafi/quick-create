import AppKit
import QuickCreateCore
import SwiftUI

/// A floating, non-activating panel: it takes keyboard focus without making Quick
/// Create the active app, so Finder stays in front behind it.
final class CreatePanel: NSPanel {
    var onCancel: (() -> Void)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 480, height: 540),
                   styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        title = "Quick Create"
        setAccessibilityLabel("Quick Create")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

@MainActor
final class CreatePanelController: NSObject, NSWindowDelegate {
    let app: AppModel
    let finder: FinderBridge
    let model: CreateModel
    var openSettings: (() -> Void)?

    private let panel = CreatePanel()
    private var keyMonitor: Any?
    private var previousApp: NSRunningApplication?
    private var didActivateSelf = false
    private var isPicking = false

    init(app: AppModel, finder: FinderBridge) {
        self.app = app
        self.finder = finder
        self.model = CreateModel(app: app)
        super.init()

        let root = CreateView(model: model, app: app,
                              onCreate: { [weak self] in self?.create() },
                              onCancel: { [weak self] in self?.cancel() },
                              onChooseFolder: { [weak self] in self?.chooseFolder() },
                              onOpenSettings: { [weak self] in self?.showSettings() })
        // Fixed-size panel with frame-based layout. Letting NSHostingView drive the window size
        // through Auto Layout caused a constraint-update loop (AppKit raised an exception).
        let size = NSSize(width: 480, height: 600)
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.autoresizingMask = [.width, .height]
        hosting.frame = effect.bounds
        hosting.autoresizingMask = [.width, .height]
        effect.addSubview(hosting)
        panel.contentView = effect
        panel.setContentSize(size)
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.cancel() }
    }

    var isVisible: Bool { panel.isVisible }

    func show(destination: ResolvedDestination, previousApp: NSRunningApplication?) {
        self.previousApp = previousApp
        didActivateSelf = false
        ItemIcons.invalidate()
        model.reset(destination: destination)
        position()
        installKeyMonitor()
        panel.makeKeyAndOrderFront(nil)
        model.focusRequest += 1
        snapshotSoon("shown")
    }

    /// Diagnostics only: render the panel after SwiftUI has updated.
    private func snapshotSoon(_ name: String) {
        guard Diagnostics.enabled else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.panel.isVisible else { return }
            Diagnostics.log("panel[\(name)]: key=\(self.panel.isKeyWindow) name=\"\(self.model.name)\" selected=\(self.model.selectedItem?.id ?? "nil") dest=\(self.model.destination?.path ?? "nil") state=\(self.model.nameState) button=\"\(self.model.createButtonTitle)\" error=\(self.model.creationError ?? "")")
            Diagnostics.snapshot(self.panel, name: name)
        }
    }

    func focus() {
        panel.makeKeyAndOrderFront(nil)
        model.focusRequest += 1
    }

    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { panel.center(); return }
        let size = panel.frame.size
        let x = frame.midX - size.width / 2
        let y = frame.minY + frame.height * 0.62 - size.height / 2
        panel.setFrameOrigin(NSPoint(x: x, y: max(frame.minY, min(y, frame.maxY - size.height))))
    }

    // MARK: Keyboard

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    /// Returns true when the event was consumed.
    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === panel, panel.attachedSheet == nil, !isPicking else { return false }
        defer { snapshotSoon("key") }
        // Let input methods (e.g. Japanese, Chinese) finish composing before we act on Return/arrows.
        if let editor = panel.firstResponder as? NSTextView, editor.hasMarkedText() { return false }
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch Int(event.keyCode) {
        case 53: // Escape
            cancel(); return true
        case 36, 76: // Return, Enter
            guard mods.isEmpty else { return false }
            create(); return true
        case 125: // Down
            guard mods.isEmpty else { return false }
            model.move(by: 1); return true
        case 126: // Up
            guard mods.isEmpty else { return false }
            model.move(by: -1); return true
        default:
            break
        }
        if mods == .command, let chars = event.charactersIgnoringModifiers?.lowercased() {
            switch chars {
            case "d": if let item = model.selectedItem { app.toggleFavorite(item) }; return true
            case "o": chooseFolder(); return true
            case ",": showSettings(); return true
            case "w": cancel(); return true
            default: return false
            }
        }
        return false
    }

    // MARK: Actions

    func cancel() {
        Diagnostics.log("panel cancelled")
        close(reactivatePrevious: true)
    }

    private func close(reactivatePrevious: Bool) {
        removeKeyMonitor()
        panel.orderOut(nil)
        if reactivatePrevious, didActivateSelf, let previousApp, !previousApp.isTerminated {
            previousApp.activate()
        }
        didActivateSelf = false
    }

    private func showSettings() {
        close(reactivatePrevious: false)
        openSettings?()
    }

    func chooseFolder() {
        guard !isPicking else { return }
        isPicking = true
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.canCreateDirectories = true
        picker.allowsMultipleSelection = false
        picker.prompt = "Choose"
        picker.message = "Choose where to create the new item."
        if let d = model.destination, DestinationCheck.problem(for: d) == nil {
            picker.directoryURL = d
        } else if let last = app.lastFinderFolder {
            picker.directoryURL = last
        }
        didActivateSelf = true
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        picker.beginSheetModal(for: panel) { [weak self] response in
            guard let self else { return }
            self.isPicking = false
            if response == .OK, let url = picker.url {
                self.model.setChosenDestination(url)
            } else {
                self.model.focusRequest += 1
            }
            self.panel.makeKeyAndOrderFront(nil)
        }
    }

    func create() {
        guard let item = model.selectedItem else { NSSound.beep(); return }
        guard let dir = model.destination else { chooseFolder(); return }
        if model.destinationProblem != nil { NSSound.beep(); return }
        guard let finalName = model.nameToCreate else { NSSound.beep(); return }

        let creator = ItemCreator(templateStore: app.templateStore)
        do {
            let url = try creator.create(item, finalName: finalName, in: dir)
            Diagnostics.log("created: \(url.path)")
            app.lastUsedItemID = item.id
            if model.source != .desktop { app.lastFinderFolder = dir }
            close(reactivatePrevious: false)
            finish(created: url, item: item, inDesktop: model.source == .desktop)
        } catch let error as CreationError {
            // Name stays as typed; the panel recomputes the state (e.g. a fresh "Name 2" suggestion).
            model.creationError = error.message
            Diagnostics.log("create failed: \(error)")
            if case .alreadyExists = error {
                model.creationError = "“\(finalName)” was just created by something else. "
                    + (model.nameToCreate.map { "Press Return to create “\($0)”." } ?? "Edit the name.")
            }
            NSSound.beep()
        } catch {
            model.creationError = error.localizedDescription
            NSSound.beep()
        }
    }

    private func finish(created url: URL, item: CreatableItem, inDesktop: Bool) {
        finder.reveal(url, onDesktop: inDesktop)
        guard app.openAfterCreate, !item.isFolder else { return }
        NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            guard let error else { return }
            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.alertStyle = .informational
                alert.messageText = "“\(url.lastPathComponent)” was created"
                alert.informativeText = "It’s in \(url.deletingLastPathComponent().path), but it couldn’t be opened automatically: \(error.localizedDescription)"
                alert.addButton(withTitle: "OK")
                alert.addButton(withTitle: "Show in Finder")
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertSecondButtonReturn {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
        }
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        // Close like a popover when the user clicks elsewhere — but not while a folder picker is up.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.panel.isVisible, !self.panel.isKeyWindow,
                  self.panel.attachedSheet == nil, !self.isPicking else { return }
            self.close(reactivatePrevious: false)
        }
    }
}
