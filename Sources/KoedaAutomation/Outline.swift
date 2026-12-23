import Foundation
import KoedaModel

/// 字下げした箇条書きとマップの相互変換。
///
/// 読み込みは、空白・タブの字下げ、`-` `*` `+` `・` `1.` の箇条書き、Markdown の見出しを受け付ける。
public enum Outline {
    // MARK: 読み込み

    /// 1 行を 1 セルにする。最上位の行がそれぞれルートになる。
    public static func parse(_ text: String) -> MindMap {
        var map = MindMap()
        /// 今いる枝。`depth` は字下げの幅から決まる、親子を比べるための値。
        var branch: [(depth: Int, id: ElementID)] = []
        var headingLevel = 0

        for rawLine in text.components(separatedBy: .newlines) {
            guard let line = Line(rawLine) else { continue }
            let depth: Int
            switch line.kind {
            case .heading(let level):
                headingLevel = level
                depth = level
            case .item(let indent):
                // 見出しの下の項目は、どの見出しよりも深いものとして扱う。
                depth = headingLevel == 0 ? indent : 100 + indent
            }
            while let last = branch.last, last.depth >= depth { branch.removeLast() }

            let content = CellContent(text: line.text)
            let child = branch.last.flatMap { try? map.addChild(content, to: $0.id) }
            guard let id = child ?? (try? map.addRoot(content, at: nil)) else { continue }
            branch.append((depth, id))
        }
        return map
    }

    private struct Line {
        enum Kind { case heading(Int), item(indent: Int) }
        let kind: Kind
        let text: String

        init?(_ raw: String) {
            let body = raw.drop { $0.isWhitespace }
            guard !body.isEmpty else { return nil }
            let indent = raw.prefix(raw.count - body.count).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }

            if let match = body.prefixMatch(of: #/(\#{1,6})\s+/#) {
                kind = .heading(match.1.count)
                text = body[match.range.upperBound...].trimmingCharacters(in: .whitespaces)
            } else {
                kind = .item(indent: indent)
                let bullet = body.prefixMatch(of: #/(?:[-*+•]\s+|・\s*|\d{1,3}[.)]\s+)/#)
                text = body[(bullet?.range.upperBound ?? body.startIndex)...].trimmingCharacters(in: .whitespaces)
            }
            if text.isEmpty { return nil }
        }
    }

    // MARK: 書き出し

    /// `showsIDs` を付けると、編集コマンドに渡せる ID と色も添える。
    public static func render(_ map: MindMap, showsIDs: Bool = false) -> String {
        var lines: [String] = []
        func append(_ id: ElementID, depth: Int) {
            guard let cell = map.cells[id] else { return }
            var line = String(repeating: "  ", count: depth) + "- " + label(cell.content)
            if showsIDs { line += "  [\(id)" + (cell.content.color == .default ? "" : " \(cell.content.color.string)") + "]" }
            lines.append(line)
            for child in cell.children { append(child, depth: depth + 1) }
        }
        for tree in map.trees { append(tree.root, depth: 0) }
        if !map.notes.isEmpty {
            if !lines.isEmpty { lines.append("") }
            for note in map.notes {
                lines.append("> " + singleLine(note.text) + (showsIDs ? "  [\(note.id)]" : ""))
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func label(_ content: CellContent) -> String {
        let image = content.image.map { "(画像 \($0.asset))" }
        let text = content.text.isEmpty ? nil : singleLine(content.text)
        return [image, text].compactMap { $0 }.joined(separator: " ")
    }

    private static func singleLine(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ⏎ ")
    }
}
