import AppKit
import KoedaModel
import KoedaScene

extension CanvasViewController: CanvasInputHandler {
    // MARK: マウス

    func mouseDown(at point: CGPoint, event: NSEvent) {
        finishEditing()
        if canvas.window?.firstResponder !== canvas { canvas.window?.makeFirstResponder(canvas) }

        if isSpaceDown || event.type == .otherMouseDown {
            begin(PanInteraction(host: self, start: point))
            return
        }
        let position = canvas.camera.toCanvas(point)
        if tool == .text {
            tool = .select
            addNote(at: position)
            return
        }
        if let id = canvas.overlay.addHandle, isOnAddHandle(point) {
            addChild(to: id)
            return
        }

        if let id = canvas.overlay.resizeHandles, isOnResizeHandle(point) {
            if event.clickCount == 2 {
                resetImageSize(of: [id])
            } else if let resizing = ResizeImageInteraction(host: self, id: id, start: point) {
                selection = [id]
                begin(resizing)
            }
            return
        }

        let isExtending = event.modifierFlags.contains(.shift)
        guard let id = canvas.scene.element(at: position) else {
            if event.clickCount == 2 {
                addRoot(centeredAt: position)
            } else {
                if !isExtending { selection = [] }
                begin(MarqueeInteraction(host: self, start: point))
            }
            return
        }
        if event.clickCount == 2 {
            beginEditing(id)
            return
        }

        let wasSelected = selection.contains(id)
        if isExtending {
            selection.formSymmetricDifference([id])
            if wasSelected { return }
        } else if !wasSelected {
            selection = [id]
        }
        begin(MoveInteraction(host: self, start: point) { [weak self] in
            // 複数選択の中の 1 つをただクリックしたら、それだけを選び直す。
            if wasSelected && !isExtending { self?.selection = [id] }
        })
    }

    func mouseDragged(to point: CGPoint, event: NSEvent) {
        interaction?.dragged(to: point, modifiers: event.modifierFlags)
        layoutFloatingViews()
        updateAutoscroll(at: point)
    }

    func mouseUp(at point: CGPoint, event: NSEvent) {
        finishInteraction { $0.ended() }
        mouseMoved(to: point)
    }

    func mouseMoved(to point: CGPoint) {
        guard interaction == nil else { return }
        let onHandle = isOnAddHandle(point)
        if canvas.overlay.isAddHandleHovered != onHandle { canvas.overlay.isAddHandleHovered = onHandle }
        let onResize = isOnResizeHandle(point)
        if !onHandle && !onResize {
            // セルから＋ボタンへ移る途中で消えないよう、その間はそのままにする。
            let hovered = canvas.scene.element(at: canvas.camera.toCanvas(point))
            if hovered != canvas.overlay.hovered, hovered != nil || !isNearAddHandle(point) {
                canvas.overlay.hovered = hovered
                updateAddHandle()
            }
        }
        if isSpaceDown {
            canvas.cursor = .openHand
        } else if tool == .text {
            canvas.cursor = .crosshair
        } else {
            canvas.cursor = onHandle ? .pointingHand : onResize ? .resizeLeftRight : .arrow
        }
    }

    func mouseExited() {
        canvas.overlay.hovered = nil
        canvas.overlay.isAddHandleHovered = false
        updateAddHandle()
    }

    private func begin(_ newInteraction: MouseInteraction) {
        interaction = newInteraction
        updateAddHandle()
        layoutFloatingViews()
    }

    private func finishInteraction(_ finish: (MouseInteraction) -> Void) {
        guard let current = interaction else { return }
        autoscrollTimer?.invalidate()
        autoscrollTimer = nil
        interaction = nil
        finish(current)
        canvas.cursor = isSpaceDown ? .openHand : .arrow
        updateAddHandle()
        layoutFloatingViews()
    }

    private var addHandleFrame: CGRect? {
        guard let id = canvas.overlay.addHandle, let frame = canvas.scene.cell(id)?.frame else { return nil }
        return CanvasOverlay.addHandleFrame(for: frame, camera: canvas.camera)
    }

    private func isOnAddHandle(_ point: CGPoint) -> Bool {
        addHandleFrame?.insetBy(dx: -3, dy: -3).contains(point) ?? false
    }

    private func isOnResizeHandle(_ point: CGPoint) -> Bool {
        guard let id = canvas.overlay.resizeHandles, let frame = canvas.scene.cell(id)?.frame else { return false }
        return CanvasOverlay.resizeHandleFrames(for: frame, camera: canvas.camera)
            .contains { $0.insetBy(dx: -4, dy: -4).contains(point) }
    }

