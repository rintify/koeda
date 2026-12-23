import CoreGraphics

/// パッケージ内 `assets/` にある画像への参照。
public struct ImageReference: Equatable, Sendable {
    public var asset: String
    /// 元画像の大きさ。ファイルを開かずにレイアウトするために持つ。
    public var size: CGSize
    /// 表示する幅。`nil` なら自動で決める。縦横比を崩せないよう、高さは持たない。
    public var displayWidth: CGFloat?

    public init(asset: String, size: CGSize, displayWidth: CGFloat? = nil) {
        self.asset = asset
        self.size = size
        self.displayWidth = displayWidth
    }
}

/// セルの中身。画像と文字は両方持てる。
public struct CellContent: Equatable, Sendable {
    public var text: String
    public var image: ImageReference?
    public var color: CellColor

    public init(text: String = "", image: ImageReference? = nil, color: CellColor = .default) {
        self.text = text
        self.image = image
        self.color = color
    }
}

public struct Cell: Equatable, Sendable, Identifiable {
    public let id: ElementID
    public var content: CellContent
    public internal(set) var parent: ElementID?
    public internal(set) var children: [ElementID] = []

    public var isRoot: Bool { parent == nil }
}

/// キャンバスに置かれた 1 本の木。
public struct Tree: Equatable, Sendable {
    public let root: ElementID
    /// ルートセルの左上。`nil` ならレイアウト側が空いている場所を選ぶ。
    public var origin: CGPoint?
}

/// セルではない、キャンバス上の自由な文字。
public struct Note: Equatable, Sendable, Identifiable {
    public let id: ElementID
    public var text: String
    /// 左上。`nil` ならレイアウト側が空いている場所を選ぶ。
    public var origin: CGPoint?
}
