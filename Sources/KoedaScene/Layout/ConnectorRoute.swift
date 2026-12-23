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

    /// 描き直しが必要な範囲。
    public var bounds: CGRect {
        let (start, end) = (points[0], points[points.count - 1])
        return CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y)
            .standardized.insetBy(dx: -2, dy: -arrowSize - 2)
    }
}
