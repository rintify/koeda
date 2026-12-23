import Foundation

/// 書類を編集させる AI のコマンドラインツール。
///
/// コマンドはシェルにそのまま渡す。次の環境変数を使える:
/// - `$KOEDA_FILE` 書類のパス
/// - `$KOEDA_CONTEXT` 書類の場所と編集方法、選択中のセルの説明
enum AgentHarness: String, CaseIterable {
    case claude, codex, gemini, custom

    var title: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .gemini: "Gemini CLI"
        case .custom: "カスタム"
        }
    }

    var defaultCommand: String {
        switch self {
        // 説明をシステムプロンプトに足し、koeda コマンドだけは確認なしで使えるようにする。
        case .claude: #"claude --allowedTools "Bash(koeda:*)" --append-system-prompt "$KOEDA_CONTEXT""#
        // 起動時に説明だけを渡す方法がないので、最初の発言として渡す。
        case .codex: #"codex "$KOEDA_CONTEXT""#
        case .gemini: #"gemini -i "$KOEDA_CONTEXT""#
        case .custom: ""
        }
    }
}

/// ハーネスを開くターミナル。`.command` ファイルを実行できるものに限る。
enum TerminalApp: String, CaseIterable {
    case terminal = "com.apple.Terminal"
    case iterm = "com.googlecode.iterm2"
    case ghostty = "com.mitchellh.ghostty"
    case warp = "dev.warp.Warp-Stable"

    var title: String {
        switch self {
        case .terminal: "ターミナル"
        case .iterm: "iTerm2"
        case .ghostty: "Ghostty"
        case .warp: "Warp"
        }
    }
}

/// AI ボタンの設定。
struct AgentSettings {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var harness: AgentHarness {
        get { defaults.string(forKey: "agentHarness").flatMap(AgentHarness.init) ?? .claude }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "agentHarness") }
    }

    var terminal: TerminalApp {
        get { defaults.string(forKey: "agentTerminal").flatMap(TerminalApp.init) ?? .terminal }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "agentTerminal") }
    }

    func command(for harness: AgentHarness) -> String {
        defaults.string(forKey: Self.commandKey(harness)) ?? harness.defaultCommand
    }

    /// 既定と同じなら保存しない。あとで既定のコマンドを直したとき、利用者にも届くようにするため。
    func setCommand(_ command: String?, for harness: AgentHarness) {
        defaults.set(command == harness.defaultCommand ? nil : command, forKey: Self.commandKey(harness))
    }

    private static func commandKey(_ harness: AgentHarness) -> String { "agentCommand.\(harness.rawValue)" }
}
