import AppKit
import QuickCreateCore
import UniformTypeIdentifiers

/// Icons for the type list: the system's document icon for the app that opens the type
/// when one is installed, otherwise a distinctive drawn fallback. The notebook and
/// to-do list always get their own icons so they never look like plain Markdown/JSON.
@MainActor
enum ItemIcons {
    private static var cache: [String: NSImage] = [:]

    static func invalidate() { cache.removeAll() }

    static func icon(for item: CreatableItem, store: TemplateStore) -> NSImage {
        if let cached = cache[item.id] { return cached }
        let image: NSImage
        switch item {
        case .builtIn(let type): image = builtInIcon(type)
        case .template(let t): image = NSWorkspace.shared.icon(forFile: store.storedURL(for: t).path)
        }
        cache[item.id] = image
        return image
    }

    private static func builtInIcon(_ type: BuiltInType) -> NSImage {
        switch type {
        case .folder: return NSWorkspace.shared.icon(for: .folder)
        case .notebook: return tile(color: NSColor(srgbRed: 0.95, green: 0.47, blue: 0.13, alpha: 1), symbol: "book.closed.fill")
        case .todo: return tile(color: NSColor(srgbRed: 0.42, green: 0.33, blue: 0.86, alpha: 1), symbol: "checklist")
        default: break
        }
        if let ext = type.fileExtension, let ut = UTType(filenameExtension: ext),
           NSWorkspace.shared.urlForApplication(toOpen: ut) != nil {
            return NSWorkspace.shared.icon(for: ut)
        }
        switch type {
        case .word: return tile(color: NSColor(srgbRed: 0.16, green: 0.36, blue: 0.78, alpha: 1), text: "W")
        case .excel: return tile(color: NSColor(srgbRed: 0.09, green: 0.47, blue: 0.27, alpha: 1), text: "X")
        case .powerpoint: return tile(color: NSColor(srgbRed: 0.82, green: 0.29, blue: 0.15, alpha: 1), text: "P")
        case .pdf: return tile(color: NSColor(srgbRed: 0.85, green: 0.15, blue: 0.15, alpha: 1), text: "PDF")
        case .plainText: return tile(color: NSColor(srgbRed: 0.45, green: 0.47, blue: 0.5, alpha: 1), symbol: "text.alignleft")
        case .markdown: return tile(color: NSColor(srgbRed: 0.2, green: 0.24, blue: 0.3, alpha: 1), text: "MD")
        case .csv: return tile(color: NSColor(srgbRed: 0.05, green: 0.55, blue: 0.6, alpha: 1), symbol: "tablecells")
        default: return NSWorkspace.shared.icon(for: .data)
        }
    }

    /// A page-shaped tile with a folded corner and a white glyph.
    static func tile(color: NSColor, symbol: String? = nil, text: String? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { _ in
            let doc = NSRect(x: 11, y: 4, width: 42, height: 56)
            let fold: CGFloat = 12
            let page = NSBezierPath()
            page.move(to: NSPoint(x: doc.minX, y: doc.minY))
            page.line(to: NSPoint(x: doc.maxX, y: doc.minY))
            page.line(to: NSPoint(x: doc.maxX, y: doc.maxY - fold))
            page.line(to: NSPoint(x: doc.maxX - fold, y: doc.maxY))
            page.line(to: NSPoint(x: doc.minX, y: doc.maxY))
            page.close()
            color.setFill()
            page.fill()
            let corner = NSBezierPath()
            corner.move(to: NSPoint(x: doc.maxX - fold, y: doc.maxY))
            corner.line(to: NSPoint(x: doc.maxX - fold, y: doc.maxY - fold))
            corner.line(to: NSPoint(x: doc.maxX, y: doc.maxY - fold))
            corner.close()
            NSColor.white.withAlphaComponent(0.5).setFill()
            corner.fill()

            let glyphArea = NSRect(x: doc.minX, y: doc.minY + 4, width: doc.width, height: doc.height - fold - 4)
            if let text {
                let size: CGFloat = text.count > 2 ? 13 : (text.count == 2 ? 16 : 24)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: size, weight: .heavy),
                    .foregroundColor: NSColor.white,
                ]
                let str = NSAttributedString(string: text, attributes: attrs)
                let s = str.size()
                str.draw(at: NSPoint(x: glyphArea.midX - s.width / 2, y: glyphArea.midY - s.height / 2))
            } else if let symbol,
                      let base = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
                let config = NSImage.SymbolConfiguration(pointSize: 20, weight: .bold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
                if let glyph = base.withSymbolConfiguration(config) {
                    let s = glyph.size
                    glyph.draw(in: NSRect(x: glyphArea.midX - s.width / 2, y: glyphArea.midY - s.height / 2,
                                          width: s.width, height: s.height))
                }
            }
            return true
        }
        return image
    }
}
