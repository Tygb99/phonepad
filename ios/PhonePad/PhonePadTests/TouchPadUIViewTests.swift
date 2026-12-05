import UIKit
import XCTest
@testable import PhonePad

final class TouchPadUIViewTests: XCTestCase {
    func testEndedTouchDoesNotMoveScrollCentroid() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let first = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let second = FakeTouch(phase: .began, location: CGPoint(x: 180, y: 20))
        let event = FakeEvent(
            allTouches: [first, second],
            touchesByView: [ObjectIdentifier(touchPad): [first, second]]
        )
        var scrolls: [Int8] = []
        touchPad.onScroll = { scrolls.append($0) }
        touchPad.touchesBegan([first, second], with: event)

        first.fakePhase = .ended
        touchPad.touchesEnded([first], with: event)
        first.fakeLocation = CGPoint(x: 20, y: 180)
        second.fakePhase = .moved
        touchPad.touchesMoved([second], with: event)

        XCTAssertEqual(scrolls, [], "A lifted finger must not produce phantom scrolling")
        touchPad.touchesCancelled([second], with: event)
    }

    func testStaggeredLiftAfterTwoFingerScrollKeepsInertia() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let first = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let second = FakeTouch(phase: .began, location: CGPoint(x: 40, y: 20))
        let event = FakeEvent(
            allTouches: [first, second],
            touchesByView: [ObjectIdentifier(touchPad): [first, second]]
        )
        touchPad.touchesBegan([first, second], with: event)
        first.fakePhase = .moved
        second.fakePhase = .moved
        first.fakeLocation = CGPoint(x: 20, y: 60)
        second.fakeLocation = CGPoint(x: 40, y: 60)
        touchPad.touchesMoved([first, second], with: event)
        first.fakeLocation = CGPoint(x: 20, y: 100)
        second.fakeLocation = CGPoint(x: 40, y: 100)
        touchPad.touchesMoved([first, second], with: event)

        let inertia = expectation(description: "Staggered lift still starts inertial scrolling")
        inertia.assertForOverFulfill = false
        touchPad.onScroll = { _ in inertia.fulfill() }
        first.fakePhase = .ended
        second.fakePhase = .stationary
        touchPad.touchesEnded([first], with: event)
        second.fakePhase = .ended
        touchPad.touchesEnded([second], with: event)

        wait(for: [inertia], timeout: 0.5)
        touchPad.onScroll = nil
        touchPad.touchesCancelled([first, second], with: event)
    }

    func testHeldRemainingFingerDropsStaleScrollVelocity() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let first = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let second = FakeTouch(phase: .began, location: CGPoint(x: 40, y: 20))
        let event = FakeEvent(
            allTouches: [first, second],
            touchesByView: [ObjectIdentifier(touchPad): [first, second]]
        )
        touchPad.touchesBegan([first, second], with: event)
        first.fakePhase = .moved
        second.fakePhase = .moved
        first.fakeLocation = CGPoint(x: 20, y: 60)
        second.fakeLocation = CGPoint(x: 40, y: 60)
        touchPad.touchesMoved([first, second], with: event)
        first.fakeLocation = CGPoint(x: 20, y: 100)
        second.fakeLocation = CGPoint(x: 40, y: 100)
        touchPad.touchesMoved([first, second], with: event)
        first.fakePhase = .ended
        second.fakePhase = .stationary
        touchPad.touchesEnded([first], with: event)

        // The remaining finger is held still; elapsed time is the behavior under test.
        let held = expectation(description: "Remaining finger stays down")
        held.isInverted = true
        wait(for: [held], timeout: 0.3)

        let staleInertia = expectation(description: "Stale velocity must not resume scrolling")
        staleInertia.isInverted = true
        touchPad.onScroll = { _ in staleInertia.fulfill() }
        second.fakePhase = .ended
        touchPad.touchesEnded([second], with: event)

        wait(for: [staleInertia], timeout: 0.2)
        touchPad.touchesCancelled([first, second], with: event)
    }

    func testWideTwoFingerTapWithStaggeredLiftEmitsTap() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let first = FakeTouch(phase: .began, location: CGPoint(x: 40, y: 20))
        let second = FakeTouch(phase: .began, location: CGPoint(x: 160, y: 20))
        let event = FakeEvent(
            allTouches: [first, second],
            touchesByView: [ObjectIdentifier(touchPad): [first, second]]
        )
        let tapped = expectation(description: "Wide two-finger tap survives staggered lift")
        touchPad.onTwoFingerTap = { tapped.fulfill() }

        touchPad.touchesBegan([first, second], with: event)
        first.fakePhase = .ended
        second.fakePhase = .stationary
        touchPad.touchesEnded([first], with: event)
        second.fakePhase = .ended
        touchPad.touchesEnded([second], with: event)

        wait(for: [tapped], timeout: 0.1)
    }

    @MainActor
    func testContinuousScrollRepeaterSendsInitialThenRepeatsUntilStopped() async throws {
        let repeater = ContinuousScrollRepeater(
            initialDelay: .milliseconds(20),
            repeatInterval: .milliseconds(15)
        )
        var amounts: [Int8] = []

        repeater.start(initialAmount: 2, repeatAmount: 1) { amount in
            amounts.append(amount)
        }

        XCTAssertEqual(amounts, [2])
        try await Task.sleep(nanoseconds: 70_000_000)
        XCTAssertGreaterThanOrEqual(amounts.count, 3)
        XCTAssertTrue(amounts.dropFirst().allSatisfy { $0 == 1 })

        repeater.stop()
        let stoppedCount = amounts.count
        try await Task.sleep(nanoseconds: 40_000_000)
        XCTAssertEqual(amounts.count, stoppedCount)
    }

    @MainActor
    func testContinuousScrollRepeaterStopsBeforeFirstRepeat() async throws {
        let repeater = ContinuousScrollRepeater(
            initialDelay: .milliseconds(30),
            repeatInterval: .milliseconds(15)
        )
        var amounts: [Int8] = []

        repeater.start(initialAmount: -2, repeatAmount: -1) { amount in
            amounts.append(amount)
        }
        repeater.stop()

        try await Task.sleep(nanoseconds: 60_000_000)
        XCTAssertEqual(amounts, [-2])
    }

    @MainActor
    func testScrollButtonSpeedScalesTicksAndKeepsDefault() async throws {
        XCTAssertEqual(ContinuousScrollRepeater.pressAmount(-3, speed: 1.0), -3)
        XCTAssertEqual(ContinuousScrollRepeater.pressAmount(3, speed: 2.0), 6)
        XCTAssertEqual(ContinuousScrollRepeater.pressAmount(-3, speed: 0.25), -1, "A press always scrolls")

        let repeater = ContinuousScrollRepeater(
            initialDelay: .milliseconds(5),
            repeatInterval: .milliseconds(5)
        )
        var amounts: [Int8] = []
        let fourTicks = expectation(description: "press plus three repeats")
        repeater.start(initialAmount: -3, repeatAmount: -2, speed: 0.25) { amount in
            amounts.append(amount)
            if amounts.count == 4 { fourTicks.fulfill() }
        }
        await fulfillment(of: [fourTicks], timeout: 1)
        repeater.stop()
        XCTAssertEqual(Array(amounts.prefix(4)), [-1, -1, -1, -1], "0.25 x 2 ticks carries into 1 tick")
    }

    func testExternalButtonAndOneLocalTouchRoutesMovementToPointer() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let externalButton = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        let localTouch = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let externalTouch = FakeTouch(phase: .stationary, location: CGPoint(x: 10, y: 10))
        let event = FakeEvent(
            allTouches: [localTouch, externalTouch],
            touchesByView: [
                ObjectIdentifier(touchPad): [localTouch],
                ObjectIdentifier(externalButton): [externalTouch],
            ]
        )
        let moved = expectation(description: "Local movement is routed to pointer callback")

        touchPad.onMove = { dx, dy in
            XCTAssertEqual(dx, 10, accuracy: 0.001)
            XCTAssertEqual(dy, 0, accuracy: 0.001)
            moved.fulfill()
        }

        touchPad.touchesBegan([localTouch], with: event)
        localTouch.fakePhase = .moved
        touchPad.touchesMoved([localTouch], with: event)
        localTouch.fakeLocation = CGPoint(x: 30, y: 20)
        touchPad.touchesMoved([localTouch], with: event)

        wait(for: [moved], timeout: 0.1)
    }

    func testPointerMovementStopsWhenLastTouchEnds() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let localTouch = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let event = FakeEvent(
            allTouches: [localTouch],
            touchesByView: [ObjectIdentifier(touchPad): [localTouch]]
        )
        let movementAfterTouchEnd = expectation(description: "Pointer movement stops after touch end")
        movementAfterTouchEnd.isInverted = true
        var movementCount = 0

        touchPad.onMove = { _, _ in
            movementCount += 1
            if movementCount == 2 {
                movementAfterTouchEnd.fulfill()
            }
        }

        touchPad.touchesBegan([localTouch], with: event)
        localTouch.fakePhase = .moved
        touchPad.touchesMoved([localTouch], with: event)
        localTouch.fakeLocation = CGPoint(x: 150, y: 20)
        touchPad.touchesMoved([localTouch], with: event)
        localTouch.fakePhase = .ended
        touchPad.touchesEnded([localTouch], with: event)

        wait(for: [movementAfterTouchEnd], timeout: 0.15)
        XCTAssertEqual(movementCount, 1)
    }

    func testTwoLocalTouchesRouteMovementToScroll() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let firstTouch = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let secondTouch = FakeTouch(phase: .began, location: CGPoint(x: 40, y: 20))
        let event = FakeEvent(
            allTouches: [firstTouch, secondTouch],
            touchesByView: [ObjectIdentifier(touchPad): [firstTouch, secondTouch]]
        )
        let scrolled = expectation(description: "Two local touches are routed to scroll callback")

        touchPad.onScroll = { ticks in
            XCTAssertEqual(ticks, -2, "20 pt must scroll 2 ticks, one per 10 pt")
            scrolled.fulfill()
        }

        touchPad.touchesBegan([firstTouch, secondTouch], with: event)
        firstTouch.fakePhase = .moved
        secondTouch.fakePhase = .moved
        touchPad.touchesMoved([firstTouch, secondTouch], with: event)
        firstTouch.fakeLocation = CGPoint(x: 20, y: 40)
        secondTouch.fakeLocation = CGPoint(x: 40, y: 40)
        touchPad.touchesMoved([firstTouch, secondTouch], with: event)

        wait(for: [scrolled], timeout: 0.1)
    }

    func testEndingLastLocalTouchEmitsTapWhenExternalTouchRemains() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let externalButton = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        let localTouch = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let externalTouch = FakeTouch(phase: .stationary, location: CGPoint(x: 10, y: 10))
        let event = FakeEvent(
            allTouches: [localTouch, externalTouch],
            touchesByView: [
                ObjectIdentifier(touchPad): [localTouch],
                ObjectIdentifier(externalButton): [externalTouch],
            ]
        )
        let tapped = expectation(description: "Ending the last local touch emits tap")
        touchPad.onTap = { tapped.fulfill() }

        touchPad.touchesBegan([localTouch], with: event)
        localTouch.fakePhase = .ended
        touchPad.touchesEnded([localTouch], with: event)

        wait(for: [tapped], timeout: 0.5)
    }

    func testStationarySecondLocalTouchPreventsPrematureCompletion() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let firstTouch = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let secondTouch = FakeTouch(phase: .began, location: CGPoint(x: 40, y: 20))
        let event = FakeEvent(
            allTouches: [firstTouch, secondTouch],
            touchesByView: [ObjectIdentifier(touchPad): [firstTouch, secondTouch]]
        )
        let prematureTap = expectation(description: "Stationary local touch blocks completion")
        prematureTap.isInverted = true
        touchPad.onTwoFingerTap = { prematureTap.fulfill() }

        touchPad.touchesBegan([firstTouch, secondTouch], with: event)
        firstTouch.fakePhase = .ended
        secondTouch.fakePhase = .stationary
        touchPad.touchesEnded([firstTouch], with: event)

        wait(for: [prematureTap], timeout: 0.1)

        let completedTap = expectation(description: "Last local touch completes gesture")
        touchPad.onTwoFingerTap = { completedTap.fulfill() }
        secondTouch.fakePhase = .ended
        touchPad.touchesEnded([secondTouch], with: event)

        wait(for: [completedTap], timeout: 0.1)
    }

    func testHeldBackFirstMoveDoesNotJumpThePointer() {
        let touchPad = TouchPadUIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let localTouch = FakeTouch(phase: .began, location: CGPoint(x: 20, y: 20))
        let event = FakeEvent(
            allTouches: [localTouch],
            touchesByView: [ObjectIdentifier(touchPad): [localTouch]]
        )
        var moves: [CGVector] = []
        touchPad.onMove = { dx, dy in moves.append(CGVector(dx: dx, dy: dy)) }

        touchPad.touchesBegan([localTouch], with: event)
        localTouch.fakePhase = .moved
        localTouch.fakeLocation = CGPoint(x: 32, y: 20)
        touchPad.touchesMoved([localTouch], with: event)
        XCTAssertEqual(moves, [], "The movement iOS held back after touch-down must not be sent at once")

        localTouch.fakeLocation = CGPoint(x: 34, y: 21)
        touchPad.touchesMoved([localTouch], with: event)
        XCTAssertEqual(moves, [CGVector(dx: 2, dy: 1)])
        touchPad.touchesCancelled([localTouch], with: event)
    }
}

