import Foundation

private final class TestAPI: StudioRemote {
    var responder: () async throws -> [StudioActivity] = { [] }
    func fetch(_ connection: StudioConnection) async throws -> [StudioActivity] { try await responder() }
    func create(_ brief: StudioBrief, transaction: String) async throws -> StudioCreation { throw CancellationError() }
}

@main enum StudioLibraryChecks {
    @MainActor static func main() async throws {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let api = TestAPI()
        let first = StudioOwner(origin: "app", slot: "", fingerprint: "snapshot", preview: false)
        let second = StudioOwner(origin: "app", slot: "2", fingerprint: "snapshot", preview: false)
        let preview = StudioOwner(origin: "app", slot: "", fingerprint: "snapshot", preview: true)
        let restored = StudioOwner(origin: "app", slot: "", fingerprint: "replacement", preview: false)
        let connection = StudioConnection(ticket: "private-proof", code: "code")
        let a = StudioContext(owner: first, connection: connection)
        let b = StudioContext(owner: second, connection: nil)
        let local = StudioLibrary(root: temporary, api: api)
        let brief = StudioBrief(kind: "book", sound: "R", interests: [StudioCatalog.shared.interests[0].tag],
                                tone: "calm", length: 4, play: "find", revision: 0)
        func fixture() -> StudioActivity {
            let firstTag = StudioCatalog.shared.interests[0]
            let steps = StudioCatalog.shared.words["R"]!.prefix(4).map { target in
                StudioStep(text: "We found a " + target.word + ".", word: target.word, emoji: target.emoji,
                           item: firstTag.item, world: firstTag.world)
            }
            return StudioActivity(id: UUID().uuidString, kind: "book", title: "Lift the lid", sound: "R",
                                  buddy: firstTag.buddy, world: firstTag.world, play: "find",
                                  interests: [firstTag.tag], steps: steps)
        }
        for position in ["i","mix","m","f"] {
            let f = StudioFocus(sound:"R",position:position,assignedWords:[])
            precondition(f.allowsCreation(brief) == ["i","mix"].contains(position))
            var game = brief; game.kind="game"
            precondition(f.allowsCreation(game))
            let custom = StudioFocus(sound:"R",position:position,assignedWords:["rose","rock"])
            precondition(!custom.allowsCreation(brief) && custom.allowsCreation(game))
        }
        let book = fixture()
        let other = fixture()
        precondition(book.isValid && other.isValid && book.id != other.id)
        local.bind(a)
        // Debug uses guided creation without a purchase, AI, or family login.
        let idea = StudioParser.parse("A game about lightning. She loves space! My email is test@example.com",
                                      previous: nil, catalog: .shared, defaults: brief)
        let sample = StudioSamples.make(idea)
        precondition(sample.isValid && sample.kind == "game")
        let debugOwner = StudioOwner(origin: "app", slot: "3", fingerprint: "demo", preview: true)
        local.bind(StudioContext(owner: debugOwner, connection: nil))
        try local.save(sample, owner: debugOwner)
        precondition(local.parent == [sample] && local.shared.isEmpty)
        try local.erase(debugOwner)
        local.bind(a)
        try local.save(book, owner: first)
        try local.save(book, owner: first)
        precondition(local.parent == [book], "duplicate save")
        for wrong in [preview, restored, second] {
            local.bind(StudioContext(owner: wrong, connection: nil))
            precondition(local.parent.isEmpty && local.shared.isEmpty, "wrong-child leak")
            do { try local.save(other, owner: first); fatalError("accepted stale draft") }
            catch StudioFailure.changed {}
            do { try local.remove(book.id, owner: first); fatalError("accepted stale removal") }
            catch StudioFailure.changed {}
        }
        local.bind(a)
        precondition(local.parent == [book])
        api.responder = { [other] }
        await local.refresh(a)
        precondition(local.shared == [other] && local.parent == [book])
        let files = try FileManager.default.contentsOfDirectory(at: temporary, includingPropertiesForKeys: nil)
        precondition(files.count == 1)
        let stored = try String(contentsOf: files[0], encoding: .utf8)
        precondition(!stored.contains("private-proof") && !stored.contains(other.id), "stored credentials or shared items")
        api.responder = { [other, other] }
        await local.refresh(a)
        precondition(local.shared.isEmpty && local.syncFailed, "duplicate server IDs accepted")
        api.responder = { throw StudioFailure.login }
        await local.refresh(a)
        precondition(local.shared.isEmpty && local.needsLogin && local.parent == [book])
        var answer: CheckedContinuation<[StudioActivity], Never>?
        api.responder = { await withCheckedContinuation { answer = $0 } }
        let late = Task { await local.refresh(a) }
        while answer == nil { await Task.yield() }
        local.bind(b)
        answer?.resume(returning: [other])
        await late.value
        precondition(local.shared.isEmpty && local.parent.isEmpty && !local.needsLogin, "late response leaked")
        try local.save(other, owner: second)
        try local.erase(first)
        precondition(local.parent == [other])
        local.bind(a)
        precondition(local.parent.isEmpty && local.shared.isEmpty)
        local.bind(b)
        try local.remove(other.id, owner: second)
        precondition(local.parent.isEmpty)
        // Release has no Studio library. It removes the same files by itself,
        // with a sibling's work left alone and nothing to find the second time.
        for owner in [first, second] {
            let art = StudioFiles.art(owner, in: temporary)
            try FileManager.default.createDirectory(at: art, withIntermediateDirectories: true)
            try Data("journey".utf8).write(to: art.appendingPathComponent("journey-v1.json"))
            try Data("shelf".utf8).write(to: temporary.appendingPathComponent(owner.file))
        }
        try StudioFiles.erase(first, in: temporary)
        try StudioFiles.erase(first, in: temporary)
        let left = Set(try FileManager.default.contentsOfDirectory(atPath: temporary.path))
        precondition(!left.contains(first.file) && !left.contains(first.file + ".art"), "a removed child's work stayed")
        precondition(left.contains(second.file) && left.contains(second.file + ".art"), "a sibling lost their work")
        try StudioFiles.erase(second, in: temporary)
        // Pre-World shelves migrate in place. A child's work never becomes a
        // new activity, a saved assignment, a practice event or a server field.
        try JSONEncoder().encode([book]).write(to: temporary.appendingPathComponent(first.file))
        local.bind(a)
        precondition(local.parent == [book])
        var custom = brief
        custom.kind = "game"; custom.play = "world"
        custom.design = StudioDesign(vehicle: "rocket", palette: "sunset", difficulty: "regular",
                                     mission: "explore", hero: "auto")
        let world = StudioSamples.make(custom)
        var albumBrief = custom
        albumBrief.play = "color"; albumBrief.length = 6
        let album = StudioSamples.make(albumBrief)
        precondition(album.isValid && Set(album.route) == ["color"])
        precondition(Set(album.steps.indices.map { album.picture(at:$0) }).count == 6)
        precondition(world.isValid && world.route == ["build", "color", "trail", "race"])
        let layers = ["window": 4, "body": 2, "decal": 0]
        let painting = ["rocket": layers]
        try local.save(world, owner:first)
        precondition(local.savePaints(painting, for:world, owner:first))
        precondition(!local.savePaints(["rocket":["decal":7]],for:world,owner:first))
        precondition(!local.savePaints(["rocket":["window":9]], for:world, owner:first))
        precondition(!local.savePaints(["bogus":layers], for:world, owner:first))
        precondition(!local.savePaints(painting, for:book, owner:first))
        local.bind(b)
        precondition(local.paints(for:world, owner:second).isEmpty)
        precondition(!local.savePaints(painting, for:world, owner:first))
        local.bind(a)
        precondition(local.paints(for:world, owner:first) == painting)
        try local.save(album, owner:first)
        let colors = Dictionary(uniqueKeysWithValues: album.steps.indices.map { (album.picture(at:$0), ["body":$0]) })
        precondition(local.savePaints(colors,for:album,owner:first))
        let afterRelaunch = StudioLibrary(root:temporary, api:api)
        afterRelaunch.bind(a)
        precondition(afterRelaunch.paints(for:album,owner:first) == colors)
        precondition(afterRelaunch.paints(for:world,owner:first) == painting)
        try local.remove(world.id, owner:first)
        precondition(local.paints(for:album,owner:first) == colors)
        let file = temporary.appendingPathComponent(first.file)
        let afterRemove = try String(contentsOf: file, encoding: .utf8)
        precondition(!afterRemove.contains("window"))
        precondition(!local.savePaints(painting, for:world, owner:first))
        api.responder = { [world] }
        await local.refresh(a)
        precondition(local.paints(for:world, owner:first).isEmpty)
        precondition(local.savePaints(painting, for:world, owner:first))
        precondition(local.paints(for:world, owner:first) == painting)
        let afterShared = try String(contentsOf:file, encoding:.utf8)
        precondition(afterShared == afterRemove)
        api.responder = { [] }
        await local.refresh(a)
        precondition(local.paints(for:world, owner:first).isEmpty)
        precondition(!local.savePaints(painting, for:world, owner:first))
        let customBody = try StudioAPI.parentRequest(custom,transaction:"proof").httpBody!
        let customText = String(decoding:customBody,as:UTF8.self)
        precondition(customText.contains("rocket") && !customText.contains("window"))
        custom.design?.vehicle = "https://bad.example"
        do { _ = try StudioAPI.parentRequest(custom,transaction:"proof"); fatalError("bad design") }
        catch StudioFailure.invalid {}
        print("PASS Studio world route, private painting, migration, revocation, and design boundary")
        let rules = StudioFocus(sound: "R", position: "i", assignedWords: [])
        precondition(rules.shows(book))
        precondition(!StudioFocus(sound: "S", position: "i", assignedWords: []).shows(book))
        precondition(!StudioFocus(sound: "R", position: "f", assignedWords: []).shows(book))
        precondition(!StudioFocus(sound: "R", position: "i", assignedWords: ["not-the-word"]).shows(book))
        var untrusted = brief
        untrusted.interests = ["the family’s raw text"]
        do {
            _ = try StudioAPI.parentRequest(untrusted, transaction: "test-jws")
            fatalError("sent raw speech or custom preferences")
        } catch StudioFailure.invalid {}
        let parentRequest = try StudioAPI.parentRequest(idea, transaction: "test-jws")
        precondition(!String(decoding: parentRequest.httpBody!, as: UTF8.self).contains("example.com"))
        let familyRequest = try StudioAPI.familyRequest(connection)
        let firstBody = try JSONSerialization.jsonObject(with: parentRequest.httpBody!) as! [String: Any]
        let secondBody = try JSONSerialization.jsonObject(with: familyRequest.httpBody!) as! [String: Any]
        precondition(Set(firstBody.keys) == ["transaction", "brief"] && Set(secondBody.keys) == ["ticket", "code"])
        let common: Set<String> = ["kind", "sound", "tone", "length", "play", "interests", "revision"]
        let ordinary = try StudioAPI.parentRequest(brief,transaction:"test-jws")
        let oldBody = try JSONSerialization.jsonObject(with:ordinary.httpBody!) as! [String:Any]
        precondition(Set((oldBody["brief"] as! [String:Any]).keys) == common)
        let worldFields = firstBody["brief"] as! [String: Any]
        precondition(Set(worldFields.keys) == common.union(["design"]))
        precondition(Set((worldFields["design"] as! [String:Any]).keys) == ["hero","vehicle","palette","difficulty","mission"])
        precondition(parentRequest.url?.absoluteString == "https://app.speaksona.com/api/studio")
        precondition(familyRequest.url?.absoluteString == "https://app.speaksona.com/api/family/studio")
        precondition(!parentRequest.httpShouldHandleCookies && !familyRequest.httpShouldHandleCookies)
        print("PASS Studio child isolation, persistence, cleanup, delayed requests, login, homework and private requests")
    }
}
