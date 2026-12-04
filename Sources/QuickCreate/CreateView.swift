import AppKit
import QuickCreateCore
import SwiftUI

struct CreateView: View {
    @ObservedObject var model: CreateModel
    @ObservedObject var app: AppModel
    var onCreate: () -> Void
    var onCancel: () -> Void
    var onChooseFolder: () -> Void
    var onOpenSettings: () -> Void

    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            nameField
            Divider()
            destinationRow
            statusMessage
            Divider()
            typeList
            Divider()
            footer
        }
        .frame(width: 480, height: 600, alignment: .top)
        // The panel has a transparent, hidden title bar; don't reserve space for it.
        .ignoresSafeArea()
        .onAppear { nameFocused = true }
        .onChange(of: model.focusRequest) { _, _ in
            DispatchQueue.main.async { nameFocused = true }
        }
    }

    // MARK: Name

    private var nameField: some View {
        HStack(spacing: 10) {
            if let item = model.selectedItem {
                Image(nsImage: ItemIcons.icon(for: item, store: app.templateStore))
                    .resizable()
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
            }
            TextField("Name", text: $model.name)
                .textFieldStyle(.plain)
                .font(.system(size: 22, weight: .regular))
                .focused($nameFocused)
                .accessibilityLabel("File name")
                .accessibilityHint("Type a name, use the up and down arrows to choose a type, then press Return.")
            if let ext = model.selectedItem?.fileExtension {
                Text(".\(ext)")
                    .font(.system(size: 22))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: Destination

    private var destinationRow: some View {
        HStack(spacing: 8) {
            Image(systemName: model.destination == nil ? "questionmark.folder" : "folder")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.destinationDisplay)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(model.destination?.path ?? "")
                if !model.sourceLabel.isEmpty {
                    Text(model.sourceLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Destination: \(model.destination?.path ?? "none"). \(model.sourceLabel)")
            Spacer(minLength: 8)
            Button(model.destination == nil ? "Choose Folder…" : "Change…", action: onChooseFolder)
                .controlSize(.small)
                .help("Choose a different folder for this item (⌘O)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var statusMessage: some View {
        if let (text, symbol, color) = statusContent {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: symbol).foregroundStyle(color)
                Text(text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .accessibilityElement(children: .combine)
        }
    }

    private var statusContent: (String, String, Color)? {
        if let err = model.creationError { return (err, "exclamationmark.triangle.fill", .red) }
        if model.destination == nil {
            return (model.destinationNote ?? "Choose a folder for the new item.", "folder.badge.questionmark", .orange)
        }
        if let problem = model.destinationProblem, let d = model.destination {
            return (problem.message(for: d), "exclamationmark.triangle.fill", .red)
        }
        switch model.nameState {
        case .invalid(let msg): return (msg, "exclamationmark.circle.fill", .red)
        case .exists(let existing, let suggestion):
            return ("“\(existing)” already exists. Press Return to create “\(suggestion)”, or edit the name.",
                    "doc.on.doc", .orange)
        default: return nil
        }
    }

    // MARK: Types

    private var typeList: some View {
        let items = model.items
        let favoriteCount = items.prefix { app.isFavorite($0) }.count
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if favoriteCount > 0 && index == 0 { sectionHeader("Favorites") }
                        if favoriteCount > 0 && index == favoriteCount { sectionHeader("All Types") }
                        TypeRow(item: item,
                                icon: ItemIcons.icon(for: item, store: app.templateStore),
                                isSelected: item.id == model.selectedItem?.id,
                                isFavorite: app.isFavorite(item),
                                onSelect: {
                                    model.selectedID = item.id
                                    model.focusRequest += 1
                                },
                                onActivate: {
                                    model.selectedID = item.id
                                    onCreate()
                                },
                                onToggleFavorite: { app.toggleFavorite(item) })
                            .id(item.id)
                    }
                }
                .padding(6)
            }
            .frame(minHeight: 280, maxHeight: .infinity)
            .onChange(of: model.selectedID) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.08)) { proxy.scrollTo(id) }
            }
            .onAppear {
                if let id = model.selectedID { proxy.scrollTo(id) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("File types")
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            Text("↑↓ Type   ↩ Create   ⎋ Close   ⌘D Favorite")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Spacer()
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings")
            .accessibilityLabel("Settings")
            Button(model.createButtonTitle, action: onCreate)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!model.canCreate)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

struct TypeRow: View {
    let item: CreatableItem
    let icon: NSImage
    let isSelected: Bool
    let isFavorite: Bool
    var onSelect: () -> Void
    var onActivate: () -> Void
    var onToggleFavorite: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                if item.isTemplate {
                    Text("Template")
                        .font(.caption2)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                }
            }
            Spacer(minLength: 8)
            Text(item.fileExtension.map { ".\($0)" } ?? "folder")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
            Button(action: onToggleFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? AnyShapeStyle(Color.yellow) : (isSelected ? AnyShapeStyle(.white.opacity(0.7)) : AnyShapeStyle(.tertiary)))
            }
            .buttonStyle(.plain)
            .help(isFavorite ? "Remove from Favorites" : "Add to Favorites")
        }
        .foregroundStyle(isSelected ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor)) : AnyShapeStyle(.primary))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? AnyShapeStyle(Color(nsColor: .selectedContentBackgroundColor)) : AnyShapeStyle(Color.clear))
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onActivate)
        .onTapGesture(count: 1, perform: onSelect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction(.default, onSelect)
        .accessibilityAction(named: isFavorite ? "Remove from Favorites" : "Add to Favorites", onToggleFavorite)
    }

    private var accessibilityText: String {
        var s = item.displayName
        if let ext = item.fileExtension { s += ", .\(ext)" }
        if item.isTemplate { s += ", template" }
        if isFavorite { s += ", favorite" }
        return s
    }
}
