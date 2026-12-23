import AppKit
import KoedaModel

/// ターミナルで AI を起動する。
///
/// 起動用の `.command` ファイルを作って開くだけにしている。AppleScript と違い、
/// ほかのアプリを操作する許可を求めずに済み、ターミナルの種類も問わない。
struct AgentLauncher {
    var file: URL
    var command: String
    var context: String
    var tools: URL

    /// AI に渡す説明。
    static func context(file: URL, map: MindMap, selection: Set<ElementID>) -> String {
        let path = Self.path(file)
        var text = """
            あなたは、マインドマップアプリ Koeda で開いている書類を編集します。
            書類: \(path)
            編集には koeda コマンドを使います (PATH に入っています)。変更は開いている画面にすぐ反映されます。
            - 最初に koeda show "$KOEDA_FILE" で、内容と各セルの ID を確かめる。
            - koeda add / set / move / delete / import / apply で編集する。使い方は koeda help で分かる。
            - 見た目は koeda export "$KOEDA_FILE" --output <一時ファイル>.png で確かめられる。
            - 頼まれた変更だけを行い、既存の ID は変えない。
            """
        let selected = map.cellsInOrder.filter(selection.contains) + map.notes.map(\.id).filter(selection.contains)
        if !selected.isEmpty {
            let lines = selected.prefix(20).map { id in
                "- [\(id)] \((map.text(of: id) ?? "").replacingOccurrences(of: "\n", with: " ").prefix(80))"
            }
            text += "\n\n起動時に利用者が選んでいた要素 (「これ」「ここ」と言われたらこれを指す):\n" + lines.joined(separator: "\n")
        }
        return text
    }

    var script: String {
        """
        #!/bin/zsh
        # Koeda が作った一時ファイル。開いた後は要らないので、すぐ消す。
        rm -f -- "$0"
        export KOEDA_FILE=\(Self.quoted(Self.path(file)))
        export KOEDA_CONTEXT=\(Self.quoted(context))
        export KOEDA_TOOLS=\(Self.quoted(tools.path(percentEncoded: false)))
        export KOEDA_COMMAND=\(Self.quoted(command))
        export PATH="$PATH:$KOEDA_TOOLS"
        cd -- "${KOEDA_FILE:h}"
        clear
        # PATH を .zshrc などで設定している人が多いので、利用者のシェルを対話モードで通す。
        "${SHELL:-/bin/zsh}" -l -i -c "$KOEDA_COMMAND"
        if [[ $? == 127 ]]; then
          print -r -- ""
          print -r -- "コマンドが見つかりません: $KOEDA_COMMAND"
          print -r -- "インストールするか、Koeda の設定 (⌘,) で別のものを選んでください。"
        fi
        exec "${SHELL:-/bin/zsh}" -l

        """
    }

    @MainActor
    func open(in terminal: TerminalApp) async throws {
        // 内容に書類の文字が入るので、本人だけが読めるようにする。
        let url = FileManager.default.temporaryDirectory.appending(path: "koeda-\(UUID().uuidString).command")
        guard FileManager.default.createFile(
            atPath: url.path(percentEncoded: false), contents: Data(script.utf8), attributes: [.posixPermissions: 0o700])
        else { throw CocoaError(.fileWriteUnknown) }

        let workspace = NSWorkspace.shared
        guard let application = workspace.urlForApplication(withBundleIdentifier: terminal.rawValue)
            ?? workspace.urlForApplication(withBundleIdentifier: TerminalApp.terminal.rawValue)
        else { throw CocoaError(.fileNoSuchFile) }
        _ = try await workspace.open([url], withApplicationAt: application, configuration: .init())
    }

    /// パッケージはフォルダなので末尾に `/` が付く。ファイル名として扱いやすいよう取り除く。
    private static func path(_ file: URL) -> String {
        let path = file.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    /// シェルに 1 つの文字列として渡す。書類名や本文に何が入っていても、命令として解釈させない。
    static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}
