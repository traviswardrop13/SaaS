import Foundation
import XCTest
@testable import SonaFamilyRules

final class NativeHomeworkProgressTests: XCTestCase {
    // Each operation gets a fresh rules context, like a phone after a relaunch.
    private var storage = [
        "sona.profile.v1": #"{"onboarded":true,"focusSounds":["S","R"],"dailyGoal":30,"slpShare":true}"#
    ]

    @discardableResult
    private func runRules<T: Encodable>(_ operation: NativeFamilyRules.Operation, _ input: T) throws -> [String: Any] {
        let output = try NativeFamilyRules.evaluate(operation, input: input, storage: storage)
        storage.merge(output.changes) { _, new in new }
        for key in output.removals { storage.removeValue(forKey: key) }
        let result = try JSONSerialization.jsonObject(with: output.value, options: .fragmentsAllowed)
        return result as? [String: Any] ?? [:]
    }

    private func read(_ operation: NativeFamilyRules.Operation) throws -> [String: Any] {
        try runRules(operation, [String: String]())
    }

    private func assign(_ id: String, _ sound: String) {
        storage["sona.homework.v1"] = #"{"hw":{"id":"\#(id)","sounds":["\#(sound)"],"pos":"i","repsPerDay":10}}"#
    }

    private struct Attempt: Encodable {
        let sound: String
        let homeworkID: String
        let level = "isolation", pass = true, reps = 5
    }

    private func checkHomework(_ count: Int, id: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let summary = try read(.summary)
        let goal = try XCTUnwrap(summary["goal"] as? [String: Any])
        let week = try XCTUnwrap(summary["parentProgress"] as? [String: Any])
        let displayed = week["homeworkToday"] as? [String: Any]
        XCTAssertEqual(displayed?["n"] as? Int, count, file: file, line: line)
        XCTAssertEqual(displayed?["goal"] as? Int, 10, file: file, line: line)
        XCTAssertEqual(goal["n"] as? Int, count, file: file, line: line)
        XCTAssertEqual(goal["goal"] as? Int, 10, file: file, line: line)
        XCTAssertEqual(goal["done"] as? Bool, count >= 10, file: file, line: line)
        let progress = try read(.enrollmentSnapshot)["homeworkProgress"] as? [String: Any]
        if count == 0 {
            XCTAssertNil(progress, file: file, line: line)
        } else {
            XCTAssertEqual(progress?["forId"] as? String, id, file: file, line: line)
            XCTAssertEqual(progress?["reps"] as? Int, count, file: file, line: line)
        }
    }

    func testStoryAloneLightsOneFamilyDayWithoutCreatingGuidedProgress() throws {
        for _ in 0..<12 { try runRules(.gameRep, ["sound": "S"]) }
        let summary = try read(.summary)
        let week = try XCTUnwrap(summary["parentProgress"] as? [String: Any])
        XCTAssertEqual(week["daysPracticed"] as? Int, 1)
        let days = try XCTUnwrap(week["days"] as? [Bool])
        XCTAssertEqual(days.filter { $0 }.count, 1)
        XCTAssertTrue(days[try XCTUnwrap(week["todayIndex"] as? Int)])
        XCTAssertEqual(week["gameWeek"] as? Int, 12)
        XCTAssertEqual(week["thisWeek"] as? Int, 0)
        XCTAssertEqual(summary["weekReps"] as? Int, 12)
        XCTAssertEqual((summary["goal"] as? [String: Any])?["n"] as? Int, 12)
        XCTAssertTrue(try XCTUnwrap(try read(.enrollmentSnapshot)["outcomes"] as? [String: Any]).isEmpty)
    }

