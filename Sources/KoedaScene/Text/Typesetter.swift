import CoreText
import Foundation

/// 折り返し済みの文字列。
public struct TextBlock {
    public struct Line {
        public let text: String
        public let width: CGFloat
        let ctLine: CTLine
    }

    public let lines: [Line]
    public let style: TextStyle
    public let size: CGSize
    /// 行の上端からベースラインまで。
    public let baseline: CGFloat

    /// `width` の中に置いたときの、行の左端とベースライン。
    public func origin(ofLine index: Int, in width: CGFloat) -> CGPoint {
        let x = style.alignment == .center ? (width - lines[index].width) / 2 : 0
        return CGPoint(x: x, y: CGFloat(index) * style.lineHeight + baseline)
    }
}

/// 文字の折り返しと採寸。同じ文字列は再計算しないので、大きなマップの再レイアウトも速い。
public final class Typesetter {
    private struct Key: Hashable {
        let text: String
        let style: TextStyle
        let maxWidth: CGFloat
    }

    private var cache: [Key: TextBlock] = [:]
    private var fonts: [TextStyle: CTFont] = [:]
    private static let cacheLimit = 20_000

    public init() {}

    public func typeset(_ text: String, style: TextStyle, maxWidth: CGFloat) -> TextBlock {
        let key = Key(text: text, style: style, maxWidth: maxWidth)
        if let block = cache[key] { return block }
        if cache.count >= Self.cacheLimit { cache.removeAll(keepingCapacity: true) }
        let block = makeBlock(text, style: style, maxWidth: maxWidth)
        cache[key] = block
        return block
    }

    private func makeBlock(_ text: String, style: TextStyle, maxWidth: CGFloat) -> TextBlock {
        let font = fonts[style] ?? style.font()
        fonts[style] = font
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .flatMap { breakLines($0, font: font, maxWidth: maxWidth) }
        let size = CGSize(
            width: ceil(lines.map(\.width).max() ?? 0), height: CGFloat(lines.count) * style.lineHeight)
        let ascent = CTFontGetAscent(font)
        return TextBlock(lines: lines, style: style, size: size, baseline: style.bottomInset() + ascent)
    }

    private func breakLines(_ paragraph: String, font: CTFont, maxWidth: CGFloat) -> [TextBlock.Line] {
        // 色は描くときに文脈から取る。同じ行を違う色のセルで使い回すため。
        let attributes: [NSAttributedString.Key: Any] = [
            .init(kCTFontAttributeName as String): font,
            .init(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        let string = NSAttributedString(string: paragraph, attributes: attributes)
        let typesetter = CTTypesetterCreateWithAttributedString(string)
        var lines: [TextBlock.Line] = []
        var start = 0
        repeat {
            let count = max(CTTypesetterSuggestLineBreak(typesetter, start, maxWidth), min(1, string.length - start))
            let line = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count))
            let width = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
            let text = (paragraph as NSString).substring(with: NSRange(location: start, length: count))
            lines.append(.init(text: text, width: max(width, 0), ctLine: line))
            start += count
        } while start < string.length
        return lines
    }
}
