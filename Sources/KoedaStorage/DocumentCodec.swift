import CoreGraphics
import Foundation
import KoedaModel

public enum DocumentError: Error, Equatable, LocalizedError {
    case missingDocument
    case unsupportedVersion(Int)
    case invalid(path: String, reason: String)

    public var errorDescription: String? {
        switch self {
        case .missingDocument:
            "\(MindMapPackage.documentName) がありません。"
        case .unsupportedVersion(let version):
            "新しい形式 (version \(version)) のファイルです。Koeda を更新してください。"
        case .invalid(let path, let reason):
            "\(MindMapPackage.documentName) を読めません\(path.isEmpty ? "" : " (\(path))"): \(reason)"
        }
    }
}

/// `document.json` と `MindMap` の相互変換。
public enum DocumentCodec {
    public static let version = 1
    public static let schemaURL = "https://raw.githubusercontent.com/rintify/koeda/main/docs/koeda.schema.json"

    // MARK: 読み込み

    private struct Document: Decodable {
        struct NoteRecord: Decodable {
            var id: String?
            var text: String
            var x: Double?
            var y: Double?
        }

        var version: Int?
        var trees: [CellRecord]?
        var notes: [NoteRecord]?
    }

    /// `imageSize` は、大きさが書かれていない画像の寸法を調べるために使う。
    public static func decode(_ data: Data, imageSize: (String) -> CGSize? = { _ in nil }) throws -> MindMap {
        let document: Document
        do {
            document = try JSONDecoder().decode(Document.self, from: data)
        } catch let error as DecodingError {
            throw DocumentError(error)
        }
        if let version = document.version, version > Self.version {
            throw DocumentError.unsupportedVersion(version)
        }

        var map = MindMap()
        for tree in document.trees ?? [] {
            try tree.insert(into: &map, under: nil, imageSize: imageSize)
        }
        for note in document.notes ?? [] {
            let requested = note.id.map { ElementID($0) }
            let id = requested.flatMap { map.contains($0) ? nil : $0 } ?? .random()
            try map.addNote(note.text, at: CGPoint(optionalX: note.x, y: note.y), id: id)
        }
        return map
    }

    // MARK: 書き出し

    public static func encode(_ map: MindMap) -> Data {
        let trees = map.trees.map { tree in value(of: tree.root, in: map, origin: tree.origin) }
        let notes = map.notes.map { note in
            JSONValue.object(
                [("id", .string(note.id.rawValue)), ("text", .string(note.text))] + position(note.origin))
        }
        let text = JSONValue.document([
            ("$schema", .string(schemaURL)),
            ("version", .number(Double(version))),
            ("trees", .array(trees)),
            ("notes", .array(notes)),
        ])
        return Data(text.utf8)
    }

    private static func value(of id: ElementID, in map: MindMap, origin: CGPoint? = nil) -> JSONValue {
        guard let cell = map.cells[id] else { return .object([]) }
        var members: [(key: String, value: JSONValue)] = [
            ("id", .string(id.rawValue)), ("text", .string(cell.content.text)),
        ]
        members += position(origin)
        if cell.content.color != .default { members.append(("color", .string(cell.content.color.string))) }
        if let image = cell.content.image {
            members.append(("image", .object([
                ("asset", .string(image.asset)),
                ("width", .number(image.size.width)), ("height", .number(image.size.height)),
            ])))
        }
        if !cell.children.isEmpty {
            members.append(("children", .array(cell.children.map { value(of: $0, in: map) })))
        }
        return .object(members)
    }

    private static func position(_ origin: CGPoint?) -> [(key: String, value: JSONValue)] {
        origin.map { [("x", .number($0.x)), ("y", .number($0.y))] } ?? []
    }
}

extension DocumentError {
    /// どこをどう直せばよいか分かる形にする。AI が自分で修正できるようにするため。
    init(_ error: DecodingError) {
        func path(_ keys: [CodingKey]) -> String {
            keys.reduce(into: "") { result, key in
                if let index = key.intValue {
                    result += "[\(index)]"
                } else {
                    result += (result.isEmpty ? "" : ".") + key.stringValue
                }
            }
        }
        switch error {
        case .typeMismatch(let type, let context):
            self = .invalid(path: path(context.codingPath), reason: "値の型が違います (\(type) が必要です)。")
        case .valueNotFound(_, let context):
            self = .invalid(path: path(context.codingPath), reason: "値がありません。")
        case .keyNotFound(let key, let context):
            self = .invalid(path: path(context.codingPath), reason: "\"\(key.stringValue)\" がありません。")
        case .dataCorrupted(let context):
            let detail = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
            self = .invalid(path: path(context.codingPath), reason: detail ?? context.debugDescription)
        @unknown default:
            self = .invalid(path: "", reason: error.localizedDescription)
        }
    }
}
