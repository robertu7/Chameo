import XCTest
@testable import Chameo

final class SelfieCountdownTests: XCTestCase {
    func testRequiresSettlingAndContinuesThroughMovementInTheOval() {
        var countdown = SelfieCountdown()
        let start = ContinuousClock.now
        func sample(_ milliseconds: Int, ready: Bool = true) -> Bool {
            countdown.update(ready: ready, inGuide: true, at: start + .milliseconds(milliseconds))
        }

        XCTAssertFalse(sample(0))
        XCTAssertFalse(sample(400, ready: false))
        XCTAssertFalse(sample(600))
        XCTAssertNil(countdown.displayedCount)
        XCTAssertFalse(sample(1100))
        XCTAssertEqual(countdown.displayedCount, 3)
        XCTAssertFalse(sample(2100, ready: false))
        XCTAssertEqual(countdown.displayedCount, 2)
        XCTAssertFalse(sample(3100, ready: false))
        XCTAssertEqual(countdown.displayedCount, 1)
        XCTAssertTrue(sample(4100, ready: false))
        XCTAssertNil(countdown.displayedCount)
        XCTAssertFalse(sample(4300))
    }

    func testBriefTrackingLossAtShutterWaitsForFramedFace() {
        var countdown = SelfieCountdown()
        let start = ContinuousClock.now
        for ms in [0, 500, 1300, 2100, 2900] {
            XCTAssertFalse(countdown.update(ready: true, inGuide: true, at: start + .milliseconds(ms)))
        }
        XCTAssertFalse(countdown.update(ready: false, inGuide: false, at: start + .milliseconds(3500)))
        XCTAssertEqual(countdown.displayedCount, 1)
        XCTAssertTrue(countdown.update(ready: false, inGuide: true, at: start + .milliseconds(3700)))
    }

    func testSustainedLossOrInterruptedFrameDeliveryRequiresFreshCountdown() {
        for framesContinue in [true, false] {
            var countdown = SelfieCountdown()
            let start = ContinuousClock.now
            for ms in [0, 500, 1200] {
                XCTAssertFalse(countdown.update(ready: true, inGuide: true, at: start + .milliseconds(ms)))
            }
            if framesContinue {
                for ms in [1500, 1900, 2300] {
                    XCTAssertFalse(countdown.update(ready: false, inGuide: false, at: start + .milliseconds(ms)))
                }
                XCTAssertNil(countdown.displayedCount)
            }
            XCTAssertFalse(countdown.update(ready: true, inGuide: true, at: start + .seconds(4)))
            XCTAssertNil(countdown.displayedCount)
            XCTAssertFalse(countdown.update(ready: true, inGuide: true, at: start + .milliseconds(4500)))
            XCTAssertEqual(countdown.displayedCount, 3)
        }
    }
}
