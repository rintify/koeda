import CoreGraphics
import KoedaModel

/// 見た目に関する値はすべてここに集める。FigJam の標準の図形とコネクタに寄せてある。
public struct Theme: Sendable {
    // セル
    public var cellText = TextStyle(size: 14, weight: .medium, lineHeight: 20, alignment: .center)
    public var cellPadding = CGSize(width: 16, height: 10)
    public var cellMinWidth: CGFloat = 64
    public var cellMaxTextWidth: CGFloat = 260
    public var cellCornerRadius: CGFloat = 8
    public var cellStrokeWidth: CGFloat = 1.5
    /// 大きさを決めていない画像は、この枠に収まるよう縮める。拡大はしない。
    public var imageMaxSize = CGSize(width: 240, height: 240)
    public var imagePadding: CGFloat = 8
    /// 利用者が決められる画像の幅。
    public var imageWidthRange: ClosedRange<CGFloat> = 32...1600

    // 選択。枠を足さず、セル自身を浮かせて示す。
    public var liftStrokeWidth: CGFloat = 1
    public var liftShadowRadius: CGFloat = 12
    public var liftShadowOffset: CGFloat = 5
    public var liftShadowAlpha: CGFloat = 0.42
    public var noteLiftPadding = CGSize(width: 10, height: 5)

    // 矢印
    public var connectorColor = RGB(0x1E1E1E)
    public var connectorWidth: CGFloat = 1.5
    public var connectorCornerRadius: CGFloat = 8
    public var arrowSize: CGFloat = 5

    // テキスト
    public var noteText = TextStyle(size: 16, weight: .regular, lineHeight: 24, alignment: .left)
    public var noteColor = RGB(0x1E1E1E)
    public var noteMaxWidth: CGFloat = 480

    // 配置
    public var levelGap: CGFloat = 56
    public var siblingGap: CGFloat = 16
    public var treeGap: CGFloat = 64

    public init() {}

    public static let standard = Theme()
}

public struct CellStyle: Equatable, Sendable {
    public var fill: RGB
    public var stroke: RGB
    public var text: RGB
}

extension CellStyle {
    public func mixed(with other: CellStyle, _ amount: CGFloat) -> CellStyle {
        CellStyle(
            fill: fill.mixed(with: other.fill, amount), stroke: stroke.mixed(with: other.stroke, amount),
            text: text.mixed(with: other.text, amount))
    }
}

extension Theme {
    private static let ink = RGB(0x1E1E1E)

    public func style(for color: CellColor) -> CellStyle {
        switch color {
        case .preset(let preset):
            let (fill, stroke) = Self.presets[preset]!
            return CellStyle(fill: RGB(fill), stroke: RGB(stroke), text: Self.ink)
        case .custom(let fill):
            return CellStyle(fill: fill, stroke: fill.darkened(by: 0.3), text: fill.isDark ? RGB(0xFFFFFF) : Self.ink)
        }
    }

    private static let presets: [CellColor.Preset: (fill: UInt32, stroke: UInt32)] = [
        .white: (0xFFFFFF, 0x1E1E1E),
        .gray: (0xE6E6E6, 0x757575),
        .red: (0xFFC7C2, 0xF24822),
        .orange: (0xFCD19C, 0xEB7D00),
        .yellow: (0xFFE8A3, 0xE5A000),
        .green: (0xAFF4C6, 0x14AE5C),
        .teal: (0xB3F4EF, 0x00A3A3),
        .blue: (0xBDE3FF, 0x0D99FF),
        .violet: (0xE4CCFF, 0x9747FF),
        .pink: (0xFFBDF2, 0xFF24BD),
    ]
}

extension RGB {
    public var cgColor: CGColor {
        CGColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }

    func mixed(with other: RGB, _ amount: CGFloat) -> RGB {
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 {
            UInt8(min(max(CGFloat(a) + (CGFloat(b) - CGFloat(a)) * amount, 0), 255))
        }
        return RGB(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }

    func darkened(by amount: Double) -> RGB {
        func scale(_ value: UInt8) -> UInt8 { UInt8(Double(value) * (1 - amount)) }
        return RGB(red: scale(red), green: scale(green), blue: scale(blue))
    }

    /// 白い文字の方が読みやすい背景か。
    var isDark: Bool {
        0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue) < 140
    }
}
