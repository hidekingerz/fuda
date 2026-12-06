# クイックアクション（ショートカットで何かを実行する）設計

## 目的

ショートカットキー 1 つで Finder のゴミ箱を空にしたい。今後も「ショートカットで何かを実行する」機能を増やしていくので、
最初の 1 つとしてゴミ箱を入れつつ、アクションを足しやすい形にしておく。

## ゴール／非ゴール

- ゴール: 設定画面で割り当てたショートカットで、ゴミ箱を空にできる。
- ゴール: 新しいアクションは `QuickAction` に case を 1 つ足すだけで、ショートカットの登録と設定画面の Recorder が増える。
- 非ゴール: ユーザーが画面からアクション（スクリプトなど）を登録する仕組み（後から広げる余地は残す）。
- 非ゴール: パネルやメニューバーからアクションを実行する UI。
- アンチゴール: 意図せずゴミ箱が空になること。既定のショートカットは割り当てない。

## 検討した作り方

- A. 専用ショートカットを 1 つ足す。最小だが、アクションを増やすたびに 3 か所を書き足すことになる。
- **B. `QuickAction` 列挙型で一覧を持つ（採用）。** 作業量は A とほぼ同じで、増やすときは case を 1 つ書けばよい。
- C. ユーザー定義アクション（スクリプト登録＋SwiftData）。編集 UI・エラー表示・保存まで要り、今回には大きすぎる。

利用者が B を選んだ。

## 設計

- `Sources/Actions/QuickAction.swift`: `enum QuickAction: CaseIterable` を置く。各 case が持つものは次のとおり。
  - `shortcutName: KeyboardShortcuts.Name`。名前は `quickAction.<rawValue>`。既定値はなし。
  - `label`（設定画面に出す名前。例:「ゴミ箱を空にする」）
  - `run()`（実行内容）
- `AppDelegate`: `QuickAction.allCases` を回して `KeyboardShortcuts.onKeyDown` を登録する。
- `SettingsView`: 「アクション」セクションを足し、`QuickAction.allCases` から Recorder を並べる。
- ゴミ箱を空にする: `NSAppleScript` で `tell application "Finder" to empty trash` を実行する。
  外付けディスクのゴミ箱も含め、Finder と同じ動きになる。確認ダイアログは出さない（手早さを優先し、既定のショートカットなしで誤操作を防ぐ）。
- 権限まわり（Hardened Runtime が有効なので必須）:
  - entitlements に `com.apple.security.automation.apple-events` を追加する（`project.yml` から生成する）。
  - Info.plist に `NSAppleEventsUsageDescription` を追加する。
- 失敗したとき（オートメーションの許可が拒否された場合など）: `NSAlert` で理由を出し、
  「システム設定 > プライバシーとセキュリティ > オートメーション」で fuda に Finder の操作を許可するよう案内する。
  成功したときの表示は次のとおり（2026-12-06 に変更。AppleScript 経由では Finder の効果音が鳴らず、反応がなかったため）。
  - 画面の中央やや下に、小さな表示（HUD）を 1.5 秒出す。文言は「N 項目を削除しました」「ゴミ箱は空です」「ゴミ箱を空にしています」（タイムアウト時）。
  - 実際に空にしたときだけ、Finder の「ゴミ箱を空にする」効果音を鳴らす。
  - 試してみてしっくりこなければ、macOS の通知に切り替える。
- Finder は空のゴミ箱に `empty trash` を送ると -128 を返す。そのため、先に項目数を数え、1 件以上あるときだけ空にする。

## 実装者に任せること

- エラーメッセージの文言、アラートからシステム設定を開くボタンを付けるかどうか。
- `QuickAction` のテスト範囲。ショートカット名が一意であること、全 case にラベルがあることなど、純粋な部分だけをテストする。
  AppleScript の実行はテストしない。
- README の「使い方」表への追記。
