import XCTest
@testable import fuda

@MainActor
final class ScreenCaptureServiceTests: XCTestCase {
    func testArgumentsOpenToolbarInRequestedMode() {
        XCTAssertEqual(ScreenCaptureService.Mode.image.arguments, ["-i", "-U", "-p", "-J", "selection"])
        XCTAssertEqual(ScreenCaptureService.Mode.video.arguments, ["-i", "-U", "-p", "-J", "video"])
    }

    func testIgnoresPressWhileToolbarIsOpen() {
        var launches: [[String]] = []
        var exit: (@Sendable () -> Void)?
        ScreenCaptureService.start(.image, launch: { args, onExit in
            launches.append(args)
            exit = onExit
        })
        ScreenCaptureService.start(.video, launch: { args, _ in launches.append(args) })
        XCTAssertEqual(launches.count, 1)

        // ツールバーを閉じたら、また開ける
        exit?()
        let reopened = expectation(description: "reopened")
        DispatchQueue.main.async {
            ScreenCaptureService.start(.video, launch: { args, onExit in
                launches.append(args)
                onExit()
                reopened.fulfill()
            })
        }
        wait(for: [reopened], timeout: 2)
        XCTAssertEqual(launches.last, ScreenCaptureService.Mode.video.arguments)
    }

    func testLaunchFailureIsReportedAndCanRetry() {
        struct LaunchError: Error {}
        var failures = 0
        ScreenCaptureService.start(.image, launch: { _, _ in throw LaunchError() }, onFailure: { _ in failures += 1 })
        XCTAssertEqual(failures, 1)

        var launched = false
        ScreenCaptureService.start(.image, launch: { _, onExit in
            launched = true
            onExit()
        })
        XCTAssertTrue(launched)
    }

    /// onExit はメインキューで状態を戻すので、次のテストの前に 1 周待つ。
    override func tearDown() {
        let settled = expectation(description: "settled")
        DispatchQueue.main.async { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        super.tearDown()
    }
}
