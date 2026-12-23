import AppKit

extension MindMapDocument {
    /// 設定で選んだ AI をターミナルで開き、この書類を編集できるようにする。
    @objc func editWithAI(_ sender: Any?) {
        let settings = AgentSettings()
        guard !settings.command(for: settings.harness).allSatisfy(\.isWhitespace) else {
            SettingsWindowController.shared.showWindow(sender)
            return
        }
        finishEditing()
        // AI はファイルを読むので、先に保存する。まだ名前のない書類では保存先を尋ねる。
        save(withDelegate: self, didSave: #selector(document(_:didSaveForAI:contextInfo:)), contextInfo: nil)
    }

    @objc private func document(_ document: NSDocument, didSaveForAI didSave: Bool, contextInfo: UnsafeMutableRawPointer?) {
        guard didSave, let fileURL else { return }
        let settings = AgentSettings()
        let canvas = windowControllers.lazy.compactMap { $0.contentViewController as? CanvasViewController }.first
        let launcher = AgentLauncher(
            file: fileURL, command: settings.command(for: settings.harness),
            context: AgentLauncher.context(file: fileURL, map: store.map, selection: canvas?.selection ?? []),
            tools: Bundle.main.bundleURL.appending(path: "Contents/Helpers"))
        Task { @MainActor in
            do {
                try await launcher.open(in: settings.terminal)
            } catch {
                presentError(error)
            }
        }
    }
}
