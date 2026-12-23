import CoreGraphics
import Foundation
import KoedaModel
import KoedaStorage

/// マップへの 1 つの変更。CLI の各コマンドも、AI が渡す JSON も、すべてこれになる。
///
///     {"op": "add", "parent": "a1b2", "text": "新しいセル", "color": "blue", "children": [{"text": "子"}]}
///     {"op": "add", "text": "新しい木", "x": 0, "y": 400}
///     {"op": "update", "id": "a1b2", "text": "書き換え", "color": "red"}
///     {"op": "update", "id": "a1b2", "imageWidth": 320}
///     {"op": "move", "id": "a1b2", "parent": "c3d4", "index": 0}
///     {"op": "move", "id": "a1b2", "x": 100, "y": 200}
///     {"op": "delete", "ids": ["a1b2"]}
///     {"op": "addNote", "text": "メモ", "x": 0, "y": -100}
public enum EditCommand: Sendable {
    /// `parent` が `nil` なら新しい木を作る。
    case add(CellRecord, parent: ElementID?, index: Int?)
    /// セルとテキストのどちらにも使える。`nil` の項目は変えない。
    /// `imageWidth` は画像の表示幅で、0 なら自動の大きさに戻す。
    case update(ElementID, text: String?, color: CellColor?, imageWidth: CGFloat? = nil)
    case move(ElementID, under: ElementID, index: Int?)
    /// `nil` なら空いている場所に置く。
    case moveToCanvas(ElementID, origin: CGPoint?)
    case delete([ElementID])
    case addNote(text: String, origin: CGPoint?, id: ElementID?)
}

public struct EditCommandError: Error, Equatable, LocalizedError {
    public let message: String
    public var errorDescription: String? { message }

    public init(_ message: String) { self.message = message }
}

// MARK: - 実行

extension MindMap {
    /// 順に実行し、追加した要素の ID を返す。途中で失敗したら何も変えない。
    @discardableResult
    public mutating func apply(
        _ commands: [EditCommand], imageSize: (String) -> CGSize? = { _ in nil }
    ) throws -> [ElementID] {
        var draft = self
        var added: [ElementID] = []
        for (index, command) in commands.enumerated() {
            do {
                if let id = try draft.apply(command, imageSize: imageSize) { added.append(id) }
            } catch {
                guard commands.count > 1 else { throw error }
                throw EditCommandError("\(index + 1) 番目の操作に失敗しました: \(error.localizedDescription)")
            }
        }
        self = draft
        return added
    }

    private mutating func apply(_ command: EditCommand, imageSize: (String) -> CGSize?) throws -> ElementID? {
        switch command {
        case .add(let record, let parent, let index):
            // 読み込みと違い、明示した ID の重複は書き手の誤りなので知らせる。
            if let id = record.id.map({ ElementID($0) }), contains(id) { throw MindMapError.duplicateID(id) }
            return try record.insert(into: &self, under: parent, at: index, imageSize: imageSize)
        case .update(let id, let text, let color, let imageWidth):
            guard contains(id) else { throw MindMapError.notFound(id) }
            if let text { try setText(text, of: id) }
            if let color {
                guard cells[id] != nil else { throw EditCommandError("テキスト「\(id)」に色は付けられません。") }
                try updateCell(id) { $0.color = color }
            }
            if let imageWidth {
                guard cells[id]?.content.image != nil else { throw EditCommandError("「\(id)」に画像はありません。") }
                try setImageWidth(imageWidth > 0 ? imageWidth : nil, of: id)
            }
        case .move(let id, let parent, let index):
            try move([id], under: parent, at: index)
        case .moveToCanvas(let id, let origin):
            if note(id) != nil {
                try updateNote(id) { $0.origin = origin }
            } else {
                try moveToCanvas(id, at: origin)
            }
        case .delete(let ids):
            for id in ids where !contains(id) { throw MindMapError.notFound(id) }
            remove(ids)
        case .addNote(let text, let origin, let id):
            return try addNote(text, at: origin, id: id ?? .random())
        }
        return nil
    }
}

// MARK: - JSON

extension EditCommand: Decodable {
    private enum CodingKeys: String, CodingKey, CaseIterable { case op, id, ids, parent, index, text, color, imageWidth, x, y }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func id(_ key: CodingKeys) throws -> ElementID? {
            try values.decodeIfPresent(String.self, forKey: key).map { ElementID($0) }
        }
        func requiredID() throws -> ElementID { ElementID(try values.decode(String.self, forKey: .id)) }
        func origin() throws -> CGPoint? {
            guard let x = try values.decodeIfPresent(Double.self, forKey: .x),
                let y = try values.decodeIfPresent(Double.self, forKey: .y)
            else { return nil }
            return CGPoint(x: x, y: y)
        }
        let index = try values.decodeIfPresent(Int.self, forKey: .index)

        switch try values.decode(String.self, forKey: .op) {
        case "add":
            self = .add(try CellRecord(from: decoder), parent: try id(.parent), index: index)
        case "update":
            let color = try values.decodeIfPresent(String.self, forKey: .color).map { name in
                guard let color = CellColor(string: name) else { throw EditCommandError("色「\(name)」は使えません。") }
                return color
            }
            self = .update(
                try requiredID(), text: try values.decodeIfPresent(String.self, forKey: .text), color: color,
                imageWidth: try values.decodeIfPresent(Double.self, forKey: .imageWidth).map { CGFloat($0) })
        case "move":
            if let parent = try id(.parent) {
                self = .move(try requiredID(), under: parent, index: index)
            } else {
                self = .moveToCanvas(try requiredID(), origin: try origin())
            }
        case "delete":
            let ids = try values.decodeIfPresent([String].self, forKey: .ids)?.map { ElementID($0) }
            self = .delete(try ids ?? [requiredID()])
        case "addNote":
            self = .addNote(text: try values.decode(String.self, forKey: .text), origin: try origin(), id: try id(.id))
        case let unknown:
            throw EditCommandError(
                "op「\(unknown)」はありません。add / update / move / delete / addNote のどれかを指定してください。")
        }
    }

    /// 操作の配列、または 1 つの操作。
    public static func decodeList(_ data: Data) throws -> [EditCommand] {
        do {
            let isArray = data.first { !" \n\r\t".utf8.contains($0) } == UInt8(ascii: "[")
            return isArray
                ? try JSONDecoder().decode([EditCommand].self, from: data)
                : [try JSONDecoder().decode(EditCommand.self, from: data)]
        } catch let error as DecodingError {
            throw EditCommandError(DocumentError.describe(error))
        }
    }
}
