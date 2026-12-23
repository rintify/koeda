// swift-tools-version: 5.10
import PackageDescription

// 依存の向きは一方通行: Model ← Scene / Storage ← Automation ← CLI, App
let package = Package(
    name: "Koeda",
    defaultLocalization: "ja",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "KoedaApp", targets: ["KoedaApp"]),
        .executable(name: "KoedaCLI", targets: ["KoedaCLI"]),
    ],
    targets: [
        // マインドマップの値型と編集操作。UI もファイルも知らない。
        .target(name: "KoedaModel"),
        // Model から「何をどこに描くか」を決め、画面 / SVG / PNG へ出力する。
        .target(name: "KoedaScene", dependencies: ["KoedaModel"]),
        // .koeda パッケージの読み書き。
        .target(name: "KoedaStorage", dependencies: ["KoedaModel"]),
        // アウトライン変換と編集コマンド。AI / CLI / 貼り付けが共用する。
        .target(name: "KoedaAutomation", dependencies: ["KoedaModel", "KoedaScene", "KoedaStorage"]),
        .executableTarget(name: "KoedaCLI", dependencies: ["KoedaAutomation"]),
        .executableTarget(name: "KoedaApp", dependencies: ["KoedaAutomation"]),
        .testTarget(name: "KoedaModelTests", dependencies: ["KoedaModel"]),
        .testTarget(name: "KoedaSceneTests", dependencies: ["KoedaScene"]),
        .testTarget(name: "KoedaStorageTests", dependencies: ["KoedaStorage"]),
        .testTarget(name: "KoedaAutomationTests", dependencies: ["KoedaAutomation"]),
        .testTarget(name: "KoedaAppTests", dependencies: ["KoedaApp"]),
    ]
)