    private func dayKey(_ date: Date) -> String {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year!, day.month!, day.day!)
    }

    func testDelayedAttemptKeepsTodaysAssignmentAndExpiredWorkStopsReporting() throws {
        assign("first", "S")
        try runRules(.attempt, Attempt(sound: "S", homeworkID: "first"))
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: Date()))
        struct Delayed: Encodable {
            let sound = "S", level = "isolation", pass = true, reps = 2, homeworkID = "first"
            let localDay: String, occurredAtMilliseconds: Double, timezoneOffsetMinutes: Int
        }
        try runRules(.attempt, Delayed(localDay: dayKey(yesterday),
            occurredAtMilliseconds: yesterday.timeIntervalSince1970 * 1000,
            timezoneOffsetMinutes: -TimeZone.current.secondsFromGMT(for: yesterday) / 60))
        try checkHomework(5, id: "first")
        storage["sona.homework.v1"] = #"{"hw":{"id":"first","sounds":["S"],"repsPerDay":10,"due":"\#(dayKey(yesterday))"}}"#
        XCTAssertNil(try read(.enrollmentSnapshot)["homeworkProgress"])
        let summary = try read(.summary)
        XCTAssertEqual((summary["goal"] as? [String: Any])?["goal"] as? Int, 30)
        XCTAssertEqual((summary["goal"] as? [String: Any])?["n"] as? Int, 5)
    }

    func testLastWeekIncludesPlayAndThisWeekStartsFresh() throws {
        let calendar = Calendar(identifier: .gregorian)
        let lastWeek = try XCTUnwrap(calendar.date(byAdding: .day, value: -7, to: Date()))
        storage["sona.gamereps.v1"] = #"{"\#(dayKey(lastWeek))":{"R":12}}"#
        let week = try XCTUnwrap(try read(.summary)["parentProgress"] as? [String: Any])
        XCTAssertEqual(week["lastWeek"] as? Int, 12)
        XCTAssertEqual(week["daysPracticed"] as? Int, 0)
    }

    func testRevertingPhoneDateDoesNotBlockFreshHomework() throws {
        assign("first", "S")
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: Date()))
        storage["sona.reps.v1"] = #"{"d":"\#(dayKey(tomorrow))","n":8,"homeworkID":"first","homeworkReps":8}"#
        try runRules(.attempt, Attempt(sound: "S", homeworkID: "first"))
        try checkHomework(5, id: "first")
    }

    func testLegacyTotalIsNotRetroactivelyAssignedAndSiblingsStaySeparate() throws {
        storage["sona.reps.v1"] = #"{"d":"\#(dayKey(Date()))","n":9}"#
        assign("first", "S")
        try checkHomework(0, id: "first")
        try runRules(.attempt, Attempt(sound: "S", homeworkID: "first"))
        try checkHomework(5, id: "first")
        storage["sona.profile.v1@k2"] = storage["sona.profile.v1"]
        storage["sona.homework.v1@k2"] = storage["sona.homework.v1"]
        storage["sona.kids.v1"] = #"{"list":[{"slot":""},{"slot":"k2"}],"active":"k2","hi":2}"#
        try checkHomework(0, id: "first")
        storage["sona.kids.v1"] = #"{"list":[{"slot":""},{"slot":"k2"}],"active":"","hi":2}"#
        try checkHomework(5, id: "first")
    }

    func testChestAndHomeworkUseSeparateTotals() throws {
        assign("first", "S")
        try runRules(.attempt, Attempt(sound: "S", homeworkID: "first"))
        for _ in 0..<5 { try runRules(.gameRep, ["sound": "S"]) }
        try checkHomework(5, id: "first")
        let rewards = try runRules(.rewards, ["scope": "test"])
        XCTAssertEqual((rewards["goal"] as? [String: Any])?["n"] as? Int, 10)
        let week = try XCTUnwrap(try read(.summary)["parentProgress"] as? [String: Any])
        XCTAssertEqual(week["daysPracticed"] as? Int, 1)
        XCTAssertEqual(week["thisWeek"] as? Int, 5)
        XCTAssertEqual(week["gameWeek"] as? Int, 5)
        try runRules(.attempt, Attempt(sound: "S", homeworkID: "first"))
        try checkHomework(10, id: "first")
    }

    func testPriorAttemptsAndOldRoundsCannotCompleteNewHomework() throws {
        try runRules(.attempt, Attempt(sound: "S", homeworkID: ""))
        assign("first", "R")
        try checkHomework(0, id: "first")
        let selected = try read(.practiceTarget)
        XCTAssertEqual(selected["homeworkID"] as? String, "first")
        try runRules(.attempt, Attempt(sound: "S", homeworkID: "first"))
        try runRules(.attempt, Attempt(sound: "R", homeworkID: ""))
        try checkHomework(0, id: "first")
        try runRules(.attempt, Attempt(sound: "R", homeworkID: "first"))
        try checkHomework(5, id: "first")
        assign("second", "R")
        try runRules(.attempt, Attempt(sound: "R", homeworkID: "first"))
        try checkHomework(0, id: "second")
        try runRules(.attempt, Attempt(sound: "R", homeworkID: "second"))
        try checkHomework(5, id: "second")
        XCTAssertEqual(try read(.summary)["weekReps"] as? Int, 30)
    }
}
