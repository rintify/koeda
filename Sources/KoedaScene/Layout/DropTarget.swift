import CoreGraphics
import KoedaModel

/// ドラッグしたものを離したときの行き先。
public enum DropTarget: Equatable, Sendable {
    /// `index` は、ドラッグ中のセルを除いた兄弟の中での位置。
    case child(of: ElementID, index: Int)
    case canvas
}

/// ポインタの位置から行き先を決める。
///
/// 判定にはドラッグ開始時の図をそのまま使う。途中で並べ替えると判定も動いてしまい、
/// 行き先がちらつくため。
public struct DropTargetResolver {
    private let scene: Scene
    private var children: [ElementID: [CGRect]] = [:]
    private var candidates: [Scene.CellItem] = []

    /// `dragging` には、動かすセルとその子孫をすべて渡す。
    public init(scene: Scene, dragging: Set<ElementID> = []) {
        self.scene = scene
        candidates = scene.cells.filter { !dragging.contains($0.id) }
        for item in candidates {
            if let parent = item.parent { children[parent, default: []].append(item.frame) }
        }
    }

    public func target(at point: CGPoint) -> DropTarget {
        if let target = targetOnCell(at: point) ?? targetInColumn(at: point) { return target }
        return .canvas
    }

    /// セルの上: 上端は前へ、下端は後ろへ、中央は子として。
    private func targetOnCell(at point: CGPoint) -> DropTarget? {
        guard let item = candidates.last(where: { $0.frame.contains(point) }) else { return nil }
        let position = (point.y - item.frame.minY) / item.frame.height
        if let parent = item.parent, position < 0.25 || position > 0.75,
            let index = children[parent]?.firstIndex(of: item.frame) {
            return .child(of: parent, index: position < 0.25 ? index : index + 1)
        }
        return .child(of: item.id, index: children[item.id]?.count ?? 0)
    }

    /// セルの外: 子が並ぶ列の中なら、上下の位置に合わせて間へ入れる。
    private func targetInColumn(at point: CGPoint) -> DropTarget? {
        let margin = scene.theme.siblingGap
        var best: (area: CGFloat, target: DropTarget)?
        for item in candidates {
            let siblings = children[item.id] ?? []
            var column = CGRect(
                x: item.frame.maxX, y: item.frame.minY, width: scene.theme.levelGap + scene.theme.cellMinWidth,
                height: item.frame.height)
            for frame in siblings { column = column.union(frame) }
            column = column.insetBy(dx: 0, dy: -margin)
            column.origin.x = item.frame.maxX
            guard column.contains(point) else { continue }

            // 重なったら、より狭い (より深い) 列を選ぶ。
            let area = column.width * column.height
            if best == nil || area < best!.area {
                let index = siblings.filter { $0.midY < point.y }.count
                best = (area, .child(of: item.id, index: index))
            }
        }
        return best?.target
    }

    /// 行き先を示す横線の位置。`canvas` には線を出さない。
    public func indicator(for target: DropTarget) -> CGRect? {
        guard case .child(let parent, let index) = target, let parentFrame = scene.frame(of: parent) else { return nil }
        let siblings = children[parent] ?? []
        let y: CGFloat
        if siblings.isEmpty {
            y = parentFrame.midY
        } else if index == 0 {
            y = siblings[0].minY - scene.theme.siblingGap / 2
        } else if index >= siblings.count {
            y = siblings[siblings.count - 1].maxY + scene.theme.siblingGap / 2
        } else {
            y = (siblings[index - 1].maxY + siblings[index].minY) / 2
        }
        return CGRect(x: parentFrame.maxX + scene.theme.levelGap, y: y, width: 96, height: 0)
    }
}
