import Foundation

/// セルの色。用意した色は名前で、それ以外は `#RRGGBB` で表す。
public enum CellColor: Hashable, Sendable {
    public enum Preset: String, CaseIterable, Sendable {
        case white, gray, red, orange, yellow, green, teal, blue, violet, pink
    }

    case preset(Preset)
    case custom(RGB)

    public static let `default` = CellColor.preset(.white)

    public init?(string: String) {
        let value = string.trimmingCharacters(in: .whitespaces).lowercased()
        if let preset = Preset(rawValue: value) {
            self = .preset(preset)
        } else if let rgb = RGB(hex: value) {
            self = .custom(rgb)
        } else {
            return nil
        }
    }

    public var string: String {
        switch self {
        case .preset(let preset): preset.rawValue
        case .custom(let rgb): rgb.hex
        }
    }
}

public struct RGB: Hashable, Sendable {
    public var red, green, blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        (self.red, self.green, self.blue) = (red, green, blue)
    }

    public init(_ value: UInt32) {
        self.init(red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    public init?(hex: String) {
        guard hex.hasPrefix("#"), hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(value)
    }

    public var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
}
