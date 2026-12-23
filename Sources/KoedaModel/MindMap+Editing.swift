import CoreGraphics
import Foundation

public enum MindMapError: Error, Equatable, LocalizedError {
    case notFound(ElementID)
    case duplicateID(ElementID)
    case cyclicMove(ElementID)
    case tooDeep

    public var errorDescription: String? {
        switch self {
        case .notFound(let id): "ID「\(id)」の要素が見つかりません。"
        case .duplicateID(let id): "ID「\(id)」はすでに使われています。"
        case .cyclicMove(let id): "セル「\(id)」を自分自身の子孫へは移せません。"
        case .tooDeep: "木の深さは \(MindMap.maximumDepth) 段までです。"
        }
    }
}

// MARK: - セル

extension MindMap {
    @discardableResult
    public mutating func addRoot(
        _ content: CellContent, at origin: CGPoint?, id: ElementID = .random()
    ) throws -> ElementID {
        try requireUnused(id)
        cells[id] = Cell(id: id, content: content)
        trees.append(Tree(root: id, origin: origin))
        return id
    }

    /// `index` を省くと末尾に加える。範囲外の値は端に丸める。
    @discardableResult
    public mutating func addChild(
        _ content: CellContent, to parent: ElementID, at index: Int? = nil, id: ElementID = .random()
    ) throws -> ElementID {
        try requireUnused(id)
        try requireCell(parent)
        guard depth(of: parent) < Self.maximumDepth else { throw MindMapError.tooDeep }
        cells[id] = Cell(id: id, content: content)
        attach([id], to: parent, at: index)
        return id
    }

    public mutating func updateCell(_ id: ElementID, _ change: (inout CellContent) -> Void) throws {
        try requireCell(id)
        change(&cells[id]!.content)
    }

    /// 画像の表示幅を変える。`nil` なら自動の大きさに戻す。画像のないセルには何もしない。
    public mutating func setImageWidth(_ width: CGFloat?, of id: ElementID) throws {
        try updateCell(id) { $0.image?.displayWidth = width }
    }

    /// セルを部分木ごと別の親へ移す。`index` は、移すセルを取り除いた後の兄弟の中での位置。
    public mutating func move(_ ids: [ElementID], under parent: ElementID, at index: Int? = nil) throws {
        try requireCell(parent)
        try ids.forEach(requireCell)
        let moving = topmostCells(in: ids)
        let parentDepth = depth(of: parent)
        for id in moving {
            if isInSubtree(parent, of: id) { throw MindMapError.cyclicMove(id) }
            if parentDepth + height(of: id) > Self.maximumDepth { throw MindMapError.tooDeep }
        }
        moving.forEach { detach($0) }
        attach(moving, to: parent, at: index)
    }

    /// セルを部分木ごとキャンバス上の位置へ移す。子だったセルは独立した木になる。
    public mutating func moveToCanvas(_ id: ElementID, at origin: CGPoint?) throws {
        try requireCell(id)
        if let index = trees.firstIndex(where: { $0.root == id }) {
            trees[index].origin = origin
        } else {
            detach(id)
            trees.append(Tree(root: id, origin: origin))
        }
    }

    private mutating func attach(_ ids: [ElementID], to parent: ElementID, at index: Int?) {
        for id in ids { cells[id]!.parent = parent }
        let count = cells[parent]!.children.count
        cells[parent]!.children.insert(contentsOf: ids, at: min(max(index ?? count, 0), count))
    }

    private mutating func detach(_ id: ElementID) {
        if let parent = cells[id]?.parent {
            cells[parent]!.children.removeAll { $0 == id }
            cells[id]!.parent = nil
        } else {
            trees.removeAll { $0.root == id }
        }
    }
}

// MARK: - テキスト

extension MindMap {
    @discardableResult
    public mutating func addNote(_ text: String, at origin: CGPoint?, id: ElementID = .random()) throws -> ElementID {
        try requireUnused(id)
        notes.append(Note(id: id, text: text, origin: origin))
        return id
    }

    public mutating func updateNote(_ id: ElementID, _ change: (inout Note) -> Void) throws {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { throw MindMapError.notFound(id) }
        change(&notes[index])
    }
}

// MARK: - セルとテキストの両方

extension MindMap {
    /// セルは部分木ごと消える。
    public mutating func remove(_ ids: some Sequence<ElementID>) {
        let ids = Set(ids)
        for id in topmostCells(in: ids) {
            let removed = subtree(of: id)
            detach(id)
            removed.forEach { cells[$0] = nil }
        }
        notes.removeAll { ids.contains($0.id) }
    }

    /// 文字だけを差し替える。セルとテキストのどちらでもよい。
    public mutating func setText(_ text: String, of id: ElementID) throws {
        if cells[id] != nil {
            try updateCell(id) { $0.text = text }
        } else {
            try updateNote(id) { $0.text = text }
        }
    }

    public func text(of id: ElementID) -> String? {
        cells[id]?.content.text ?? note(id)?.text
    }

    public var hasUnplacedElements: Bool {
        trees.contains { $0.origin == nil } || notes.contains { $0.origin == nil }
    }

    /// 位置が未定の木とテキストに、レイアウトが選んだ位置を書き込む。
    public mutating func pinOrigins(_ origin: (ElementID) -> CGPoint?) {
        for index in trees.indices where trees[index].origin == nil {
            trees[index].origin = origin(trees[index].root)
        }
        for index in notes.indices where notes[index].origin == nil {
            notes[index].origin = origin(notes[index].id)
        }
    }

    private func requireUnused(_ id: ElementID) throws {
        if contains(id) { throw MindMapError.duplicateID(id) }
    }

    private func requireCell(_ id: ElementID) throws {
        if cells[id] == nil { throw MindMapError.notFound(id) }
    }
}
