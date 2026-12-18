#if DEBUG && STUDIO_LIFECYCLE_FIXTURES
import Foundation
import CoreGraphics
import ImageIO

/// Synthetic wire boundary. Only structured, catalog-checked data may leave
/// the device. No child activity titles, drawings, speech or preferences are
/// accepted as fields in either request.
private final class StudioFixtureService {
    private struct Parent: Decodable { let brief: StudioBrief; let transaction: String }
    private struct Creation: Encodable { let ok = true; let activity: StudioActivity; let source = "guided" }
    private struct Assignment: Encodable { let ok = true; let activities: [StudioActivity] }
    var assigned: [StudioActivity] = []
    var status = 200
    var changedRoute = false
    var fetches = 0
    var creations = 0

    func intercept(_ request: URLRequest) async throws -> (Data,URLResponse) {
        let url = request.url!
        precondition(url.scheme == "https" && url.host == "app.speaksona.com" && url.query == nil)
        precondition(request.httpMethod == "POST" && !request.httpShouldHandleCookies)
        let body = request.httpBody!
        let fields = try JSONSerialization.jsonObject(with:body) as! [String:Any]
        let http = HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:nil)!
        let raw = String(decoding:body,as:UTF8.self)
        for forbidden in ["@example.com","never-upload","favoriteTags","passport","privateArt","test-child-ID",
                          "labels","soundsPracticed","transcript","custody","sharedPaints","gateID"] {
            precondition(!raw.contains(forbidden))
        }
        switch url.path {
        case "/api/studio":
            creations += 1
            precondition(Set(fields.keys) == ["transaction","brief"])
            let payload = try JSONDecoder().decode(Parent.self,from:body)
            precondition(payload.transaction == "fixture-parent-purchase")
            let brief = fields["brief"] as! [String:Any]
            let allowed: Set<String> = ["kind","sound","play","tone","interests","length","revision","design","engines"]
            precondition(Set(brief.keys).isSubset(of:allowed))
            var built = StudioSamples.make(payload.brief)
            if changedRoute { built.levels?[0].engine = "cook" }
            precondition(built.isValid)
            return (try JSONEncoder().encode(Creation(activity:built)),http)
        case "/api/family/studio":
            fetches += 1
            precondition(Set(fields.keys) == ["ticket","code"])
            precondition(fields["ticket"] as? String == "fixture-family-ticket" &&
                         fields["code"] as? String == "fixture-invitation")
            return (try JSONEncoder().encode(Assignment(activities:assigned)),http)
        default: fatalError("unexpected route")
        }
    }
}

@main enum StudioLifecycleChecks {
    private static let owner = StudioOwner(origin:"app",slot:"test-child-ID",fingerprint:"household",preview:false)
    private static let sibling = StudioOwner(origin:"app",slot:"other",fingerprint:"household",preview:false)
    private static let household = StudioContext(owner:owner,connection:nil)
    private static let linked = StudioContext(owner:owner,connection:.init(ticket:"fixture-family-ticket",code:"fixture-invitation"))
    private static let transaction = "fixture-parent-purchase"

