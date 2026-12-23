# AI からの操作

アプリの AI ボタン (⇧⌘A) は、設定で選んだ AI を書類のあるフォルダで起動します。`koeda` は PATH に入り、
`$KOEDA_FILE` に書類のパス、`$KOEDA_CONTEXT` に編集方法と選択中のセルの説明が入ります。

Koeda の書類 (`.koeda`) はただのフォルダです。AI は次のどちらでも編集でき、アプリで開いている書類にも即座に反映されます。
反映された変更は、アプリ側で ⌘Z を押せば取り消せます。

## 1. `koeda` コマンド (おすすめ)

アプリに同梱されています。

```bash
ln -s /Applications/Koeda.app/Contents/Helpers/koeda /usr/local/bin/koeda
```

まず `show` で ID を確かめ、その ID を指定して編集します。

```console
$ koeda show 企画.koeda
- 新アプリの企画  [d8c7q9yw]
  - 目的  [qs5pcs8t yellow]
    - 考えを素早く整理する  [bwc2hzk6]

> セルではない文字  [rwx7rb5x]

$ koeda add 企画.koeda --parent qs5pcs8t --text "会議中に使える"
4j8txmq4
```

| コマンド | 内容 |
|---|---|
| `new <file> [--outline <path\|->]` | 書類を作る。箇条書きや Markdown の見出しから木を作れる |
| `show <file> [--json]` | 内容を ID 付きの箇条書きで表示する |
| `add <file> [--parent ID] [--index N] [--text T] [--color C] [--image PATH] [--at X,Y]` | セルを加える。`--parent` を省くと新しい木 |
| `note <file> --text T [--at X,Y]` | セルではない文字を加える |
| `set <file> <ID>... [--text T] [--color C] [--image-width N]` | 文字・色・画像の表示幅を変える。幅 0 で自動に戻す |
| `move <file> <ID> (--parent ID [--index N] \| --at X,Y)` | 枝ごと移す |
| `delete <file> <ID>...` | 枝ごと消す |
| `import <file> [--parent ID] [--outline <path\|->]` | 箇条書きをまとめて加える |
| `apply <file> [<ops.json\|->]` | 複数の操作をまとめて行う |
| `export <file> --output <path.svg\|png\|md> [--id ID]` | 書き出す。PNG にすれば AI が見た目を確かめられる |
| `validate <file>` | 正しく読めるか確かめる |

加えた要素の ID は標準出力に 1 行ずつ出ます。終了コードは 0 が成功、1 が失敗、2 が使い方の誤りです。

### まとめて編集する

`apply` は 1 つでも失敗すると何も変えません。自分で `id` を決めておけば、後の操作から参照できます。

```bash
koeda apply 企画.koeda - <<'JSON'
[
  {"op": "add", "id": "plan", "parent": "d8c7q9yw", "text": "計画", "color": "blue",
   "children": [{"text": "設計"}, {"text": "実装"}]},
  {"op": "update", "id": "qs5pcs8t", "text": "ねらい", "color": "#FFE8A3"},
  {"op": "update", "id": "kig6xard", "imageWidth": 320},
  {"op": "move", "id": "bwc2hzk6", "parent": "plan", "index": 0},
  {"op": "move", "id": "plan", "x": 0, "y": 400},
  {"op": "delete", "ids": ["4j8txmq4"]},
  {"op": "addNote", "text": "メモ", "x": 0, "y": -80}
]
JSON
```

## 2. `document.json` を直接編集する

```
企画.koeda/
  document.json   マップ本体
  assets/         画像
```

```json
{
  "version": 1,
  "trees": [
    { "id": "d8c7q9yw", "text": "新アプリの企画", "x": 0, "y": 140, "children": [
      { "id": "qs5pcs8t", "text": "目的", "color": "yellow" },
      { "text": "新しいセルは text だけでよい" }
    ] }
  ],
  "notes": [
    { "id": "rwx7rb5x", "text": "セルではない文字", "x": 0, "y": -60 }
  ]
}
```

- 位置を持つのはルートとテキストだけです。子セルは `children` の順に自動で並びます。
- `id`、`color`、`x` / `y` は省けます。既存の `id` は変えないでください。
- 色は `white gray red orange yellow green teal blue violet pink` か `#RRGGBB` です。
- 画像は `assets/` に置き、`"image": {"asset": "ファイル名"}` で参照します。参照されていない画像は次の保存で消えます。
- 画像の表示幅は `image` の `displayWidth` で変えます。`width` と `height` は元画像の大きさなので変えないでください。
- 書き終えたら `koeda validate` で確かめてください。壊れた JSON はアプリに反映されません。

正確な定義は [koeda.schema.json](koeda.schema.json) にあります。

## 画面を操作する AI へ

セルとテキストは、アクセシビリティ要素として公開されています。ラベルは文字、識別子は `document.json` の `id` と同じです。
