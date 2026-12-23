import AppKit
import KoedaModel
import KoedaScene

/// 選んだセルとテキストを動かす。
///
/// セルを別のセルの上や兄弟の間で離すとそこへ移り、何もない場所で離すと独立した木になる。
final class MoveInteraction: MouseInteraction {
    let autoscrolls = true

    private static let threshold: CGFloat = 4
    private static let snapDistance: CGFloat = 6

    private unowned let host: InteractionHost
    private let start: CGPoint
    private let startInView: CGPoint
    /// 部分木の一番上にあるセルだけ。
    private let cells: [ElementID]
    private let notes: [ElementID]
    private let elements: Set<ElementID>
    private let resolver: DropTargetResolver
    private let snapResolver: SnapResolver
    /// 揃える基準にする範囲。枝全体ではなく、つかんだ要素だけで決める。
    private let anchor: CGRect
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
        snapResolver = SnapResolver(scene: host.canvas.scene, excluding: elements)
        anchor = (cells + notes).compactMap(host.canvas.scene.frame).reduce(CGRect.null) { $0.union($1) }
    }

    func dragged(to point: CGPoint, modifiers: NSEvent.ModifierFlags) {
        if !hasMoved {
            guard hypot(point.x - startInView.x, point.y - startInView.y) >= Self.threshold else { return }
            hasMoved = true
            host.canvas.cursor = .closedHand
        }
        let current = host.canvas.camera.toCanvas(point)
        offset = CGSize(width: current.x - start.x, height: current.y - start.y)
        // ⌘ を押している間は、近くの木にも揃う線にも吸い付かせず、自由に置ける。
        target = cells.isEmpty || modifiers.contains(.command) ? .canvas : resolver.target(at: current)

        let guides = target == .canvas && !modifiers.contains(.command) ? snap() : []
        if !guides.isEmpty, guides != host.canvas.overlay.guides { Haptics.align() }
        host.canvas.overlay.guides = guides
        host.canvas.overlay.drag = .init(elements: elements, offset: offset)
        host.canvas.overlay.dropHint = dropHint
    }

    /// ほかの要素と揃う位置へ `offset` を寄せる。
    private func snap() -> [SnapGuide] {
        let camera = host.canvas.camera
        let result = snapResolver.snap(
            anchor.offsetBy(dx: offset.width, dy: offset.height), tolerance: Self.snapDistance / camera.zoom,
            visible: camera.toCanvas(host.canvas.bounds))
        offset.width += result.offset.width
        offset.height += result.offset.height
        return result.guides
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
        host.canvas.overlay.guides = []
    }
}
