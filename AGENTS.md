# AGENTS.md

- `.koeda` ファイルを読み書きしたいだけなら [docs/AI.md](docs/AI.md) を読む。
- コードを変えるなら [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) を読む。

## 開発

```bash
swift build                  # ビルド
swift test                   # テスト
./scripts/build-app.sh       # dist/Koeda.app を作る
```

- 依存の向き (Model ← Scene / Storage ← Automation ← CLI, App) を崩さない。外部パッケージは使わない。
- マップの変更は `MindMap` の操作として `KoedaModel` に書き、アプリからは `MapStore.edit` で呼ぶ。
- 寸法や色を直接書かず、`Theme` に置く。
- 保存形式を変えたら `docs/koeda.schema.json` と `docs/AI.md` も直す。古いファイルを読めなくする変更では `DocumentCodec.version` を上げる。
- 操作を変えたら `Tests/KoedaAppTests` にイベントを送るテストを足す。
- コメントと UI の文言は日本語。コメントには「なぜ」を書く。
