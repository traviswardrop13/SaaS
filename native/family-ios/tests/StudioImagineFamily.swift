import Foundation

/// These checks use the app's JS runtime and private disk store. No rep,
/// purchase or network transport exists in this test executable.
@main @MainActor enum StudioImagineFamily {
    struct Failure: Error, CustomStringConvertible {
        var description: String
        init(_ line: String) { description = line }
    }
    static func check(_ condition: Bool, _ message: String) throws {
        if !condition { throw Failure(message) }
    }

    static func expectBlocked(_ probe: FamilyProbe, _ item: StudioActivity, _ reason: String) async throws {
        do { try await probe.add(item) }
        catch StudioOriginalFailure.ineligible { return }
        catch StudioFailure.changed { return }
        throw Failure(reason)
    }

    // Keep the same family rules and real iOS game selection. A model may
    // draw and animate a word but cannot choose the repetition policy.
    static func prepare(_ item: StudioActivity) async throws {
        let profile = #"{"childAge":"8","focusSounds":["\#(item.sound)"],"targetSound":"\#(item.sound)","wordPosition":"i","soundOn":false,"volume":0,"onboarded":true}"#
        var storage = ["sona.profile.v1":profile, "sona.freeera.v1":"post"]
        for n in 2...5 { storage["sona.freeera\(n).v1"] = "done" }
        let free = NativeFamilyRules.AccessProjection(premium:false,appleActive:false,
            legacyBuddies:false,keptFreeVersion:false)
        func select(_ page: NativeReadingPageInput) throws -> NativeReadingSelection {
            let result = try NativeFamilyRules.evaluate(.bookWord,input:page,storage:storage,canSell:true,access:free)
            try check(result.changes.isEmpty && result.removals.isEmpty,
                      "Preparing a page changed unrelated family records")
            return try JSONDecoder().decode(NativeReadingSelection.self,from:result.value)
        }
        if item.kind == "book" {
            for right in [false,true] {
                let path = item.reading(alternate:right)
                for step in path.steps {
                    let pick = try select(path.pageInput(step))
                    try check(pick.word?.lowercased() == step.word && pick.sound == item.sound && !pick.voiceOn,
                              "Printed word or silent setting changed")
                }
            }
            return
        }
        func game() throws -> NativeSpeechGameSelection {
            let result = try NativeFamilyRules.evaluate(.speechGame,input:["game":"treasure"],
                                                        storage:storage,canSell:true,access:free)
            return try JSONDecoder().decode(NativeSpeechGameSelection.self,from:result.value)
        }
        let access = NativeReadingAccess(selection:{try select($0)},isCurrent:{true})
        let base = try game()
        try check(base.sound == item.sound && base.targets.count >= item.steps.count, "Wrong native selection \(base.sound)")
        let play = PlayProbe(item,base)
        await play.prepare(access)
        guard case .game(let selection) = play.phase else {throw Failure("Could not prepare \(item.sound)")}
        try check(selection.sound == item.sound && selection.sayings == base.sayings && !selection.voiceOn &&
                  selection.targets.map(\.word) == item.steps.map(\.word), "Unexpected targets \(selection.targets.map(\.word)), voice \(selection.voiceOn), base \(base.targets.map(\.position))")
        if item.sound == "R" {
            storage["sona.homework.v1"] = #"{"hw":{"id":"local","sounds":["R"],"pos":"f","words":["car"],"due":"2999-01-01"}}"#
            let assigned = PlayProbe(item,try game())
            assigned.useAssignedWords = true
            await assigned.prepare(access)
            guard case .game(let custom) = assigned.phase else { throw Failure("Assignment could not open") }
            try check(custom.targets.allSatisfy { $0.word == "car" && $0.position == "f" },
                      "Generated text displaced the assigned word")
            storage.removeValue(forKey:"sona.homework.v1")
            storage["sona.profile.v1"] = profile.replacingOccurrences(of:#""childAge":"8""#,with:#""childAge":"3""#)
            await play.prepare(access)
            guard case .age = play.phase else { throw Failure("Younger profile passed the R word gate") }
        }
    }

    static func play(_ seat: StudioPassportSeat) throws -> Int {
        let item = seat.activity
        if item.kind == "book" {
            let main = item.reading(alternate:false), other = item.reading(alternate:true)
            try check(item.fork != nil && main.steps.prefix(2) == other.steps.prefix(2), "Lost the book choice")
            try check(main.steps.map(\.word) == other.steps.map(\.word), "Second path changed the targets")
            try check(main.steps.last?.text != other.steps.last?.text, "Both endings are the same")
            for step in main.steps + other.steps.dropFirst(2) {
                guard let script = step.script, let scene = StudioOriginal.start(script, book:true),
                      !scene.actors.isEmpty else { throw Failure("Book illustration missing") }
            }
            return 0
        }
        var moves = 0
        for (i,step) in item.steps.enumerated() {
            guard let script = step.script, var state = StudioOriginal.start(script,book:false),
                  !state.won else { throw Failure("Round \(i+1) would not start") }
            for _ in 0..<16 {
                guard let hint = StudioOriginal.hint(script,state:state),
                      StudioOriginal.events(script,state:state).contains(hint),
                      let next = StudioOriginal.act(script,state:state,event:hint)
                    else { throw Failure("No route in round \(i+1)") }
                moves += 1
                state = next
                if state.won { break }
            }
            try check(state.won && StudioOriginal.events(script,state:state).isEmpty, "Unfinished round \(i+1)")
        }
        return moves
    }

    static func visible(_ screen: FamilyProbe, _ item: StudioActivity, borrowed:Bool) throws -> StudioPassportSeat {
        let selected = screen.active
        guard selected.count == 1, let seat = selected.first, seat.activity == item, seat.borrowed == borrowed,
              screen.studio.page(for:seat)?.stars == 0 else { throw Failure("Unexpected child shelf or practice credit") }
        let focus = screen.studioFocus
        let other = item.sound == "R" ? "S" : "R"
        screen.studioFocus = StudioFocus(sound:other,position:"i",assignedWords:[])
        try check(screen.active.isEmpty, "Wrong sound visible")
        screen.studioFocus = StudioFocus(sound:item.sound,position:"f",assignedWords:[])
        try check(screen.active.isEmpty == (item.kind == "book"), "Wrong word position policy")
        screen.studioFocus = StudioFocus(sound:item.sound,position:"i",assignedWords:["unrelated"])
        try check(screen.active.isEmpty == (item.kind == "book"), "Wrong assigned word policy")
        screen.studioFocus = StudioFocus(sound:item.sound,position:"i",assignedWords:item.steps.map(\.word),
            assignment:.init(id:"assignment", start:"2026-12-02",due:"2026-12-03"))
        try check(screen.active.isEmpty, "Assignment started early")
        screen.today = "2026-12-02"
        try check(screen.active == [seat], "Assigned words disappeared")
        screen.today = "2026-12-04"
        try check(screen.active.isEmpty, "Expired assignment is visible")
        screen.today = "2026-12-01"
        screen.studioFocus = focus
        try check(screen.active == [seat], "Original shelf did not return")
        return seat
    }

    static func family(_ data: Data, root:URL) async throws -> (kind:String,steps:Int,moves:Int) {
        let label = "FictionalFamilySlot"
        let item = try StudioPortable.check(data,replyTo:nil,privateLabel:label)
        let other = try StudioPortable.check(data,replyTo:nil,privateLabel:label)
        try check(item.id != other.id && item.steps == other.steps, "Imported an existing assignment identity")
        let owner = StudioOwner(origin:"app",slot:"one",fingerprint:"synthetic",preview:false)
        let sibling = StudioOwner(origin:"app",slot:"two",fingerprint:"synthetic",preview:false)
        let scope = StudioContext(owner:owner,connection:nil)
        let second = StudioContext(owner:sibling,connection:nil)
        let library = StudioLibrary(root:root)
        library.bind(scope)
        let parent = FamilyProbe(library,scope,item.sound)
        let doc = parent.project
        doc.open(item,source:.manual)
        try check(doc.current == item && !doc.reviewed && doc.nextUnchecked == 0, "An import arrived preapproved")
        try await expectBlocked(parent,item,"unreviewed draft was saved")
        for i in doc.pages.indices {
            try check(!doc.reviewed && doc.nextUnchecked == i, "A page or ending escaped review")
            if i == doc.pages.count - 1 { try await expectBlocked(parent,item,"Incomplete review accepted") }
            doc.approve(i)
        }
        try check(doc.reviewed && doc.nextUnchecked == nil && parent.active.isEmpty, "Review changed the shelf")
        parent.choices = []
        try await expectBlocked(parent,item,"Wrong target accepted")
        parent.choices = [item.sound]
        if item.kind == "game" {
            parent.checkSound = { _ in false }
            try await expectBlocked(parent,item,"Unavailable sound accepted")
            parent.checkSound = { _ in doc.open(other,source:.manual); return true }
            try await expectBlocked(parent,item,"Saved a stale draft during a sound check")
            doc.undo()
            try check(doc.current == item && !doc.reviewed, "Undo reused a prior approval")
            for i in doc.pages.indices { doc.approve(i) }
            parent.checkSound = { $0 == item.sound }
        } else {
            parent.studioFocus = StudioFocus(sound:item.sound,position:"f",assignedWords:[])
            try await expectBlocked(parent,item,"Position conflict accepted")
            parent.studioFocus = StudioFocus(sound:item.sound,position:"i",assignedWords:[])
        }
        doc.idea = "A fictional private revision for a parent"
        try await parent.add(item)
        let disk = root.appendingPathComponent(owner.file)
        let contents = try String(contentsOf:disk,encoding:.utf8)
        try check(!contents.contains(doc.idea) && !contents.contains(label), "Editor input in child archive")
        doc.clear()
        let original = try visible(parent,item,borrowed:false)
        library.bind(second)
        try check(parent.active.isEmpty && library.parent.isEmpty && library.page(for:original)==nil, "Sibling leak")
        do { try parent.save(item); throw Failure("Stale owner saved to sibling") } catch StudioFailure.changed {}
        try library.save(other,owner:sibling)

        let fresh = StudioLibrary(root:root)
        fresh.bind(scope)
        let child = FamilyProbe(fresh,scope,item.sound)
        let local = try visible(child,item,borrowed:false)
        try check(fresh.page(for:original) == nil && local.id != original.id, "Reused a stale play session")
        try await prepare(local.activity)
        let moves = try play(local)
        try check(fresh.page(for:local)?.stars == 0, "Replay gave speech credit")
        try fresh.erase(owner)
        fresh.bind(scope)
        try check(!FileManager.default.fileExists(atPath:disk.path) && child.active.isEmpty &&
                  fresh.page(for:local) == nil, "Deleted activity remained accessible")
        fresh.bind(second)
        try check(fresh.parent == [other], "Deletion crossed profiles")
        try fresh.erase(sibling)

        // Simulate a clinician assignment using the real signed-in family fetch
        // and JSON decoding path. No creator proof or child details may travel.
        let link = StudioConnection(ticket:"fixture-ticket",code:"fixture-code")
        let family = StudioContext(owner:owner,connection:link)
        final class Inbox { var items = [StudioActivity](); var reads = 0 }
        let inbox = Inbox()
        inbox.items = [item]
        let api = StudioAPI(fixture:{ request in
            let body = try JSONDecoder().decode([String:String].self,from:request.httpBody ?? Data())
            guard body == ["ticket":link.ticket,"code":link.code],
                  let url = request.url, url.path == "/api/family/studio", url.query == nil,
                  let response = HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,headerFields:nil)
                else {throw Failure("Unexpected assignment request")}
            inbox.reads += 1
            struct Reply: Encodable { let ok:Bool;let activities:[StudioActivity] }
            return (try JSONEncoder().encode(Reply(ok:true,activities:inbox.items)), response)
        })
        let guest = StudioLibrary(root:root,api:api)
        guest.bind(family)
        await guest.refresh(family)
        let shared = FamilyProbe(guest,family,item.sound)
        let seat = try visible(shared,item,borrowed:true)
        try check(try play(seat) == moves && guest.page(for:seat)?.stars == 0, "Different shared replay")
        try check(inbox.reads == 1 && guest.parent.isEmpty && !FileManager.default.fileExists(atPath:disk.path),
                  "Reading created a purchase, extra request or private copy")
        inbox.items = []
        await guest.refresh(family)
        try check(!guest.syncFailed && inbox.reads == 2 && shared.active.isEmpty && guest.page(for:seat)==nil,
                  "Revoked activity still available")
        return (item.kind,item.steps.count,moves)
    }

