import AppKit
import KoedaModel
import XCTest
@testable import KoedaApp
@testable import KoedaStorage

/// 本物のウインドウとイベントでキャンバスを操作する。画面には出さない。
@MainActor
final class CanvasHarness {
    let store = MapStore()
    let undoManager = UndoManager()
    let controller: CanvasViewController
    private let window: NSWindow

    init(_ build: (inout MindMap) throws -> Void) throws {
        var map = MindMap()
        try build(&map)
        store.load(MindMapPackage(map: map))
        undoManager.groupsByEvent = false
        store.undoManager = undoManager
        controller = CanvasViewController(store: store)
        window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        window.setContentSize(CGSize(width: 1000, height: 700))
        // 表示を 100%・原点 (-300, -300) に固定して、座標を読みやすくする。
        var camera = Camera()
        camera.origin = CGPoint(x: -300, y: -300)
        controller.setCamera(camera)
        window.makeFirstResponder(controller.canvas)
    }

    var map: MindMap { store.map }
    var canvas: CanvasView { controller.canvas }

    /// 1 回の操作を 1 つの Undo にまとめる。実際のアプリではイベントごとに自動でまとまる。
    func grouped(_ body: () throws -> Void) rethrows {
        undoManager.beginUndoGrouping()
        defer { undoManager.endUndoGrouping() }
        try body()
    }

    func center(_ id: ElementID) -> CGPoint {
        let frame = canvas.camera.toView(canvas.scene.frame(of: id)!)
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    /// 動きが終わるまで待つ。
    func settle() { play(0.45) }

    /// 画面に出していないウインドウには更新の合図が来ないので、自分でコマを進める。
    func play(_ duration: TimeInterval) {
        let end = Date().addingTimeInterval(duration)
        while Date() < end {
            RunLoop.main.run(until: min(end, Date().addingTimeInterval(1 / 60)))
            controller.animator.tick()
        }
    }

    // MARK: 入力

    func click(_ point: CGPoint, count: Int = 1, modifiers: NSEvent.ModifierFlags = []) {
        for number in 1...count {
            send(.leftMouseDown, at: point, count: number, modifiers: modifiers)
            send(.leftMouseUp, at: point, count: number, modifiers: modifiers)
        }
    }

    func press(_ point: CGPoint) { send(.leftMouseDown, at: point) }
    func drag(_ point: CGPoint, modifiers: NSEvent.ModifierFlags = []) {
        send(.leftMouseDragged, at: point, modifiers: modifiers)
    }
    func release(_ point: CGPoint) { send(.leftMouseUp, at: point) }

    func drag(from start: CGPoint, to end: CGPoint, modifiers: NSEvent.ModifierFlags = []) {
        press(start)
        drag(CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2), modifiers: modifiers)
        drag(end, modifiers: modifiers)
        release(end)
        settle()
    }

    private func send(
        _ type: NSEvent.EventType, at point: CGPoint, count: Int = 1, modifiers: NSEvent.ModifierFlags = []
    ) {
        let event = NSEvent.mouseEvent(
            with: type, location: canvas.convert(point, to: nil), modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            eventNumber: 0, clickCount: count, pressure: 1)!
        switch type {
        case .leftMouseDown:
            let target = canvas.hitTest(canvas.superview!.convert(point, from: canvas))
            (target ?? canvas).mouseDown(with: event)
        case .leftMouseDragged: canvas.mouseDragged(with: event)
        default: canvas.mouseUp(with: event)
        }
    }

    enum Key: String {
        case enter = "\r", tab = "\t", escape = "\u{1B}", delete = "\u{7F}"
        case up = "\u{F700}", down = "\u{F701}", left = "\u{F702}", right = "\u{F703}"

        var code: UInt16 {
            switch self {
            case .enter: 36
            case .tab: 48
            case .escape: 53
            case .delete: 51
            case .up: 126
            case .down: 125
            case .left: 123
            case .right: 124
            }
        }
    }

    func key(_ key: Key, modifiers: NSEvent.ModifierFlags = []) {
        send(key.rawValue, code: key.code, modifiers: modifiers)
    }

    func type(_ text: String) {
        for character in text { send(String(character), code: 0) }
    }

    /// 日本語入力が変換中の文字を渡してくるときと同じ呼び方をする。
    func compose(_ text: String) {
        guard let client = window.firstResponder as? NSTextInputClient else { return XCTFail("入力欄がない") }
        let marked = NSAttributedString(string: text, attributes: [
            .underlineStyle: NSUnderlineStyle.single.rawValue, .markedClauseSegment: 0,
        ])
        client.setMarkedText(
            marked, selectedRange: NSRange(location: marked.length, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    private func send(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
        // 実際のアプリと同じく、⌘ の付いたキーは先に performKeyEquivalent へ流れる。
        if modifiers.contains(.command), canvas.performKeyEquivalent(with: event) { return }
        window.firstResponder?.keyDown(with: event)
    }

    /// いまの見た目を PNG にする。
    func snapshot() -> Data? {
        canvas.layoutSubtreeIfNeeded()
        guard let bitmap = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds) else { return nil }
        canvas.cacheDisplay(in: canvas.bounds, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])
    }
}
