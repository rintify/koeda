import CoreGraphics
import Foundation
import UniformTypeIdentifiers

/// Figma に貼り付けて編集できる SVG にする。
///
/// Figma の取り込みに合わせた制約:
/// - `marker` と `pattern` は無視されるので、矢じりは線で、画像は `image` で直接描く。
/// - `id` がレイヤー名になるので、セルの文字を入れておく。
/// - 文字は Figma 自身の書き出しと同じ「`text` の中に行ごとの `tspan`」にする。
public struct SVGExporter {
    /// Figma の標準フォント。日本語は Figma 側で代替フォントになる。
    public var fontFamily = "Inter"

    public init() {}

    public func export(_ scene: Scene, assets: (String) -> Data?) -> String {
        guard !scene.bounds.isNull else { return "" }
        let margin = scene.theme.cellStrokeWidth
        let bounds = scene.bounds.insetBy(dx: -margin, dy: -margin)
        var writer = Writer(offset: CGPoint(x: -bounds.minX, y: -bounds.minY), fontFamily: fontFamily)

        let (width, height) = (number(bounds.width), number(bounds.height))
        writer.lines.append(
            #"<svg width="\#(width)" height="\#(height)" viewBox="0 0 \#(width) \#(height)" fill="none" "#
                + #"xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">"#)
        for item in scene.cells {
            if let route = scene.connector(to: item) { writer.add(route, theme: scene.theme) }
        }
        for item in scene.cells { writer.add(item, theme: scene.theme, assets: assets) }
        for item in scene.notes { writer.add(item) }
        writer.lines.append("</svg>")
        return writer.lines.joined(separator: "\n")
    }
}

private struct Writer {
    let offset: CGPoint
    let fontFamily: String
    var lines: [String] = []
    private var usedNames: [String: Int] = [:]

    init(offset: CGPoint, fontFamily: String) {
        (self.offset, self.fontFamily) = (offset, fontFamily)
    }

    mutating func add(_ route: ConnectorRoute, theme: Theme) {
        lines.append(
            #"<path id="\#(name("Arrow"))" d="\#(pathData(route.path()))" stroke="\#(theme.connectorColor.hex)" "#
                + #"stroke-width="\#(number(theme.connectorWidth))" stroke-linecap="round" stroke-linejoin="round"/>"#)
    }

    mutating func add(_ item: Scene.CellItem, theme: Theme, assets: (String) -> Data?) {
        let label = item.text.map(plainText) ?? ""
        lines.append(#"<g id="\#(name(label.isEmpty ? "Cell" : label))">"#)
        lines.append(
            #"<rect \#(attributes(item.frame)) rx="\#(number(theme.cellCornerRadius))" "#
                + #"fill="\#(item.style.fill.hex)" stroke="\#(item.style.stroke.hex)" "#
                + #"stroke-width="\#(number(theme.cellStrokeWidth))"/>"#)
        if let image = item.image, let data = assets(image.reference.asset) {
            let frame = image.frame.offsetBy(dx: item.frame.minX, dy: item.frame.minY)
            let type = UTType(filenameExtension: (image.reference.asset as NSString).pathExtension)
            let source = "data:\(type?.preferredMIMEType ?? "image/png");base64,\(data.base64EncodedString())"
            lines.append(#"<image \#(attributes(frame)) xlink:href="\#(source)"/>"#)
        }
        if let text = item.text {
            add(text, color: item.style.text.hex, in: item.textFrame.offsetBy(dx: item.frame.minX, dy: item.frame.minY))
        }
        lines.append("</g>")
    }

    mutating func add(_ item: Scene.NoteItem) {
        add(item.text, color: item.color.hex, in: item.frame)
    }

    private mutating func add(_ text: TextBlock, color: String, in frame: CGRect) {
        guard text.lines.contains(where: { !$0.text.isEmpty }) else { return }
        let spans = text.lines.indices.map { index in
            let origin = text.origin(ofLine: index, in: frame.width)
            let x = number(frame.minX + origin.x + offset.x)
            let y = number(frame.minY + origin.y + offset.y)
            return #"<tspan x="\#(x)" y="\#(y)">\#(escape(text.lines[index].text))</tspan>"#
        }
        lines.append(
            #"<text fill="\#(color)" xml:space="preserve" style="white-space: pre" font-family="\#(fontFamily)" "#
                + #"font-size="\#(number(text.style.size))" font-weight="\#(text.style.weight.rawValue)">"#
                + spans.joined() + "</text>")
    }

    /// Figma のレイヤー名。同じ名前には番号を付けて `id` の重複を避ける。
    private mutating func name(_ text: String) -> String {
        let short = String(text.replacingOccurrences(of: "\n", with: " ").prefix(40))
        let count = usedNames[short, default: 0] + 1
        usedNames[short] = count
        return escape(count == 1 ? short : "\(short) \(count)")
    }

    private func plainText(_ block: TextBlock) -> String {
        block.lines.map(\.text).joined()
    }

    private func attributes(_ rect: CGRect) -> String {
        #"x="\#(number(rect.minX + offset.x))" y="\#(number(rect.minY + offset.y))" "#
            + #"width="\#(number(rect.width))" height="\#(number(rect.height))""#
    }

    private func pathData(_ path: CGPath) -> String {
        var parts: [String] = []
        func point(_ point: CGPoint) -> String { "\(number(point.x + offset.x)) \(number(point.y + offset.y))" }
        path.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint: parts.append("M\(point(element.points[0]))")
            case .addLineToPoint: parts.append("L\(point(element.points[0]))")
            case .addQuadCurveToPoint: parts.append("Q\(point(element.points[0])) \(point(element.points[1]))")
            case .addCurveToPoint:
                parts.append("C\(point(element.points[0])) \(point(element.points[1])) \(point(element.points[2]))")
            case .closeSubpath: parts.append("Z")
            @unknown default: break
            }
        }
        return parts.joined()
    }
}

/// XML に書けない制御文字も取り除く。混ざると Figma が貼り付けを受け付けない。
private func escape(_ text: String) -> String {
    var result = ""
    for scalar in text.unicodeScalars {
        switch scalar {
        case "&": result += "&amp;"
        case "<": result += "&lt;"
        case ">": result += "&gt;"
        case "\"": result += "&quot;"
        case _ where scalar.value < 0x20 && scalar != "\t": break
        default: result.unicodeScalars.append(scalar)
        }
    }
    return result
}

private func number(_ value: CGFloat) -> String {
    let rounded = (Double(value) * 100).rounded() / 100
    return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
}
