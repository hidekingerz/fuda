# fuda

- UI、キー、設定、HUD、メニュー、文言に触れる変更では `funpon:funpon` スキルを使う。
- 見た目と操作の決まりは、共有パッケージ funpon の `.claude/skills/funpon/design-system.md` にある（https://github.com/hidekingerz/funpon）。部品で済むものは funpon の部品を使い、fuda で作り直さない。
- `project.yml` が正。`fuda.xcodeproj` と Info.plist は XcodeGen で作る。
- テスト: `xcodegen generate && xcodebuild test -project fuda.xcodeproj -scheme fuda -destination 'platform=macOS' -derivedDataPath build.noindex/DerivedData`
