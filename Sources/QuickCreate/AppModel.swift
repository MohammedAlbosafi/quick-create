import AppKit
import QuickCreateCore
import ServiceManagement

/// Shared, observable app state: preferences, templates and favorites.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let defaults = UserDefaults.standard
    let templateStore = TemplateStore()
    let favorites = FavoritesStore()

    @Published var openAfterCreate: Bool { didSet { defaults.set(openAfterCreate, forKey: Keys.openAfterCreate) } }
    @Published var shortcut: Shortcut { didSet { saveShortcut(); onShortcutChanged?() } }
    @Published var hotKeyError: String?
    @Published var launchAtLoginError: String?
    @Published private(set) var launchAtLogin: Bool = false
    /// Bumped whenever templates or favorites change, so views refresh.
    @Published private(set) var revision = 0

    var onShortcutChanged: (() -> Void)?

    enum Keys {
        static let openAfterCreate = "openAfterCreate"
        static let shortcut = "shortcut"
        static let lastFinderFolder = "lastFinderFolder"
        static let lastUsedItemID = "lastUsedItemID"
    }

    private init() {
        openAfterCreate = defaults.bool(forKey: Keys.openAfterCreate)
        if let data = defaults.data(forKey: Keys.shortcut), let s = try? JSONDecoder().decode(Shortcut.self, from: data) {
            shortcut = s
        } else {
            shortcut = .default
        }
        refreshLaunchAtLogin()
    }

    private func saveShortcut() {
        if let data = try? JSONEncoder().encode(shortcut) { defaults.set(data, forKey: Keys.shortcut) }
    }

    var lastFinderFolder: URL? {
        get { defaults.string(forKey: Keys.lastFinderFolder).map { URL(fileURLWithPath: $0, isDirectory: true) } }
        set { defaults.set(newValue?.path, forKey: Keys.lastFinderFolder) }
    }

    var lastUsedItemID: String? {
        get { defaults.string(forKey: Keys.lastUsedItemID) }
        set { defaults.set(newValue, forKey: Keys.lastUsedItemID) }
    }

    // MARK: Items

    var allItems: [CreatableItem] {
        BuiltInType.allCases.map(CreatableItem.builtIn) + templateStore.templates.map(CreatableItem.template)
    }

    var orderedItems: [CreatableItem] { favorites.ordered(allItems) }

    func isFavorite(_ item: CreatableItem) -> Bool { favorites.isFavorite(item.id) }

    func toggleFavorite(_ item: CreatableItem) {
        favorites.toggle(item.id)
        revision += 1
    }

    // MARK: Templates

    @discardableResult
    func addTemplate(from url: URL) throws -> CustomTemplate {
        let t = try templateStore.add(from: url)
        revision += 1
        return t
    }

    func renameTemplate(_ t: CustomTemplate, to name: String) throws {
        try templateStore.rename(t.id, to: name)
        revision += 1
    }

    func removeTemplate(_ t: CustomTemplate) throws {
        try templateStore.remove(t.id)
        favorites.remove(CreatableItem.template(t).id)
        ItemIcons.invalidate()
        revision += 1
    }

    // MARK: Launch at login (SMAppService, macOS 13+)

    func refreshLaunchAtLogin() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = "Couldn’t \(on ? "enable" : "disable") launch at login: \(error.localizedDescription)"
        }
        refreshLaunchAtLogin()
        if on, SMAppService.mainApp.status == .requiresApproval {
            launchAtLoginError = "Approve Quick Create in System Settings › General › Login Items."
        }
    }
}