final class MoveAccumulatorTests: XCTestCase {
    func testReportsMergeMovementAndWheelUntilThirtyHzDeadline() {
        var accumulator = MoveAccumulator()
        accumulator.add(dx: 1, dy: 0)
        XCTAssertEqual(accumulator.takeReport(at: 10)?.dx, 1)

        accumulator.add(dx: 0.4, dy: -2)
        accumulator.add(wheel: 2)
        XCTAssertNil(accumulator.takeReport(at: 10.016))
        accumulator.add(dx: 1.2, dy: -3)
        accumulator.add(wheel: 3)
        XCTAssertNil(accumulator.takeReport(at: 10.033))

        let report = accumulator.takeReport(at: 10.034)
        XCTAssertEqual(report?.dx, 1)
        XCTAssertEqual(report?.dy, -5)
        XCTAssertEqual(report?.wheel, 5)
        accumulator.add(dx: 0.5, dy: 0)
        XCTAssertEqual(accumulator.takeReport(at: 10.068)?.dx, 1, "The fractional remainder must survive batching")
    }

    func testLargeReportDrainsAcrossTicksWithoutAnotherTouch() {
        var accumulator = MoveAccumulator()
        accumulator.add(dx: 300, dy: 0)
        accumulator.add(wheel: 127)
        accumulator.add(wheel: 73)
        let first = accumulator.takeReport(at: 10)
        XCTAssertEqual(first?.dx, 127)
        XCTAssertEqual(first?.wheel, 127)
        XCTAssertNil(accumulator.takeReport(at: 10.001))
        let second = accumulator.takeReport(at: 10.034)
        XCTAssertEqual(second?.dx, 127)
        XCTAssertEqual(second?.wheel, 73)
        XCTAssertEqual(accumulator.takeReport(at: 10.068)?.dx, 46)
        XCTAssertFalse(accumulator.hasPendingReport)
    }

