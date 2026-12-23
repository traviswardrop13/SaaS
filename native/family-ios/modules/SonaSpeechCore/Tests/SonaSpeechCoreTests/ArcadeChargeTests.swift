import XCTest
@testable import SonaSpeechCore

final class ArcadeChargeTests: XCTestCase {
    private let target = PracticeFlowContent(sound: "R", rung: .word, text: "rain")
    private let easier = PracticeFlowContent(sound: "R", rung: .syllable, text: "ree")

    private func submit(_ count: Int, verdict: PracticeWordVerdict = .pass, to flow: inout PracticeFlowMachine) throws -> [PracticeFlowMachine.Effect] {
        let turn = try XCTUnwrap(flow.currentTurn)
        let result = PracticeAttemptResult(reps: count, verdict: verdict, interrupted: false)
        let effects = flow.send(.completed(turn.id, result))
        XCTAssertTrue(flow.send(.completed(turn.id, result)).isEmpty, "late duplicate")
        return effects
    }

    private func launches(_ effects: [PracticeFlowMachine.Effect]) -> [PracticeFlowMachine.Ready] {
        effects.compactMap { if case .readyForGame(let ready) = $0 { return ready }; return nil }
    }

    func testPartialTimeoutAndInterruptionCarryFourThenOne() throws {
        var flow = try PracticeFlowMachine(content: target, masteredRung: 1, requiredReps: 3, isArcadeCharge: true)
        _ = flow.send(.start)
        XCTAssertEqual(flow.currentTurn?.requiredReps, 5)
        let first = try submit(4, to: &flow)
        XCTAssertTrue(launches(first).isEmpty)
        XCTAssertEqual(flow.chargedReps, 4)
        let continuation = try XCTUnwrap(flow.currentTurn)
        XCTAssertEqual(continuation.requiredReps, 1)
        XCTAssertEqual(continuation.prompt, "Ready? Say rain, one more time. Go!")
        _ = flow.send(.quiet(continuation.id, microphoneUnavailable: true))
        XCTAssertEqual(flow.chargedReps, 4)
        _ = flow.send(.retryQuiet)
        XCTAssertEqual(flow.currentTurn?.requiredReps, 1)
        XCTAssertEqual(flow.currentTurn?.content, target)
        let end = try submit(1, to: &flow)
        XCTAssertEqual(launches(end).map(\.verifiedReps), [5])
        XCTAssertFalse(end.contains(.recordRungWin(target)), "partial windows do not fabricate a full burst")
        XCTAssertEqual(flow.phase, .ready)
        XCTAssertTrue(flow.send(.retryQuiet).isEmpty)
    }

    func testCoachingAndStepDownPreserveActualLedgerButNeverAwardARejectedWindow() throws {
        var flow = try PracticeFlowMachine(content: target, masteredRung: 1, stepNext: easier, isArcadeCharge: true)
        _ = flow.send(.start)
        var effects = try submit(5, verdict: .fail, to: &flow)
        XCTAssertEqual(flow.currentTurn?.stage, .retry)
        XCTAssertEqual(flow.currentTurn?.requiredReps, 3)
        effects += try submit(3, verdict: .fail, to: &flow)
        XCTAssertEqual(flow.currentTurn?.stage, .stepDown)
        XCTAssertEqual(flow.currentTurn?.content, easier)
        XCTAssertEqual(flow.chargedReps, 0)
        effects += try submit(3, to: &flow)
        XCTAssertTrue(launches(effects).isEmpty)
        XCTAssertEqual(flow.chargedReps, 3)
        XCTAssertEqual(flow.currentTurn?.requiredReps, 2)
        XCTAssertEqual(flow.currentTurn?.content, easier)
        effects += try submit(2, to: &flow)
        XCTAssertEqual(launches(effects).map(\.verifiedReps), [13])
        XCTAssertEqual(flow.chargedReps, 5)
        XCTAssertFalse(effects.contains(.recordRungWin(target)))
        XCTAssertFalse(effects.contains(.recordRungWin(easier)))
    }

    func testSilenceAndStaleResultsCantUnlockOrFollowAChild() throws {
        var old = try PracticeFlowMachine(content: target, masteredRung: 0, isArcadeCharge: true)
        _ = old.send(.start)
        _ = try submit(1, to: &old)
        let turn = try XCTUnwrap(old.currentTurn)
        _ = try submit(1, verdict: .unknown, to: &old)
        XCTAssertEqual(old.chargedReps, 1)
        _ = old.send(.cancel)
        var next = try PracticeFlowMachine(content: easier, masteredRung: 0, isArcadeCharge: true)
        _ = next.send(.start)
        XCTAssertTrue(next.send(.completed(turn.id, .init(reps: 4, verdict: .pass, interrupted: false))).isEmpty)
        XCTAssertTrue(try launches(submit(0, to: &next)).isEmpty)
        XCTAssertEqual(next.chargedReps, 0)
        XCTAssertEqual(next.verifiedReps, 0)
    }

    func testNoStepDownAndTwoFailuresStayClosed() throws {
        let sound = PracticeFlowContent(sound: "S", rung: .isolation, text: "ssss")
        var flow = try PracticeFlowMachine(content: sound, masteredRung: 0, isArcadeCharge: true)
        _ = flow.send(.start)
        _ = try submit(5, verdict: .fail, to: &flow)
        XCTAssertTrue(try launches(submit(3, verdict: .fail, to: &flow)).isEmpty)
        XCTAssertEqual(flow.phase, .quiet)
        XCTAssertEqual(flow.chargedReps, 0)
        _ = flow.send(.retryQuiet)
        _ = try submit(3, to: &flow)
        XCTAssertEqual(flow.currentTurn?.requiredReps, 2)
        XCTAssertEqual(try launches(submit(2, to: &flow)).count, 1)
    }

    func testStandalonePracticeRemainsIndependent() throws {
        var plain = try PracticeFlowMachine(content: target, masteredRung: 0)
        _ = plain.send(.start)
        XCTAssertEqual(try launches(submit(1, to: &plain)).map(\.verifiedReps), [1])
    }
}
