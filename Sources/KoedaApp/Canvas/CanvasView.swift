import AppKit
import KoedaModel
import KoedaScene

/// キャンバスで起きた入力の受け取り手。座標はすべてビュー座標。
@MainActor
protocol CanvasInputHandler: AnyObject {
    func mouseDown(at point: CGPoint, event: NSEvent)
    func mouseDragged(to point: CGPoint, event: NSEvent)
    func mouseUp(at point: CGPoint, event: NSEvent)
    func mouseMoved(to point: CGPoint)
    func mouseExited()
    func scroll(by delta: CGSize)
    func zoom(by factor: CGFloat, around point: CGPoint)
    func smartZoom(at point: CGPoint)
    /// 処理しなければ `false`。
    func handleKeyDown(_ event: NSEvent) -> Bool
    func handleKeyUp(_ event: NSEvent)
    func contextMenu(at point: CGPoint) -> NSMenu?
    func canvasDidResize()

    func dropUpdated(_ info: NSDraggingInfo, at point: CGPoint) -> NSDragOperation
    func dropExited()
    func performDrop(_ info: NSDraggingInfo, at point: CGPoint) -> Bool
}

/// `Scene` と `CanvasOverlay` を描き、入力を渡すだけのビュー。判断はしない。
final class CanvasView: NSView {
    weak var input: CanvasInputHandler?

    var scene: Scene { didSet { needsDisplay = true } }
    var camera = Camera() { didSet { if camera != oldValue { needsDisplay = true } } }
    var overlay = CanvasOverlay() {
        didSet {
            needsDisplay = true
            onOverlayChange?()
        }
    }
    var effects = CanvasEffects() { didSet { needsDisplay = true } }
    var onOverlayChange: (() -> Void)?
    var cursor = NSCursor.arrow { didSet { if cursor != oldValue { cursor.set() } } }
    var emptyMessage = ""

    private let renderer: SceneRenderer

    init(scene: Scene, images: ImageProviding) {
        self.scene = scene
        renderer = SceneRenderer(images: images)
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.isOpaque = true
        clipsToBounds = true
        focusRingType = .none
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) は使わない") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: 描画

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(.white)
        context.fill(bounds)

        let visible = camera.toCanvas(bounds)
        let scale = camera.zoom * (window?.backingScaleFactor ?? 2)
        let dragged = overlay.drag?.elements ?? []

        context.saveGState()
        context.scaleBy(x: camera.zoom, y: camera.zoom)
        context.translateBy(x: -camera.origin.x, y: -camera.origin.y)
        for ghost in effects.ghosts {
            renderer.draw(
                ghost.scene, in: context, visible: visible, scale: scale,
                options: .init(only: Set(ghost.effects.keys), effects: ghost.effects, includesOuterConnectors: true))
        }
        // 浮いて見えるのは手元の方だけ。元の場所に残る影は浮かせない。
        let resting = dragged.isEmpty ? effects.elements : effects.elements.filter { !dragged.contains($0.key) }
        renderer.draw(
            scene, in: context, visible: visible, scale: scale,
            options: .init(hiddenText: overlay.editing, dimmed: dragged, effects: resting))
        if let drag = overlay.drag {
            context.translateBy(x: drag.offset.width, y: drag.offset.height)
            renderer.draw(
                scene, in: context, visible: visible.offsetBy(dx: -drag.offset.width, dy: -drag.offset.height),
                scale: scale, options: .init(only: drag.elements, opacity: 0.9, effects: effects.elements))
        }
        context.restoreGState()

        overlay.draw(in: context, scene: scene, camera: camera, effects: effects)
        if scene.cells.isEmpty && scene.notes.isEmpty { drawEmptyMessage() }
    }

    private func drawEmptyMessage() {
        let text = NSAttributedString(string: emptyMessage, attributes: [
            .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor(white: 0.6, alpha: 1),
        ])
        let size = text.size()
        text.draw(at: CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        input?.canvasDidResize()
    }

    // MARK: マウスとトラックパッド

    private func point(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    override func mouseDown(with event: NSEvent) { input?.mouseDown(at: point(event), event: event) }
    override func mouseDragged(with event: NSEvent) { input?.mouseDragged(to: point(event), event: event) }
    override func mouseUp(with event: NSEvent) { input?.mouseUp(at: point(event), event: event) }
    override func otherMouseDown(with event: NSEvent) { input?.mouseDown(at: point(event), event: event) }
    override func otherMouseDragged(with event: NSEvent) { input?.mouseDragged(to: point(event), event: event) }
    override func otherMouseUp(with event: NSEvent) { input?.mouseUp(at: point(event), event: event) }
    override func mouseMoved(with event: NSEvent) { input?.mouseMoved(to: point(event)) }
    override func mouseExited(with event: NSEvent) { input?.mouseExited() }
    override func menu(for event: NSEvent) -> NSMenu? { input?.contextMenu(at: point(event)) }

    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            let step = event.hasPreciseScrollingDeltas ? 0.005 : 0.1
            input?.zoom(by: exp(event.scrollingDeltaY * step), around: point(event))
        } else {
            let step: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 16
            input?.scroll(by: CGSize(width: event.scrollingDeltaX * step, height: event.scrollingDeltaY * step))
        }
    }

    override func magnify(with event: NSEvent) {
        input?.zoom(by: 1 + event.magnification, around: point(event))
    }

    override func smartMagnify(with event: NSEvent) { input?.smartZoom(at: point(event)) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate],
            owner: self))
    }

    override func cursorUpdate(with event: NSEvent) { cursor.set() }

    // MARK: キーボード

    override func keyDown(with event: NSEvent) {
        if input?.handleKeyDown(event) != true { super.keyDown(with: event) }
    }

    override func keyUp(with event: NSEvent) { input?.handleKeyUp(event) }

    // MARK: アクセシビリティ

    /// 図の中の要素。キャンバスは 1 枚の絵なので、別に用意する必要がある。
    var accessibleElements: (() -> [Any])?

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .layoutArea }
    override func accessibilityLabel() -> String? { "キャンバス" }
    override func accessibilityChildren() -> [Any]? {
        (accessibleElements?() ?? []) + subviews.filter { !$0.isHidden }
    }

    // MARK: ドロップ

    private func point(_ info: NSDraggingInfo) -> CGPoint { convert(info.draggingLocation, from: nil) }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        input?.dropUpdated(sender, at: point(sender)) ?? []
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { input?.dropExited() }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        input?.performDrop(sender, at: point(sender)) ?? false
    }
}
