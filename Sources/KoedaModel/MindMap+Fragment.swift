import CoreGraphics

/// コピー / 貼り付け。切り出した一部も `MindMap` なので、保存や書き出しの処理をそのまま使える。
extension MindMap {
    /// 選んだ要素だけを含むマップ。セルは部分木ごと入り、選択の一番上のセルがルートになる。
    public func fragment(of ids: some Sequence<ElementID>, origin: (ElementID) -> CGPoint?) -> MindMap {
        let ids = Set(ids)
        var result = MindMap()
        for root in topmostCells(in: ids) {
            for id in subtree(of: root) { result.cells[id] = cells[id] }
            result.cells[root]!.parent = nil
            result.trees.append(Tree(root: root, origin: origin(root)))
        }
        result.notes = notes.filter { ids.contains($0.id) }.map {
            Note(id: $0.id, text: $0.text, origin: origin($0.id))
        }
        return result
    }

    /// `fragment` の木を `parent` の子として加える。テキストは対象外。加えたセルの ID を返す。
    @discardableResult
    public mutating func insertTrees(
        of fragment: MindMap, under parent: ElementID, at index: Int? = nil
    ) throws -> [ElementID] {
        guard cells[parent] != nil else { throw MindMapError.notFound(parent) }
        let fresh = fragment.withFreshIDs()
        let roots = fresh.trees.map(\.root)
        let deepest = roots.map(fresh.height).max() ?? 0
        guard depth(of: parent) + deepest <= Self.maximumDepth else { throw MindMapError.tooDeep }

        cells.merge(fresh.cells) { current, _ in current }
        for root in roots { cells[root]!.parent = parent }
        let count = cells[parent]!.children.count
        cells[parent]!.children.insert(contentsOf: roots, at: min(max(index ?? count, 0), count))
        return roots
    }

    /// `fragment` をキャンバスへ加える。加えたルートとテキストの ID を返す。
    @discardableResult
    public mutating func insert(_ fragment: MindMap, offset: CGVector = .zero) -> [ElementID] {
        let fresh = fragment.withFreshIDs()
        func moved(_ origin: CGPoint?) -> CGPoint? {
            origin.map { CGPoint(x: $0.x + offset.dx, y: $0.y + offset.dy) }
        }
        cells.merge(fresh.cells) { current, _ in current }
        trees += fresh.trees.map { Tree(root: $0.root, origin: moved($0.origin)) }
        notes += fresh.notes.map { Note(id: $0.id, text: $0.text, origin: moved($0.origin)) }
        return fresh.trees.map(\.root) + fresh.notes.map(\.id)
    }

    private func withFreshIDs() -> MindMap {
        var ids: [ElementID: ElementID] = [:]
        for id in cells.keys { ids[id] = .random() }

        var result = MindMap()
        for cell in cells.values {
            let id = ids[cell.id]!
            result.cells[id] = Cell(
                id: id, content: cell.content,
                parent: cell.parent.flatMap { ids[$0] },
                children: cell.children.compactMap { ids[$0] })
        }
        result.trees = trees.map { Tree(root: ids[$0.root]!, origin: $0.origin) }
        result.notes = notes.map { Note(id: .random(), text: $0.text, origin: $0.origin) }
        return result
    }
}