    private func isNearAddHandle(_ point: CGPoint) -> Bool {
        addHandleFrame?.insetBy(dx: -14, dy: -14).contains(point) ?? false
    }

    // MARK: 端での自動スクロール

    private func updateAutoscroll(at point: CGPoint) {
        autoscrollTimer?.invalidate()
        autoscrollTimer = nil
        guard interaction?.autoscrolls == true else { return }
        let speed = autoscrollSpeed(at: point)
        guard speed != .zero else { return }

        let modifiers = NSEvent.modifierFlags
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                var camera = self.canvas.camera
                camera.pan(by: speed)
                self.setCamera(camera)
                self.interaction?.dragged(to: point, modifiers: modifiers)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        autoscrollTimer = timer
    }

    private func autoscrollSpeed(at point: CGPoint) -> CGSize {
        let margin: CGFloat = 28
        func speed(_ position: CGFloat, _ length: CGFloat) -> CGFloat {
            if position < margin { return min((margin - position) * 0.4, 20) }
            if position > length - margin { return max((length - margin - position) * 0.4, -20) }
            return 0
        }
        return CGSize(width: speed(point.x, canvas.bounds.width), height: speed(point.y, canvas.bounds.height))
    }

    // MARK: 移動と拡大

    func scroll(by delta: CGSize) {
        var camera = canvas.camera
        camera.pan(by: delta)
        setCamera(camera)
    }

    func zoom(by factor: CGFloat, around point: CGPoint) {
        var camera = canvas.camera
        camera.zoom(to: camera.zoom * factor, around: point)
        setCamera(camera)
    }

    /// 2 本指のダブルタップ。指した要素に寄り、もう一度で全体に戻る。
    func smartZoom(at point: CGPoint) {
        guard let id = canvas.scene.element(at: canvas.camera.toCanvas(point)), canvas.camera.zoom < 1.5,
            let frame = canvas.scene.frame(of: id)
        else { return zoomToFitContent(animated: true) }
        moveCamera { $0.fit(frame, in: unobstructedArea, maximumZoom: 2) }
    }

    // MARK: キーボード

    func handleKeyDown(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard !modifiers.contains(.command), !modifiers.contains(.control) else { return false }

        switch event.specialKey {
        case .tab: addChildCell(nil)
        case .carriageReturn, .enter, .newline:
            if modifiers.isDisjoint(with: [.shift, .option]) { addSiblingCell(nil) } else { editOnNewLine() }
        case .delete, .deleteForward, .backspace: delete(nil)
        case .leftArrow: navigate(.left)
        case .rightArrow: navigate(.right)
        case .upArrow: navigate(.up)
        case .downArrow: navigate(.down)
        case .f2: editSelection(nil)
        case .some: return false
        case nil: return keyDownCharacter(event)
        }
        return true
    }

    /// 選んだだけの状態で改行を求められたら、続きの行から書き始める。
    private func editOnNewLine() {
        guard selection.count == 1, let id = selection.first else { return }
        beginEditing(id)
        editor.insertNewline()
    }

    private func keyDownCharacter(_ event: NSEvent) -> Bool {
        guard let characters = event.characters, let first = characters.unicodeScalars.first else { return false }
        if first.value == 0x1B {
            escape()
        } else if characters == " " {
            isSpaceDown = true
            if interaction == nil { canvas.cursor = .openHand }
        } else if first.value < 0x20 {
            return false
        } else if selection.count == 1, let id = selection.first {
            // 選んで打ち始めるだけで書き換えられる。
            beginEditing(id, replacing: event)
        } else if characters.lowercased() == "t" {
            activateTextTool(nil)
        } else {
            return false
        }
        return true
    }

    func handleKeyUp(_ event: NSEvent) {
        guard event.characters == " " else { return }
        isSpaceDown = false
        if interaction == nil { canvas.cursor = .arrow }
    }

    private func escape() {
        if interaction != nil {
            finishInteraction { $0.cancelled() }
        } else if tool != .select {
            tool = .select
        } else {
            selection = []
        }
    }

    private func navigate(_ direction: SpatialNavigator.Direction) {
        let map = store.map
        let current = selection.first { map.cells[$0] != nil }
        let next = current.map {
            SpatialNavigator(map: map, scene: canvas.scene).neighbor(of: $0, toward: direction)
        } ?? map.trees.first?.root
        guard let next else { return }
        selection = [next]
        reveal(next)
    }
}
