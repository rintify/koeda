import AppKit
import KoedaModel

/// メニューバー。各項目はレスポンダチェーン (多くは `CanvasViewController`) が受け取る。
enum MainMenu {
    static func make() -> NSMenu {
        let menu = NSMenu()
        for submenu in [application(), file(), edit(), insert(), cell(), view(), window()] {
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }

    private static func application() -> NSMenu {
        NSMenu(title: "Koeda", items: [
            item("Koeda について", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("設定…", #selector(AppDelegate.showSettings(_:)), ","),
            .separator(),
            item("Koeda を隠す", #selector(NSApplication.hide(_:)), "h"),
            item("ほかを隠す", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("すべてを表示", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Koeda を終了", #selector(NSApplication.terminate(_:)), "q"),
        ])
    }

    private static func file() -> NSMenu {
        // 「最近使った項目を開く」は AppKit が自動で加える。
        return NSMenu(title: "ファイル", items: [
            item("新規", #selector(NSDocumentController.newDocument(_:)), "n"),
            item("開く…", #selector(NSDocumentController.openDocument(_:)), "o"),
            .separator(),
            item("AI で編集", #selector(MindMapDocument.editWithAI(_:)), "a", [.command, .shift]),
            .separator(),
            item("閉じる", #selector(NSWindow.performClose(_:)), "w"),
            item("保存…", #selector(NSDocument.save(_:)), "s"),
            item("複製", #selector(NSDocument.duplicate(_:)), "s", [.command, .shift]),
            item("名称変更…", #selector(NSDocument.rename(_:))),
            item("移動…", #selector(NSDocument.move(_:))),
            item("最後に保存した状態に戻す", #selector(NSDocument.revertToSaved(_:))),
        ])
    }

    private static func edit() -> NSMenu {
        NSMenu(title: "編集", items: [
            item("取り消す", Selector(("undo:")), "z"),
            item("やり直す", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("カット", #selector(NSText.cut(_:)), "x"),
            item("コピー (Figma に貼り付け可)", #selector(NSText.copy(_:)), "c"),
            item("箇条書きとしてコピー", #selector(CanvasViewController.copyAsOutline(_:)), "c", [.command, .shift]),
            item("ペースト", #selector(NSText.paste(_:)), "v"),
            item("複製", #selector(CanvasViewController.duplicateSelection(_:)), "d"),
            item("削除", #selector(NSText.delete(_:))),
            item("すべてを選択", #selector(NSText.selectAll(_:)), "a"),
        ])
    }

    private static func insert() -> NSMenu {
        NSMenu(title: "挿入", items: [
            item("新しい木", #selector(CanvasViewController.addRootCell(_:)), "\r", [.command, .shift]),
            item("子セル (Tab)", #selector(CanvasViewController.addChildCell(_:))),
            item("下にセル (Return)", #selector(CanvasViewController.addSiblingCell(_:)), "\r"),
            .separator(),
            item("テキスト", #selector(CanvasViewController.activateTextTool(_:)), "t", [.command, .shift]),
            item("画像…", #selector(CanvasViewController.chooseImage(_:)), "k", [.command, .shift]),
        ])
    }

    private static func cell() -> NSMenu {
        let colors = CellColor.Preset.allCases.enumerated().map { index, preset in
            let key = index < 9 ? "\(index + 1)" : "0"
            let item = item(preset.title, #selector(CanvasViewController.applyPresetColor(_:)), key, [.control])
            item.representedObject = preset.rawValue
            return item
        }
        let color = NSMenuItem(title: "色", action: nil, keyEquivalent: "")
        color.submenu = NSMenu(title: "色", items: colors + [
            .separator(), item("カスタム…", #selector(CanvasViewController.showColorPanel(_:))),
        ])
        return NSMenu(title: "セル", items: [
            item("文字を編集", #selector(CanvasViewController.editSelection(_:))),
            color,
            .separator(),
            item("画像を大きく", #selector(CanvasViewController.enlargeImage(_:)), "+", [.command, .option]),
            item("画像を小さく", #selector(CanvasViewController.shrinkImage(_:)), "-", [.command, .option]),
            item("画像の大きさを元に戻す", #selector(CanvasViewController.resetImageSize(_:)), "0", [.command, .option]),
            .separator(),
            item("上へ移動", #selector(CanvasViewController.moveSelectionUp(_:)), upArrow),
            item("下へ移動", #selector(CanvasViewController.moveSelectionDown(_:)), downArrow),
        ])
    }

    private static func view() -> NSMenu {
        NSMenu(title: "表示", items: [
            item("拡大", #selector(CanvasViewController.zoomIn(_:)), "+"),
            item("縮小", #selector(CanvasViewController.zoomOut(_:)), "-"),
            item("実際のサイズ", #selector(CanvasViewController.zoomToActualSize(_:)), "0"),
            item("全体を表示", #selector(CanvasViewController.zoomToFit(_:)), "1"),
            .separator(),
            item("フルスクリーンにする", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
    }

    private static func window() -> NSMenu {
        let menu = NSMenu(title: "ウインドウ", items: [
            item("しまう", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("拡大／縮小", #selector(NSWindow.performZoom(_:))),
        ])
        NSApplication.shared.windowsMenu = menu
        return menu
    }

    private static let upArrow = String(UnicodeScalar(NSUpArrowFunctionKey)!)
    private static let downArrow = String(UnicodeScalar(NSDownArrowFunctionKey)!)

    private static func item(
        _ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }
}

extension NSMenu {
    fileprivate convenience init(title: String, items: [NSMenuItem]) {
        self.init(title: title)
        items.forEach(addItem)
    }
}

extension CellColor.Preset {
    var title: String {
        switch self {
        case .white: "白"
        case .gray: "グレー"
        case .red: "赤"
        case .orange: "オレンジ"
        case .yellow: "黄"
        case .green: "緑"
        case .teal: "ティール"
        case .blue: "青"
        case .violet: "紫"
        case .pink: "ピンク"
        }
    }
}