    func testDelayedTickDoesNotCatchUpWithABurst() {
        var accumulator = MoveAccumulator()
        accumulator.add(dx: 300, dy: 0)
        _ = accumulator.takeReport(at: 10)
        XCTAssertEqual(accumulator.takeReport(at: 11)?.dx, 127)
        XCTAssertNil(accumulator.takeReport(at: 11.001))
        XCTAssertEqual(accumulator.takeReport(at: 11.034)?.dx, 46)
    }

    func testReleaseDiscardsMovementWheelAndOldDeadline() {
        var accumulator = MoveAccumulator()
        accumulator.add(dx: 2, dy: 0)
        _ = accumulator.takeReport(at: 10)
        accumulator.add(dx: 30.5, dy: -20)
        accumulator.add(wheel: -12)
        accumulator.reset()
        XCTAssertNil(accumulator.takeReport(at: 10.001))
        accumulator.add(wheel: 1)
        let report = accumulator.takeReport(at: 10.002)
        XCTAssertEqual(report?.dx, 0)
        XCTAssertEqual(report?.dy, 0)
        XCTAssertEqual(report?.wheel, 1)
    }

    func testFractionsCarryIntoLaterPackets() {
        var accumulator = MoveAccumulator()
        var sent: [Int8] = []
        for _ in 0..<5 {
            accumulator.add(dx: 0.4, dy: 0)
            if let counts = accumulator.takeCounts() { sent.append(counts.dx) }
        }
        XCTAssertEqual(sent, [1, 1], "Five 0.4 steps must still move 2 counts in total")
    }

