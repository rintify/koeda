import CoreGraphics
import KoedaModel

/// `document.json` でのセル 1 つ。子を入れ子で持つ。
///
/// AI が手で書くことを想定し、必須の項目はない。`id` も省略でき、読み込み時に割り当てる。
public struct CellRecord: Decodable, Sendable {
    public struct Image: Decodable, Sendable {
        public var asset: String
        public var width: Double?
        public var height: Double?
        public var displayWidth: Double?

        public init(asset: String, width: Double? = nil, height: Double? = nil, displayWidth: Double? = nil) {
            (self.asset, self.width, self.height, self.displayWidth) = (asset, width, height, displayWidth)
        }
    }

    public var id: String?
    public var text: String?
    public var color: String?
    public var image: Image?
    /// ルートのときだけ使う、キャンバス上の左上。
    public var x: Double?
    public var y: Double?
    public var children: [CellRecord]?

    public init(
        id: String? = nil, text: String? = nil, color: String? = nil, image: Image? = nil, x: Double? = nil,
        y: Double? = nil, children: [CellRecord]? = nil
    ) {
        (self.id, self.text, self.color, self.image) = (id, text, color, image)
        (self.x, self.y, self.children) = (x, y, children)
    }

    private enum CodingKeys: String, CodingKey { case id, text, color, image, x, y, children }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id)
        text = try values.decodeIfPresent(String.self, forKey: .text)
        color = try values.decodeIfPresent(String.self, forKey: .color)
        image = try values.decodeIfPresent(Image.self, forKey: .image)
        x = try values.decodeIfPresent(Double.self, forKey: .x)
        y = try values.decodeIfPresent(Double.self, forKey: .y)
        children = try values.decodeIfPresent([CellRecord].self, forKey: .children)
        if let color, CellColor(string: color) == nil {
            let names = CellColor.Preset.allCases.map(\.rawValue).joined(separator: ", ")
            throw DecodingError.dataCorruptedError(
                forKey: .color, in: values, debugDescription: "色「\(color)」は使えません。\(names) か #RRGGBB で指定してください。")
        }
    }

    /// このセルと子孫をマップへ加える。`parent` が `nil` ならルートになる。
    @discardableResult
    public func insert(
        into map: inout MindMap, under parent: ElementID?, at index: Int? = nil,
        imageSize: (String) -> CGSize?
    ) throws -> ElementID {
        let content = CellContent(
            text: text ?? "",
            image: image.map { image in
                ImageReference(
                    asset: image.asset, size: image.size ?? imageSize(image.asset) ?? Self.unknownImageSize,
                    displayWidth: image.displayWidth.flatMap { $0 > 0 ? CGFloat($0) : nil })
            },
            color: color.flatMap(CellColor.init(string:)) ?? .default)

        // 書き写しで重複した ID は、後から現れた方に新しい ID を振って読み込みを続ける。
        let requested = id.map { ElementID($0) }
        let newID = requested.flatMap { $0.rawValue.isEmpty || map.contains($0) ? nil : $0 } ?? .random()
        if let parent {
            try map.addChild(content, to: parent, at: index, id: newID)
        } else {
            try map.addRoot(content, at: CGPoint(optionalX: x, y: y), id: newID)
        }
        for child in children ?? [] {
            try child.insert(into: &map, under: newID, imageSize: imageSize)
        }
        return newID
    }

    /// 画像が見つからないセルも消さず、代わりの枠として見せる。
    private static let unknownImageSize = CGSize(width: 160, height: 120)
}

extension CellRecord.Image {
    fileprivate var size: CGSize? {
        guard let width, let height, width > 0, height > 0 else { return nil }
        return CGSize(width: width, height: height)
    }
}

extension CGPoint {
    /// どちらかが欠けていれば「位置は未定」とみなす。
    init?(optionalX x: Double?, y: Double?) {
        guard let x, let y, x.isFinite, y.isFinite else { return nil }
        self.init(x: x, y: y)
    }
}
