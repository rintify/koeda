import AppKit

/// 設定画面。いまは AI ボタンの設定だけ。変えるとすぐ保存する。
final class SettingsWindowController: NSWindowController, NSTextFieldDelegate {
    static let shared = SettingsWindowController()

    private let settings: AgentSettings
    private let harnessMenu = NSPopUpButton()
    private let commandField = NSTextField()
    private let resetButton = NSButton(title: "既定に戻す", target: nil, action: nil)
    private let terminalMenu = NSPopUpButton()

    init(settings: AgentSettings = AgentSettings()) {
        self.settings = settings
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.title = "設定"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.contentView = makeContent()
        window.setContentSize(window.contentView!.fittingSize)
        window.center()
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) は使わない") }

    private func makeContent() -> NSView {
        for harness in AgentHarness.allCases { harnessMenu.addItem(withTitle: harness.title) }
        for terminal in TerminalApp.allCases {
            terminalMenu.addItem(withTitle: terminal.title)
            let isInstalled = NSWorkspace.shared.urlForApplication(withBundleIdentifier: terminal.rawValue) != nil
            terminalMenu.lastItem?.isHidden = !isInstalled && terminal != settings.terminal
        }
        for (control, action) in [
            (harnessMenu, #selector(harnessDidChange)), (terminalMenu, #selector(terminalDidChange)),
            (resetButton, #selector(resetCommand)),
        ] as [(NSControl, Selector)] {
            control.target = self
            control.action = action
        }
        harnessMenu.setAccessibilityLabel("ハーネス")
        terminalMenu.setAccessibilityLabel("ターミナル")
        commandField.setAccessibilityLabel("コマンド")
        commandField.delegate = self
        commandField.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        commandField.placeholderString = #"例: my-agent "$KOEDA_CONTEXT""#
        commandField.usesSingleLineMode = false
        commandField.cell?.wraps = true
        commandField.widthAnchor.constraint(equalToConstant: 420).isActive = true
        commandField.heightAnchor.constraint(equalToConstant: 56).isActive = true

        let note = NSTextField(wrappingLabelWithString: """
            AI ボタン (⇧⌘A) を押すと、書類のあるフォルダでこのコマンドを実行します。
            $KOEDA_FILE は書類のパス、$KOEDA_CONTEXT は編集方法と選択中のセルの説明に置き換わります。
            """)
        note.font = .systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 420

        func label(_ text: String) -> NSTextField { NSTextField(labelWithString: text) }
        let grid = NSGridView(views: [
            [label("ハーネス:"), harnessMenu],
            [label("コマンド:"), commandField],
            [NSGridCell.emptyContentView, resetButton],
            [NSGridCell.emptyContentView, note],
            [label("ターミナル:"), terminalMenu],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 10
        grid.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
        ])
        return content
    }

    private func update() {
        let harness = settings.harness
        harnessMenu.selectItem(at: AgentHarness.allCases.firstIndex(of: harness)!)
        terminalMenu.selectItem(at: TerminalApp.allCases.firstIndex(of: settings.terminal)!)
        commandField.stringValue = settings.command(for: harness)
        resetButton.isHidden = harness == .custom
        resetButton.isEnabled = commandField.stringValue != harness.defaultCommand
    }

    @objc private func harnessDidChange() {
        settings.harness = AgentHarness.allCases[harnessMenu.indexOfSelectedItem]
        update()
    }

    @objc private func terminalDidChange() {
        settings.terminal = TerminalApp.allCases[terminalMenu.indexOfSelectedItem]
    }

    @objc private func resetCommand() {
        settings.setCommand(nil, for: settings.harness)
        update()
    }

    func controlTextDidChange(_ notification: Notification) {
        settings.setCommand(commandField.stringValue, for: settings.harness)
        resetButton.isEnabled = commandField.stringValue != settings.harness.defaultCommand
    }
}
