import AppKit
import KoedaModel
import KoedaScene

/// 図の上に重ねる、保存されない表示 (選択、＋ボタン、ドラッグの案内など)。
///
/// 選択と指しているセルは枠で囲まず、セル自身を浮かせて示す。描くのは `SceneRenderer` で、
/// ここでは強さ (`lifts`) だけを決める。
struct CanvasOverlay {
    struct Drag {
        /// 動かしている要素。子孫も含む。
        var elements: Set<ElementID>
        /// ドラッグ開始からの移動量 (キャンバス座標)。
        var offset: CGSize
    }

    /// 離すとどこに入るか。
    struct DropHint: Equatable {
        var parent: ElementID
        var line: CGRect
    }

    /// 画像の大きさを変えている途中の表示。
    struct Resize: Equatable {
        var id: ElementID
        var size: CGSize
        /// 同じ幅に揃った、ほかの画像。
        var matches: Set<ElementID>
    }

    /// 操作の部品に使う色。図の線と同じ墨色にして、図になじませる。
    static let accent = NSColor(srgbRed: 0x1E / 255, green: 0x1E / 255, blue: 0x1E / 255, alpha: 1)
    /// 揃ったことを示す線の色。図の線と見分けが付くようにする。
    private static let guideColor = NSColor(srgbRed: 0xF2 / 255, green: 0x48 / 255, blue: 0x22 / 255, alpha: 1)

    var selection: Set<ElementID> = []
    var hovered: ElementID?
    var editing: ElementID?
    var marquee: CGRect?
    var drag: Drag?
    var dropHint: DropHint?
    var guides: [SnapGuide] = []
    var resize: Resize?
    /// ＋ボタンを出すセル。
    var addHandle: ElementID?
    var isAddHandleHovered = false
    /// 大きさを変えるつまみを出す画像セル。
    var resizeHandles: ElementID?

    /// 要素ごとの浮き上がりの強さ。
    var lifts: [ElementID: CGFloat] {
        var result = Dictionary(uniqueKeysWithValues: selection.map { ($0, CGFloat(1)) })
        if let hovered, drag == nil, result[hovered] == nil { result[hovered] = 0.4 }
        for id in resize?.matches ?? [] { result[id] = 0.7 }
        if let editing { result[editing] = 1 }
        if let dropHint { result[dropHint.parent] = 1 }
        return result
    }

    // MARK: ＋ボタンとつまみ

    private static let handleRadius: CGFloat = 10
    private static let handleDistance: CGFloat = 20

    static func addHandleFrame(for cell: CGRect, camera: Camera) -> CGRect {
        let frame = camera.toView(cell)
        return CGRect(
            x: frame.maxX + handleDistance - handleRadius, y: frame.midY - handleRadius,
            width: handleRadius * 2, height: handleRadius * 2)
    }

    /// セルは左端の位置が決まっているので、つまみは動かせる右側の角だけに出す。
    static func resizeHandleFrames(for cell: CGRect, camera: Camera) -> [CGRect] {
        let frame = camera.toView(cell)
        return [frame.minY, frame.maxY].map { y in
            CGRect(x: frame.maxX, y: y, width: 0, height: 0).insetBy(dx: -5, dy: -5)
        }
    }

    // MARK: 描画

    /// ビュー座標で描く。線の太さが倍率に影響されないようにするため。
    func draw(in context: CGContext, scene: Scene, camera: Camera, effects: CanvasEffects) {
        if let addHandle, let frame = scene.cell(addHandle)?.frame {
            drawAddHandle(in: Self.addHandleFrame(for: frame, camera: camera), scale: effects.addHandle, context: context)
        }
        if let id = resize?.id ?? resizeHandles, let frame = scene.cell(id)?.frame {
            for rect in Self.resizeHandleFrames(for: frame, camera: camera) { drawResizeHandle(in: rect, context: context) }
        }
        if let resize, let frame = scene.cell(resize.id)?.frame {
            drawLabel(resize, below: camera.toView(frame))
        }
        if let dropHint { draw(dropHint, progress: effects.dropHint, in: context, scene: scene, camera: camera) }
        for guide in guides { draw(guide, in: context, camera: camera) }
        if let marquee {
            let rect = camera.toView(marquee)
            let radius = min(6, rect.width / 2, rect.height / 2)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.setFillColor(Self.accent.withAlphaComponent(0.06).cgColor)
            context.fillPath()
        }
    }

    private func drawAddHandle(in rect: CGRect, scale: CGFloat, context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        let scale = max(scale, 0.01) * (isAddHandleHovered ? 1.15 : 1)
        context.translateBy(x: rect.midX, y: rect.midY)
        context.scaleBy(x: scale, y: scale)

        let radius = Self.handleRadius
        context.setFillColor(isAddHandleHovered ? Self.accent.cgColor : .white)
        context.setStrokeColor(Self.accent.cgColor)
        context.setLineWidth(1.5)
        context.addEllipse(in: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
        context.drawPath(using: .fillStroke)

        context.setStrokeColor(isAddHandleHovered ? .white : Self.accent.cgColor)
        context.setLineCap(.round)
        let arm: CGFloat = 4
        context.move(to: CGPoint(x: -arm, y: 0))
        context.addLine(to: CGPoint(x: arm, y: 0))
        context.move(to: CGPoint(x: 0, y: -arm))
        context.addLine(to: CGPoint(x: 0, y: arm))
        context.strokePath()
    }

    private func drawResizeHandle(in rect: CGRect, context: CGContext) {
        context.setFillColor(.white)
        context.setStrokeColor(Self.accent.cgColor)
        context.setLineWidth(1.5)
        context.addEllipse(in: rect)
        context.drawPath(using: .fillStroke)
    }

    private func drawLabel(_ resize: Resize, below cell: CGRect) {
        let size = "\(Int(resize.size.width.rounded())) × \(Int(resize.size.height.rounded()))"
        let text = NSAttributedString(string: size, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.white,
        ])
        let textSize = text.size()
        let rect = CGRect(
            x: cell.midX - textSize.width / 2 - 8, y: cell.maxY + 12, width: textSize.width + 16, height: textSize.height + 6)
        Self.accent.setFill()
        NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
        text.draw(at: CGPoint(x: rect.minX + 8, y: rect.minY + 3))
    }

    private func draw(_ guide: SnapGuide, in context: CGContext, camera: Camera) {
        let (start, end) = (camera.toView(guide.start), camera.toView(guide.end))
        context.setStrokeColor(Self.guideColor.cgColor)
        context.setLineWidth(1)
        context.move(to: start)
        context.addLine(to: end)
        context.strokePath()
    }

    /// 入る位置に仮のセルを置き、親から矢印を伸ばす。
    private func draw(
        _ hint: DropHint, progress: CGFloat, in context: CGContext, scene: Scene, camera: Camera
    ) {
        guard let parent = scene.cell(hint.parent)?.frame else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.setStrokeColor(Self.accent.cgColor)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        let line = camera.toView(hint.line)
        context.setAlpha(progress)
        context.setLineWidth(5)
        context.move(to: CGPoint(x: line.minX + 5, y: line.midY))
        context.addLine(to: CGPoint(x: line.minX + 5 + (line.width - 5) * progress, y: line.midY))
        context.strokePath()

        context.setAlpha(1)
        context.scaleBy(x: camera.zoom, y: camera.zoom)
        context.translateBy(x: -camera.origin.x, y: -camera.origin.y)
        context.setLineWidth(2.5 / camera.zoom)
        context.addPath(ConnectorRoute(from: parent, to: hint.line, theme: scene.theme).path(progress: progress))
        context.strokePath()
    }
}
