import CoreGraphics
import KoedaModel

/// セルの大きさから位置を決める。別の並べ方を足すときはこれを実装する。
public protocol LayoutEngine {
    /// すべてのセルとテキストの左上を返す。
    func origins(for map: MindMap, sizes: [ElementID: CGSize]) -> [ElementID: CGPoint]
}

/// ルートから右へ伸びる木。兄弟は縦に並び、親は子全体の上下中央に来る。
public struct RightwardTreeLayout: LayoutEngine {
    public var levelGap: CGFloat
    public var siblingGap: CGFloat
    public var treeGap: CGFloat

    public init(theme: Theme) {
        (levelGap, siblingGap, treeGap) = (theme.levelGap, theme.siblingGap, theme.treeGap)
    }

    public func origins(for map: MindMap, sizes: [ElementID: CGSize]) -> [ElementID: CGPoint] {
        var pass = Pass(map: map, sizes: sizes, levelGap: levelGap, siblingGap: siblingGap)
        for tree in map.trees { pass.measure(tree.root) }

        for tree in map.trees {
            if let origin = tree.origin { pass.placeTree(tree.root, at: origin) }
        }
        for note in map.notes {
            if let origin = note.origin { pass.place(note.id, at: origin) }
        }

        // 位置が未定のものは、置き終えた全体の下へ順に並べる。
        for tree in map.trees where tree.origin == nil {
            let corner = pass.nextFreeCorner(gap: treeGap)
            let inset = (pass.extents[tree.root]! - sizes[tree.root]!.height) / 2
            pass.placeTree(tree.root, at: CGPoint(x: corner.x, y: corner.y + inset))
        }
        for note in map.notes where note.origin == nil {
            pass.place(note.id, at: pass.nextFreeCorner(gap: treeGap))
        }
        return pass.origins
    }

    private struct Pass {
        let map: MindMap
        let sizes: [ElementID: CGSize]
        let levelGap: CGFloat
        let siblingGap: CGFloat
        /// 部分木が縦に占める長さ。
        var extents: [ElementID: CGFloat] = [:]
        var origins: [ElementID: CGPoint] = [:]
        var bounds = CGRect.null

        init(map: MindMap, sizes: [ElementID: CGSize], levelGap: CGFloat, siblingGap: CGFloat) {
            (self.map, self.sizes, self.levelGap, self.siblingGap) = (map, sizes, levelGap, siblingGap)
            extents.reserveCapacity(map.cells.count)
            origins.reserveCapacity(map.cells.count + map.notes.count)
        }

        @discardableResult
        mutating func measure(_ id: ElementID) -> CGFloat {
            var children: CGFloat = 0
            for child in map.cells[id]!.children { children += measure(child) }
            let extent = max(sizes[id]!.height, children + gaps(id))
            extents[id] = extent
            return extent
        }

        mutating func placeTree(_ root: ElementID, at origin: CGPoint) {
            let top = origin.y - (extents[root]! - sizes[root]!.height) / 2
            placeSubtree(root, x: origin.x, top: top)
        }

        private mutating func placeSubtree(_ id: ElementID, x: CGFloat, top: CGFloat) {
            let size = sizes[id]!
            let extent = extents[id]!
            place(id, at: CGPoint(x: x, y: top + (extent - size.height) / 2))

            let children = map.cells[id]!.children
            var childTop = top + (extent - children.reduce(gaps(id)) { $0 + extents[$1]! }) / 2
            for child in children {
                placeSubtree(child, x: x + size.width + levelGap, top: childTop)
                childTop += extents[child]! + siblingGap
            }
        }

        mutating func place(_ id: ElementID, at origin: CGPoint) {
            origins[id] = origin
            bounds = bounds.union(CGRect(origin: origin, size: sizes[id]!))
        }

        func nextFreeCorner(gap: CGFloat) -> CGPoint {
            bounds.isNull ? .zero : CGPoint(x: bounds.minX, y: bounds.maxY + gap)
        }

        private func gaps(_ id: ElementID) -> CGFloat {
            siblingGap * CGFloat(max(map.cells[id]!.children.count - 1, 0))
        }
    }
}
