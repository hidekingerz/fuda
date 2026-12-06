import XCTest
@testable import fuda

@MainActor
final class TrashServiceTests: XCTestCase {
    func testRunsScriptOffMainThread() {
        let done = expectation(description: "completion")
        let ranOnMain = LockedFlag()
        TrashService.empty(
            runner: {
                ranOnMain.set(Thread.isMainThread)
                return .alreadyEmpty
            },
            completion: { _ in done.fulfill() }
        )
        wait(for: [done], timeout: 2)
        XCTAssertFalse(ranOnMain.value)
    }

    func testIgnoresPressWhileRunning() {
        let done = expectation(description: "completion")
        let calls = LockedCounter()
        let gate = DispatchSemaphore(value: 0)
        TrashService.empty(
            runner: {
                calls.increment()
                gate.wait()
                return .alreadyEmpty
            },
            completion: { _ in done.fulfill() }
        )
        TrashService.empty(runner: { calls.increment(); return .alreadyEmpty }, completion: { _ in XCTFail("二重に実行された") })
        gate.signal()
        wait(for: [done], timeout: 2)
        XCTAssertEqual(calls.value, 1)
    }

    func testOutcomeFromScriptResult() {
        XCTAssertEqual(TrashService.outcome(count: 12, failure: nil), .emptied(12))
        XCTAssertEqual(TrashService.outcome(count: 0, failure: nil), .alreadyEmpty)
        XCTAssertEqual(TrashService.outcome(count: nil, failure: nil), .alreadyEmpty)
        // タイムアウトは Finder が空にし続けているだけなので、失敗として扱わない
        let timeout = TrashService.Failure(number: TrashService.timeoutErrorNumber, message: nil)
        XCTAssertEqual(TrashService.outcome(count: nil, failure: timeout), .stillEmptying)
        let denied = TrashService.Failure(number: TrashService.notPermittedErrorNumber, message: nil)
        XCTAssertEqual(TrashService.outcome(count: nil, failure: denied), .failed(denied))
    }

    func testHUDMessages() {
        XCTAssertEqual(TrashService.Outcome.emptied(12).hudMessage, "ゴミ箱の 12 項目を削除しました")
        XCTAssertEqual(TrashService.Outcome.alreadyEmpty.hudMessage, "ゴミ箱は空です")
        XCTAssertEqual(TrashService.Outcome.stillEmptying.hudMessage, "ゴミ箱を空にしています")
        XCTAssertNil(TrashService.Outcome.failed(.init(number: -1, message: nil)).hudMessage)
    }

    func testSoundOnlyWhenEmptied() {
        XCTAssertTrue(TrashService.Outcome.emptied(1).playsSound)
        XCTAssertFalse(TrashService.Outcome.alreadyEmpty.playsSound)
        XCTAssertFalse(TrashService.Outcome.stillEmptying.playsSound)
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = true
    var value: Bool { lock.withLock { stored } }
    func set(_ newValue: Bool) { lock.withLock { stored = newValue } }
}

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = 0
    var value: Int { lock.withLock { stored } }
    func increment() { lock.withLock { stored += 1 } }
}
