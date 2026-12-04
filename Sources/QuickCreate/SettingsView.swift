import AppKit
import QuickCreateCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var app: AppModel
    var onRecordingChanged: (Bool) -> Void
    var finderAccessStatus: () -> String

    var body: some View {
        TabView {
            GeneralSettings(app: app, onRecordingChanged: onRecordingChanged, finderAccessStatus: finderAccessStatus)
                .tabItem { Label("General", systemImage: "gearshape") }
            FavoritesSettings(app: app)
                .tabItem { Label("Favorites", systemImage: "star") }
            TemplatesSettings(app: app)
                .tabItem { Label("Templates", systemImage: "doc.on.doc") }
        }
        .frame(width: 540, height: 460)
    }
}

// MARK: General

struct GeneralSettings: View {
    @ObservedObject var app: AppModel
    var onRecordingChanged: (Bool) -> Void
    var finderAccessStatus: () -> String
    @State private var shortcutMessage: String?
    @State private var accessText = ""

    var body: some View {
        Form {
            Section("Keyboard Shortcut") {
                HStack {
                    Text("Open Quick Create")
                    Spacer()
                    ShortcutRecorder(shortcut: app.shortcut,
                                     onChange: { new in
                                         if let problem = new.validationProblem {
                                             shortcutMessage = problem
                                         } else {
                                             shortcutMessage = nil
                                             app.shortcut = new
                                         }
                                     },
                                     onRecordingChanged: onRecordingChanged)
                        .frame(width: 150, height: 24)
                    Button("Reset") {
                        shortcutMessage = nil
                        app.shortcut = .default
                    }
                    .disabled(app.shortcut == .default)
                }
                if let err = app.hotKeyError {
                    Label(err, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                } else if let shortcutMessage {
                    Label(shortcutMessage, systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                } else {
                    Text("Click the shortcut, then press a new key combination. Press Esc to cancel.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Section("After Creating") {
                Toggle("Open new files in their default app", isOn: $app.openAfterCreate)
                Text("New items are always revealed and selected in Finder. Folders are never opened automatically.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Startup") {
                Toggle("Launch at login", isOn: Binding(get: { app.launchAtLogin },
                                                         set: { app.setLaunchAtLogin($0) }))
                if let err = app.launchAtLoginError {
                    Label(err, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            Section("Finder Access") {
                Text(accessText).font(.callout)
                Button("Open Automation Privacy Settings…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            app.refreshLaunchAtLogin()
            accessText = finderAccessStatus()
        }
    }
}

// MARK: Favorites

struct FavoritesSettings: View {
    @ObservedObject var app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Favorites appear at the top of the Quick Create panel. You can also press ⌘D in the panel.")
                .font(.callout).foregroundStyle(.secondary)
            List {
                ForEach(app.allItems) { item in
                    HStack(spacing: 10) {
                        Image(nsImage: ItemIcons.icon(for: item, store: app.templateStore))
                            .resizable().frame(width: 22, height: 22)
                            .accessibilityHidden(true)
                        Text(item.displayName)
                        if item.isTemplate { Text("Template").font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        Text(item.fileExtension.map { ".\($0)" } ?? "folder")
                            .font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                        Toggle(isOn: Binding(get: { app.isFavorite(item) }, set: { _ in app.toggleFavorite(item) })) {
                            EmptyView()
                        }
                        .toggleStyle(StarToggleStyle())
                        .accessibilityLabel("Favorite \(item.displayName)")
                    }
                }
            }
        }
        .padding()
        .id(app.revision)
    }
}

struct StarToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Image(systemName: configuration.isOn ? "star.fill" : "star")
                .foregroundStyle(configuration.isOn ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(.secondary))
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

// MARK: Templates

struct TemplatesSettings: View {
    @ObservedObject var app: AppModel
    @State private var errorText: String?
    @State private var selection: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add any file as a template. Quick Create keeps its own copy, so moving or deleting the original won’t break it. New items are exact copies with the name you type and the template’s extension.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if app.templateStore.templates.isEmpty {
                VStack {
                    Spacer()
                    Text("No templates yet").foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
            } else {
                List(selection: $selection) {
                    ForEach(app.templateStore.templates) { t in
                        TemplateRow(app: app, template: t, errorText: $errorText).tag(t.id)
                    }
                }
            }
            if let errorText {
                Label(errorText, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.callout)
            }
            HStack {
                Button("Add Template…", action: addTemplate)
                Spacer()
            }
        }
        .padding()
        .id(app.revision)
    }

    private func addTemplate() {
        let picker = NSOpenPanel()
        picker.canChooseFiles = true
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = true
        picker.treatsFilePackagesAsDirectories = false
        picker.prompt = "Add Template"
        picker.message = "Choose one or more files to use as templates."
        guard picker.runModal() == .OK else { return }
        errorText = nil
        for url in picker.urls {
            do { try app.addTemplate(from: url) } catch let e as TemplateError {
                errorText = e.message
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}

struct TemplateRow: View {
    @ObservedObject var app: AppModel
    let template: CustomTemplate
    @Binding var errorText: String?
    @State private var draft = ""
    @FocusState private var editing: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: ItemIcons.icon(for: .template(template), store: app.templateStore))
                .resizable().frame(width: 24, height: 24)
                .accessibilityHidden(true)
            TextField("Template name", text: $draft)
                .textFieldStyle(.roundedBorder)
                .focused($editing)
                .onSubmit(commit)
                .onChange(of: editing) { _, isEditing in if !isEditing { commit() } }
                .accessibilityLabel("Template name")
            Text(template.fileExtension.isEmpty ? "no ext" : ".\(template.fileExtension)")
                .font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
            Button {
                app.toggleFavorite(.template(template))
            } label: {
                Image(systemName: app.isFavorite(.template(template)) ? "star.fill" : "star")
                    .foregroundStyle(app.isFavorite(.template(template)) ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(.secondary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(app.isFavorite(.template(template)) ? "Remove \(template.name) from Favorites" : "Add \(template.name) to Favorites")
            Button(role: .destructive) {
                do { try app.removeTemplate(template) } catch { errorText = error.localizedDescription }
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Remove template")
            .accessibilityLabel("Remove \(template.name)")
        }
        .help("Copied from “\(template.originalFileName)”")
        .onAppear { draft = template.name }
    }

    private func commit() {
        guard draft != template.name else { return }
        do {
            try app.renameTemplate(template, to: draft)
            errorText = nil
        } catch let e as TemplateError {
            errorText = e.message
            draft = template.name
        } catch {
            errorText = error.localizedDescription
        }
    }
}

// MARK: Shortcut recorder

struct ShortcutRecorder: NSViewRepresentable {
    var shortcut: Shortcut
    var onChange: (Shortcut) -> Void
    var onRecordingChanged: (Bool) -> Void

    func makeNSView(context: Context) -> RecorderButton {
        let b = RecorderButton()
        b.shortcut = shortcut
        b.onChange = onChange
        b.onRecordingChanged = onRecordingChanged
        return b
    }

    func updateNSView(_ b: RecorderButton, context: Context) {
        b.onChange = onChange
        b.onRecordingChanged = onRecordingChanged
        if !b.isRecording { b.shortcut = shortcut }
    }
}

final class RecorderButton: NSButton {
    var shortcut: Shortcut = .default { didSet { updateTitle() } }
    var onChange: ((Shortcut) -> Void)?
    var onRecordingChanged: ((Bool) -> Void)?
    private(set) var isRecording = false

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(toggleRecording)
        updateTitle()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    @objc private func toggleRecording() {
        setRecording(!isRecording)
    }

    private func setRecording(_ on: Bool) {
        guard on != isRecording else { return }
        isRecording = on
        if on { window?.makeFirstResponder(self) }
        updateTitle()
        onRecordingChanged?(on)
    }

    private func updateTitle() {
        title = isRecording ? "Type shortcut…" : shortcut.displayString
        setAccessibilityLabel(isRecording ? "Recording shortcut. Press the new key combination." : "Shortcut \(shortcut.spokenString). Click to change.")
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else { super.keyDown(with: event); return }
        capture(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        capture(event)
        return true
    }

    override func resignFirstResponder() -> Bool {
        setRecording(false)
        return super.resignFirstResponder()
    }

    private func capture(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection(Shortcut.relevantModifiers)
        if event.keyCode == 53 && mods.isEmpty { // Esc cancels
            setRecording(false)
            return
        }
        let new = Shortcut(keyCode: UInt32(event.keyCode), modifiers: mods.rawValue,
                           keyLabel: Shortcut.label(forKeyCode: event.keyCode))
        setRecording(false)
        onChange?(new)
    }
}
