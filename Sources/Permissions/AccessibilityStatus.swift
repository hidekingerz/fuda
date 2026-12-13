import AppKit
import Observation

/// メニューに出す Accessibility 権限の状態。貼り付けのときの判定は毎回 OS に問い合わせるので、この値には頼らない。
///
/// 追いつく経路は 3 つある。
/// - 未許可のあいだの 1 秒ごとの読み直し。許可されたら止まる。
/// - TCC の分散通知。届いた直後は古い判定が返るので、少し待ってから読む（`TrustSettling`）。
/// - メニューを開いたとき。許可済みのあいだは 1 秒ごとの読み直しが止まっているので、取り消しはここでも拾う。
@MainActor
@Observable
final class AccessibilityStatus {
    private(set) var isTrusted: Bool
    /// 今の許可状態を OS に問い合わせる。テストで差し替える。
    @ObservationIgnored private let readTrust: @MainActor () -> Bool
    @ObservationIgnored private let pollInterval: Duration
    @ObservationIgnored private let settleDelay: Duration
    @ObservationIgnored private var polling: Task<Void, Never>?

    /// - Parameter settleDelay: 分散通知のあと、読み直すまでの待ち時間。`AccessibilityPermission` が読むのを
    ///   控えるあいだ（`TrustSettling.window`）より少し長くする。
    init(
        readTrust: @escaping @MainActor () -> Bool = { AccessibilityPermission.isTrusted },
        pollInterval: Duration = .seconds(1),
        settleDelay: Duration = TrustSettling.window + .milliseconds(100)
    ) {
        self.readTrust = readTrust
        self.pollInterval = pollInterval
        self.settleDelay = settleDelay
        isTrusted = readTrust()
        // 権限が変わると TCC がこの分散通知を投げる
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.permissionDidChange() }
        }
        // メニューを開くたびに今の状態を読み直す。メニューが出る前に済ませたいので、その場で読む
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        pollUntilTrusted()
    }

    /// 権限が変わった通知が届いた。すぐには読まない。通知は変更が反映される少し前に届くので、
    /// すぐ読むと変更前の判定をつかみ、それが次の通知まで残る。
    func permissionDidChange() {
        Task { [weak self, settleDelay] in
            try? await Task.sleep(for: settleDelay)
            self?.refresh()
        }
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
