import CoreGraphics
import Foundation
import ImageIO

/// 画像データを、表示に必要な大きさまで縮めて展開し、使い回す。
///
/// 元の大きさのまま毎フレーム縮小すると、写真を数枚置いただけで重くなるため。
public final class ImageCache: ImageProviding {
    private let data: (String) -> Data?
    private let cache = NSCache<NSString, CGImage>()

    public init(data: @escaping (String) -> Data?) {
        self.data = data
        cache.totalCostLimit = 256 * 1024 * 1024
    }

    public func image(for asset: String, pixelSize: CGSize) -> CGImage? {
        // 拡大のたびに作り直さないよう、大きさは 2 の累乗に切り上げる。
        let longest = max(pixelSize.width, pixelSize.height, 1)
        let side = min(max(pow(2, ceil(log2(longest))), 128), 4096)
        let key = "\(asset)@\(Int(side))" as NSString
        if let image = cache.object(forKey: key) { return image }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        guard let data = data(asset), let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }
}
