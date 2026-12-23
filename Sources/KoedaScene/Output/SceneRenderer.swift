import CoreGraphics
import CoreText
import KoedaModel

public protocol ImageProviding {
    /// `pixelSize` 以上の大きさで描ける画像。まだ用意できなければ `nil`。
    func image(for asset: String, pixelSize: CGSize) -> CGImage?
}

/// `Scene` を Core Graphics で描く。y が下向きの座標系を前提とする。
public struct SceneRenderer {
    public struct Options {
        /// 編集中のため、文字を描かない要素。
        public var hiddenText: ElementID?
        /// 薄く描く要素。
        public var dimmed: Set<ElementID> = []
        /// 指定すると、この要素だけを描く。
        public var only: Set<ElementID>?
        /// 全体の濃さ。
        public var opacity: CGFloat = 1

        public init(
            hiddenText: ElementID? = nil, dimmed: Set<ElementID> = [], only: Set<ElementID>? = nil, opacity: CGFloat = 1
        ) {
            (self.hiddenText, self.dimmed, self.only, self.opacity) = (hiddenText, dimmed, only, opacity)
        }
    }

    fileprivate static let dimmedAlpha: CGFloat = 0.3
    /// 画面上でこれより小さい文字は読めないので描かない。
    private static let minimumTextSize: CGFloat = 2.5

    private let images: ImageProviding

    public init(images: ImageProviding) {
        self.images = images
    }

    /// `visible` の外にあるものは描かない。`scale` は 1pt あたりのピクセル数。
    public func draw(
        _ scene: Scene, in context: CGContext, visible: CGRect, scale: CGFloat, options: Options = Options()
    ) {
        context.saveGState()
        defer { context.restoreGState() }
        drawConnectors(scene, in: context, visible: visible, options: options)
        for item in scene.cells where item.frame.intersects(visible) && options.includes(item.id) {
            context.setAlpha(options.alpha(of: item.id))
            draw(item, theme: scene.theme, in: context, scale: scale, showsText: options.hiddenText != item.id)
        }
        for item in scene.notes where item.frame.intersects(visible) && options.includes(item.id) {
            guard options.hiddenText != item.id else { continue }
            context.setAlpha(options.alpha(of: item.id))
            draw(item.text, color: item.color, in: item.frame, context: context, scale: scale)
        }
    }

    private func drawConnectors(_ scene: Scene, in context: CGContext, visible: CGRect, options: Options) {
        context.setLineWidth(scene.theme.connectorWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor(scene.theme.connectorColor.cgColor)
        // 同じ親から出る線は途中まで重なる。1 本ずつ描くと重なりが濃くなるので、親ごとにまとめて描く。
        var bundles: [ConnectorBundle: CGMutablePath] = [:]
        for item in scene.cells {
            guard let parent = item.parent, options.includes(item.id), options.includes(parent),
                let route = scene.connector(to: item), route.bounds.intersects(visible)
            else { continue }
            let bundle = ConnectorBundle(parent: parent, alpha: options.alpha(of: item.id))
            let path = bundles[bundle] ?? CGMutablePath()
            path.addPath(route.path())
            bundles[bundle] = path
        }
        for (bundle, path) in bundles {
            context.setAlpha(bundle.alpha)
            context.addPath(path)
            context.strokePath()
        }
    }

    private struct ConnectorBundle: Hashable {
        let parent: ElementID
        let alpha: CGFloat
    }

    private func draw(
        _ item: Scene.CellItem, theme: Theme, in context: CGContext, scale: CGFloat, showsText: Bool
    ) {
        context.setFillColor(item.style.fill.cgColor)
        context.setStrokeColor(item.style.stroke.cgColor)
        context.setLineWidth(theme.cellStrokeWidth)
        context.addPath(CGPath(
            roundedRect: item.frame, cornerWidth: theme.cellCornerRadius, cornerHeight: theme.cellCornerRadius,
            transform: nil))
        context.drawPath(using: .fillStroke)

        if let image = item.image {
            let frame = image.frame.offsetBy(dx: item.frame.minX, dy: item.frame.minY)
            draw(image.reference, in: frame, context: context, scale: scale)
        }
        if let text = item.text, showsText {
            let frame = item.textFrame.offsetBy(dx: item.frame.minX, dy: item.frame.minY)
            draw(text, color: item.style.text, in: frame, context: context, scale: scale)
        }
    }

    private func draw(_ reference: ImageReference, in frame: CGRect, context: CGContext, scale: CGFloat) {
        let pixelSize = CGSize(width: frame.width * scale, height: frame.height * scale)
        guard let image = images.image(for: reference.asset, pixelSize: pixelSize) else {
            context.setFillColor(CGColor(gray: 0.5, alpha: 0.15))
            context.fill(frame)
            return
        }
        context.saveGState()
        context.translateBy(x: frame.minX, y: frame.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(origin: .zero, size: frame.size))
        context.restoreGState()
    }

    private func draw(_ text: TextBlock, color: RGB, in frame: CGRect, context: CGContext, scale: CGFloat) {
        guard text.style.size * scale >= Self.minimumTextSize else { return }
        context.setFillColor(color.cgColor)
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for index in text.lines.indices {
            let origin = text.origin(ofLine: index, in: frame.width)
            context.textPosition = CGPoint(x: frame.minX + origin.x, y: frame.minY + origin.y)
            CTLineDraw(text.lines[index].ctLine, context)
        }
    }
}

extension SceneRenderer.Options {
    fileprivate func includes(_ id: ElementID) -> Bool { only?.contains(id) ?? true }
    fileprivate func alpha(of id: ElementID) -> CGFloat { opacity * (dimmed.contains(id) ? SceneRenderer.dimmedAlpha : 1) }
}
