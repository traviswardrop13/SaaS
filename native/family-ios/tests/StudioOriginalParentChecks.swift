import Foundation

@main enum OriginalParentChecks {
    private final class Switch { weak var library: StudioLibrary? }

    private static func reject(_ action: () async throws -> Void) async {
        do { try await action(); fatalError("Unexpected success") } catch {}
    }

    @MainActor static func main() async throws {
        let samples = StudioOriginalDocument.samples()
        guard let game = samples.first(where: { $0.brief.kind == "game" }),
              let book = samples.first(where: { $0.brief.kind == "book" }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var raw = game.brief
        let compiled = StudioOriginal.compile(raw, game.manuscript)!
        precondition(compiled.isOriginal && compiled.isValid)
        let approved = StudioOriginal.manuscript(compiled)!
        raw.previous = approved
        raw.idea = "Change the background and the final challenge."
        let turns = try StudioAPI.originalRequest(raw, transaction: "signed")
        let body = try JSONSerialization.jsonObject(with: turns.httpBody!) as! [String:Any]
        let original = body["original"] as! [String:Any]
        precondition(Set(body.keys) == ["transaction", "original"] && original["idea"] as? String == raw.idea)
        precondition(Set(original.keys) == ["kind","sound","length","idea","previous"])
        precondition(turns.url?.absoluteString == "https://app.speaksona.com/api/studio" &&
                     !turns.httpShouldHandleCookies && turns.httpMethod == "POST" && turns.timeoutInterval >= 140)
        await reject { _ = try StudioAPI.originalRequest(raw, transaction: "") }
        var privateData = raw
        privateData.idea = "My child is named Miriam. Email parent@example.com."
        await reject { _ = try StudioAPI.originalRequest(privateData, transaction: "signed") }

        // Only the public targets reviewed by the parent cross the boundary.
        // A book has two endings but the same four targets on either path.
        for format in ["game", "book"] {
            let rotated = StudioOriginalBrief(localSet:1, kind:format, sound:"R", length:4, idea:"A friendly forest adventure.")
            let request = try StudioAPI.originalRequest(rotated, transaction:"signed")
            let wire = try JSONSerialization.jsonObject(with:request.httpBody!) as! [String:Any]
            let prompt = wire["original"] as! [String:Any]
            guard Set(wire.keys) == ["transaction", "original", "wordPack"],
                  Set(prompt.keys) == ["idea", "kind", "sound", "length"],
                  wire["wordPack"] as? String == "robot-rose-rock-ribbon",
                  wire["wordPack"] as? String == StudioOriginal.words(rotated).prefix(4).joined(separator:"-")
            else { print("FAIL rotated words must match the reviewed request"); exit(1) }
            var wrong = rotated
            wrong.localSet = Int.max
            await reject { _ = try StudioAPI.originalRequest(wrong,transaction:"signed") }
            wrong = rotated
            wrong.length = 6
            await reject { _ = try StudioAPI.originalRequest(wrong,transaction:"signed") }
        }

        let current = StudioOwner(origin:"app",slot:"one",fingerprint:"local",preview:true)
        let other = StudioOwner(origin:"app",slot:"two",fingerprint:"local",preview:true)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = game.brief
        let shelf = StudioLibrary(root:root,api:StudioAPI(fixture: { _ in fatalError("unexpected request") }))
        shelf.bind(StudioContext(owner:current, connection:nil))
        await reject { _ = try await shelf.createOriginal(input, transaction:"signed", owner:other) }

        let data = try JSONSerialization.jsonObject(with: JSONEncoder().encode(compiled))
        func response(_ status:Int = 200, source:String = "ai", result:Any? = nil, wrongOrigin:Bool = false,
                      switchUser:(@MainActor () -> Void)? = nil) -> StudioAPI {
            StudioAPI(fixture: { request in
                switchUser?()
                let answer:[String:Any] = ["ok":true,"activity":result ?? data,"source":source,
                    "usage":["inputTokens":222,"outputTokens":701,"estimatedMicros":1534]]
                return (try JSONSerialization.data(withJSONObject:answer), HTTPURLResponse(
                    url:wrongOrigin ? URL(string:"https://example.org")! : request.url!,
                    statusCode:status,httpVersion:nil,headerFields:nil)!)
            })
        }
        let accepted = try await response().createOriginal(input,transaction:"signed")
        precondition(accepted.activity == compiled && accepted.usage.estimatedMicros == 1534)
        for status in [400,401,402,403,404,422,429,503] {
            await reject { _ = try await response(status).createOriginal(input,transaction:"signed") }
        }
        await reject { _ = try await response(source:"guided").createOriginal(input,transaction:"signed") }
        await reject { _ = try await response(wrongOrigin:true).createOriginal(input,transaction:"signed") }
        // A sign-out and immediate sign-in must not deliver a stale paid draft.
        let change = Switch()
        let bouncing = StudioLibrary(root:root, api:response(switchUser:{
            change.library?.bind(StudioContext(owner:other,connection:nil))
            change.library?.bind(StudioContext(owner:current,connection:nil))
        }))
        change.library = bouncing
        bouncing.bind(StudioContext(owner:current,connection:nil))
        do {
            _ = try await bouncing.createOriginal(input, transaction:"signed", owner:current)
            fatalError("Delivered a draft into a different session")
        } catch StudioFailure.changed {}

        // The family endpoint returns up to eight originals. No purchase
        // proof, private idea or creator access is needed to load the shelf.
        let link = StudioConnection(ticket:"fixture",code:"family")
        let shared = (0..<8).map { _ in StudioOriginal.compile(input,game.manuscript)! }
        let objects = try JSONSerialization.jsonObject(with:JSONEncoder().encode(shared))
        let envelope = try JSONSerialization.data(withJSONObject:["ok":true,"activities":objects])
        func family(bytes:Int) -> StudioAPI {
            StudioAPI(fixture: { request in
                let payload = try JSONSerialization.jsonObject(with:request.httpBody!) as! [String:Any]
                precondition(Set(payload.keys) == ["ticket","code"])
                let data = envelope + Data(repeating:32,count:max(0,bytes-envelope.count))
                return (data,HTTPURLResponse(url:request.url!,statusCode:200,httpVersion:nil,headerFields:nil)!)
            })
        }
        let familyScope = StudioContext(owner:current,connection:link)
        let borrowed = StudioLibrary(root:root,api:family(bytes:260*1024))
        borrowed.bind(familyScope)
        await borrowed.refresh(familyScope)
        precondition(borrowed.shared == shared && borrowed.parent.isEmpty)
        await reject { _ = try await family(bytes:281*1024).fetch(link) }
        print("PASS family readback, response size, account changes during generation")
        var edited = data as! [String:Any]
        var steps = edited["steps"] as! [[String:Any]]
        steps[0]["script"] = "fetch https://example.com"
        edited["steps"] = steps
        await reject { _ = try await response(result:edited).createOriginal(input,transaction:"signed") }
        print("PASS original request isolation, StoreKit proof, domain, error handling and compiler validation")
        let test = StudioOriginalDocument()
        precondition(test.selected("",choices:["S","R"]).isEmpty && test.selected("",choices:["S"]) == "S")
        test.idea = "Build a playground for Rene."
        await reject { _ = try test.proposal(defaultSound:input.sound, choices:[input.sound], privateLabel:"René Example") }
        test.idea = "Build a playground for renegade robots."
        _ = try test.proposal(defaultSound:input.sound, choices:[input.sound], privateLabel:"Rene")
        test.open(compiled)
        precondition(!test.reviewed && test.current != nil)
        for i in test.pages.indices { test.approve(i) }
        precondition(test.reviewed)
        test.idea = "Give each player a different reward"
        let revision = try test.proposal(defaultSound:"", choices:[input.sound],privateLabel:"Player 1")
        precondition(revision.previous == approved && revision.sound == input.sound)
        test.revisionIndex=0
        let single = try test.proposal(defaultSound:"",choices:[input.sound],privateLabel:"Player 1")
        precondition(single.pageIndex==0 && StudioOriginal.compile(single,approved)==nil)
        await reject { _ = try await response().createOriginal(single,transaction:"signed") }
        var local = approved
        local.title="The Garden of Renee"
        let copy = StudioOriginalDocument()
        copy.open(StudioOriginal.compile(input,local)!,source:.manual)
        copy.idea="Add a rocket to the last round."
        await reject { _ = try copy.proposal(defaultSound:input.sound,choices:[input.sound],privateLabel:"Renée") }
        local=approved
        local.pages[0].script += "\non tap rabbit -> say Hi Bo!"
        precondition(local.containsProfile("Bo"))
        local=approved
        local.pages[0].script += "\nput mia 🐇 15 35 12"
        precondition(local.containsProfile("Mía"))
        let story = StudioOriginal.compile(book.brief,book.manuscript)!
        test.open(story)
        precondition(test.revisionIndex==nil)
        precondition(!test.reviewed && test.pages.count == 2 * book.brief.length - 2)
        for i in 0..<book.brief.length { test.approve(i) }
        precondition(!test.reviewed)
        for i in test.pages.indices { test.approve(i) }
        precondition(test.reviewed)
        precondition(test.changes.count == 1 && test.changes[0].contains(compiled.title))
        test.undo()
        precondition(test.current == compiled && test.future.count == 1 && !test.reviewed)
        test.redo()
        precondition(test.current == story && test.future.isEmpty && !test.reviewed)
        test.undo()
        test.open(compiled)
        precondition(test.future.isEmpty && test.changes[0].contains("unchanged"))
        for _ in 0..<8 { test.open(story) }
        precondition(test.versions.count == 5)
        for _ in 0..<8 { test.undo() }
        precondition(test.versions.count == 1 && test.future.count == 4)
        test.clear()
        test.redo()
        precondition(test.future.isEmpty && test.versions.isEmpty)
        precondition(test.current == nil && test.idea.isEmpty && !test.reviewed)
        try shelf.save(compiled,owner:current)
        shelf.bind(StudioContext(owner:other,connection:nil))
        precondition(shelf.parent.isEmpty)
        shelf.bind(StudioContext(owner:current,connection:nil))
        precondition(shelf.parent == [compiled])
        let disk = try Data(contentsOf:root.appendingPathComponent(current.file))
        let json = String(decoding:disk,as:UTF8.self)
        precondition(!json.contains(raw.idea) && !json.contains("inputTokens") && !json.contains("transaction") && !json.contains("signed"))
        print("PASS original review, branching choices, revision context, owner binding, ephemeral prompts and offline shelf")
    }
}
