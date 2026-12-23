import CoreGraphics

/// 親の右端から子の左端へ、角を丸めて直角に曲がる矢印。
public struct ConnectorRoute {
    /// 曲がり角を含む通り道。始点・終点と、折れる場合は途中の 2 点。
    let points: [CGPoint]
    let radius: CGFloat
    let arrowSize: CGFloat

    public init(from parent: CGRect, to child: CGRect, theme: Theme) {
        let start = CGPoint(x: parent.maxX, y: parent.midY)
        let end = CGPoint(x: child.minX, y: child.midY)
        let drop = abs(end.y - start.y)
        if drop < 0.5 {
            points = [start, CGPoint(x: end.x, y: start.y)]
        } else {
            let middle = (start.x + end.x) / 2
            points = [start, CGPoint(x: middle, y: start.y), CGPoint(x: middle, y: end.y), end]
        }
        radius = min(theme.connectorCornerRadius, drop / 2, abs(end.x - start.x) / 2)
        arrowSize = theme.arrowSize
    }

    /// 線と矢じりをまとめたパス。塗らずに線だけで描く。
    public func path() -> CGPath {
        let path = CGMutablePath()
        path.move(to: points[0])
        if points.count == 4 {
            path.addArc(tangent1End: points[1], tangent2End: points[2], radius: radius)
            path.addArc(tangent1End: points[2], tangent2End: points[3], radius: radius)
        }
        let tip = points[points.count - 1]
        path.addLine(to: tip)
        path.move(to: CGPoint(x: tip.x - arrowSize, y: tip.y - arrowSize))
        path.addLine(to: tip)
        path.addLine(to: CGPoint(x: tip.x - arrowSize, y: tip.y + arrowSize))
        return path
    }

    /// 始点から `progress` (0...1) まで伸びた途中の矢印。矢じりは先端に付いて、進む向きを向く。
    public func path(progress: CGFloat) -> CGPath {
        guard progress < 1 else { return path() }
        let path = CGMutablePath()
        guard progress > 0 else { return path }

        let outline = flattened()
        let lengths = zip(outline, outline.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        var remaining = lengths.reduce(0, +) * progress
        let total = remaining
        var tip = outline[0]
        var direction = CGVector(dx: 1, dy: 0)
        path.move(to: tip)
        for (index, length) in lengths.enumerated() where length > 0 {
            let (from, to) = (outline[index], outline[index + 1])
            let ratio = min(remaining / length, 1)
            direction = CGVector(dx: (to.x - from.x) / length, dy: (to.y - from.y) / length)
            tip = CGPoint(x: from.x + (to.x - from.x) * ratio, y: from.y + (to.y - from.y) * ratio)
            path.addLine(to: tip)
            remaining -= length
            if remaining <= 0 { break }
        }
        // 伸び始めに矢じりだけが飛び出さないよう、長さに合わせて育てる。
        let size = min(arrowSize, total)
        func barb(_ side: CGFloat) -> CGPoint {
            CGPoint(
                x: tip.x - (direction.dx + direction.dy * side) * size,
                y: tip.y - (direction.dy - direction.dx * side) * size)
        }
        path.move(to: barb(1))
        path.addLine(to: tip)
        path.addLine(to: barb(-1))
        return path
    }

    /// 角の丸みを短い線に分けた通り道。
    private func flattened() -> [CGPoint] {
        guard points.count == 4 else { return points }
        var result = [points[0]]
        for index in 1...2 {
            let (previous, corner, next) = (points[index - 1], points[index], points[index + 1])
            func unit(_ a: CGPoint, _ b: CGPoint) -> CGVector {
                let length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
                return CGVector(dx: (b.x - a.x) / length, dy: (b.y - a.y) / length)
            }
            let (incoming, outgoing) = (unit(previous, corner), unit(corner, next))
            for step in 0...6 {
                let angle = CGFloat(step) / 6 * .pi / 2
                let (along, across) = (radius * (sin(angle) - 1), radius * (1 - cos(angle)))
                result.append(CGPoint(
                    x: corner.x + incoming.dx * along + outgoing.dx * across,
                    y: corner.y + incoming.dy * along + outgoing.dy * across))
            }
        }
        return result + [points[3]]
    }

    /// 描き直しが必要な範囲。
    public var bounds: CGRect {
        let (start, end) = (points[0], points[points.count - 1])
        return CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y)
            .standardized.insetBy(dx: -2, dy: -arrowSize - 2)
    }
}
