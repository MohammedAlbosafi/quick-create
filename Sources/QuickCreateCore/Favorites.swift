import Foundation

/// Ordered set of favorite item IDs persisted in UserDefaults.
public final class FavoritesStore {
    private let defaults: UserDefaults
    private let key: String
    public private(set) var ids: [String]

    public init(defaults: UserDefaults = .standard, key: String = "favoriteItemIDs") {
        self.defaults = defaults
        self.key = key
        self.ids = defaults.stringArray(forKey: key) ?? []
    }

    public func isFavorite(_ id: String) -> Bool { ids.contains(id) }

    public func toggle(_ id: String) {
        if let i = ids.firstIndex(of: id) { ids.remove(at: i) } else { ids.append(id) }
        defaults.set(ids, forKey: key)
    }

    public func remove(_ id: String) {
        ids.removeAll { $0 == id }
        defaults.set(ids, forKey: key)
    }

    /// Favorites first (in the order they were favorited), then everything else in its original order.
    public func ordered(_ items: [CreatableItem]) -> [CreatableItem] {
        let favs = ids.compactMap { id in items.first { $0.id == id } }
        let rest = items.filter { !ids.contains($0.id) }
        return favs + rest
    }
}
