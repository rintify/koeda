import CoreGraphics
import KoedaModel

/// 何をどこに描くかを決め終えた、出力先に依存しない図。
///
/// 画面・SVG・PNG はすべてこれを描くだけなので、見た目が食い違わない。
public struct Scene {
    public struct CellItem {
        public let id: ElementID
        public let parent: ElementID?
        public var frame: CGRect
        public let style: CellStyle
        /// 以下はセルの左上を原点とする。
        public let text: TextBlock?
        public let textFrame: CGRect
        public let image: (reference: ImageReference, frame: CGRect)?
    }

    public struct NoteItem {
        public let id: ElementID
        public var frame: CGRect
        public let color: RGB
        public let text: TextBlock
    }

    public let theme: Theme
    /// 親が必ず子より前に来る。
    public internal(set) var cells: [CellItem]
    public internal(set) var notes: [NoteItem]
    private let cellIndex: [ElementID: Int]
    private let noteIndex: [ElementID: Int]

    init(theme: Theme, cells: [CellItem], notes: [NoteItem]) {
        self.theme = theme
        self.cells = cells
        self.notes = notes
        cellIndex = Dictionary(uniqueKeysWithValues: cells.enumerated().map { ($1.id, $0) })
        noteIndex = Dictionary(uniqueKeysWithValues: notes.enumerated().map { ($1.id, $0) })
    }

    public func cell(_ id: ElementID) -> CellItem? { cellIndex[id].map { cells[$0] } }
    public func note(_ id: ElementID) -> NoteItem? { noteIndex[id].map { notes[$0] } }
    public func frame(of id: ElementID) -> CGRect? { cell(id)?.frame ?? note(id)?.frame }

    /// 全要素を囲む範囲。空なら `null`。
    public var bounds: CGRect {
        let cellBounds = cells.reduce(CGRect.null) { $0.union($1.frame) }
        return notes.reduce(cellBounds) { $0.union($1.frame) }
    }

    public func connector(to item: CellItem) -> ConnectorRoute? {
        guard let parent = item.parent.flatMap(cell) else { return nil }
        return ConnectorRoute(from: parent.frame, to: item.frame, theme: theme)
    }

    /// 前面にあるものを優先して返す。
    public func element(at point: CGPoint) -> ElementID? {
        notes.last { $0.frame.contains(point) }?.id ?? cells.last { $0.frame.contains(point) }?.id
    }

    public func elements(in rect: CGRect) -> Set<ElementID> {
        Set(cells.lazy.filter { $0.frame.intersects(rect) }.map(\.id))
            .union(notes.lazy.filter { $0.frame.intersects(rect) }.map(\.id))
    }

    /// `origins` にある要素を、そこから本来の位置へ `progress` (0...1) だけ進めた図。
    public func moved(from origins: [ElementID: CGPoint], progress: CGFloat) -> Scene {
        func shift(_ frame: inout CGRect, _ id: ElementID) {
            guard let start = origins[id] else { return }
            frame.origin.x = start.x + (frame.origin.x - start.x) * progress
            frame.origin.y = start.y + (frame.origin.y - start.y) * progress
        }
        var result = self
        for index in cells.indices { shift(&result.cells[index].frame, cells[index].id) }
        for index in notes.indices { shift(&result.notes[index].frame, notes[index].id) }
        return result
    }

    public var origins: [ElementID: CGPoint] {
        var result: [ElementID: CGPoint] = [:]
        result.reserveCapacity(cells.count + notes.count)
        for item in cells { result[item.id] = item.frame.origin }
        for item in notes { result[item.id] = item.frame.origin }
        return result
    }
}
