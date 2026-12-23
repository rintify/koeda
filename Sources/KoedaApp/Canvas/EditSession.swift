import KoedaModel

/// 文字を入力している間の下書き。
///
/// 確定するまで `MapStore` には触らない。そのため新しいセルの追加と入力は 1 回の Undo で戻り、
/// 何も入力しなければ跡が残らない。入力中に AI がファイルを変えても、新しい内容の上に重ね直せる。
struct EditSession {
    let id: ElementID
    let actionName: String
    /// 新しい要素を下書きに加える。既存の要素を編集するときは `nil`。
    let insert: ((inout MindMap) throws -> Void)?
    var text: String

    var isNew: Bool { insert != nil }

    /// `map` に下書きを重ねる。編集対象が消えていれば `nil`。
    func applied(to map: MindMap) -> MindMap? {
        var draft = map
        do {
            try insert?(&draft)
            try draft.setText(text, of: id)
            return draft
        } catch {
            return nil
        }
    }

    mutating func trimTrailingNewlines() {
        while text.last?.isNewline == true { text.removeLast() }
    }

    /// 空のまま終えたとき、要素ごと取り除くべきか。
    func shouldDiscard(in map: MindMap) -> Bool {
        let isEmpty = text.allSatisfy(\.isWhitespace)
        return isEmpty && (isNew || map.note(id) != nil)
    }
}