    // Author from a prompt using the actual native first-turn model, save through
    // the purchase and parent checks, quit, reopen, edit and play the new copy.
    static func author(_ kind: String, root: URL) async throws {
        let owner = StudioOwner(origin:"app", slot:"one", fingerprint:"synthetic", preview:false)
        let scope = StudioContext(owner:owner, connection:nil)
        let library = StudioLibrary(root:root)
        library.bind(scope)
        let parent = FamilyProbe(library,scope,"R")
        let access = StudioImagineAccess(sounds:["R"],books:["R"],profileLabel:parent.childLabel)
        let doc = parent.project
        doc.kind = kind
        doc.idea = kind == "game" ? "A prehistoric fossil hunt with gliding through a rainforest" :
            "A stranded humpback beneath the waves"
        let first = try doc.proposal(defaultSound:"R",choices:["R"],privateLabel:parent.childLabel)
        let draft = try await access.build(first,prior:nil)
        let design = try JSONSerialization.jsonObject(with:Data(draft.plan.utf8)) as? [String:Any]
        let game = kind == "game"
        try check(design?["hero"] as? String == (game ? "trex" : "whale") &&
                  design?["setting"] as? String == (game ? "forest" : "ocean") &&
                  design?["plot"] as? String == (game ? "mystery" : "rescue"), "Incorrect inferred scene")
        if game { try check((design?["actions"] as? [String])?.first == "swipe", "Lost the requested gesture") }
        let item = draft.item
        try doc.accept(item,for:first,privateLabel:parent.childLabel,offlinePlan:draft.plan)
        for i in doc.pages.indices { doc.approve(i) }
        parent.canCreate = false
        do { try await parent.add(item); throw Failure("Expired Premium saved a draft") }
        catch StudioFailure.subscription {}
        parent.canCreate = true
        // The selected child can change before the shelf's binding task runs.
        if game { parent.checkSound = { _ in parent.isCurrent = false; return true } }
        else { parent.isCurrent = false }
        try await expectBlocked(parent,item,"Saved after the active profile changed")
        try check(library.parent.isEmpty && doc.reviewed && doc.current == item, "Lost reviewed draft")
        parent.isCurrent = true
        parent.checkSound = { $0 == item.sound }
        try await parent.add(item)
        let disk = try String(contentsOf:root.appendingPathComponent(owner.file),encoding:.utf8)
        try check(!disk.contains(first.idea), "Parent request in archive")
        let relaunched = StudioLibrary(root:root)
        relaunched.bind(scope)
        let fresh = FamilyProbe(relaunched,scope,"R")
        let seat = try visible(fresh,item,borrowed:false)
        _ = try play(seat)
        try await prepare(item)
        fresh.reopen(seat.activity)
        let version = fresh.project.versions.last
        try check(version?.offlinePlan == draft.plan && !fresh.project.reviewed, "Plan did not survive relaunch")
        fresh.project.idea = game ? "Make round two a painting round" : "Move the story to space"
        let revision = try fresh.project.proposal(defaultSound:"R",choices:["R"],privateLabel:fresh.childLabel)
        let changed = try await access.build(revision,prior:version?.offlinePlan)
        try check(access.checkedPlan(changed.plan,for:item) == nil, "Accepted a plan for another project")
        try fresh.project.accept(changed.item,for:revision,privateLabel:fresh.childLabel,offlinePlan:changed.plan)
        for i in fresh.project.pages.indices { fresh.project.approve(i) }
        try await fresh.add(changed.item)
        try check(fresh.active.count == 2 && changed.item.id != item.id, "The copy overwrote a saved original")
        try relaunched.remove(item.id,owner:owner)
        try check(relaunched.offlinePlan(for:item,owner:owner) == nil, "Deleted plan retained")
        _ = try play(visible(fresh,changed.item,borrowed:false))
        try await prepare(changed.item)
        print("PASS authored",kind,"from an idea, checked Premium, played, relaunched, edited and played a copy")
    }

    static func main() async {
        let files = FileManager.default
        let base = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var games = 0, books = 0, rounds = 0, moves = 0, current = ""
        do {
            defer { try? files.removeItem(at:base) }
            let folder = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
            let exports = try files.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
                .filter { $0.pathExtension == "json" }.sorted { $0.path < $1.path }
            try check(!exports.isEmpty, "No projects supplied")
            for url in exports {
                current = url.lastPathComponent
                let info = try await family(Data(contentsOf:url),root:base.appendingPathComponent(UUID().uuidString))
                if info.kind == "game" { games += 1; rounds += info.steps; moves += info.moves }
                else { books += 1 }
            }
            for kind in ["game", "book"] {
                current = kind + " creation"
                try await author(kind,root:base.appendingPathComponent(kind))
            }
            print("PASS \(games) games, \(rounds) rounds, \(moves) accepted moves, \(books) books with \(2*books) endings on both local and shared shelves.")
            print("PASS adult approval, sound and homework gates, relaunch, sibling isolation, deletion and free assignment revocation.")
        } catch {
            let message = (error as? Failure)?.description ?? error.localizedDescription
            FileHandle.standardError.write(Data(("FAIL "+current+" "+message+"\n").utf8))
            exit(1)
        }
    }
}
