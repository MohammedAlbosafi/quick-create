import AppKit
import QuickCreateCore

/// State for one invocation of the creation panel.
@MainActor
final class CreateModel: ObservableObject {
    let app: AppModel

    @Published var name = "" { didSet { if name != oldValue { creationError = nil } } }
    @Published var selectedID: String? { didSet { if selectedID != oldValue { creationError = nil } } }
    @Published var destination: URL?
    @Published var source: DestinationSource = .none
    /// Why no destination was resolved automatically (Recents, Search, no permission…).
    @Published var destinationNote: String?
    /// Last creation failure; cleared when the user edits.
    @Published var creationError: String?
    /// Bumped to ask the view to put focus back in the name field.
    @Published var focusRequest = 0

    init(app: AppModel) { self.app = app }

    var items: [CreatableItem] { app.orderedItems }

    var selectedItem: CreatableItem? {
        items.first { $0.id == selectedID } ?? items.first
    }

    func reset(destination resolved: ResolvedDestination) {
        name = ""
        creationError = nil
        destination = resolved.url
        source = resolved.source
        destinationNote = resolved.note
        let ids = items.map(\.id)
        if let last = app.lastUsedItemID, ids.contains(last) {
            selectedID = last
        } else {
            selectedID = ids.first
        }
        focusRequest += 1
    }

    func setChosenDestination(_ url: URL) {
        destination = url
        source = .chosen
        destinationNote = nil
        creationError = nil
        focusRequest += 1
    }

    func move(by delta: Int) {
        let ids = items.map(\.id)
        guard !ids.isEmpty else { return }
        let current = selectedID.flatMap { ids.firstIndex(of: $0) } ?? 0
        let next = min(max(current + delta, 0), ids.count - 1)
        selectedID = ids[next]
    }

    // MARK: Derived state

    var destinationProblem: DestinationProblem? {
        destination.flatMap { DestinationCheck.problem(for: $0) }
    }

    var destinationDisplay: String {
        guard let d = destination else { return "No folder selected" }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let p = d.path
        return p.hasPrefix(home) ? "~" + p.dropFirst(home.count) : p
    }

    var sourceLabel: String {
        switch source {
        case .finderWindow: return "Front Finder window"
        case .desktop: return "Desktop"
        case .lastFinderFolder: return "Last Finder folder"
        case .chosen: return "Chosen folder"
        case .none: return ""
        }
    }

    enum NameState: Equatable {
        case needsName
        case invalid(String)
        case ready(String)
        case exists(existing: String, suggestion: String)
    }

    var nameState: NameState {
        guard let item = selectedItem else { return .needsName }
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .needsName }
        switch FileNaming.resolve(name, fileExtension: item.fileExtension, isFolder: item.isFolder) {
        case .failure(let issue): return .invalid(issue.message)
        case .success(let final):
            if let dir = destination, destinationProblem == nil, FileNaming.itemExists(named: final, in: dir) {
                let suggestion = FileNaming.nextAvailableName(after: final, fileExtension: item.fileExtension) {
                    FileNaming.itemExists(named: $0, in: dir)
                }
                return .exists(existing: final, suggestion: suggestion)
            }
            return .ready(final)
        }
    }

    /// The name that pressing Return will create, if any.
    var nameToCreate: String? {
        switch nameState {
        case .ready(let n): return n
        case .exists(_, let s): return s
        default: return nil
        }
    }

    var canCreate: Bool { nameToCreate != nil && destination != nil && destinationProblem == nil }

    var createButtonTitle: String {
        if let n = nameToCreate { return "Create “\(n)”" }
        return "Create"
    }
}
