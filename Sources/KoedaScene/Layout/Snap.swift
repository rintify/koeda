import CoreGraphics
import KoedaModel

/// 揃ったことを示す線。
public struct SnapGuide: Equatable, Sendable {
    public var start: CGPoint
    public var end: CGPoint
}

/// 動かしているものを、ほかの要素の端や中央に吸い付ける。
public struct SnapResolver {
    private let frames: [CGRect]

    public init(scene: Scene, excluding moving: Set<ElementID>) {
        frames = scene.cells.filter { !moving.contains($0.id) }.map(\.frame)
            + scene.notes.filter { !moving.contains($0.id) }.map(\.frame)
    }

    /// `rect` を揃えるために足す移動量と、揃った線。`visible` の外にあるものには揃えない。
    public func snap(_ rect: CGRect, tolerance: CGFloat, visible: CGRect) -> (offset: CGSize, guides: [SnapGuide]) {
        let candidates = frames.filter { $0.intersects(visible) }
        let x = Self.nearest(rect.horizontal, candidates.map(\.horizontal), tolerance)
        let y = Self.nearest(rect.vertical, candidates.map(\.vertical), tolerance)
        let snapped = rect.offsetBy(dx: x ?? 0, dy: y ?? 0)

        var guides: [SnapGuide] = []
        if x != nil, let line = Self.guide(snapped.horizontal, snapped.vertical, candidates.map { ($0.horizontal, $0.vertical) }) {
            guides.append(.init(
                start: CGPoint(x: line.position, y: line.range.lowerBound), end: CGPoint(x: line.position, y: line.range.upperBound)))
        }
        if y != nil, let line = Self.guide(snapped.vertical, snapped.horizontal, candidates.map { ($0.vertical, $0.horizontal) }) {
            guides.append(.init(
                start: CGPoint(x: line.range.lowerBound, y: line.position), end: CGPoint(x: line.range.upperBound, y: line.position)))
        }
        return (CGSize(width: x ?? 0, height: y ?? 0), guides)
    }

    /// 端は端どうし、中央は中央どうしで揃える。混ぜると、意味のない位置で頻繁に引っかかる。
    private static func pairs(_ a: Span, _ b: Span) -> [(CGFloat, CGFloat)] {
        [(a.mid, b.mid), (a.min, b.min), (a.max, b.max), (a.min, b.max), (a.max, b.min)]
    }

    private static func nearest(_ moving: Span, _ others: [Span], _ tolerance: CGFloat) -> CGFloat? {
        var best: CGFloat?
        for other in others {
            for (from, to) in pairs(moving, other) where abs(to - from) <= min(tolerance, abs(best ?? .infinity)) {
                if best == nil || abs(to - from) < abs(best!) { best = to - from }
            }
        }
        return best
    }

    /// 揃った線のうち最初のものを、揃った要素すべてに届く長さで返す。
    private static func guide(
        _ moving: Span, _ movingCross: Span, _ others: [(Span, Span)]
    ) -> (position: CGFloat, range: ClosedRange<CGFloat>)? {
        var position: CGFloat?
        var (low, high) = (movingCross.min, movingCross.max)
        for (along, cross) in others {
            guard let match = pairs(moving, along).first(where: { abs($0.0 - $0.1) < 0.01 })?.0,
                abs(match - (position ?? match)) < 0.01
            else { continue }
            position = match
            (low, high) = (min(low, cross.min), max(high, cross.max))
        }
        return position.map { ($0, low...high) }
    }
}

private struct Span {
    var min: CGFloat
    var max: CGFloat
    var mid: CGFloat { (min + max) / 2 }
}

extension CGRect {
    fileprivate var horizontal: Span { Span(min: minX, max: maxX) }
    fileprivate var vertical: Span { Span(min: minY, max: maxY) }
}