    func testLargeMoveSplitsIntoInt8Packets() {
        var accumulator = MoveAccumulator()
        accumulator.add(dx: 300, dy: -10)
        var packets: [Int8] = []
        while let counts = accumulator.takeCounts() { packets.append(counts.dx) }
        XCTAssertEqual(packets, [127, 127, 46])
    }

    func testHalfCountDoesNotPingPong() {
        var accumulator = MoveAccumulator()
        accumulator.add(dx: 1.5, dy: -0.5)
        var packets: [(Int8, Int8)] = []
        while let counts = accumulator.takeCounts(), packets.count < 10 { packets.append(counts) }
        XCTAssertEqual(packets.map(\.0), [1], "1.5 must send 1 and keep 0.5, not 2 then -1 then +1 ...")
        XCTAssertEqual(packets.map(\.1), [0])
    }

    func testSteadyStrokeNeverSendsTheOppositeWay() {
        // The owner's pointer speed 4.25 on 1/3 pt steps hit exactly 0.5 in 44 of 46 touches.
        var accumulator = MoveAccumulator()
        var sent: [Int8] = []
        for _ in 0..<60 {
            accumulator.add(dx: 4.25 / 3, dy: 0)
            while let counts = accumulator.takeCounts(), sent.count < 500 { sent.append(counts.dx) }
        }
        XCTAssertTrue(sent.allSatisfy { $0 > 0 })
        XCTAssertTrue((84...85).contains(sent.reduce(0) { $0 + Int($1) }), "60 x 1.4167 counts is 85")
    }
}

private final class FakeTouch: UITouch {
    var fakePhase: UITouch.Phase
    var fakeLocation: CGPoint

    init(phase: UITouch.Phase, location: CGPoint) {
        fakePhase = phase
        fakeLocation = location
        super.init()
    }

    override var phase: UITouch.Phase {
        fakePhase
    }

    override func location(in view: UIView?) -> CGPoint {
        fakeLocation
    }
}

private final class FakeEvent: UIEvent {
    private let fakeAllTouches: Set<UITouch>
    private let touchesByView: [ObjectIdentifier: Set<UITouch>]

    init(allTouches: Set<UITouch>, touchesByView: [ObjectIdentifier: Set<UITouch>]) {
        fakeAllTouches = allTouches
        self.touchesByView = touchesByView
        super.init()
    }

    override var allTouches: Set<UITouch>? {
        fakeAllTouches
    }

    override func touches(for view: UIView) -> Set<UITouch>? {
        touchesByView[ObjectIdentifier(view)]
    }
}
