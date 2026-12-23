import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 白い背景の PNG にする。
public struct PNGExporter {
    public var scale: CGFloat = 2
    public var margin: CGFloat = 24
    /// 巨大なマップでもメモリを使い切らないための、1 辺の上限。
    private static let maximumSide: CGFloat = 12_000

    public init() {}

    public func export(_ scene: Scene, images: ImageProviding) -> Data? {
        guard !scene.bounds.isNull else { return nil }
        let bounds = scene.bounds.insetBy(dx: -margin, dy: -margin)
        let scale = min(scale, Self.maximumSide / max(bounds.width, bounds.height))
        let (width, height) = (Int(ceil(bounds.width * scale)), Int(ceil(bounds.height * scale)))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }

        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -bounds.minX, y: -bounds.minY)
        SceneRenderer(images: images).draw(scene, in: context, visible: bounds, scale: scale)

        let output = NSMutableData()
        guard let image = context.makeImage(),
            let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}
