# Koeda

mac 専用の軽量マインドマップアプリです。Swift / AppKit 製で外部依存がなく、アプリは約 1.4 MB です。

![Koeda の画面](docs/screenshot.jpg)

- セルは自動で整列し、ルートはキャンバスの好きな場所に置けます
- コピーして Figma に貼ると、編集できるレイヤーになります
- 画像は貼り付けかドラッグ&ドロップでセルになります
- 書類はパッケージ (`.koeda`) で、AI が直接、または `koeda` コマンドで編集できます。開いている画面にも即座に反映されます

## インストール

macOS 14 以降と Xcode 15.4 以降が必要です。

```bash
git clone https://github.com/rintify/koeda.git
cd koeda
./scripts/build-app.sh
cp -R dist/Koeda.app /Applications/
```

## 操作

| したいこと | 操作 |
|---|---|
| 新しい木を作る | 何もない場所をダブルクリック |
| 子セルを加える | <kbd>Tab</kbd>、またはセルの右の ＋ |
| 下にセルを加える | <kbd>Return</kbd> |
| 文字を書き換える | 選んでそのまま入力。続きから書くならダブルクリック |
| 改行する | <kbd>Shift</kbd> + <kbd>Return</kbd> |
| 別の木や枝へ移す | セルの上か、セルの間へドラッグ |
| 独立した木にする | 何もない場所へドラッグ (<kbd>⌘</kbd> を押すと近くの木に吸い付かない) |
| 順番を変える | ドラッグ、または <kbd>⌘</kbd> + <kbd>↑</kbd> / <kbd>↓</kbd> |
| 色を変える | 選ぶと下に出る色、または <kbd>⌃</kbd> + 数字 |
| セルではない文字を置く | <kbd>T</kbd> を押してクリック |
| 画像をセルにする | 貼り付け、またはドラッグ&ドロップ |
| 移動・拡大 | 2 本指スクロール・ピンチ (<kbd>Space</kbd> + ドラッグ、<kbd>⌘</kbd> + スクロールでも可) |
| 全体を見る | <kbd>⌘</kbd> + <kbd>1</kbd> |
| Figma に貼る | <kbd>⌘C</kbd> して Figma で <kbd>⌘V</kbd>。何も選ばなければ全体をコピー |

箇条書きや Markdown の見出しを貼り付けると、そのまま木になります。

## AI で編集する

```console
$ koeda show 企画.koeda
- 新アプリの企画  [d8c7q9yw]
  - 目的  [qs5pcs8t yellow]

$ koeda add 企画.koeda --parent qs5pcs8t --text "会議中に使える" --color blue
```

コマンドの一覧と保存形式は [docs/AI.md](docs/AI.md) にあります。

## 開発

```bash
swift test --parallel
```

モジュールの分け方と機能の足し方は [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) にあります。
