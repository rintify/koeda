// アプリアイコンを描く。使い方: swift scripts/make-icon.swift Support/AppIcon.icns
import AppKit

func draw(_ side: CGFloat, in context: CGContext) {
    // 1024pt の座標で描き、必要な大きさに縮める。
    context.scaleBy(x: side / 1024, y: side / 1024)
    let ink = CGColor(srgbRed: 0.118, green: 0.118, blue: 0.118, alpha: 1)

    func cell(_ rect: CGRect, fill: CGColor, stroke: CGColor) {
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 44, cornerHeight: 44, transform: nil))
        context.setFillColor(fill)
        context.setStrokeColor(stroke)
        context.setLineWidth(22)
        context.drawPath(using: .fillStroke)
    }

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.28))
    context.addPath(CGPath(
        roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil))
    context.setFillColor(.white)
    context.fillPath()
    context.restoreGState()

    let root = CGRect(x: 190, y: 432, width: 230, height: 160)
    let children = [CGRect(x: 604, y: 640, width: 230, height: 150), CGRect(x: 604, y: 234, width: 230, height: 150)]
    context.setStrokeColor(ink)
    context.setLineWidth(22)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    for child in children {
        let middle = (root.maxX + child.minX) / 2 - 14
        let tip = CGPoint(x: child.minX - 22, y: child.midY)
        context.move(to: CGPoint(x: root.maxX, y: root.midY))
        context.addArc(tangent1End: CGPoint(x: middle, y: root.midY), tangent2End: CGPoint(x: middle, y: child.midY), radius: 50)
        context.addArc(tangent1End: CGPoint(x: middle, y: child.midY), tangent2End: tip, radius: 50)
        context.addLine(to: tip)
        context.move(to: CGPoint(x: tip.x - 38, y: tip.y - 38))
        context.addLine(to: tip)
        context.addLine(to: CGPoint(x: tip.x - 38, y: tip.y + 38))
        context.strokePath()
    }
    cell(root, fill: .white, stroke: ink)
    cell(children[0], fill: CGColor(srgbRed: 0.741, green: 0.89, blue: 1, alpha: 1), stroke: CGColor(srgbRed: 0.05, green: 0.6, blue: 1, alpha: 1))
    cell(children[1], fill: CGColor(srgbRed: 0.686, green: 0.957, blue: 0.776, alpha: 1), stroke: CGColor(srgbRed: 0.078, green: 0.682, blue: 0.361, alpha: 1))
}

let output = CommandLine.arguments[1]
let iconset = FileManager.default.temporaryDirectory.appending(path: "Koeda-\(UUID()).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let side = points * scale
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(CGFloat(side), in: context)
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let data = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
        try data.write(to: iconset.appending(path: name))
    }
}
let process = try Process.run(
    URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path(), "-o", output])
process.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
exit(process.terminationStatus)
