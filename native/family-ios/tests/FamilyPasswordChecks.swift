import Foundation
import SonaFamilyMigration

// The account store only needs the game ID and outgoing Studio credential.
struct NativeGame { let shippingID: String }
struct StudioConnection { let ticket, code: String }

private final class Storage: FamilyConnectionStorage {
    var rows = [String:Data]()
    var rejectTicket: String?
    func read(account: String) -> Data? { rows[account] }
    func write(_ data: Data, account: String) throws {
        if let rejectTicket, String(decoding: data, as: UTF8.self).contains(rejectTicket) {
            throw CocoaError(.fileWriteNoPermission)
        }
        rows[account] = data
    }
    func delete(account: String) { rows[account] = nil }
}

private func ticket(_ proof: String, child: String = "child1", user: String = "leaf", code: String = "clinic") -> String {
    let login = proof.isEmpty ? "" : #","login":"\#(user).\#(String(repeating:proof,count:43))""#
    let json = #"{"t":"enrol","code":"\#(code)","cid":"\#(child)"\#(login)}"#
    return Data(json.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        + "." + String(repeating: "x", count: 43)
}

private final class Fixture: URLProtocol {
    static var handle: ((URLRequest, [String:Any]) -> (Int, [String:Any]))!
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let data: Data
        if let body = request.httpBody { data = body }
        else {
            let stream = request.httpBodyStream!
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 4096)
            let count = stream.read(&bytes, maxLength: bytes.count)
            data = Data(bytes.prefix(count))
        }
        let body = try! JSONSerialization.jsonObject(with: data) as! [String:Any]
        let (status, reply) = Self.handle(request, body)
        let response = HTTPURLResponse(url:request.url!,statusCode:status,httpVersion:nil,headerFields:nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: reply))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@main private enum FamilyPasswordChecks {
    @MainActor static func main() async throws {
        let defaultsKey = "family-password-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: defaultsKey)!
        defer { defaults.removePersistentDomain(forName: defaultsKey) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Fixture.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let client = FamilyLoginClient(session: session)
        let houseData = """
        {"origin":"https://app.speaksona.com","slots":["","k2"],"slotHighWaterMark":2,
         "sourceFingerprint":"unit", "storage":{}, "activeSlot":"",
         "promises":{"founder":false,"founding":false,"grandfathered":false,
         "keptFreeVersion":false,"keptLegacyBuddies":false}}
        """
        let home = try JSONDecoder().decode(NativeFamilyOrigin.self, from: Data(houseData.utf8))
        let child = home.children[0], sibling = home.children[1]
        let owner = FamilyConnectionOwner(child: child.id, isPreview: false, generation: UUID())
        for scenario in ["share","decline","rejected","offline","legacy","missing","mismatch","wrongChild","wrongCode","malformed","stale","storage","switched","rebound"] {
            let storage = Storage()
            let store = FamilyConnectionStore(client:client, defaults:defaults, storage:storage)
            let shares = scenario != "decline"
            let link = FamilyLink(user:"leaf", clinician:"Clinic", code:"CLINIC", ticket:ticket(scenario == "legacy" ? "" : "a"),
                                  invite:"keep", childID:"child1", covered:true, coverageCheckedAt:Date(),
                                  consentAt:shares ? Date(timeIntervalSince1970:123) : nil)
            let original:[String:Any] = [
                "owner":owner.account,"needsSharingChoice":false,
                "link":try JSONSerialization.jsonObject(with:JSONEncoder().encode(link)),
                "games":["tiles"], "gamesKnown":true, "homeworkKnown":true,
                "deliveredProgressDigest": Data([1,2]).base64EncodedString()
            ]
            storage.rows[owner.account] = try JSONSerialization.data(withJSONObject:original)
            func bind(_ target: NativeFamilyChild) {
                store.bind(child:target,household:home,isPreview:false)
                while let change = store.change { store.acknowledgeChange(change.id) }
            }
            bind(child)
            precondition(store.link == link)
            if scenario == "storage" { storage.rejectTicket = ticket("b") }
            var calls = [String]()
            let (ready, waiting) = AsyncStream<Void>.makeStream()
            let resume = DispatchSemaphore(value:0)
            Fixture.handle = { request, body in
                let path = request.url!.path
                precondition(request.url?.host == "app.speaksona.com" && request.httpMethod == "POST")
                calls.append(path)
                precondition(body["username"] as? String == "leaf")
                guard path == "/api/family/password", body["ticket"] as? String == link.ticket else {
                    print("FAIL password request omitted the scoped enrolment ticket or used a separate sign-in")
                    exit(1)
                }
                precondition(body["password"] as? String == "old-pass" && body["newPassword"] as? String == "next-pass")
                precondition(body.count == 4)
                if scenario == "rejected" { return (403,["ok":false]) }
                if scenario == "offline" { return (503,["ok":false]) }
                if scenario == "legacy" || scenario == "missing" { return (200,["ok":true]) }
                if scenario == "malformed" { return (200,["ok":true,"ticket":String(ticket("b").dropLast())]) }
                if scenario == "switched" || scenario == "rebound" {
                    waiting.yield(())
                    waiting.finish()
                    precondition(resume.wait(timeout:.now()+5) == .success)
                }
                return (200,["ok":true,"ticket":ticket(scenario == "stale" ? "a" : "b",
                    child:scenario == "wrongChild" ? "child2" : "child1",
                    user:scenario == "mismatch" ? "other" : "leaf",
                    code:scenario == "wrongCode" ? "other" : "clinic")])
            }
            let operation = Task { try await store.changePassword(current:"old-pass", replacement:"next-pass") }
            if scenario == "switched" || scenario == "rebound" {
                let timeout = Task {
                    try await Task.sleep(nanoseconds:5_000_000_000)
                    waiting.finish()
                }
                var iterator = ready.makeAsyncIterator()
                guard await iterator.next() != nil else { fatalError("No password request reached the fixture") }
                timeout.cancel()
                do {
                    try await store.changePassword(current:"old-pass", replacement:"next-pass")
                    fatalError("Concurrent password update was accepted.")
                } catch {}
                bind(sibling)
                if scenario == "rebound" { bind(child) }
                resume.signal()
            }
            let outcome = await operation.result
            let succeeded = scenario == "share" || scenario == "decline" || scenario == "legacy"
            if case .success = outcome {
                guard succeeded else { print("FAIL \(scenario) unexpectedly succeeded"); exit(1) }
            } else if succeeded { print("FAIL \(scenario) did not finish"); exit(1) }
            precondition(calls == ["/api/family/password"])
            if ["rejected","offline","legacy","rebound"].contains(scenario) {
                precondition(store.link == link && store.change == nil)
                precondition(store.studioConnection(for: child.id, preview: false)?.ticket == link.ticket)
            } else {
                if succeeded {
                    var expected = link
                    expected.ticket = ticket("b")
                    precondition(store.link == expected && !store.needsSharingChoice && store.change?.child == child.id)
                    precondition(store.change?.householdValues["sona.slpticket"] == expected.ticket)
                    precondition(store.change?.profilePatch.isEmpty == true && store.change?.pilotPatch.isEmpty == true)
                    precondition(store.studioConnection(for: child.id, preview: false)?.ticket == expected.ticket)
                    let restored = FamilyConnectionStore(client:client, defaults:defaults, storage:storage)
                    restored.bind(child:child,household:home,isPreview:false)
                    precondition(restored.link == expected && !restored.needsSharingChoice)
                } else {
                    guard case .failure(let error) = outcome, error.localizedDescription.contains("password changed") else {
                        fatalError("A committed change needs a distinct recovery message")
                    }
                    precondition(store.change == nil && store.studioConnection(for:child.id,preview:false) == nil)
                    let restored = FamilyConnectionStore(client:client,defaults:defaults,storage:storage)
                    restored.bind(child:child,household:home,isPreview:false)
                    if scenario != "switched" {
                        precondition(restored.studioConnection(for:child.id,preview:false) == nil)
                    }
                    if scenario == "switched" { precondition(store.link == nil) }
                    else { precondition(store.link == link && !store.needsSharingChoice) }
                }
            }
            let row = storage.rows[owner.account]!
            precondition(!String(decoding:row,as:UTF8.self).contains("next-pass"))
            let json = try JSONSerialization.jsonObject(with:row) as! [String:Any]
            precondition(json["games"] as? [String] == ["tiles"])
            precondition(json["deliveredProgressDigest"] as? String == original["deliveredProgressDigest"] as? String)
        }
        print("PASS password rotation, consent, ticket persistence, failures, concurrent edits and sibling isolation")
    }
}
