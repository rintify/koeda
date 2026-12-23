import Foundation

/// キーの順番を保ち、セル 1 つを 1 行で書く JSON 出力。
///
/// `JSONEncoder` は順番を選べず 1 項目 1 行になる。ここでは AI や人が読みやすく、
/// 差分が行単位で見え、トークン数も少ない形を優先している。
indirect enum JSONValue {
    case string(String)
    case number(Double)
    case object([(key: String, value: JSONValue)])
    /// 要素を 1 行ずつ改行して並べる。
    case array([JSONValue])

    func text(indent: Int = 0) -> String {
        switch self {
        case .string(let value):
            return Self.quoted(value)
        case .number(let value):
            // 1/100 pt より細かい位置は意味がないので丸める。
            let rounded = (value * 100).rounded() / 100
            return rounded == rounded.rounded() && abs(rounded) < 1e15 ? String(Int64(rounded)) : String(rounded)
        case .object(let members):
            let body = members.map { "\(Self.quoted($0.key)): \($0.value.text(indent: indent))" }
            return "{ " + body.joined(separator: ", ") + " }"
        case .array(let elements):
            if elements.isEmpty { return "[]" }
            let padding = String(repeating: "  ", count: indent + 1)
            let body = elements.map { padding + $0.text(indent: indent + 1) }
            return "[\n" + body.joined(separator: ",\n") + "\n" + String(repeating: "  ", count: indent) + "]"
        }
    }

    /// 一番外側のオブジェクト用。項目ごとに改行する。
    static func document(_ members: [(key: String, value: JSONValue)]) -> String {
        let body = members.map { "  \(quoted($0.key)): \($0.value.text(indent: 1))" }
        return "{\n" + body.joined(separator: ",\n") + "\n}\n"
    }

    private static func quoted(_ string: String) -> String {
        var result = "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            case _ where scalar.value < 0x20 || scalar.value == 0x2028 || scalar.value == 0x2029:
                result += String(format: "\\u%04x", scalar.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }
}
