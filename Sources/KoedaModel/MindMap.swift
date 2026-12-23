import CoreGraphics

/// 1 つのキャンバスの内容すべて。
///
/// 値型なので、代入だけで Undo 用のスナップショットやドラッグ中の下書きを作れる。
/// 木の整合性 (親子の相互参照、循環なし) は `MindMap+Editing` の操作だけが変更することで守る。
public struct MindMap: Equatable, Sendable {
    public internal(set) var cells: [ElementID: Cell] = [:]
    public internal(set) var trees: [Tree] = []
    public internal(set) var notes: [Note] = []

    /// 木の深さの上限。保存形式の JSON は入れ子なので、読み戻せる深さに抑える。
    public static let maximumDepth = 200

    public init() {}

    public var isEmpty: Bool { trees.isEmpty && notes.isEmpty }

    public func contains(_ id: ElementID) -> Bool {
        cells[id] != nil || notes.contains { $0.id == id }
    }

    public func note(_ id: ElementID) -> Note? {
        notes.first { $0.id == id }
    }

    /// セルを親 → 子、上 → 下の順に並べたもの。
    public var cellsInOrder: [ElementID] {
        trees.flatMap { subtree(of: $0.root) }
    }

    /// `id` 自身を先頭に、その子孫を親 → 子の順で返す。
    public func subtree(of id: ElementID) -> [ElementID] {
        var result: [ElementID] = []
        var stack = [id]
        while let next = stack.popLast() {
            guard let cell = cells[next] else { continue }
            result.append(next)
            stack.append(contentsOf: cell.children.reversed())
        }
        return result
    }

    /// `id` が `ancestor` 自身か、その子孫か。
    public func isInSubtree(_ id: ElementID, of ancestor: ElementID) -> Bool {
        var current: ElementID? = id
        while let next = current {
            if next == ancestor { return true }
            current = cells[next]?.parent
        }
        return false
    }

    /// 指定したセルのうち、親や先祖が一緒に選ばれていないものを表示順で返す。
    public func topmostCells(in ids: some Sequence<ElementID>) -> [ElementID] {
        let selected = Set(ids.lazy.filter { cells[$0] != nil })
        guard selected.count > 1 else { return Array(selected) }
        let topmost = selected.filter { id in
            var parent = cells[id]?.parent
            while let next = parent {
                if selected.contains(next) { return false }
                parent = cells[next]?.parent
            }
            return true
        }
        return cellsInOrder.filter(topmost.contains)
    }

    /// 兄弟の中での位置。ルートなら `nil`。
    public func siblingIndex(of id: ElementID) -> Int? {
        guard let parent = cells[id]?.parent else { return nil }
        return cells[parent]?.children.firstIndex(of: id)
    }

    func depth(of id: ElementID) -> Int {
        var depth = 1
        var parent = cells[id]?.parent
        while let next = parent {
            depth += 1
            parent = cells[next]?.parent
        }
        return depth
    }

    func height(of id: ElementID) -> Int {
        var height = 0
        var level = [id]
        while !level.isEmpty {
            height += 1
            level = level.flatMap { cells[$0]?.children ?? [] }
        }
        return height
    }
}
