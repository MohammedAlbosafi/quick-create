import CoreGraphics
import Foundation

/// Produces the initial bytes for each built-in file type.
public enum ContentGenerator {
    public enum PaperSize: Sendable {
        case letter, a4
        var rect: CGRect {
            switch self {
            case .letter: return CGRect(x: 0, y: 0, width: 612, height: 792)
            case .a4: return CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
            }
        }
        /// Letter for US-measurement locales, A4 elsewhere.
        public static var current: PaperSize {
            Locale.current.measurementSystem == .us ? .letter : .a4
        }
    }

    /// Bytes for `type`, or nil for folders. `title` is the item's base name (used by the to-do heading).
    public static func data(for type: BuiltInType, title: String, paper: PaperSize = .current, date: Date = Date()) -> Data? {
        switch type {
        case .word: return OfficeDocuments.docx(date: date)
        case .excel: return OfficeDocuments.xlsx(date: date)
        case .powerpoint: return OfficeDocuments.pptx(date: date)
        case .pdf: return blankPDF(paper: paper)
        case .plainText, .markdown, .csv: return Data()
        case .notebook: return notebook()
        case .todo: return todo(title: title)
        case .folder: return nil
        }
    }

    public static func blankPDF(paper: PaperSize) -> Data {
        let data = NSMutableData()
        var box = paper.rect
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        ctx.beginPDFPage(nil)
        ctx.endPDFPage()
        ctx.closePDF()
        return data as Data
    }

    /// nbformat 4.5 notebook with one empty Python code cell.
    public static func notebook() -> Data {
        let cellID = String(UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(8))
        let nb: [String: Any] = [
            "cells": [[
                "cell_type": "code",
                "execution_count": NSNull(),
                "id": cellID,
                "metadata": [String: Any](),
                "outputs": [Any](),
                "source": [String](),
            ]],
            "metadata": [
                "kernelspec": ["display_name": "Python 3", "language": "python", "name": "python3"],
                "language_info": ["name": "python"],
            ],
            "nbformat": 4,
            "nbformat_minor": 5,
        ]
        let json = (try? JSONSerialization.data(withJSONObject: nb, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return json + Data("\n".utf8)
    }

    public static func todo(title: String) -> Data {
        let heading = title.trimmingCharacters(in: .whitespaces).isEmpty ? "To-do" : title
        // A task-list item needs text after "[ ]" to render as a checkbox in every Markdown renderer.
        return Data("# \(heading)\n\n- [ ] New task\n".utf8)
    }
}
