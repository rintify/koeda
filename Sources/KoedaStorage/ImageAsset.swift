import CryptoKit
import Foundation
import ImageIO
import KoedaModel
import UniformTypeIdentifiers

/// パッケージへ入れられる状態になった画像。
public struct ImageAsset: Sendable {
    public let name: String
    public let data: Data
    public let size: CGSize

    public var reference: ImageReference { ImageReference(asset: name, size: size) }

    /// そのまま保存する形式。Figma が受け付けるものに揃え、他は PNG へ変換する。
    private static let keptTypes: Set<UTType> = [.png, .jpeg, .gif, .webP]

    /// 画像として読めなければ `nil`。
    public init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let typeName = CGImageSourceGetType(source) as String?, let type = UTType(typeName),
            let size = Self.size(of: source)
        else { return nil }

        if Self.keptTypes.contains(type) {
            self.init(data: data, type: type, size: size)
        } else {
            guard let converted = Self.png(from: source, longestSide: max(size.width, size.height)) else { return nil }
            self.init(data: converted, type: .png, size: size)
        }
    }

    private init(data: Data, type: UTType, size: CGSize) {
        // 内容から名前を決めるので、同じ画像を何度貼っても 1 ファイルで済む。
        let digest = SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
        name = "\(digest).\(type.preferredFilenameExtension ?? "png")"
        self.data = data
        self.size = size
    }

    public static func size(of data: Data) -> CGSize? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap(size(of:))
    }

    /// 撮影時の回転を反映した、見た目どおりの大きさ。
    private static func size(of source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Double,
            let height = properties[kCGImagePropertyPixelHeight] as? Double, width > 0, height > 0
        else { return nil }
        let orientation = properties[kCGImagePropertyOrientation] as? UInt32 ?? 1
        return orientation >= 5 ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    private static func png(from source: CGImageSource, longestSide: CGFloat) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
        ]
        let output = NSMutableData()
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}
