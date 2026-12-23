import AppKit
import KoedaModel
import KoedaScene
import KoedaStorage

/// 書類・選択・編集中の文字・表示をつなぐ。
///
/// 役割ごとの処理は拡張に分けている:
/// `+Input` マウスとキー、`+Commands` メニュー、`+Clipboard` コピーとドロップ。
final class CanvasViewController: NSViewController, InteractionHost {
    enum Tool { case select, text }

    let store: MapStore
    let canvas: CanvasView
    let editor = InlineEditor()
    /// テストで利用者のクリップボードを上書きしないよう、差し替えられるようにしている。
    var pasteboard = NSPasteboard.general
    private(set) var session: EditSession?
    var preview: ((inout MindMap) throws -> Void)?

    var interaction: MouseInteraction?
    var autoscrollTimer: Timer?
    var isSpaceDown = false
    var tool = Tool.select { didSet { toolDidChange() } }
    var selection: Set<ElementID> = [] {
        didSet { if selection != oldValue { selectionDidChange() } }
    }

    private let builder = SceneBuilder()
    private(set) var animator: CanvasAnimator!
    private var accessibility: CanvasAccessibility!
    private let toolbar = CanvasToolbar()
    private let colorBar = ColorBar()
    private let editingHint = EditingHintBar()
    private var hasFramedContent = false

    init(store: MapStore) {
        self.store = store
        let images = ImageCache { [store] name in MainActor.assumeIsolated { store.assets[name] } }
        canvas = CanvasView(scene: builder.build(store.map), images: images)
        super.init(nibName: nil, bundle: nil)

        animator = CanvasAnimator(canvas: canvas) { [weak self] in self?.layoutFloatingViews() }
        accessibility = CanvasAccessibility(canvas: canvas) { [weak self] in self?.selection = [$0] }
        canvas.accessibleElements = { [weak self] in self?.accessibility.children() ?? [] }
        canvas.input = self
        canvas.onOverlayChange = { [weak self] in self?.animator.overlayDidChange() }
        canvas.emptyMessage = "ダブルクリックでセルを追加"
        canvas.registerForDraggedTypes(ClipboardReader.draggedTypes)
        store.onChange = { [weak self] in self?.storeDidChange() }
        editor.onTextChange = { [weak self] in self?.editorTextDidChange($0) }
        editor.onEnd = { [weak self] in self?.editorDidEnd($0) }
        pinUnplacedElements()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) は使わない") }