    private static func artwork(_ tone: CGFloat) -> Data {
        let context = CGContext(data:nil,width:24,height:24,bitsPerComponent:8,bytesPerRow:0,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(red:tone,green:0.7,blue:0.4,alpha:1)
        context.fill(CGRect(x:0,y:0,width:24,height:24))
        let data = NSMutableData()
        let writer = CGImageDestinationCreateWithData(data,"public.jpeg" as CFString,1,nil)!
        CGImageDestinationAddImage(writer,context.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(writer))
        return data as Data
    }

    private static var request: StudioBrief {
        let initial = StudioBrief(kind:"game",sound:"R",interests:[],tone:"adventure",length:6,play:"world",revision:0)
        let raw = "Make a whole world with dinosaurs, trucks and volcanoes. Dig for fossils, then play mini golf. " +
            "They are working on the letter R sound. never-upload@example.com"
        var brief = StudioParser.parse(raw,previous:nil,catalog:.shared,defaults:initial)
        precondition(brief.play == "world" && brief.sound == "R" && brief.interests.contains("dinosaurs"))
        // As if a grown-up adjusted the exact route in the creator.
        brief.engines = ["dig","putt","crane","color","band","sail"]
        return brief
    }

    @MainActor private static func create(_ library: StudioLibrary,service: StudioFixtureService) async throws ->
        (StudioActivity,StudioActivity) {
        var invalid = request
        invalid.engines = ["dig","unknown"]
        do { _ = try await library.create(invalid,transaction:transaction,owner:owner); fatalError("unchecked engine") }
        catch StudioFailure.invalid {}
        do { _ = try await library.create(request,transaction:"",owner:owner); fatalError("unguarded creator") }
        catch StudioFailure.subscription {}
        precondition(service.creations == 0)
        service.changedRoute = true
        do { _ = try await library.create(request,transaction:transaction,owner:owner); fatalError("ignored explicit engine order") }
        catch StudioFailure.invalid {}
        service.changedRoute = false
        let world = try await library.create(request,transaction:transaction,owner:owner).activity
        precondition(world.route == request.engines && world.levels?.count == 6)
        precondition(world.steps.map(\.scene) == world.levels!.map { Optional($0.scene) })
        var story = request
        story.kind = "book"; story.play = "find"; story.design = nil; story.engines = nil
        let book = try await library.create(story,transaction:transaction,owner:owner).activity
        precondition(book.fork?.alternate.count == 4 && book.steps.count == 6)
        let left = book.reading(alternate:false), right = book.reading(alternate:true)
        precondition(left.steps.prefix(2) == right.steps.prefix(2))
        precondition(left.steps.last?.text != right.steps.last?.text)
        precondition(left.steps.map(\.word) == right.steps.map(\.word) && left.isValid && right.isValid)
        precondition(library.parent.isEmpty,"preview saved without approval")
        try library.save(world,owner:owner)
        try library.save(book,owner:owner)
        let regular = artwork(0.2), alternate = artwork(0.9)
        try library.savePrivateArt(regular,for:book,owner:owner,page:2)
        try library.savePrivateArt(alternate,for:book,owner:owner,page:6)
        try library.savePrivateArt(alternate,for:book,owner:owner,page:9)
        precondition(library.privateArt(for:book,owner:owner,page:2) == regular)
        precondition(library.privateArt(for:book,owner:owner,page:6) == alternate)
        precondition(library.privateArt(for:book,owner:owner,page:9) == alternate)
        precondition(library.privateArt(for:book,owner:owner,page:10) == nil)
        precondition(library.privateArt(for:right,owner:owner,page:2) == nil)
        return (world,book)
    }

    /// A synthetic *already accepted* spoken turn. Never creates a practice
    /// event. The separate speech gate suite covers the word check itself.
    @MainActor private static func practice(_ library:StudioLibrary,_ seat:StudioPassportSeat) {
        let item = seat.activity
        precondition(library.page(for:seat)?.stars == 0 && item.steps.count == 6)
        precondition(!library.finishBonus(0,for:seat))
        for step in item.steps.indices {
            let gate = UUID()
            precondition(library.earned(gate:gate,sequence:1,for:seat))
            precondition(!library.earned(gate:gate,sequence:1,for:seat))
            precondition(!library.earned(gate:gate,sequence:2,for:seat))
            precondition(library.page(for:seat)?.stars == step+1)
        }
        precondition(library.page(for:seat)?.treasures == 4)
        var trail = StudioPassportTrail(seed:item.steps[0].scene?.key ?? 17,simple:false)
        while let choice = trail.hint { precondition(trail.step(choice)) }
        precondition(trail.solved && library.finishBonus(0,for:seat))
        precondition(library.decorate(.place(3,at:0),for:seat))
        precondition(library.decorate(.sky(2),for:seat))
        precondition(!library.decorate(.feature(6),for:seat))
        precondition(library.decorate(.feature(item.islandPictures.count-1),for:seat))
        precondition(!library.finishBonus(2,for:seat) && library.page(for:seat)?.stars == 6)
    }

    @MainActor private static func checkMemory(_ library: StudioLibrary,world: StudioActivity,book: StudioActivity) throws {
        let page = library.seat(for:world,owner:owner)!
        practice(library,page)
        let ink = [world.picture(at:3):["body":4,"decal":0]]
        precondition(library.savePaints(ink,for:world,owner:owner))
        precondition(library.passport.recent == [world.id])
        precondition(library.passport.favorites(in:library.parent).first == world.interests.first)
        let picks = ["puppies","space","ocean","unicorns","bees"]
        try library.setPreferences(.pin(picks),owner:owner)
        precondition(library.passport.favorites(in:library.parent) == picks)
        let idea = library.passport.suggestion(in:library.parent)!
        let defaults = StudioBrief(kind:"game",sound:"R",interests:[],tone:"adventure",length:6,play:"world",revision:0)
        let prompt = StudioParser.parse(idea,previous:nil,catalog:.shared,defaults:defaults)
        precondition(prompt.interests == picks,"some of the grown-up’s pinned topics disappeared")
        precondition(prompt.sound == "R" && prompt.hasValidDesign)
        for topic in StudioCatalog.shared.interests {
            try library.setPreferences(.pin([topic.tag]),owner:owner)
            let idea = library.passport.suggestion(in:library.parent)!
            let draft = StudioParser.parse(idea,previous:nil,catalog:.shared,defaults:defaults)
            precondition(draft.interests.contains(topic.tag),"lost the selected topic " + topic.tag)
            precondition(draft.sound == defaults.sound && draft.hasValidDesign)
        }
        try library.setPreferences(.pin([]),owner:owner)
        precondition(library.passport.favorites(in:library.parent).first == world.interests.first)
        try library.setPreferences(.forget,owner:owner)
        precondition(library.passport == StudioPassport())
        precondition(library.paints(for:world,owner:owner) == ink)
        precondition(library.privateArt(for:book,owner:owner,page:2) == artwork(0.2))
        try library.setPreferences(.remember(false),owner:owner)
        precondition(library.earned(gate:UUID(),sequence:1,for:page))
        precondition(library.passport.suggestion(in:library.parent) == nil)
        try library.setPreferences(.remember(true),owner:owner)
        precondition(library.page(for:page)?.stars == 1,"enabling memory erased current visit")
        try library.setPreferences(.forget,owner:owner)
        practice(library,page)
        practice(library,library.seat(for:book,owner:owner)!)
    }

    @MainActor private static func assignedDevice(_ directory: URL,service: StudioFixtureService,
                                                  game: StudioActivity,book: StudioActivity) async throws {
        let api = StudioAPI(fixture:service.intercept)
        let device = StudioLibrary(root:directory,api:api)
        device.bind(linked)
        service.assigned = [game,book]
        let created = service.creations
        await device.refresh(linked)
        precondition(device.parent.isEmpty && device.shared == [game,book] && !device.needsLogin)
        let matching = StudioFocus(sound:"R",position:"i",assignedWords:book.steps.map(\.word))
        precondition(device.shared.filter(matching.shows) == [game,book])
        var active = matching
        active.assignment = .init(id:"first",start:"2026-05-01",due:"2026-05-03")
        var next = active
        next.assignment = .init(id:"replacement",start:"2026-05-01",due:"2026-05-03")
        precondition(active != next,"replacement assignment reused an active speech gate")
        precondition(!active.covers("2026-04-30") && active.covers("2026-05-01"))
        precondition(active.covers("2026-05-03") && !active.covers("2026-05-04"))
        precondition(matching.covers("2026-05-04"))
        precondition(active.acceptsCredit(for:game,gameID:"studio",sound:"R",day:"2026-05-02"))
        precondition(!active.acceptsCredit(for:game,gameID:"studio",sound:"S",day:"2026-05-02"))
        precondition(!active.acceptsCredit(for:game,gameID:"studio",sound:"R",day:"2026-05-04"))
        precondition(!active.acceptsCredit(for:book,gameID:"studio",sound:"R",day:"2026-05-01"))
        precondition(active.acceptsCredit(for:book,gameID:"book",sound:"R",day:"2026-05-03"))
        let final = StudioFocus(sound:"R",position:"f",assignedWords:["alternate"])
        precondition(device.shared.filter(final.shows) == [game])
        let other = StudioFocus(sound:"S",position:"mix",assignedWords:[])
        precondition(device.shared.filter(other.shows).isEmpty)
        let seat = device.seat(for:game,owner:owner)!
        let reader = device.seat(for:book,owner:owner)!
        precondition(seat.borrowed && reader.borrowed)
        practice(device,seat)
        practice(device,reader)
        precondition(device.privateArt(for:book,owner:owner,page:2) == nil)
        precondition(device.paints(for:game,owner:owner).isEmpty)
        let ink = [game.picture(at:3):["body":3]]
        precondition(device.savePaints(ink,for:game,owner:owner))
        precondition(device.passport.pages.isEmpty && device.passport.favorites(in:device.parent).isEmpty)
        precondition(!FileManager.default.fileExists(atPath:directory.path),"assigned content wrote to disk")
        service.assigned = [game]
        await device.refresh(linked)
        precondition(device.page(for:reader) == nil && device.page(for:seat)?.stars == 6)
        precondition(device.paints(for:game,owner:owner) == ink)
        var replacement = game
        replacement.levels?[0].goal = game.levels?[0].goal == 2 ? 3 : 2
        precondition(replacement.isValid)
        service.assigned = [replacement]
        await device.refresh(linked)
        precondition(device.page(for:seat) == nil && !device.earned(gate:UUID(),sequence:1,for:seat))
        let revised = device.seat(for:replacement,owner:owner)!
        precondition(device.page(for:revised)?.stars == 0 && device.paints(for:replacement,owner:owner).isEmpty)
        var malformed = replacement
        malformed.levels?[0].obstacle = "unsafe"
        service.assigned = [malformed]
        await device.refresh(linked)
        precondition(device.syncFailed && device.shared.isEmpty && device.page(for:revised) == nil)
        service.assigned = [book,game]
        await device.refresh(linked)
        let current = device.seat(for:game,owner:owner)!
        service.status = 403
        await device.refresh(linked)
        precondition(device.needsLogin && device.shared.isEmpty && device.page(for:current) == nil)
        precondition(service.creations == created,"free play called premium creation")
        precondition(!FileManager.default.fileExists(atPath:directory.path))
        service.status = 200
    }

    @MainActor private static func recovery(_ directory: URL, service: StudioFixtureService,
                                             world: StudioActivity, book: StudioActivity) throws {
        let api = StudioAPI(fixture:service.intercept)
        let file = directory.appendingPathComponent(owner.file)
        let bytes = try Data(contentsOf:file)
        let text = String(decoding:bytes,as:UTF8.self)
        for excluded in ["fixture-parent-purchase","never-upload","fixture-family-ticket","test-child-ID","@example.com"] {
            precondition(!text.contains(excluded))
        }
        let decoded = try JSONSerialization.jsonObject(with:bytes) as! [String:Any]
        var data = decoded
        let reader = StudioLibrary(root:directory,api:api)
        func restore(_ object:Any) throws {
            reader.bind(nil)
            try JSONSerialization.data(withJSONObject:object).write(to:file)
            reader.bind(household)
        }
        var passport = decoded["passport"] as! [String:Any]
        var pages = passport["pages"] as! [String:[String:Any]]
        pages[world.id]?["stars"] = Int.max
        pages["foreign"] = pages[book.id]
        passport["pages"] = pages
        passport["pins"] = ["foreign-tag","raw-draft"]
        passport["recent"] = [book.id,world.id,"foreign",book.id]
        data["passport"] = passport
        try restore(data)
        precondition(!reader.storageFailed && reader.passport.recent == [book.id])
        precondition(reader.passport.pages.count == 1 && reader.passport.pins.isEmpty)
        precondition(reader.parent == [book,world])
        data["passport"] = "not-an-object"
        try restore(data)
        precondition(!reader.storageFailed && reader.parent == [book,world])
        precondition(!reader.passport.remembers && reader.passport.pages.isEmpty)
        precondition(reader.privateArt(for:book,owner:owner,page:6) == artwork(0.9))
        data.removeValue(forKey:"passport")
        try restore(data)
        precondition(reader.parent == [book,world] && reader.passport == StudioPassport())
        precondition(reader.paints(for:world,owner:owner)[world.picture(at:3)]?["body"] == 4)
        var old = world
        old.levels = nil
        let raw = try JSONSerialization.jsonObject(with:JSONEncoder().encode([old]))
        try restore(raw)
        precondition(reader.parent == [old] && old.route == ["build","color","match","trail","sequence","race"])
        precondition(reader.earned(gate:UUID(),sequence:1,for:reader.seat(for:old,owner:owner)!))
        let upgraded = try JSONSerialization.jsonObject(with:Data(contentsOf:file)) as! [String:Any]
        precondition(upgraded["passport"] != nil && upgraded["activities"] != nil && upgraded["gallery"] != nil)
        data = decoded
        data["activities"] = ["broken"]
        try restore(data)
        precondition(reader.storageFailed && reader.parent.isEmpty)
        let corrupt = try Data(contentsOf:file)
        do { try reader.save(book,owner:owner); fatalError("overwrote corrupt archive") }
        catch StudioFailure.storage {}
        let stillCorrupt = try Data(contentsOf:file)
        precondition(stillCorrupt == corrupt)
        try restore(decoded)
        precondition(reader.passport.pages[world.id]?.sky == 2 && reader.passport.pages[book.id]?.stars == 6)
        try reader.remove(book.id,owner:owner)
        try reader.save(book,owner:owner)
        precondition(reader.privateArt(for:book,owner:owner,page:2) == nil)
        precondition(reader.privateArt(for:book,owner:owner,page:9) == nil)
        precondition(reader.passport.pages[book.id] == nil && reader.passport.pages[world.id]?.stars == 6)
    }

    // Exercise the parent originals against real files. An interrupted write
    // must leave the reviewed draft available for another tap without AI.
    @MainActor private static func originals(_ directory: URL) async throws {
        let service = StudioFixtureService()
        let api = StudioAPI(fixture:service.intercept)
        let samples = StudioOriginalDocument.samples()
        let game = samples.first { $0.brief.kind == "game" }!
        let story = samples.first { $0.brief.kind == "book" }!
        let shelf = StudioLibrary(root:directory, api:api)
        shelf.bind(linked)
        let file = directory.appendingPathComponent(owner.file)
        let fm = FileManager.default
        var saved = [StudioActivity]()
        for sample in [game, story] {
            let editor = StudioOriginalDocument()
            let draft = StudioOriginal.compile(sample.brief, sample.manuscript)!
            try editor.accept(draft, for:sample.brief, privateLabel:"PrivatePlayer")
            for page in editor.pages.indices { editor.approve(page) }
            precondition(editor.reviewed)

            // A regular file where the shelf folder should be forces a
            // real write error even on test devices with elevated privileges.
            let backup = directory.appendingPathExtension("backup")
            if !saved.isEmpty { try fm.moveItem(at:directory,to:backup) }
            try Data([0]).write(to:directory)
            editor.run { try shelf.save(draft,owner:owner) }
            while editor.busy { await Task.yield() }
            precondition(editor.error != nil && editor.current == draft && editor.reviewed && shelf.parent == saved)
            try fm.removeItem(at:directory)
            if !saved.isEmpty { try fm.moveItem(at:backup,to:directory) }
            editor.run { try shelf.save(draft,owner:owner) }
            while editor.busy { await Task.yield() }
            try shelf.save(draft,owner:owner)
            saved.insert(draft,at:0)
            precondition(editor.error == nil && shelf.parent == saved)

            let fresh = StudioLibrary(root:directory,api:api)
            fresh.bind(linked)
            precondition(fresh.parent == saved)
            let seat = fresh.seat(for:draft,owner:owner)!
            fresh.bind(StudioContext(owner:sibling,connection:nil))
            precondition(fresh.parent.isEmpty && fresh.page(for:seat) == nil)
            do { try fresh.save(draft,owner:owner); fatalError("saved to a sibling") }
            catch StudioFailure.changed {}
            fresh.bind(linked)
            precondition(fresh.parent == saved && fresh.page(for:seat) == nil)
            precondition(fresh.seat(for:draft,owner:owner) != nil)
        }
        precondition(service.creations == 0)

        let bytes = try Data(contentsOf:file)
        let collision = StudioOriginal.compile(story.brief,story.manuscript,id:saved[1].id)!
        do { try shelf.save(collision,owner:owner); fatalError("overwrote a different creation with the same ID") }
        catch StudioFailure.invalid {}
        let unchanged = try Data(contentsOf:file)
        precondition(bytes == unchanged && shelf.parent == saved)

        // Simulate protected files being readable again. Retrying a local
        // read must not revoke an unrelated, current therapist assignment.
        let guest = StudioOriginal.compile(game.brief,game.manuscript)!
        service.assigned = [guest]
        try Data("unreadable".utf8).write(to:file)
        let retry = StudioLibrary(root:directory,api:api)
        retry.bind(linked)
        precondition(retry.storageFailed && retry.parent.isEmpty)
        await retry.refresh(linked)
        let loan = retry.seat(for:guest,owner:owner)!
        precondition(loan.borrowed && retry.earned(gate:UUID(),sequence:1,for:loan))
        try bytes.write(to:file)
        retry.bind(linked)
        precondition(!retry.storageFailed && retry.parent == saved)
        precondition(retry.page(for:loan)?.stars == 1, "local retry revoked shared practice")
        do { try retry.save(guest,owner:owner); fatalError("copied a borrowed assignment") }
        catch StudioFailure.invalid {}
        let revision = StudioOriginal.compile(game.brief,game.manuscript)!
        try retry.save(revision,owner:owner)
        retry.bind(household)
        precondition(retry.parent == [revision] + saved && retry.shared.isEmpty)
        print("PASS reviewed game and branching book save failures, retry, reopen, stale saves and temporary assignments")
    }

    @MainActor static func main() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let directory = folder.appendingPathComponent("parent")
        let service = StudioFixtureService()
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        try await originals(folder.appendingPathComponent("originals"))
        let library = StudioLibrary(root:directory,api:StudioAPI(fixture:service.intercept))
        library.bind(household)
        let (world,book) = try await create(library,service:service)
        try checkMemory(library,world:world,book:book)
        let original = library.passport
        library.bind(nil)
        library.bind(household)
        precondition(library.passport == original && library.passport.recent == [book.id,world.id])
        precondition(library.privateArt(for:book,owner:owner,page:9) == artwork(0.9))
        try await assignedDevice(folder.appendingPathComponent("family"),service:service,game:world,book:book)
        let other = StudioContext(owner:sibling,connection:nil)
        library.bind(other)
        precondition(library.parent.isEmpty && library.passport == StudioPassport())
        try library.save(book,owner:sibling)
        try library.savePrivateArt(artwork(0.6),for:book,owner:sibling,page:0)
        try recovery(directory,service:service,world:world,book:book)
        try library.erase(owner)
        precondition(library.parent == [book] && library.privateArt(for:book,owner:sibling,page:0) == artwork(0.6))
        let files = try FileManager.default.contentsOfDirectory(atPath:directory.path)
        precondition(files.allSatisfy { $0.hasPrefix(sibling.file) })
        try library.erase(sibling)
        let remaining = try FileManager.default.contentsOfDirectory(atPath:directory.path)
        precondition(remaining.isEmpty)
        print("PASS synthetic parent, six-stop assignment, branching book, protected art, progress, adult controls, revocation, migration and deletion")
    }
}
#endif
