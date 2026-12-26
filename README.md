# fuda

macOS 用のクリップボード履歴＋スニペット管理アプリ。
ショートカットでパネルを呼び出し、履歴または登録済みスニペットを選んで元のアプリに貼り付ける。
ゴミ箱を空にするなどのアクションも、パネルから選んで実行できる。
パネルには「履歴」「スニペット」「アクション」の 3 つのモードがあり、⇥ で切り替える。

<p align="center">
  <img src="docs/images/panel.png" width="520" alt="履歴モードのパネル。「ピン留め」と「履歴」の見出しに分かれて、ピン留めした履歴、ファイル、テキストの履歴が並ぶ。右端に経過時間、下にキーの案内が出ている">
</p>

<p align="center">
  <img src="docs/images/panel-snippets.png" width="520" alt="スニペットモードのパネル。「sig」で検索していて、左にキーワードが一致したスニペット、右にその本文が出ている">
</p>

## 必要なもの

- macOS 26 以降
- Xcode 26 以降
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）

## ビルドと実行

```sh
xcodegen generate            # fuda.xcodeproj を生成（project.yml が正）
open fuda.xcodeproj          # Xcode で開いて ⌘R
```

コマンドラインの場合:

```sh
xcodebuild build -project fuda.xcodeproj -scheme fuda -configuration Debug -derivedDataPath build.noindex/DerivedData
open build.noindex/DerivedData/Build/Products/Debug/fuda.app
```

テスト:

```sh
xcodebuild test -project fuda.xcodeproj -scheme fuda -destination 'platform=macOS' -derivedDataPath build.noindex/DerivedData
```

出力先のフォルダ名を `.noindex` で終わらせているのは、ビルドした `fuda.app` を Spotlight の検索に出さないためです。`.noindex` で終わるフォルダの中は、Spotlight の索引に入りません。

## 使い方

| 操作 | キー |
|---|---|
| パネルを開く／閉じる | ⌘⇧V（設定で変更可） |
| モードを切り替える | ⇥ / ⇧⇥（または ⌘1 / ⌘2 / ⌘3） |
| 項目を選ぶ | ↑ / ↓（または ^P / ^N） |
| コピーのみ（既定） | ⏎ |
| 貼り付け（元のアプリへ ⌘V を送る） | ⇧⏎ |
| 閉じる | esc |
| スニペットを追加 | ⌘N またはパネル右上の「+」 |
| 選択中のスニペットを編集 | ⌘E |
| 選択中の履歴をピン留めする／ピンを外す | ⌘P |
| 選択中の履歴からスニペットを作る | ⌘S（テキストの履歴だけ） |
| 選択中の履歴やスニペットを削除 | ⌘⌫（検索欄が空のとき） |
| 削除を取り消す／やり直す | ⌘Z / ⌘⇧Z（パネルを閉じるまで） |
| アクションを実行 | アクションモードで選んで ⏎、または設定の「ショートカット」で割り当てたキー（既定なし） |
| 設定を開く | ⌘, |

編集、ピン留め、スニペットにする、削除は、行を右クリックしたメニューからも選べます。

⏎ の動作は、設定の「一般」タブの「⏎ の動作」で「コピーのみ」「貼り付け」から選べます。⇧⏎ はもう一方の動作です。
既定を「コピーのみ」にしているのは、改行を含む内容をターミナルに貼り付けると各行がそのまま実行されるなど、
意図しない場所への貼り付けを避けるためです。

パネルは前回開いていたモードで開きます（アクションモードは覚えません）。検索中は、ほかのモードで一致した件数を知らせます。
スニペットモードでは右側に本文が表示されるので、中身を確かめてから貼り付けられます。
設定の「スニペットを開く」「アクションを開く」にショートカットを割り当てると、そのモードで直接開けます。既定では割り当てていません。

履歴は「新しい順」「よく使う順」「最近貼り付けた順」、スニペットは「よく使う順」「名前順」「更新順」に並べ替えられます（パネル右上のボタン）。
ピン留めした履歴は、どの並び順でも先に並び、保存件数の上限を超えても消えません。

スニペットのフォームに書きかけがあるままパネルが閉じても、内容は消えません。次に開くと、書きかけのフォームが出ます。

### アクション

アクションモードには、次の 3 つがあります。設定の「ショートカット」タブでキーを割り当てると、どのアプリを使っていても実行できます。

