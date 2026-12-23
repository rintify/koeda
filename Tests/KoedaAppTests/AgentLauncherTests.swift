import KoedaModel
import XCTest
@testable import KoedaApp

final class AgentLauncherTests: XCTestCase {
    /// 書類名や本文に記号が入っていても、命令として実行されずにそのまま届くこと。
    func testScriptPassesValuesVerbatim() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "koeda 'テスト' $(x) \(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "企画's `id` \"$HOME\".koeda")

        var map = MindMap()
        try map.addRoot(CellContent(text: "これ'; touch pwned; '$(touch pwned)\n二行目"), at: .zero, id: "a")
        let context = AgentLauncher.context(file: file, map: map, selection: ["a"])
        XCTAssertTrue(context.contains("[a] これ'"))
        let launcher = AgentLauncher(
            file: file, command: #"printf '%s\0' "$KOEDA_FILE" "$KOEDA_CONTEXT" "$PWD" "$PATH" > out"#, context: context,
            tools: URL(filePath: "/Koeda 1.app/Helpers"))

        let script = directory.appending(path: "run.command")
        try Data(launcher.script.utf8).write(to: script)
        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = [script.path(percentEncoded: false)]
        // 利用者のシェル設定に左右されないようにする。
        process.environment = ["HOME": directory.path(percentEncoded: false), "SHELL": "/bin/zsh", "PATH": "/usr/bin:/bin", "TERM": "dumb"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()

        let output = try String(contentsOf: directory.appending(path: "out"), encoding: .utf8)
        let values = output.split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
        XCTAssertEqual(values[0], file.path(percentEncoded: false))
        XCTAssertEqual(values[1], context)
        XCTAssertEqual(URL(filePath: values[2]).lastPathComponent, directory.lastPathComponent)
        XCTAssertTrue(values[3].split(separator: ":").contains("/Koeda 1.app/Helpers"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appending(path: "pwned").path(percentEncoded: false)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: script.path(percentEncoded: false)), "一時ファイルが残っている")
    }

    func testSettingsKeepOnlyChangedCommands() throws {
        let name = "koeda.tests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AgentSettings(defaults: defaults)
        XCTAssertEqual(settings.harness, .claude)
        settings.harness = .codex
        settings.setCommand("codex --x", for: .codex)
        XCTAssertEqual(AgentSettings(defaults: defaults).harness, .codex)
        XCTAssertEqual(settings.command(for: .codex), "codex --x")
        settings.setCommand(AgentHarness.codex.defaultCommand, for: .codex)
        XCTAssertNil(defaults.string(forKey: "agentCommand.codex"))
        XCTAssertEqual(settings.command(for: .claude), AgentHarness.claude.defaultCommand)
    }
}
