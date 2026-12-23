import CoreGraphics
import CoreText
import KoedaModel

public protocol ImageProviding {
    /// `pixelSize` 以上の大きさで描ける画像。まだ用意できなければ `nil`。
    func image(for asset: String, pixelSize: CGSize) -> CGImage?
}

/// 要素 1 つにかける、保存されない演出。
public struct ElementEffect: Equatable {
    /// 親からの矢印がどこまで伸びているか (0...1)。
    public var connector: CGFloat = 1
    public var scale: CGFloat = 1
    public var opacity: CGFloat = 1
    /// 浮き上がりの強さ (0...1)。選択や、指していることを示す。
    public var lift: CGFloat = 0
    /// 色が変わる途中の色。
    public var style: CellStyle?

    public init() {}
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
        public var effects: [ElementID: ElementEffect] = [:]
        /// `only` に入っていない親からの矢印も描く。
        public var includesOuterConnectors = false

        public init(
            hiddenText: ElementID? = nil, dimmed: Set<ElementID> = [], only: Set<ElementID>? = nil,
            opacity: CGFloat = 1, effects: [ElementID: ElementEffect] = [:], includesOuterConnectors: Bool = false
        ) {
            (self.hiddenText, self.dimmed, self.only, self.opacity) = (hiddenText, dimmed, only, opacity)
            (self.effects, self.includesOuterConnectors) = (effects, includesOuterConnectors)
        }
    }

    fileprivate static let dimmedAlpha: CGFloat = 0.3
    /// 画面上でこれより小さい文字は読めないので描かない。
    private static let minimumTextSize: CGFloat = 2.5
    /// 影は重いので、これより多く浮いているときは省く。
    private static let maximumShadows = 60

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
        let castsShadow = options.effects.count <= Self.maximumShadows
        for item in scene.cells where item.frame.intersects(visible) && options.includes(item.id) {
            let effect = options.effects[item.id]
            context.setAlpha(options.alpha(of: item.id))
            // 矢印の先から生えるように、子は左端を、ルートは中央を軸にする。
            let anchor = CGPoint(x: item.parent == nil ? item.frame.midX : item.frame.minX, y: item.frame.midY)
            scaled(effect, around: anchor, in: context) {
                draw(
                    item, theme: scene.theme, in: context, scale: scale, showsText: options.hiddenText != item.id,
                    effect: effect, castsShadow: castsShadow)
            }
        }
        for item in scene.notes where item.frame.intersects(visible) && options.includes(item.id) {
            let effect = options.effects[item.id]
            context.setAlpha(options.alpha(of: item.id))
            if let lift = effect?.lift, lift > 0.01 { drawNoteLift(item, lift: lift, theme: scene.theme, in: context) }
            guard options.hiddenText != item.id else { continue }
            scaled(effect, around: CGPoint(x: item.frame.midX, y: item.frame.midY), in: context) {
                draw(item.text, color: item.color, in: item.frame, context: context, scale: scale)
            }
        }
    }

    private func scaled(_ effect: ElementEffect?, around anchor: CGPoint, in context: CGContext, _ body: () -> Void) {
        guard let scale = effect?.scale, scale != 1 else { return body() }
        context.saveGState()
        context.translateBy(x: anchor.x, y: anchor.y)
        context.scaleBy(x: max(scale, 0.01), y: max(scale, 0.01))
        context.translateBy(x: -anchor.x, y: -anchor.y)
        body()
        context.restoreGState()
    }

    /// 枠のない文字は、淡い下地で示す。
    private func drawNoteLift(_ item: Scene.NoteItem, lift: CGFloat, theme: Theme, in context: CGContext) {
        let rect = item.frame.insetBy(dx: -theme.noteLiftPadding.width, dy: -theme.noteLiftPadding.height)
        let radius = min(theme.cellCornerRadius, rect.height / 2, rect.width / 2)
        context.setFillColor(item.color.cgColor.copy(alpha: 0.08 * lift)!)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }

    private func drawConnectors(_ scene: Scene, in context: CGContext, visible: CGRect, options: Options) {
        context.setLineWidth(scene.theme.connectorWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor(scene.theme.connectorColor.cgColor)
        // 同じ親から出る線は途中まで重なる。1 本ずつ描くと重なりが濃くなるので、親ごとにまとめて描く。
        var bundles: [ConnectorBundle: CGMutablePath] = [:]
        for item in scene.cells {
            guard let parent = item.parent, options.includes(item.id),
                options.includesOuterConnectors || options.includes(parent),
                let route = scene.connector(to: item), route.bounds.intersects(visible)
            else { continue }
            let bundle = ConnectorBundle(parent: parent, alpha: options.connectorAlpha(of: item.id))
            let path = bundles[bundle] ?? CGMutablePath()
            path.addPath(route.path(progress: options.effects[item.id]?.connector ?? 1))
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
        _ item: Scene.CellItem, theme: Theme, in context: CGContext, scale: CGFloat, showsText: Bool,
        effect: ElementEffect?, castsShadow: Bool
    ) {
        let style = effect?.style ?? item.style
        let lift = effect?.lift ?? 0
        let path = CGPath(
            roundedRect: item.frame, cornerWidth: theme.cellCornerRadius, cornerHeight: theme.cellCornerRadius,
            transform: nil)
        context.setFillColor(style.fill.cgColor)
        context.setStrokeColor(style.stroke.cgColor)
        // 縮小しても選択が分かるよう、足す太さは画面上で 2 ピクセルを下回らせない。
        context.setLineWidth(theme.cellStrokeWidth + lift * max(theme.liftStrokeWidth, 2 / scale))
        if lift > 0.01, castsShadow {
            // 影の大きさと向きは座標変換を受けないので、自分で倍率を掛け、画面の下へ落とす。
            let down: CGFloat = context.convertToDeviceSpace(CGSize(width: 0, height: 1)).height < 0 ? -1 : 1
            context.saveGState()
            context.setShadow(
                offset: CGSize(width: 0, height: down * theme.liftShadowOffset * lift * scale),
                blur: theme.liftShadowRadius * lift * scale,
                color: style.stroke.cgColor.copy(alpha: theme.liftShadowAlpha * lift))
            context.addPath(path)
            context.fillPath()
            context.restoreGState()
        }
        context.addPath(path)
        context.drawPath(using: .fillStroke)

        if let image = item.image {
            let frame = image.frame.offsetBy(dx: item.frame.minX, dy: item.frame.minY)
            draw(image.reference, in: frame, context: context, scale: scale)
        }
        if let text = item.text, showsText {
            let frame = item.textFrame.offsetBy(dx: item.frame.minX, dy: item.frame.minY)
            draw(text, color: style.text, in: frame, context: context, scale: scale)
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
    fileprivate func connectorAlpha(of id: ElementID) -> CGFloat {
        opacity * (dimmed.contains(id) ? SceneRenderer.dimmedAlpha : 1)
    }
    fileprivate func alpha(of id: ElementID) -> CGFloat { connectorAlpha(of: id) * (effects[id]?.opacity ?? 1) }
}
