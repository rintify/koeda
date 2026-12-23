import AppKit
import KoedaModel
import KoedaStorage

@objc(MindMapDocument)
final class MindMapDocument: NSDocument {
    let store = MapStore()
    private var watcher: PackageWatcher?
    /// 最後に読み書きした `document.json`。自分の保存を外部の変更と取り違えないために持つ。
    private var knownDocument: Data?
    /// 変わっていない画像を保存のたびに書き直さないために持つ。
    private var assetFiles: [String: FileWrapper] = [:]

    override init() {
        super.init()
        store.undoManager = undoManager
        store.onCoalescedChange = { [weak self] in self?.updateChangeCount(.changeDone) }
    }

    /// 新規書類。すぐ書き始められるよう、最初のセルを置いておく。
    convenience init(type typeName: String) throws {
        self.init()
        fileType = typeName
        var map = MindMap()
        try map.addRoot(CellContent(text: "中心テーマ"), at: .zero)
        store.load(MindMapPackage(map: map))
    }

    override class var autosavesInPlace: Bool { true }

    override func makeWindowControllers() {
        addWindowController(CanvasWindowController(store: store))
    }

    // MARK: 入力中の文字の確定

    func finishEditing() {
        for controller in windowControllers {
            (controller.contentViewController as? CanvasViewController)?.finishEditing()
        }
    }

    override func save(_ sender: Any?) {
        finishEditing()
        super.save(sender)
    }

    override func canClose(
        withDelegate delegate: Any, shouldClose shouldCloseSelector: Selector?, contextInfo: UnsafeMutableRawPointer?
    ) {
        finishEditing()
        super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
    }

    // MARK: 読み書き

    override func read(from fileWrapper: FileWrapper, ofType typeName: String) throws {
        let package = try MindMapPackage(fileWrapper: fileWrapper)
        knownDocument = fileWrapper.fileWrappers?[MindMapPackage.documentName]?.regularFileContents
        // 並行読み込みを許可していないので、必ずメインスレッドで呼ばれる。
        MainActor.assumeIsolated { store.load(package) }
    }

    override func fileWrapper(ofType typeName: String) throws -> FileWrapper {
        let wrapper = store.package.fileWrapper(reusing: &assetFiles)
        knownDocument = wrapper.fileWrappers?[MindMapPackage.documentName]?.regularFileContents
        return wrapper
    }

    // MARK: 外部からの変更

    override var fileURL: URL? {
        didSet {
            guard fileURL != oldValue else { return }
            watcher = fileURL.flatMap { url in
                PackageWatcher(url: url) { [weak self] in self?.reloadIfChangedExternally() }
            }
        }
    }

    private func reloadIfChangedExternally() {
        guard let url = fileURL,
            let document = try? Data(contentsOf: url.appending(path: MindMapPackage.documentName)),
            document != knownDocument
        else { return }
        // 書きかけで読めないことがある。その場合は次の通知で読み直す。
        guard let package = try? MindMapPackage(contentsOf: url) else { return }

        knownDocument = document
        // 更新しておかないと、次の保存で「ほかのアプリが変更しました」と警告される。
        fileModificationDate = try? FileManager.default
            .attributesOfItem(atPath: url.path(percentEncoded: false))[.modificationDate] as? Date
        store.adoptExternalChange(package)
    }
}