    override func loadView() {
        view = canvas
        canvas.addSubview(colorBar)
        canvas.addSubview(editingHint)
        canvas.addSubview(toolbar)
        for panel in [colorBar, editingHint, toolbar] { panel.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            toolbar.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            toolbar.bottomAnchor.constraint(equalTo: canvas.bottomAnchor, constant: -20),
            colorBar.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            colorBar.bottomAnchor.constraint(equalTo: toolbar.topAnchor, constant: -8),
            editingHint.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            editingHint.bottomAnchor.constraint(equalTo: toolbar.topAnchor, constant: -8),
        ])
        colorBar.onPick = { [weak self] in self?.setColor($0) }
        colorBar.onCustom = { [weak self] in self?.showColorPanel(nil) }
        layoutFloatingViews()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(canvas)
        if selection.isEmpty, store.map.cells.count == 1 { selection = Set(store.map.cells.keys) }
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        // カラーパネルはアプリに 1 つで、送り先を保持しない。
        NSColorPanel.shared.setTarget(nil)
    }

    override var undoManager: UndoManager? { store.undoManager }

    // MARK: 表示

    /// 編集中の下書きも含めた、画面に出すべき内容。
    var displayedMap: MindMap {
        var map = session?.applied(to: store.map) ?? store.map
        // 途中で外部から変更されて当てはまらなくなったら、何もしない。
        try? preview?(&map)
        return map
    }

    func refresh(animated: Bool) {
        animator.show(builder.build(displayedMap), animated: animated)
    }

    func setCamera(_ camera: Camera) { animator.setCamera(camera) }

    /// ボタンやメニューからの拡大・移動。続けて押しても、行き先から計算するのでずれない。
    func moveCamera(_ change: (inout Camera) -> Void) {
        var camera = animator.finalCamera
        change(&camera)
        animator.show(builder.build(displayedMap), camera: camera, animated: true)
    }

    func zoomToFitContent(animated: Bool) {
        let scene = builder.build(displayedMap)
        var camera = canvas.camera
        camera.fit(scene.bounds, in: unobstructedArea)
        animator.show(scene, camera: camera, animated: animated)
    }

    /// 下のツールバーと色の一覧に隠れない範囲。
    var unobstructedArea: CGRect {
        let (margin, bottom): (CGFloat, CGFloat) = (56, 130)
        let size = canvas.bounds.size
        return CGRect(
            x: margin, y: margin, width: max(size.width - margin * 2, 50), height: max(size.height - margin - bottom, 50))
    }

    /// 要素が画面の外なら、見えるところまで動かす。
    func reveal(_ id: ElementID) {
        let scene = builder.build(displayedMap)
        guard let frame = scene.frame(of: id) else { return }
        var camera = animator.finalCamera
        camera.reveal(frame, in: unobstructedArea)
        animator.show(scene, camera: camera, animated: true)
    }

    func canvasDidResize() {
        if !hasFramedContent, canvas.bounds.width > 100, canvas.window != nil {
            hasFramedContent = true
            zoomToFitContent(animated: false)
        }
        layoutFloatingViews()
    }

    private func pinUnplacedElements() {
        guard store.map.hasUnplacedElements else { return }
        let origins = builder.build(store.map).origins
        store.pinOrigins { origins[$0] }
    }

    private func storeDidChange() {
        pinUnplacedElements()
        // 編集中の要素が Undo や外部の変更で消えたら、編集をやめる。
        if let session, session.applied(to: store.map) == nil {
            self.session = nil
            editor.end()
            canvas.overlay.editing = nil
        }
        selection = selection.filter(displayedMap.contains)
        if let hovered = canvas.overlay.hovered, !displayedMap.contains(hovered) { canvas.overlay.hovered = nil }
        refresh(animated: true)
        updateAddHandle()
    }

    private func selectionDidChange() {
        store.endCoalescing()
        canvas.overlay.selection = selection
        updateAddHandle()
        layoutFloatingViews()
    }

    private func toolDidChange() {
        toolbar.isTextToolActive = tool == .text
        canvas.cursor = tool == .text ? .crosshair : .arrow
    }

    /// 選択や表示位置に合わせて、色の一覧・入力欄・倍率表示を更新する。
    func layoutFloatingViews() {
        toolbar.zoom = canvas.camera.zoom
        if let placement = editorPlacement() { editor.update(placement, camera: canvas.camera) }

        let colors = Set(selection.compactMap { store.map.cells[$0]?.content.color })
        colorBar.isShown = !colors.isEmpty && session == nil
        editingHint.isShown = session != nil
        colorBar.current = colors.count == 1 ? colors.first : nil
    }

    /// ＋ボタンとつまみは、指しているセル、なければ 1 つだけ選んだセルに出す。
    func updateAddHandle() {
        guard interaction == nil, session == nil, tool == .select else {
            if canvas.overlay.addHandle != nil { canvas.overlay.addHandle = nil }
            if canvas.overlay.resizeHandles != nil { canvas.overlay.resizeHandles = nil }
            return
        }
        let hovered = canvas.overlay.hovered.flatMap { store.map.cells[$0]?.id }
        let selected = selection.count == 1 ? selection.first.flatMap { store.map.cells[$0]?.id } : nil
        let target = hovered ?? selected
        canvas.overlay.addHandle = target
        canvas.overlay.resizeHandles = target.flatMap { store.map.cells[$0]?.content.image == nil ? nil : $0 }
    }

    // MARK: 文字の編集

    /// 既存の要素を編集する。`replacing` を渡すと、その入力で元の文字を置き換える。
    func beginEditing(_ id: ElementID, replacing event: NSEvent? = nil) {
        guard let text = store.map.text(of: id) else { return }
        begin(EditSession(id: id, actionName: "文字の編集", insert: nil, text: text), replacing: event)
    }

    /// 新しい要素を作りながら編集を始める。`insert` は渡された ID で要素を加える。
    func beginInserting(_ actionName: String, _ insert: @escaping (inout MindMap, ElementID) throws -> Void) {
        let id = ElementID.random()
        begin(EditSession(id: id, actionName: actionName, insert: { try insert(&$0, id) }, text: ""), replacing: nil)
    }

    private func begin(_ newSession: EditSession, replacing event: NSEvent?) {
        finishEditing()
        guard newSession.applied(to: store.map) != nil else { return NSSound.beep() }
        session = newSession
        canvas.overlay.editing = newSession.id
        canvas.overlay.hovered = nil
        selection = [newSession.id]
        reveal(newSession.id)
        updateAddHandle()
        guard let placement = editorPlacement() else { return }
        editor.begin(in: canvas, text: newSession.text, placement: placement, camera: canvas.camera, replacing: event)
        layoutFloatingViews()
    }

    /// 編集中なら内容を確定する。空の新しい要素は捨てる。
    func finishEditing() {
        editor.commitMarkedText()
        guard var finished = session else { return }
        // 書き終わりに押した Return で、セルの下に空の行が残らないようにする。開いただけなら何も変えない。
        if finished.text != store.map.text(of: finished.id) { finished.trimTrailingNewlines() }
        session = nil
        editor.end()
        canvas.overlay.editing = nil

        if finished.shouldDiscard(in: store.map) {
            if !finished.isNew { store.edit("削除") { $0.remove([finished.id]) } }
            selection.remove(finished.id)
        } else if let result = finished.applied(to: store.map) {
            store.edit(finished.actionName) { $0 = result }
        }
        refresh(animated: true)
        updateAddHandle()
        layoutFloatingViews()
    }

    private func editorTextDidChange(_ text: String) {
        session?.text = text
        refresh(animated: false)
        if let id = session?.id, let frame = canvas.scene.frame(of: id) {
            var camera = canvas.camera
            camera.reveal(frame, in: unobstructedArea)
            if camera != canvas.camera { setCamera(camera) }
        }
    }

    private func editorDidEnd(_ ending: InlineEditor.Ending) {
        guard let finished = session else { return }
        let fallback = finished.isNew ? displayedMap.cells[finished.id]?.parent : nil
        finishEditing()
        guard store.map.contains(finished.id) else {
            // 何も書かずに終えた。続けて操作できるよう、元のセルを選び直す。
            if let fallback { selection = [fallback] }
            return
        }
        // セルではない文字には下も子もないので、確定だけする。
        guard store.map.cells[finished.id] != nil else { return }
        switch ending {
        case .finished: break
        case .addChild: addChild(to: finished.id)
        case .addSibling:
            selection = [finished.id]
            addSiblingCell(nil)
        }
    }

    private func editorPlacement() -> InlineEditor.Placement? {
        guard let id = session?.id else { return nil }
        let theme = canvas.scene.theme
        if let item = canvas.scene.cell(id) {
            return .init(
                textFrame: item.textFrame.offsetBy(dx: item.frame.minX, dy: item.frame.minY),
                elementFrame: item.frame, maxTextWidth: theme.cellMaxTextWidth, style: theme.cellText,
                color: NSColor(cgColor: item.style.text.cgColor) ?? .black)
        }
        return canvas.scene.note(id).map { item in
            .init(
                textFrame: item.frame, elementFrame: item.frame, maxTextWidth: theme.noteMaxWidth,
                style: theme.noteText, color: NSColor(cgColor: item.color.cgColor) ?? .black)
        }
    }
}
