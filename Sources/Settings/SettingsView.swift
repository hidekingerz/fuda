import Combine
import KeyboardShortcuts
import SwiftData
import SwiftUI

/// 設定ウィンドウの横幅。高さはタブごとの中身に合わせる。
private let settingsWidth: CGFloat = 420

private extension View {
    func settingsForm() -> some View {
        formStyle(.grouped)
            .frame(width: settingsWidth)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct GeneralSettingsView: View {
    @AppStorage(PanelTextSize.defaultsKey) private var textSize: PanelTextSize = .large
    @AppStorage(ConfirmAction.defaultsKey) private var enterAction: ConfirmAction = .default

    var body: some View {
        Form {
            Section("Enter の動作") {
                Picker("⏎ で", selection: $enterAction) {
                    ForEach(ConfirmAction.allCases) { action in
                        Text(action.label).tag(action)
                    }
                }
                .pickerStyle(.segmented)
                Text("もう一方の動作は ⇧⏎ で行えます。「貼り付け」は元のアプリへ ⌘V を送るため、改行を含む内容をターミナルに貼ると各行が実行されます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("表示") {
                Picker("パネルの文字サイズ", selection: $textSize) {
                    ForEach(PanelTextSize.allCases) { size in
                        Text(size.label).tag(size)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .settingsForm()
    }
}

struct ShortcutSettingsView: View {
    var body: some View {
        Form {
            Section("パネル") {
                KeyboardShortcuts.Recorder("パネルを開く:", name: .togglePanel)
                KeyboardShortcuts.Recorder("スニペットを開く:", name: .toggleSnippets)
                KeyboardShortcuts.Recorder("アクションを開く:", name: .toggleActions)
                Text("パネルは前回のモードで開きます。開いたあとは ⇥ で履歴・スニペット・アクションを切り替えられます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("アクション") {
                ForEach(QuickAction.allCases) { action in
                    KeyboardShortcuts.Recorder("\(action.label):", name: action.shortcutName)
                }
                Text("ショートカットを割り当てると、どのアプリを使っていても実行できます。ゴミ箱を空にするときは確認しません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .settingsForm()
    }
}

struct HistorySettingsView: View {
    @AppStorage(HistoryStore.limitKey) private var historyLimit: Int = HistoryStore.defaultLimit
    @AppStorage(HistoryStore.imageLimitKey) private var imageLimit: Int = HistoryStore.defaultImageLimit
    @AppStorage(HistoryStore.imageMaxBytesKey) private var imageMaxBytes: Int = HistoryStore.defaultImageMaxBytes
    @AppStorage(PasteEventStore.retentionDaysKey) private var retentionDays: Int = PasteEventStore.defaultRetentionDays
    @State private var pasteEventCount = 0
    @State private var confirmClear = false

    private let pasteEvents = PasteEventStore(context: PersistenceController.shared.mainContext)

    var body: some View {
        Form {
            Section("履歴") {
                Stepper(value: $historyLimit, in: 10...2000, step: 10) {
                    HStack {
                        Text("保存件数の上限")
                        Spacer()
                        Text("\(historyLimit) 件").foregroundStyle(.secondary)
                    }
                }
                Stepper(value: $imageLimit, in: 5...500, step: 5) {
                    HStack {
                        Text("画像の保存件数の上限")
                        Spacer()
                        Text("\(imageLimit) 件").foregroundStyle(.secondary)
                    }
                }
                Stepper(value: $imageMaxBytes, in: 1_048_576...209_715_200, step: 1_048_576) {
                    HStack {
                        Text("保存する画像の最大サイズ")
                        Spacer()
                        Text(ImageProcessing.sizeText(bytes: imageMaxBytes)).foregroundStyle(.secondary)
                    }
                }
                Text("ピン留めした項目は上限の対象外です。最大サイズを超える画像は保存しません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("貼り付けの記録") {
                Stepper(value: $retentionDays, in: 1...365, step: 1) {
                    HStack {
                        Text("保持期間")
                        Spacer()
                        Text("\(retentionDays) 日").foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Text("記録件数")
                    Spacer()
                    Text("\(pasteEventCount) 件").foregroundStyle(.secondary)
                    Button("消去…") { confirmClear = true }
                        .disabled(pasteEventCount == 0)
                }
                Text("何を・いつ・どのアプリに貼り付けたかを記録し、「よく使う順」などの並び替えに使います。内容そのものは記録しません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .settingsForm()
        .onAppear { refreshPasteEventCount() }
        .confirmationDialog("貼り付けの記録をすべて消去しますか？", isPresented: $confirmClear) {
            Button("消去", role: .destructive) {
                try? pasteEvents.deleteAll()
                refreshPasteEventCount()
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("「よく使う順」の並びがリセットされます。この操作は取り消せません。")
        }
    }

    private func refreshPasteEventCount() {
        pasteEventCount = (try? pasteEvents.count()) ?? 0
    }
}

struct PermissionSettingsView: View {
    @State private var accessibilityTrusted = AccessibilityPermission.isTrusted

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("アクセシビリティ") {
                HStack {
                    Image(systemName: accessibilityTrusted ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(accessibilityTrusted ? .green : .red)
                    Text(accessibilityTrusted ? "アクセシビリティ: 許可済み" : "アクセシビリティ: 未許可")
                    Spacer()
                    if !accessibilityTrusted {
                        Button("システム設定を開く") { AccessibilityPermission.openSystemSettings() }
                    }
                }
                Text("「貼り付け」（元のアプリへの ⌘V 送信）にだけ必要です。「コピーのみ」では使いません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .settingsForm()
        .onReceive(timer) { _ in
            accessibilityTrusted = AccessibilityPermission.isTrusted
        }
    }
}
