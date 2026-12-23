import CoreGraphics
import CoreText

public struct TextStyle: Hashable, Sendable {
    public enum Weight: Int, Sendable { case regular = 400, medium = 500 }
    public enum Alignment: Sendable { case left, center }

    public var size: CGFloat
    public var weight: Weight
    public var lineHeight: CGFloat
    public var alignment: Alignment

    /// システムフォント。編集欄でも同じものを `scale` 倍して使い、表示とのずれをなくす。
    public func font(scale: CGFloat = 1) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, size * scale, nil)!
        guard weight == .medium else { return base }
        let traits = [kCTFontTraitsAttribute: [kCTFontWeightTrait: 0.23]] as CFDictionary
        return CTFontCreateCopyWithAttributes(base, size * scale, nil, CTFontDescriptorCreateWithAttributes(traits))
    }

    /// 行の高さの中で文字を上下中央に置くための、フォント本来の下端からの余白。
    public func bottomInset(scale: CGFloat = 1) -> CGFloat {
        let font = font(scale: scale)
        return (lineHeight * scale - CTFontGetAscent(font) - CTFontGetDescent(font)) / 2
    }
}
