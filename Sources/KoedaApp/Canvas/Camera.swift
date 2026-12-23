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

    /// `rect` 全体が中央に収まるようにする。
    mutating func fit(_ rect: CGRect, in size: CGSize, padding: CGFloat = 80, maximumZoom: CGFloat = 1) {
        guard !rect.isNull, size.width > 0, size.height > 0 else { return }
        let available = CGSize(width: max(size.width - padding * 2, 50), height: max(size.height - padding * 2, 50))
        let scale = min(available.width / max(rect.width, 1), available.height / max(rect.height, 1), maximumZoom)
        zoom = max(scale, Self.zoomRange.lowerBound)
        origin = CGPoint(x: rect.midX - size.width / zoom / 2, y: rect.midY - size.height / zoom / 2)
    }

    /// `rect` が見えていなければ、見えるところまで最小限だけ動かす。
    mutating func reveal(_ rect: CGRect, in size: CGSize, margin: CGFloat = 40) {
        let target = toView(rect).insetBy(dx: -margin, dy: -margin)
        func shift(_ low: CGFloat, _ high: CGFloat, _ length: CGFloat) -> CGFloat {
            if low < 0 { return -low }
            if high > length { return max(length - high, -low) }
            return 0
        }
        pan(by: CGSize(
            width: shift(target.minX, target.maxX, size.width), height: shift(target.minY, target.maxY, size.height)))
    }

    func interpolated(to other: Camera, progress: CGFloat) -> Camera {
        var result = self
        result.origin.x += (other.origin.x - origin.x) * progress
        result.origin.y += (other.origin.y - origin.y) * progress
        result.zoom += (other.zoom - zoom) * progress
        return result
    }
}
