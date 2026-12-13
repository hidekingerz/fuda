import AppKit
import Observation

/// メニューに出す Accessibility 権限の状態。貼り付けのときの判定は毎回 OS に問い合わせるので、この値には頼らない。
@MainActor
@Observable
final class AccessibilityStatus {
    private(set) var isTrusted: Bool
    /// 今の許可状態を OS に問い合わせる。テストで差し替える。
    @ObservationIgnored private let readTrust: () -> Bool
    @ObservationIgnored private let pollInterval: Duration
    @ObservationIgnored private var polling: Task<Void, Never>?

    init(readTrust: @escaping () -> Bool = { AccessibilityPermission.isTrusted }, pollInterval: Duration = .seconds(1)) {
        self.readTrust = readTrust
        self.pollInterval = pollInterval
        isTrusted = readTrust()
        // 権限が変わると TCC がこの分散通知を投げる
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        // メニューを開くたびに今の状態を読み直す。メニューが出る前に済ませたいので、その場で読む
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        pollUntilTrusted()
    }

    func refresh() {
        let trusted = readTrust()
        if trusted != isTrusted {
            isTrusted = trusted
        }
        pollUntilTrusted()
    }

    /// 通知は Dock に出ないアプリでは当てにならないので、未許可のあいだは 1 秒ごとに読み直す（tatami と同じ）。
    private func pollUntilTrusted() {
        guard !isTrusted, polling == nil else { return }
        polling = Task { [weak self, pollInterval] in
            while !Task.isCancelled {
                try? await Task.sleep(for: pollInterval)
                guard let self else { return }
                if readTrust() {
                    isTrusted = true
                    polling = nil
                    return
                }
            }
        }
    }
}
