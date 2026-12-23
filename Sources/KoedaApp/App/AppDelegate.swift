import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // すぐ保存しておくと、AI や CLI がいつでも最新の内容を読める。
        NSDocumentController.shared.autosavingDelay = 1
        NSWindow.allowsAutomaticWindowTabbing = true
    }

    @objc func showSettings(_ sender: Any?) { SettingsWindowController.shared.showWindow(sender) }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}

@objc(KoedaApplication)
final class KoedaApplication: NSApplication {
    /// 書類の保存確認より先に、入力中の文字を確定する。
    override func terminate(_ sender: Any?) {
        NSDocumentController.shared.documents.forEach { ($0 as? MindMapDocument)?.finishEditing() }
        super.terminate(sender)
    }
}
