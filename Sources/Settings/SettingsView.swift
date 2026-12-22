import Combine
import Funpon
import KeyboardShortcuts
import SwiftData
import SwiftUI

struct GeneralSettingsView: View {
    @AppStorage(TextSize.panelDefaultsKey) private var textSize: TextSize = .large
    @AppStorage(ConfirmAction.defaultsKey) private var enterAction: ConfirmAction = .default

    var body: some View {
        Form {
            Section("⏎ の動作") {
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
                    ForEach(TextSize.allCases) { size in
                        Text(size.label).tag(size)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .funponSettingsForm()
    }
}

struct ShortcutSettingsView: View {
    var body: some View {
        Form {
            Section("パネル") {
                ForEach(ShortcutCatalog.panel, id: \.name) { recorder($0) }
                Text("パネルは前回のタブで開きます。開いたあとは ⇥ で履歴・スニペット・アクションを切り替えられます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("アクション") {
                ForEach(ShortcutCatalog.actions, id: \.name) { recorder($0) }
                Text("ショートカットを割り当てると、どのアプリを使っていても実行できます。ゴミ箱を空にするときは確認しません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .funponSettingsForm()
    }

    /// 記録欄。ほかの欄と同じショートカットは断る。
    private func recorder(_ entry: ShortcutCatalog.Entry) -> some View {
        KeyboardShortcuts.Recorder("\(entry.label):", name: entry.name)
            .shortcutValidation { ShortcutCatalog.validate($0, for: entry.name) }
    }
}

struct HistorySettingsView: View {
    @AppStorage(HistoryStore.limitKey) private var historyLimit: Int = HistoryStore.defaultLimit
    @AppStorage(HistoryStore.imageLimitKey) private var imageLimit: Int = HistoryStore.defaultImageLimit
    @AppStorage(HistoryStore.imageMaxBytesKey) private var imageMaxBytes: Int = HistoryStore.defaultImageMaxBytes
    @AppStorage(PasteEventStore.retentionDaysKey) private var retentionDays: Int = PasteEventStore.defaultRetentionDays
    @State private var pasteEventCount = 0
    @State private var confirmClear = false
    @State private var clearFailed = false

    private let pasteEvents = PasteEventStore(context: PersistenceController.shared.mainContext)

    var body: some View {
        Form {
            Section("履歴") {
                NumberSettingRow(label: "保存件数の上限", value: $historyLimit, range: 10...2000, step: 10, unit: "件")
                NumberSettingRow(label: "画像の保存件数の上限", value: $imageLimit, range: 5...500, step: 5, unit: "件")
                NumberSettingRow(
                    label: "保存する画像の最大サイズ", value: imageMaxMegabytes,
                    range: ImageProcessing.megabyteRange, step: 1, unit: "MB"
                )
                Text("ピン留めした項目は上限の対象外です。最大サイズを超える画像は保存しません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("貼り付けの記録") {
                NumberSettingRow(label: "保持期間", value: $retentionDays, range: 1...365, step: 1, unit: "日")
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
        .funponSettingsForm()
        .onAppear { refreshPasteEventCount() }
        .confirmationDialog("貼り付けの記録をすべて消去しますか？", isPresented: $confirmClear) {
            Button("記録を消去", role: .destructive) {
                do {
                    try pasteEvents.deleteAll()
                } catch {
                    NSLog("貼り付けの記録の消去に失敗: \(error)")
                    clearFailed = true
                }
                refreshPasteEventCount()
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("「よく使う順」の並びがリセットされます。この操作は取り消せません。")
        }
        .alert("貼り付けの記録を消去できませんでした", isPresented: $clearFailed) {
            Button("閉じる", role: .cancel) {}
        } message: {
            Text("もう一度お試しください。続くときは fuda を再起動してください。")
        }
    }

    private func refreshPasteEventCount() {
        pasteEventCount = (try? pasteEvents.count()) ?? 0
    }

    /// 画像の最大サイズを MB で読み書きする。保存はバイトのまま（`HistoryStore.imageMaxBytesKey`）。
    private var imageMaxMegabytes: Binding<Int> {
        Binding(
            get: { ImageProcessing.megabytes(fromBytes: imageMaxBytes) },
            set: { imageMaxBytes = ImageProcessing.bytes(fromMegabytes: $0) }
        )
    }
}

/// 数値の設定の行。欄に打つか、ステッパーで変える。打った値は範囲に収めて保存する（#71）。
private struct NumberSettingRow: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let unit: String

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 6) {
                TextField(label, value: clamped, format: .number.grouping(.never))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 60)
                // 単位の幅をそろえて、行ごとに欄の位置がずれないようにする（「MB」が最も広い）
                Text(unit)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, alignment: .leading)
                Stepper(label, value: clamped, in: range, step: step)
                    .labelsHidden()
            }
        }
    }

    private var clamped: Binding<Int> {
        Binding(get: { value }, set: { value = SettingsNumber.clamp($0, to: range) })
    }
}

/// 設定の数値の扱い。
enum SettingsNumber {
    /// 範囲の外の値を、近いほうの端に寄せる。
    static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

struct PermissionSettingsView: View {
    @State private var accessibilityTrusted = AccessibilityPermission.isTrusted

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
        .funponSettingsForm()
        // 設定ウインドウは閉じても中身を持ち続けるので、タイマーで見張らない。
        // システム設定で許可して fuda に戻ったとき（前面に来た、ウインドウがキーになった）に確かめる。
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refresh() }
    }

    private func refresh() {
        accessibilityTrusted = AccessibilityPermission.isTrusted
    }
}
