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
./build.sh
cp -R dist/Koeda.app /Applications/
```

`./zip.sh` を実行すると、Git で共有するファイルだけを `dist/Koeda-source.zip` にまとめます。

## 操作

| したいこと | 操作 |
|---|---|
| 新しい木を作る | 何もない場所をダブルクリック、または <kbd>⇧⌘</kbd> + <kbd>Return</kbd> |
| 子セルを加える | <kbd>Tab</kbd>、またはセルの右の ＋ |
| 下にセルを加える | セルを選んで <kbd>Return</kbd> (<kbd>⌘</kbd> + <kbd>Return</kbd> でも可) |
| 文字を書き足す | 選んでそのまま入力、またはダブルクリック。末尾から書き始める |
| 改行する | 文字の入力中に <kbd>Return</kbd>。選んだだけの状態からは <kbd>Shift</kbd> + <kbd>Return</kbd> |
| 入力を終えて下にセルを加える | 入力中に <kbd>⌘</kbd> + <kbd>Return</kbd> |
| 入力を終える | <kbd>Esc</kbd>、またはセルの外をクリック |
| 別の木や枝へ移す | セルの上か、セルの間へドラッグ |
| 独立した木にする | 何もない場所へドラッグ (<kbd>⌘</kbd> を押すと近くの木や揃う線に吸い付かない) |
| 順番を変える | ドラッグ、または <kbd>⌘</kbd> + <kbd>↑</kbd> / <kbd>↓</kbd> |
| 色を変える | 選ぶと下に出る色、または <kbd>⌃</kbd> + 数字 |
| セルではない文字を置く | <kbd>T</kbd> を押してクリック |
| 画像をセルにする | 貼り付け、またはドラッグ&ドロップ |
| 画像の大きさを変える | 右側の角をドラッグ、または <kbd>⌥⌘</kbd> + <kbd>+</kbd> / <kbd>-</kbd>。角をダブルクリックで元に戻る |
| AI に編集させる | 右下の AI ボタン、または <kbd>⇧⌘A</kbd> |
| 移動・拡大 | 2 本指スクロール・ピンチ (<kbd>Space</kbd> + ドラッグ、<kbd>⌘</kbd> + スクロールでも可) |
| 全体を見る | <kbd>⌘</kbd> + <kbd>1</kbd> |
| Figma に貼る | <kbd>⌘C</kbd> して Figma で <kbd>⌘V</kbd>。何も選ばなければ全体をコピー |

箇条書きや Markdown の見出しを貼り付けると、そのまま木になります。

## AI で編集する

AI ボタンを押すと、ターミナルで Claude Code などが開き、すぐにこの書類の編集を頼めます。選んでいるセルも伝わります。
使うツールとコマンドは設定 (<kbd>⌘,</kbd>) で変えられます。既定の Claude Code では、`koeda` コマンドだけを確認なしで許可します。

自分で開いた AI からは、`koeda` コマンドで編集できます。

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
