/// セルとテキストに共通の識別子。AI や人が書き写しやすいよう短い英数字にしている。
public struct ElementID: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }

    public var description: String { rawValue }

    /// 見間違えやすい文字 (0/o, 1/l) を除いた 8 文字。
    public static func random() -> ElementID {
        ElementID(String((0..<8).map { _ in alphabet.randomElement()! }))
    }

    private static let alphabet = Array("abcdefghijkmnpqrstuvwxyz23456789")
}
