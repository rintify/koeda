import Foundation

/// 1 つのサブコマンド。足すときはこれを実装して `CommandLineTool.commands` に並べる。
protocol Command {
    static var name: String { get }
    /// `koeda <name>` に続く部分。
    static var usage: String { get }
    static var summary: String { get }
    /// 値を取る `--option` の名前。
    static var options: Set<String> { get }
    /// 値を取らない `--flag` の名前。
    static var flags: Set<String> { get }
    static func run(_ arguments: Arguments) throws
}

extension Command {
    static var options: Set<String> { [] }
    static var flags: Set<String> { [] }
}

/// 使い方の誤り。使い方も合わせて表示する。
struct UsageError: Error { let message: String }

enum CommandLineTool {
    static let commands: [Command.Type] = [
        NewCommand.self, ShowCommand.self, AddCommand.self, NoteCommand.self, SetCommand.self, MoveCommand.self,
        DeleteCommand.self, ImportCommand.self, ApplyCommand.self, ExportCommand.self, ValidateCommand.self,
    ]

    /// 終了コードを返す。0 = 成功、1 = 実行時の失敗、2 = 使い方の誤り。
    static func run(_ arguments: [String]) -> Int32 {
        guard let name = arguments.first, !["help", "--help", "-h"].contains(name) else {
            print(help)
            return arguments.isEmpty ? 2 : 0
        }
        guard let command = commands.first(where: { $0.name == name }) else {
            printError("コマンド「\(name)」はありません。\n\n\(help)")
            return 2
        }
        if arguments.contains("--help") {
            print("\(command.summary)\n使い方: koeda \(command.name) \(command.usage)")
            return 0
        }
        do {
            try command.run(Arguments(arguments.dropFirst(), options: command.options, flags: command.flags))
            return 0
        } catch let error as UsageError {
            printError("\(error.message)\n使い方: koeda \(command.name) \(command.usage)")
            return 2
        } catch {
            printError("エラー: \(error.localizedDescription)")
            return 1
        }
    }

    private static var help: String {
        let lines = commands.map { "  koeda \($0.name) \($0.usage)\n      \($0.summary)" }
        return """
            koeda — マインドマップ (.koeda) を読み書きする

            \(lines.joined(separator: "\n"))

            ID は show で確認できます。色: white gray red orange yellow green teal blue violet pink か #RRGGBB。
            「-」を指定すると標準入力から読みます。アプリで開いている書類にも、そのまま反映されます。
            """
    }

    private static func printError(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}
