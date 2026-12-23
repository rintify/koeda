import CoreGraphics
import KoedaModel

/// 矢印キーで隣のセルへ移るときの行き先。見た目の位置で決める。
public struct SpatialNavigator {
    public enum Direction: Sendable { case left, right, up, down }

    private let map: MindMap
    private let scene: Scene

    public init(map: MindMap, scene: Scene) {
        (self.map, self.scene) = (map, scene)
    }

    public func neighbor(of id: ElementID, toward direction: Direction) -> ElementID? {
        guard let cell = map.cells[id], let frame = scene.frame(of: id) else { return nil }
        switch direction {
        case .left:
            return cell.parent
        case .right:
            return cell.children.min { abs(midY($0) - frame.midY) < abs(midY($1) - frame.midY) }
        case .up, .down:
            // 左端の揃ったもの (= 兄弟やいとこ) を優先しつつ、一番近いものを選ぶ。
            let sign: CGFloat = direction == .up ? -1 : 1
            func distance(_ item: Scene.CellItem) -> CGFloat {
                (item.frame.midY - frame.midY) * sign + abs(item.frame.minX - frame.minX) * 2
            }
            return scene.cells
                .filter { ($0.frame.midY - frame.midY) * sign > 0.5 }
                .min { distance($0) < distance($1) }?.id
        }
    }

    private func midY(_ id: ElementID) -> CGFloat { scene.frame(of: id)?.midY ?? 0 }
}
