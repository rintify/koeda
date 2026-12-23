# 設計

## 全体像

```
KoedaModel ──┬─▶ KoedaScene ────┐
             └─▶ KoedaStorage ──┴─▶ KoedaAutomation ──┬─▶ KoedaCLI  (koeda コマンド)
                                                      └─▶ KoedaApp  (Koeda.app)
```

依存は左から右への一方通行で、`Package.swift` のターゲット分割によってコンパイラが守ります。

| モジュール | 責務 | 知らないこと |
|---|---|---|
| `KoedaModel` | マップの値型 `MindMap` と編集操作。木の整合性を保証する | 見た目、ファイル、UI |
| `KoedaScene` | `MindMap` → `Scene` (何をどこに描くか) → 画面 / SVG / PNG | ファイル、UI |
| `KoedaStorage` | `.koeda` パッケージと画像の読み書き | 見た目、UI |
| `KoedaAutomation` | 箇条書きの変換、編集コマンド、協調的なファイル更新 | UI |
| `KoedaCLI` | 引数を編集コマンドに変えるだけ | |
| `KoedaApp` | ウインドウ、入力、クリップボード | |

## 要になる決まり

**状態は `MapStore` の `MindMap` だけ。** 変更は必ず `MapStore.edit` を通り、値型のスナップショットで自動的に Undo できます。
操作ごとに Undo を書く必要はありません。

**見た目は `Scene` だけが決める。** 画面・SVG・PNG は同じ `Scene` を描くだけなので、Figma に貼ったものと画面が食い違いません。
寸法と色は `Theme` に集めています。

**入力中の文字は下書き。** `EditSession` は確定するまで `MapStore` に触れません。
追加と入力が 1 回の Undo になり、空のまま終えれば跡が残らず、入力中に AI がファイルを変えても重ね直せます。

**ドラッグの行き先は開始時の図で判定する。** `DropTargetResolver` は途中で並べ替えないので、行き先がちらつきません。
セルの移動と画像のドロップで共用しています。

**演出は図と分ける。** `EffectTimeline` が図の変化と選択から「矢印の伸び」「浮き上がり」などを作り、`CanvasView` は描くだけです。
`Scene` は常に最終形なので、書き出しやヒット判定は演出の影響を受けません。時刻は外から渡すので、画面なしで確かめられます。

**操作中の変更は `preview` に置く。** 画像の大きさを変えている間などは `MapStore` に書かず、離したときに 1 回だけ `edit` します。

**外部の変更は Undo できる編集として取り込む。** `PackageWatcher` が検知し、`MapStore.adoptExternalChange` に渡します。

## Figma へのコピー

クリップボードには SVG のコードと、Koeda 同士で使う専用形式を載せます。SVG には次の制約があります。

- `marker` と `pattern` は [Figma が取り込まない](https://help.figma.com/hc/en-us/articles/360040030374)ので、矢じりは線で、画像は `image` で描く。
- PNG は載せない。編集できない 1 枚絵として貼られるおそれがあるため。
- 日本語は全角幅のヒラギノ角ゴで採寸する。既定の UI 用字形は幅が狭く、Figma で枠からずれるため。

## 機能を足すとき

| 足したいもの | 触る場所 |
|---|---|
| セルの新しい属性 | `CellContent` → `CellRecord` / `DocumentCodec` → `SceneBuilder` |
| 別の並べ方 | `LayoutEngine` を実装して `SceneBuilder` に渡す |
| 書き出し形式 | `Scene` を受け取る型を `KoedaScene/Output` に足す |
| マウス操作 | `MouseInteraction` を実装し、`CanvasViewController+Input` で始める |
| CLI コマンド | `Command` を実装して `CommandLineTool.commands` に並べる |
| 動き | `ElementEffect` に値を足し、`EffectTimeline` で時間変化を決める |
| AI ボタンで開くツール | `AgentHarness` に加える |
| 色 | `CellColor.Preset` と `Theme.presets` |

## テスト

`swift test` で全モジュールを確かめます。`KoedaAppTests` は本物のウインドウに合成イベントを送り、
キー操作・ドラッグ・貼り付けを端から端まで検証します。利用者のクリップボードには触れません。

見た目を確かめたいときは、書き出し先を指定すると画像が出ます。

```bash
KOEDA_SAMPLE_DIR=/tmp swift test
```
