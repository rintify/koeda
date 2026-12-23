import AppKit
import KoedaModel
import KoedaScene

/// 図の上に重ねる、保存されない表示 (選択枠、＋ボタン、ドラッグの案内など)。
struct CanvasOverlay {
    struct Drag {
        /// 動かしている要素。子孫も含む。
        var elements: Set<ElementID>
        /// ドラッグ開始からの移動量 (キャンバス座標)。
        var offset: CGSize
    }

    /// 離すとどこに入るか。
    struct DropHint {
        var parent: ElementID
        var line: CGRect
    }

    static let accent = NSColor(srgbRed: 0x0D / 255, green: 0x99 / 255, blue: 1, alpha: 1)

    var selection: Set<ElementID> = []
    var hovered: ElementID?
    var editing: ElementID?
    var marquee: CGRect?
    var drag: Drag?
    var dropHint: DropHint?
    /// ＋ボタンを出すセル。
    var addHandle: ElementID?
    var isAddHandleHovered = false

    // MARK: ＋ボタン

    private static let handleRadius: CGFloat = 10
    private static let handleDistance: CGFloat = 18

    static func addHandleFrame(for cell: CGRect, camera: Camera) -> CGRect {
        let frame = camera.toView(cell)
        return CGRect(
            x: frame.maxX + handleDistance - handleRadius, y: frame.midY - handleRadius,
            width: handleRadius * 2, height: handleRadius * 2)
    }

    // MARK: 描画

    /// ビュー座標で描く。線の太さが倍率に影響されないようにするため。
    func draw(in context: CGContext, scene: Scene, camera: Camera) {
        let hiddenDuringDrag = drag?.elements ?? []
        if let hovered, !selection.contains(hovered), drag == nil, hovered != editing {
            outline(hovered, width: 1, in: context, scene: scene, camera: camera)
        }
        for id in selection where !hiddenDuringDrag.contains(id) && id != editing {
            outline(id, width: 2, in: context, scene: scene, camera: camera)
        }
        if let editing { outline(editing, width: 2, in: context, scene: scene, camera: camera) }
        if let addHandle, let frame = scene.cell(addHandle)?.frame {
            drawAddHandle(in: Self.addHandleFrame(for: frame, camera: camera), context: context)
        }
        if let dropHint { draw(dropHint, in: context, scene: scene, camera: camera) }
        if let marquee {
            let rect = camera.toView(marquee)
            context.setFillColor(Self.accent.withAlphaComponent(0.1).cgColor)
            context.fill(rect)
            context.setStrokeColor(Self.accent.cgColor)
            context.setLineWidth(1)
            context.stroke(rect)
        }
    }

    private func outline(_ id: ElementID, width: CGFloat, in context: CGContext, scene: Scene, camera: Camera) {
        guard let frame = scene.frame(of: id) else { return }
        let rect = camera.toView(frame).insetBy(dx: -3, dy: -3)
        let radius = scene.cell(id) == nil ? 2 : scene.theme.cellCornerRadius * camera.zoom + 3
        strokeRounded(rect, radius: radius, width: width, in: context)
    }

    private func strokeRounded(_ rect: CGRect, radius: CGFloat, width: CGFloat, in context: CGContext) {
        let radius = min(radius, rect.width / 2, rect.height / 2)
        context.setStrokeColor(Self.accent.cgColor)
        context.setLineWidth(width)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.strokePath()
    }

    private func drawAddHandle(in rect: CGRect, context: CGContext) {
        context.setFillColor(isAddHandleHovered ? Self.accent.cgColor : .white)
        context.fillEllipse(in: rect)
        context.setStrokeColor(Self.accent.cgColor)
        context.setLineWidth(1.5)
        context.strokeEllipse(in: rect)

        context.setStrokeColor(isAddHandleHovered ? .white : Self.accent.cgColor)
        context.setLineCap(.round)
        let arm: CGFloat = 4
        context.move(to: CGPoint(x: rect.midX - arm, y: rect.midY))
        context.addLine(to: CGPoint(x: rect.midX + arm, y: rect.midY))
        context.move(to: CGPoint(x: rect.midX, y: rect.midY - arm))
        context.addLine(to: CGPoint(x: rect.midX, y: rect.midY + arm))
        context.strokePath()
    }

    /// 行き先の親を囲み、入る位置に線を引き、両者を矢印で結ぶ。
    private func draw(_ hint: DropHint, in context: CGContext, scene: Scene, camera: Camera) {
        guard let parent = scene.cell(hint.parent)?.frame else { return }
        outline(hint.parent, width: 2, in: context, scene: scene, camera: camera)

        context.saveGState()
        context.setStrokeColor(Self.accent.cgColor)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setLineWidth(4)
        let line = camera.toView(hint.line)
        context.move(to: CGPoint(x: line.minX + 4, y: line.midY))
        context.addLine(to: CGPoint(x: line.maxX, y: line.midY))
        context.strokePath()

        context.scaleBy(x: camera.zoom, y: camera.zoom)
        context.translateBy(x: -camera.origin.x, y: -camera.origin.y)
        context.setLineWidth(2 / camera.zoom)
        context.addPath(ConnectorRoute(from: parent, to: hint.line, theme: scene.theme).path())
        context.strokePath()
        context.restoreGState()
    }
}
