import CoreGraphics
import CoreText

public struct TextStyle: Hashable, Sendable {
    public enum Weight: Int, Sendable { case regular = 400, medium = 500 }
    public enum Alignment: Sendable { case left, center }

    public var size: CGFloat
    public var weight: Weight
    public var lineHeight: CGFloat
    public var alignment: Alignment

    /// 編集欄でも同じものを `scale` 倍して使い、表示とのずれをなくす。
    ///
    /// 欧文は Figma の Inter に近いシステムフォント。日本語は、既定だと UI 用に詰めた字形になり
    /// 全角幅で組む Figma に貼ったとき枠からずれるので、全角幅のヒラギノ角ゴを指定する。
    public func font(scale: CGFloat = 1) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, size * scale, nil)!
        let japanese = [kCTFontNameAttribute: weight == .medium ? "HiraginoSans-W5" : "HiraginoSans-W3"]
        let attributes: [CFString: Any] = [
            kCTFontTraitsAttribute: [kCTFontWeightTrait: weight == .medium ? 0.23 : 0],
            kCTFontCascadeListAttribute: [CTFontDescriptorCreateWithAttributes(japanese as CFDictionary)],
        ]
        return CTFontCreateCopyWithAttributes(
            base, size * scale, nil, CTFontDescriptorCreateWithAttributes(attributes as CFDictionary))
    }

    /// 行の高さの中で文字を上下中央に置くための、フォント本来の下端からの余白。
    public func bottomInset(scale: CGFloat = 1) -> CGFloat {
        let font = font(scale: scale)
        return (lineHeight * scale - CTFontGetAscent(font) - CTFontGetDescent(font)) / 2
    }
}
