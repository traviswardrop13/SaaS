import XCTest
import Foundation
@testable import SonaFamilyMigration
import SonaFamilyAccess
@testable import SonaFamilyStorefront

private final class RecheckDisk: NativeFamilyDocumentStore, @unchecked Sendable {
    var value: NativeFamilyDocument?
    func read() throws -> NativeFamilyDocument? { value }
    func commit(_ document: NativeFamilyDocument) throws { value = document }
}
/// The exact reply bytes the phone would get. Nil is no connection.
private final class ServerStub: URLProtocol {
    static var status = 200
    static var body: String? = "{}"
    static var asked: [String] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.asked.append(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value ?? "")
        guard let body = Self.body else { client?.urlProtocol(self, didFailWithError: URLError(.timedOut)); return }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8)); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
/// Runs something while the server is answering.
private struct SlowClient: FamilyEmailRestoreClient {
    let answer: NativeFamilyWebsiteAnswer
    let during: @Sendable () async throws -> Void
    func subscriptionActive(email: String) async throws -> Bool { answer.active }
    func websiteAnswer(email: String) async throws -> NativeFamilyWebsiteAnswer { try await during(); return answer }
}

@MainActor final class WebsiteRecheckTests: XCTestCase {
    private static let day: TimeInterval = 86_400
    private let email = "parent@example.invalid"
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)
    private var disk = RecheckDisk()
    private var repo: NativeFamilyRepository!
    private var defaults: UserDefaults!
    private var changes = 0
    private let inactive = #"{"ok":true,"active":false}"#
    private let once = #"{"ok":true,"active":true,"kind":"once"}"#
    private let subscription = #"{"ok":true,"active":true,"kind":"subscription"}"#
    private func apple(_ end: Date?) -> String {
        #"{"ok":true,"active":true,"kind":"apple","exp":\#(Int((end?.timeIntervalSince1970 ?? 0) * 1000))}"#
    }

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "recheck-" + UUID().uuidString)
        ServerStub.status = 200; ServerStub.body = "{}"; ServerStub.asked = []
        try await seed()
    }
    private func seed(_ extra: [String: String] = [:]) async throws {
        var archive = MigrationArchive()
        for origin in LegacyOrigin.allCases {
            var storage = ["sona.freeera.v1":"post", "sona.freeera2.v1":"done", "sona.freeera3.v1":"done", "sona.freeera4.v1":"done",
                           "sona.freeera5.v1":"done", "sona.freever.v1":"post", "sona.buddyset.v1":"post",
                           "sona.profile.v1":#"{"childName":"Fictional A","onboarded":true,"focusSounds":["R"]}"#]
            if origin == .app { storage.merge(extra) { _, new in new } }
            archive.origins[origin.rawValue] = try SnapshotImporter.prepare(.init(origin: origin, storage: storage))
        }
        disk = RecheckDisk(); repo = NativeFamilyRepository(store: disk)
        _ = try await repo.seed(from: archive, primaryOrigin: .app)
    }
    private var saved: NativeFamilyWebsiteAccess? { disk.value?.websiteAccess?[LegacyOrigin.app.rawValue] }
    /// A restore made two days ago. `kind` nil is what 1.0.19 saved.
    private func restored(_ kind: String?, end: Date? = nil, email: String? = nil) async throws {
        let token = try await repo.websiteRestoreToken(for: .app)
        _ = try await repo.recordWebsiteRestore(active: true, email: email ?? self.email, checkedAt: clock.addingTimeInterval(-2 * Self.day),
                                                origin: .app, expected: token, operationID: UUID(), kind: kind, expiresAt: end)
    }
    private func access() throws -> FamilyEntitlementState {
        let family = try XCTUnwrap(disk.value?.origins[LegacyOrigin.app.rawValue])
        var access = FamilyEntitlementState.legacy(family.accessEvidence(), configuration: try .bundled())
        if let saved { access.applyWebsiteAccess(saved) }
        if let apple = disk.value?.appleAccess?[LegacyOrigin.app.rawValue] {
            if apple.active { access.grants.insert(.apple) } else { access.grants.remove(.apple) }
        }
        return access
    }
    private func refresher(_ client: (any FamilyEmailRestoreClient)? = nil, bundle: String = "com.speaksona.app") -> FamilyWebsiteAccessRefresher {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ServerStub.self]
        return .init(repository: repo, client: client ?? FamilyWebsiteSubscriptionClient(session: URLSession(configuration: config)),
                     defaults: defaults, now: { self.clock }, actualBundleIdentifier: bundle) { self.changes += 1 }
    }
    @discardableResult
    private func check(_ body: String?, status: Int = 200, after days: Double = 0, playing: Bool = false) async -> NativeFamilyWebsiteCheckResult? {
        clock += days * Self.day
        ServerStub.body = body; ServerStub.status = status
        return await refresher().refreshIfDue(origin: .app, mayRemove: { !playing })
    }

    // MARK: each answer

    func testOnceMarksLifetimeAndIsNeverRemoved() async throws {
        try await restored("subscription")
        var result = await check(inactive); XCTAssertEqual(result, .updated); XCTAssertNotNil(saved?.inactiveSince)
        result = await check(once, after: 1); XCTAssertEqual(result, .updated)
        XCTAssertEqual(saved?.kind, "once"); XCTAssertNil(saved?.inactiveSince)
        for _ in 0..<6 { result = await check(inactive, after: 4); XCTAssertEqual(result, .kept) }
        // A later reply naming a subscription cannot make lifetime removable.
        await check(subscription, after: 4); XCTAssertEqual(saved?.kind, "once")
        await check(inactive, after: 4); await check(inactive, after: 4)
        XCTAssertEqual(saved?.active, true); XCTAssertTrue(try access().premium)
    }
    func testSubscriptionStaysAndClearsAnEarlierInactiveAnswer() async throws {
        try await restored("subscription")
        await check(inactive)
        await check(subscription, after: 2)
        XCTAssertEqual(saved?.active, true); XCTAssertEqual(saved?.kind, "subscription"); XCTAssertNil(saved?.inactiveSince)
        // So the count starts again: the next inactive answer is a first one.
        let result = await check(inactive, after: 2); XCTAssertEqual(result, .updated)
        XCTAssertEqual(saved?.active, true); XCTAssertEqual(saved?.inactiveSince, clock)
    }
    func testAppleIsKeptUntilItsEndDate() async throws {
        let end = clock.addingTimeInterval(20 * Self.day)
        try await restored(nil)
        await check(apple(end)); XCTAssertEqual(saved?.kind, "apple"); XCTAssertEqual(saved?.expiresAt, end)
        for _ in 0..<4 { let result = await check(inactive, after: 4); XCTAssertEqual(result, .kept) }
        XCTAssertNil(saved?.inactiveSince, "before the end date an inactive answer is not even counted")
        var result = await check(inactive, after: 5); XCTAssertEqual(result, .updated)
        XCTAssertEqual(saved?.active, true)
        result = await check(inactive, after: 3); XCTAssertEqual(result, .removed)
    }
    func testAppleRenewalMovesTheEndDate() async throws {
        try await restored("apple", end: clock.addingTimeInterval(-Self.day))
        await check(inactive); XCTAssertNotNil(saved?.inactiveSince)
        let end = clock.addingTimeInterval(30 * Self.day)
        await check(apple(end), after: 2)
        XCTAssertEqual(saved?.expiresAt, end); XCTAssertNil(saved?.inactiveSince)
        let result = await check(inactive, after: 4); XCTAssertEqual(result, .kept)
    }
    func testAppleWithNoEndDateIsNeverRemoved() async throws {
        for body in [apple(nil), #"{"ok":true,"active":true,"kind":"apple"}"#, #"{"ok":true,"active":true,"kind":"apple","exp":null}"#] {
            try await seed(); try await restored(nil)
            await check(body, after: 2); XCTAssertEqual(saved?.kind, "apple"); XCTAssertNil(saved?.expiresAt)
            for _ in 0..<3 { let result = await check(inactive, after: 4); XCTAssertEqual(result, .kept) }
            XCTAssertEqual(saved?.active, true)
        }
    }
    func testFirstInactiveAnswerOnlyNotesTheDate() async throws {
        try await restored("subscription")
        let result = await check(inactive)
        XCTAssertEqual(result, .updated); XCTAssertEqual(saved?.inactiveSince, clock); XCTAssertEqual(saved?.active, true)
        XCTAssertEqual(try access().grants, [.stripe])
    }
    func testSecondInactiveAnswerRemovesOnlyAfterThreeDays() async throws {
        try await restored("subscription")
        await check(inactive)
        let first = clock
        for _ in 0..<2 {
            let early = await check(inactive, after: 1.2); XCTAssertEqual(early, .kept)
            XCTAssertEqual(saved?.active, true); XCTAssertEqual(saved?.inactiveSince, first, "a repeat does not move the first date")
        }
        let result = await check(inactive, after: 1.2)
        XCTAssertEqual(result, .removed); XCTAssertEqual(saved?.active, false); XCTAssertFalse(try access().premium)
        XCTAssertEqual(changes, 2, "the app hears of the note and the removal")
        // Removed access is not asked about again.
        ServerStub.asked = []; let after = await check(subscription, after: 5)
        XCTAssertNil(after); XCTAssertEqual(ServerStub.asked, [])
    }
    func testExactlyThreeDaysIsEnoughAndAClockMovedBackStartsAgain() {
        func record(_ since: Date?) -> NativeFamilyWebsiteAccess {
            .init(active: true, email: email, checkedAt: clock, revision: UUID(), operationID: UUID(), kind: "subscription", inactiveSince: since)
        }
        let no = NativeFamilyWebsiteAnswer(active: false)
        XCTAssertEqual(NativeFamilyWebsiteCheck.decide(record(clock.addingTimeInterval(-3 * Self.day)), no, at: clock), .remove)
        XCTAssertEqual(NativeFamilyWebsiteCheck.decide(record(clock.addingTimeInterval(-3 * Self.day + 1)), no, at: clock), .keep)
        XCTAssertEqual(NativeFamilyWebsiteCheck.decide(record(clock.addingTimeInterval(9)), no, at: clock),
                       .update(kind: "subscription", expiresAt: nil, inactiveSince: clock))
    }
    func testFailuresAndUnclearRepliesChangeNothing() async throws {
        try await restored("subscription")
        await check(inactive)
        let before = disk.value
        // Each comes where a clear "not active" would remove access.
        let replies: [(String?, Int)] = [(nil, 200), (inactive, 404), (inactive, 429), (inactive, 500), (inactive, 502), (inactive, 503), (inactive, 504),
            (inactive, 302), (inactive, 401), ("", 200), ("<html>", 200), ("[]", 200), ("{}", 200), (#"{"ok":true}"#, 200),
            (#"{"ok":false,"active":false}"#, 200), (#"{"active":false}"#, 200), (#"{"ok":true,"active":null}"#, 200),
            (#"{"ok":true,"active":"false"}"#, 200), (#"{"ok":true,"active":0}"#, 200)]
        for (body, status) in replies {
            let result = await check(body, status: status, after: 4)
            XCTAssertNil(result, "\(status) \(body ?? "offline")"); XCTAssertEqual(disk.value, before, "\(status) \(body ?? "offline")")
        }
        XCTAssertTrue(try access().premium)
    }
    func testAnActiveReplyOfAnUnknownTypeNeverEndsOrRetypesAccess() async throws {
        for body in [#"{"ok":true,"active":true}"#, #"{"ok":true,"active":true,"kind":"gift"}"#, #"{"ok":true,"active":true,"kind":7}"#,
                     #"{"ok":true,"active":true,"kind":"apple","exp":"soon"}"#, #"{"ok":true,"active":true,"kind":"apple","exp":-5}"#] {
            try await seed(); try await restored("subscription")
            await check(inactive, after: 2); await check(body, after: 4)
            XCTAssertEqual(saved?.active, true, body); XCTAssertEqual(saved?.kind, "subscription", body); XCTAssertNil(saved?.inactiveSince, body)
            try await seed(); try await restored(nil)
            await check(body, after: 2); XCTAssertNil(saved?.kind, body)
        }
    }
    func testBothSpellingsMustBeInactive() async throws {
        try await restored("subscription", email: "Parent@Example.invalid")
        await check(inactive)
        XCTAssertEqual(ServerStub.asked, ["Parent@Example.invalid", "parent@example.invalid"])
        XCTAssertEqual(saved?.email, "Parent@Example.invalid"); XCTAssertNotNil(saved?.inactiveSince)
    }

    // MARK: records from 1.0.19

    func testOldRecordOpensAndIsNeverRemovedByInactiveAnswers() async throws {
        try await restored(nil)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(XCTUnwrap(disk.value))) as? [String: Any])
        var all = try XCTUnwrap(json["websiteAccess"] as? [String: [String: Any]])
        // Exactly the five fields 1.0.19 wrote.
        let old: [String: Any] = ["active": true, "email": email, "checkedAt": clock.timeIntervalSinceReferenceDate - 9 * Self.day,
                                  "revision": UUID().uuidString, "operationID": UUID().uuidString]
        XCTAssertEqual(Set(try XCTUnwrap(all[LegacyOrigin.app.rawValue]).keys), Set(old.keys), "an untyped record is still saved the old way")
        all[LegacyOrigin.app.rawValue] = old; json["websiteAccess"] = all
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("recheck-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: json).write(to: folder.appendingPathComponent("native-family-v1.json"))
        disk.value = try LocalNativeFamilyDocumentStore(directory: folder).read()
        let opened = try await repo.snapshot(); XCTAssertNotNil(opened)
        XCTAssertNil(saved?.kind); XCTAssertNil(saved?.expiresAt); XCTAssertNil(saved?.inactiveSince)
        XCTAssertEqual(try access().grants, [.stripe])
        let before = disk.value
        for _ in 0..<5 { let result = await check(inactive, after: 4); XCTAssertEqual(result, .kept) }
        XCTAssertEqual(disk.value, before)
        await check(once, after: 1); XCTAssertEqual(saved?.kind, "once")
    }
    func testOldRecordIsTypedByAnActiveAnswer() async throws {
        try await restored(nil)
        let result = await check(subscription); XCTAssertEqual(result, .updated); XCTAssertEqual(saved?.kind, "subscription")
        await check(inactive, after: 4); XCTAssertEqual(saved?.active, true)
        await check(inactive, after: 4); XCTAssertEqual(saved?.active, false)
    }
    func testAnUnknownSavedTypeStillOpensAndIsKept() async throws {
        try await restored("something-new")
        disk.value = try JSONDecoder().decode(NativeFamilyDocument.self, from: JSONEncoder().encode(XCTUnwrap(disk.value)))
        await check(inactive); let result = await check(inactive, after: 4)
        XCTAssertEqual(result, .kept); XCTAssertEqual(saved?.active, true)
    }

    // MARK: other access

    func testRemovalLeavesEveryOtherGrant() async throws {
        let cases: [(FamilyPremiumGrant, [String: String])] = [
            (.founder, ["sona.founder": "1"]), (.freeEra, ["sona.profile.v1": #"{"childName":"Fictional A","onboarded":true,"earlyAdopter":true}"#]),
            (.foundingFamily, ["sona.founding.v1": #"{"code":"ff-fictional","at":"2026-09-01T00:00:00Z"}"#]),
            (.clinicianCoverage, ["sona.caseplan.v1": #"{"active":true,"checked":1}"#]), (.apple, [:])]
        for (grant, storage) in cases {
            try await seed(storage)
            if grant == .apple { _ = try await repo.recordAppleAccess(.init(active: true, checkedAt: clock), origin: .app, source: .refresh(expectedRevision: nil)) }
            guard try access().grants == [grant] else { XCTFail("fixture \(grant): \(try access().grants)"); continue }
            try await restored("subscription")
            XCTAssertEqual(try access().grants, [grant, .stripe])
            let origins = disk.value?.origins, promises = disk.value?.householdPromises, store = disk.value?.appleAccess
            await check(inactive, after: 2); let result = await check(inactive, after: 3)
            XCTAssertEqual(result, .removed); XCTAssertEqual(try access().grants, [grant], "\(grant)"); XCTAssertTrue(try access().premium)
            XCTAssertEqual(disk.value?.origins, origins); XCTAssertEqual(disk.value?.householdPromises, promises); XCTAssertEqual(disk.value?.appleAccess, store)
        }
        // Emailed-code lifetime lives only in memory, so apply the record beside it.
        var parent = FamilyEntitlementState(); parent.grants = [.parentLifetime, .stripe]
        parent.applyWebsiteAccess(try XCTUnwrap(saved)); XCTAssertEqual(parent.grants, [.parentLifetime])
    }

    // MARK: changed while checking, once a day, and play

    func testChangedEmailOrRecordDuringTheCheckIsIgnored() async throws {
        for (address, kind) in [("other@example.invalid", "subscription"), (email, "subscription")] {
            try await seed(); try await restored("subscription")
            await check(inactive, after: 2); clock += 4 * Self.day
            let repo = self.repo!, now = clock
            let client = SlowClient(answer: .init(active: false)) {
                let token = try await repo.websiteRestoreToken(for: .app)
                _ = try await repo.recordWebsiteRestore(active: true, email: address, checkedAt: now, origin: .app, expected: token,
                                                        operationID: UUID(), kind: kind)
            }
            let result = await refresher(client).refreshIfDue(origin: .app, mayRemove: { true })
            XCTAssertEqual(result, .superseded); XCTAssertEqual(saved?.active, true); XCTAssertEqual(saved?.email, address); XCTAssertNil(saved?.inactiveSince)
        }
    }
    func testAsksAtMostOnceADayEvenAfterAFailureOrRelaunch() async throws {
        try await restored("subscription")
        await check(nil); XCTAssertEqual(ServerStub.asked.count, 1)
        for _ in 0..<3 { await check(inactive, after: 0.3) }
        XCTAssertEqual(ServerStub.asked.count, 1); XCTAssertNil(saved?.inactiveSince)
        await check(inactive, after: 0.2); XCTAssertEqual(ServerStub.asked.count, 2)
        // A restore the parent just made is fresh already.
        try await restored("subscription"); let token = try await repo.websiteRestoreToken(for: .app)
        _ = try await repo.recordWebsiteRestore(active: true, email: email, checkedAt: clock, origin: .app, expected: token, operationID: UUID())
        defaults = UserDefaults(suiteName: "recheck-" + UUID().uuidString); let fresh = await check(inactive, after: 0.5); XCTAssertNil(fresh)
        XCTAssertEqual(ServerStub.asked.count, 2)
    }
    func testNothingIsAskedWithoutSavedAccessOrInThePreviewApp() async throws {
        await check(inactive); XCTAssertEqual(ServerStub.asked, [])
        try await restored("subscription")
        let result = await refresher(bundle: "com.speaksona.family.native-preview").refreshIfDue(origin: .app, mayRemove: { true })
        XCTAssertNil(result); XCTAssertEqual(ServerStub.asked, [])
    }
    func testRemovalWaitsForPlayToEnd() async throws {
        try await restored("subscription")
        // Noting the first answer is not a removal, so play does not stop it.
        let note = await check(inactive, playing: true); XCTAssertEqual(note, .updated)
        clock += 4 * Self.day; ServerStub.asked = []
        let before = disk.value, app = refresher(); var playing = true
        let result = await app.refreshIfDue(origin: .app, mayRemove: { !playing })
        XCTAssertEqual(result, .held); XCTAssertEqual(disk.value, before); XCTAssertTrue(try access().premium)
        let still = await app.applyHeldRemoval(mayRemove: { !playing }); XCTAssertNil(still); XCTAssertEqual(disk.value, before)
        playing = false
        let done = await app.applyHeldRemoval(mayRemove: { !playing })
        XCTAssertEqual(done, .removed); XCTAssertFalse(try access().premium); XCTAssertEqual(ServerStub.asked.count, 1, "closing the game asks nothing new")
        let again = await app.applyHeldRemoval(mayRemove: { true }); XCTAssertNil(again)
    }
    func testAGameOpenedWhileTheServerAnswersStillCounts() async throws {
        try await restored("subscription"); await check(inactive); clock += 4 * Self.day
        final class Flag: @unchecked Sendable { var playing = false }
        let flag = Flag()
        let result = await refresher(SlowClient(answer: .init(active: false)) { flag.playing = true })
            .refreshIfDue(origin: .app, mayRemove: { !flag.playing })
        XCTAssertEqual(result, .held); XCTAssertEqual(saved?.active, true)
    }
    func testAHeldRemovalIsDroppedWhenAccessChangesOrADayPasses() async throws {
        for restoredMeanwhile in [true, false] {
            try await seed(); try await restored("subscription")
            await check(inactive, after: 2); clock += 4 * Self.day; ServerStub.body = inactive
            let app = refresher(); let result = await app.refreshIfDue(origin: .app, mayRemove: { false }); XCTAssertEqual(result, .held)
            if restoredMeanwhile { try await restored("subscription") } else { clock += 1.5 * Self.day }
            let late = await app.applyHeldRemoval(mayRemove: { true })
            XCTAssertEqual(late, restoredMeanwhile ? .superseded : nil); XCTAssertEqual(saved?.active, true)
        }
    }

    // MARK: a parent's own restore

    func testManualRestoreSavesTheTypeAndNeverForgetsLifetime() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ServerStub.self]
        let store = FamilyEmailRestoreStore(repository: repo, origin: .app, client: FamilyWebsiteSubscriptionClient(session: URLSession(configuration: config)),
                                            actualBundleIdentifier: "com.speaksona.app")
        let end = clock.addingTimeInterval(5 * Self.day)
        ServerStub.body = apple(end); await store.restore(email: email)
        XCTAssertEqual(store.notice, .restored); XCTAssertEqual(saved?.kind, "apple"); XCTAssertEqual(saved?.expiresAt, end)
        ServerStub.body = once; await store.restore(email: email); XCTAssertEqual(saved?.kind, "once"); XCTAssertNil(saved?.expiresAt)
        ServerStub.body = subscription; await store.restore(email: "PARENT@example.invalid"); XCTAssertEqual(saved?.kind, "once")
        await store.restore(email: "other@example.invalid"); XCTAssertEqual(saved?.kind, "subscription", "another buyer's access is its own")
        ServerStub.body = #"{"ok":true,"active":true,"kind":7,"exp":"x"}"#; await store.restore(email: "third@example.invalid")
        XCTAssertEqual(store.notice, .restored, "odd extra detail never fails a restore"); XCTAssertNil(saved?.kind)
    }
}
