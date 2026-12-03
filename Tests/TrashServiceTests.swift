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
                return nil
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
                return nil
            },
            completion: { _ in done.fulfill() }
        )
        TrashService.empty(runner: { calls.increment(); return nil }, completion: { _ in XCTFail("二重に実行された") })
        gate.signal()
        wait(for: [done], timeout: 2)
        XCTAssertEqual(calls.value, 1)
    }

    func testOnlyRealFailuresAreReported() {
        XCTAssertFalse(TrashService.shouldReport(nil))
        // タイムアウトは Finder が空にし続けているだけなので、失敗として扱わない
        XCTAssertFalse(TrashService.shouldReport(.init(number: TrashService.timeoutErrorNumber, message: nil)))
        XCTAssertTrue(TrashService.shouldReport(.init(number: TrashService.notPermittedErrorNumber, message: nil)))
        XCTAssertTrue(TrashService.shouldReport(.init(number: -1, message: "x")))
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