| アクション | 動作 |
|---|---|
| ゴミ箱を空にする | Finder のゴミ箱を空にします。取り消せません |
| スクリーンショットを撮る | macOS のスクリーンショットのツールバー（⌘⇧5）を、画像を撮るモードで開きます |
| 画面を収録する | 同じツールバーを、動画を撮るモードで開きます |

「ゴミ箱を空にする」は取り消せないので、パネルからは ⏎ を 2 回押して実行します（1 回目で「もう一度 ⏎ で空にします」と出ます）。
割り当てたショートカットから実行したときは、確認しません。

他のツールから開くには `fuda://panel` を使います。`q` を付けると検索欄にその文字列を入れた状態で、`mode` に `history` か `snippets` を付けるとそのモードで開きます。`fuda://settings` で設定ウィンドウが開きます。

```sh
open "fuda://panel?mode=snippets&q=sig"
```

初めて起動すると、設定ウィンドウの「ショートカット」タブが開きます。fuda は Dock に出ないので、ここでパネルを開くキーを確かめてください。

アクセシビリティ権限は「貼り付け」（元アプリへの ⌘V 送信）にだけ使います。初めて貼り付けを選んだときに、システムの確認が出ます。
システム設定 > プライバシーとセキュリティ > アクセシビリティ で fuda を許可してください。許可するまでは、内容をクリップボードにコピーするだけになります。
クリップボード履歴の取得と「コピーのみ」は、権限がなくても動きます。

## 構成

- `project.yml` — XcodeGen のプロジェクト定義
- `Sources/App` — エントリポイント、メニューバー、グローバルショートカット
- `Sources/Models` — SwiftData モデル（`ClipboardItem` / `Snippet`）とストア
- `Sources/Clipboard` — クリップボード監視と貼り付け
- `Sources/Panel` — NSPanel と SwiftUI のパネル UI
- `Sources/Settings` — 設定ウィンドウ
- `Tests` — ユニットテスト
- `docs/superpowers/specs` — 設計メモ

パネルの窓、HUD、設定ウィンドウ、文字サイズ、キーのヒントなどの共通部品は、tatami と共有するパッケージ [funpon](https://github.com/hidekingerz/funpon) から使います。見た目や操作の決まりも funpon の `design-system.md` にあります。

データは `~/Library/Application Support/fuda/fuda.store` に保存されます。
環境変数 `FUDA_STORE_PATH` で保存先を差し替えられます（デモやデバッグ用）。

## アイコン

アプリアイコンは Icon Composer 形式の `Sources/AppIcon.icon`（ガラス表現）、
メニューバーのアイコンは `Sources/Assets.xcassets/MenuBarIcon.imageset` です。絵柄は `scripts/render-icon.swift` で描いています。
形や線を変えたいときはスクリプトを直して次を実行し、出力を差し替えてください。

```sh
swift scripts/render-icon.swift /tmp/fuda-icon
cp /tmp/fuda-icon/tag-layer.png Sources/AppIcon.icon/Assets/tag.png
cp /tmp/fuda-icon/menubar.png /tmp/fuda-icon/menubar@2x.png Sources/Assets.xcassets/MenuBarIcon.imageset/
```

背景色や影は `Sources/AppIcon.icon/icon.json` で指定しています（Xcode の Icon Composer でも開けます）。

## スクリーンショットの撮り直し

README の画像はデモ用ストアで撮っています。実際の履歴を写さないよう、次の手順で再現できます。

```sh
TEST_RUNNER_FUDA_DEMO_STORE=/path/to/demo.store xcodebuild test -project fuda.xcodeproj -scheme fuda \
  -destination 'platform=macOS' -derivedDataPath build.noindex/DerivedData -only-testing:fudaTests/DemoStoreTests
FUDA_STORE_PATH=/path/to/demo.store build.noindex/DerivedData/Build/Products/Debug/fuda.app/Contents/MacOS/fuda -panelTextSize large &
open -a build.noindex/DerivedData/Build/Products/Debug/fuda.app "fuda://panel?mode=history"
open -a build.noindex/DerivedData/Build/Products/Debug/fuda.app "fuda://panel?mode=snippets&q=sig"
```

`/Applications` に fuda を入れている場合、`open -a` を付けないとそちらが URL を受け取り、実際の履歴が表示されます。
撮る前に `/Applications` の fuda を終了しておいてください。

`-panelTextSize large` は、パネルの文字サイズを初期値の「大」にして撮るための指定です。その起動のあいだだけ効き、保存してある設定は変えません。
アクションモードは URL では開けないので、画像にするときは ⌘3 で切り替えてから撮ります。
