import AppKit
import KoedaModel
import KoedaScene

/// 選んだセルとテキストを動かす。
///
/// セルを別のセルの上や兄弟の間で離すとそこへ移り、何もない場所で離すと独立した木になる。
final class MoveInteraction: MouseInteraction {
    let autoscrolls = true

    private static let threshold: CGFloat = 4

    private unowned let host: InteractionHost
    private let start: CGPoint
    private let startInView: CGPoint
    /// 部分木の一番上にあるセルだけ。
    private let cells: [ElementID]
    private let notes: [ElementID]
    private let elements: Set<ElementID>
    private let resolver: DropTargetResolver
    private let onClick: () -> Void
    private var offset = CGSize.zero
    private var target = DropTarget.canvas
    private var hasMoved = false

    /// `onClick` は、動かさずに離したときに呼ばれる。
    init(host: InteractionHost, start: CGPoint, onClick: @escaping () -> Void) {
        let map = host.store.map
        self.host = host
        self.start = host.canvas.camera.toCanvas(start)
        startInView = start
        self.onClick = onClick
        cells = map.topmostCells(in: host.selection)
        notes = map.notes.map(\.id).filter(host.selection.contains)
        elements = Set(cells.flatMap(map.subtree)).union(notes)
        resolver = DropTargetResolver(scene: host.canvas.scene, dragging: elements)
    }

    func dragged(to point: CGPoint, modifiers: NSEvent.ModifierFlags) {
        if !hasMoved {
            guard hypot(point.x - startInView.x, point.y - startInView.y) >= Self.threshold else { return }
            hasMoved = true
            host.canvas.cursor = .closedHand
        }
        let current = host.canvas.camera.toCanvas(point)
        offset = CGSize(width: current.x - start.x, height: current.y - start.y)
        // ⌘ を押している間は、近くの木に吸い付かせず自由に置ける。
        target = cells.isEmpty || modifiers.contains(.command) ? .canvas : resolver.target(at: current)

        host.canvas.overlay.drag = .init(elements: elements, offset: offset)
        host.canvas.overlay.dropHint = dropHint
    }

    private var dropHint: CanvasOverlay.DropHint? {
        guard case .child(let parent, _) = target, let line = resolver.indicator(for: target) else { return nil }
        return .init(parent: parent, line: line)
    }

    func ended() {
        guard hasMoved else { return onClick() }
        let scene = host.canvas.scene
        func movedOrigin(_ id: ElementID) -> CGPoint? {
            scene.frame(of: id).map { CGPoint(x: $0.minX + offset.width, y: $0.minY + offset.height) }
        }
        // 浮いて見えている位置から動き出すよう、描画側の図も合わせてずらしておく。
        host.canvas.scene = scene.moved(
            from: Dictionary(uniqueKeysWithValues: elements.compactMap { id in movedOrigin(id).map { (id, $0) } }),
            progress: 0)
        cancelled()

        do {
            try host.store.edit("移動") { map in
                for id in notes { try map.updateNote(id) { $0.origin = movedOrigin(id) } }
                switch target {
                case .canvas:
                    for id in cells { try map.moveToCanvas(id, at: movedOrigin(id)) }
                case .child(let parent, let index):
                    try map.move(cells, under: parent, at: index)
                }
            }
        } catch {
            NSSound.beep()
        }
        // 元と同じ場所に落としたときは変更通知が来ないので、ここで図を戻す。
        host.refresh(animated: true)
    }

    func cancelled() {
        host.canvas.overlay.drag = nil
        host.canvas.overlay.dropHint = nil
    }
}
