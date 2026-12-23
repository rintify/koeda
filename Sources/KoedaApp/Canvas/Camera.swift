import CoreGraphics

/// キャンバスのどこを、どの倍率で見ているか。
struct Camera: Equatable {
    static let zoomRange: ClosedRange<CGFloat> = 0.05...6

    /// ビューの左上に来るキャンバス座標。
    var origin = CGPoint.zero
    private(set) var zoom: CGFloat = 1

    func toCanvas(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + point.x / zoom, y: origin.y + point.y / zoom)
    }

    func toCanvas(_ rect: CGRect) -> CGRect {
        CGRect(origin: toCanvas(rect.origin), size: CGSize(width: rect.width / zoom, height: rect.height / zoom))
    }

    func toView(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - origin.x) * zoom, y: (point.y - origin.y) * zoom)
    }

    func toView(_ rect: CGRect) -> CGRect {
        CGRect(origin: toView(rect.origin), size: CGSize(width: rect.width * zoom, height: rect.height * zoom))
    }

    /// 中身を `delta` (ビュー座標) だけ動かす。
    mutating func pan(by delta: CGSize) {
        origin.x -= delta.width / zoom
        origin.y -= delta.height / zoom
    }

    /// `anchor` (ビュー座標) の下にあるものを動かさずに拡大・縮小する。
    mutating func zoom(to newZoom: CGFloat, around anchor: CGPoint) {
        let fixed = toCanvas(anchor)
        zoom = min(max(newZoom, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        origin = CGPoint(x: fixed.x - anchor.x / zoom, y: fixed.y - anchor.y / zoom)
    }

    /// `rect` 全体が `area` (ビュー座標) の中央に収まるようにする。
    mutating func fit(_ rect: CGRect, in area: CGRect, maximumZoom: CGFloat = 1) {
        guard !rect.isNull, area.width > 0, area.height > 0 else { return }
        let scale = min(area.width / max(rect.width, 1), area.height / max(rect.height, 1), maximumZoom)
        zoom = max(scale, Self.zoomRange.lowerBound)
        origin = CGPoint(x: rect.midX - area.midX / zoom, y: rect.midY - area.midY / zoom)
    }

    /// `rect` が `area` (ビュー座標) に入っていなければ、入るところまで最小限だけ動かす。
    mutating func reveal(_ rect: CGRect, in area: CGRect) {
        let target = toView(rect)
        /// 大きくて入りきらないときは、左上を優先して見せる。
        func shift(_ low: CGFloat, _ high: CGFloat, into range: ClosedRange<CGFloat>) -> CGFloat {
            if low < range.lowerBound { return range.lowerBound - low }
            if high > range.upperBound { return max(range.upperBound - high, range.lowerBound - low) }
            return 0
        }
        pan(by: CGSize(
            width: shift(target.minX, target.maxX, into: area.minX...area.maxX),
            height: shift(target.minY, target.maxY, into: area.minY...area.maxY)))
    }

    func interpolated(to other: Camera, progress: CGFloat) -> Camera {
        var result = self
        result.origin.x += (other.origin.x - origin.x) * progress
        result.origin.y += (other.origin.y - origin.y) * progress
        result.zoom += (other.zoom - zoom) * progress
        return result
    }
}
