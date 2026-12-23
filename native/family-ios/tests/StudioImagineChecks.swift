import Foundation

@main enum StudioImagineChecks {
    static func checkCatalog(_ access: StudioImagineAccess) async throws {
        let storyIDs = Set(["robo", "lulu", "fizz", "sandy", "zippy", "kiki", "gus", "shelly", "chip", "theo"])
        let entries = StudioCatalogIdeas.games.map { ($0.key, storyIDs.contains($0.key) ? "book" : "game", $0.value) }
            + StudioCatalogIdeas.books.map { ($0.key, "book", $0.value) }
        for (key, kind, idea) in entries {
            let brief = StudioOriginalBrief(kind:kind, sound:"R", length:4, idea:idea)
            do {
                let result = try await access.build(brief, prior:nil, fallbackTheme:StudioCatalogIdeas.themes[0].1)
                precondition(result.item.kind == kind && result.item.sound == "R" && result.item.isValid)
            } catch {
                fatalError("Offline catalog starter \(key) failed: \(error)")
            }
        }
        let unsafe = StudioOriginalBrief(kind:"game", sound:"R", length:4, idea:"Make a game about Ada.")
        do {
            _ = try await access.build(unsafe, prior:nil, fallbackTheme:StudioCatalogIdeas.themes[0].1)
            fatalError("A fallback theme bypassed the private name check")
        } catch {}
        print("PASS", entries.count, "built-in catalog ideas with the selected offline backup theme")
    }

    @MainActor static func checkComposer(_ access: StudioImagineAccess) async throws {
        let doc = StudioOriginalDocument()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let owner = StudioOwner(origin:"test", slot:"first", fingerprint:"test", preview:true)
        let other = StudioOwner(origin:"test", slot:"other", fingerprint:"test", preview:true)
        let library = StudioLibrary(root:root)
        let scope = StudioContext(owner:owner, connection:nil)
        library.bind(scope)
        func brief() throws -> StudioOriginalBrief {
            try doc.proposal(defaultSound: "R", choices: ["R"], privateLabel: access.profileLabel)
        }
        for kind in ["book", "game"] {
            doc.clear()
            doc.kind = kind
            // Neither prompt names the format. The segmented control is authoritative.
            doc.idea = kind == "game" ? "Tap a robot and drag a star across the sky." :
                "A purple dragon and a unicorn find treasure in the castle."
            let first = try brief()
            let start = try await access.build(first, prior: nil)
            precondition(start.item.kind == kind && start.item.sound == "R")
            if kind == "game" {
                precondition(start.item.steps.allSatisfy { StudioOriginal.isSolvable($0.script ?? "") })
            } else {
                precondition(start.item.fork?.alternate.count == 2)
            }
            try doc.accept(start.item, for: first, privateLabel: access.profileLabel, offlinePlan: start.plan)
            precondition(doc.versions.last?.source == .manual)
            doc.pages.indices.forEach { doc.approve($0) }
            precondition(doc.reviewed)
            let verified = access.checkedPlan(doc.versions.last?.offlinePlan, for:start.item)
            precondition(verified == start.plan)
            try library.save(start.item, owner:owner, offlinePlan:verified)
            let archive = try Data(contentsOf:root.appendingPathComponent(owner.file))
            precondition(!String(decoding:archive,as:UTF8.self).contains(first.idea))
            library.bind(StudioContext(owner:other, connection:nil))
            precondition(library.offlinePlan(for:start.item, owner:owner) == nil)
            precondition(library.offlinePlan(for:start.item, owner:other) == nil)
            doc.clear()
            library.bind(scope)
            guard let reopened = library.parent.first else { fatalError("Missing original") }
            let stored = library.offlinePlan(for:reopened, owner:owner)
            precondition(stored == start.plan)
            doc.open(reopened, offlinePlan:access.checkedPlan(stored, for:reopened))
            precondition(doc.versions.last?.offlinePlan == start.plan)
            var injected = try JSONSerialization.jsonObject(with:Data(start.plan.utf8)) as! [String:Any]
            injected["prompt"] = first.idea
            let altered = String(decoding:try JSONSerialization.data(withJSONObject:injected), as:UTF8.self)
            precondition(access.checkedPlan(altered, for:reopened) == nil)
            doc.idea = kind == "game" ? "Make round two a swipe" : "Take them underwater"
            let revision = try brief()
            precondition(!StudioImagineAccess.supports(revision, prior: nil))
            let revised = try await access.build(revision, prior: doc.versions.last?.offlinePlan)
            precondition(start.item.steps != revised.item.steps)
            precondition(access.checkedPlan(revised.plan, for:start.item) == nil)
            if kind == "game" {
                for i in start.item.steps.indices {
                    precondition((start.item.steps[i] == revised.item.steps[i]) == (i != 1))
                }
            }
            try doc.accept(revised.item, for: revision, privateLabel: access.profileLabel, offlinePlan: revised.plan)
            precondition(!doc.reviewed && doc.versions.last?.offlinePlan == revised.plan)
            doc.undo()
            precondition(doc.versions.last?.offlinePlan == start.plan)
            doc.redo()
            precondition(doc.versions.last?.offlinePlan == revised.plan)
            let saved = try StudioPortable.encode(revised.item, privateLabel: access.profileLabel)
            precondition(!String(decoding: saved, as: UTF8.self).contains(first.idea))
            try library.remove(reopened.id, owner:owner)
            library.bind(nil)
            library.bind(scope)
            precondition(library.parent.isEmpty && library.offlinePlan(for:reopened, owner:owner) == nil)
            let cleared = try Data(contentsOf:root.appendingPathComponent(owner.file))
            precondition(!String(decoding:cleared, as:UTF8.self).contains(reopened.id))
            doc.clear()
            precondition(doc.versions.isEmpty && doc.future.isEmpty)
            var longer = first
            longer.length = 6
            precondition(!StudioImagineAccess.supports(longer, prior: nil))
            for input in ["A dinosaur in space for L", "A mystery with Ada and a robot"] {
                var invalid = first
                invalid.idea = input
                do {
                    _ = try await access.build(invalid, prior: nil)
                    fatalError("An offline request bypassed the selected sound or private name")
                } catch {}
            }
        }
        print("PASS offline composer creates, saves, reopens and revises games and branching books, with owner, tamper and deletion checks")
    }

    static func main() async throws {
        let access=StudioImagineAccess(sounds:["R","L"],books:["R"],profileLabel:"Ada")
        try await checkCatalog(access)
        try await checkComposer(access)
        let prompt="My kid loves dinosaurs and race cars. Make a space game for R."
        let first=try await access.create(prompt,prior:nil,sound:"L",useModel:false)
        precondition(first.item.sound=="R" && first.item.steps.count==4 && first.item.isValid)
        let purple=try await access.create("Make the dinosaur purple",prior:first.plan,sound:"R",useModel:false)
        precondition(purple.plan.contains("9B65EC") && purple.item.steps != first.item.steps)
        let swipe=try await access.create("Make round two a swipe",prior:purple.plan,sound:"R",useModel:false)
        for i in 0..<4 {
            precondition((swipe.item.steps[i] == purple.item.steps[i]) == (i != 1))
        }
        let book=try await access.create("Make it a mystery book",prior:swipe.plan,sound:"R",useModel:false)
        precondition(book.item.kind=="book" && book.item.fork?.alternate.count==2)
        let paint=try await access.create("Make it a coloring game",prior:book.plan,sound:"R",useModel:false)
        precondition(paint.item.steps.allSatisfy { $0.script?.contains("paint ")==true })
        for input in ["A game about Ada and a robot","Give me a robot story for L","A fairy for /sh/","call me at 2085551234","Pikachu in a race","Make a game about a robot and his diagnosis"] {
            do {_ = try await access.create(input,prior:nil,sound:"R",useModel:false);fatalError("Bypassed private or sound controls")}
            catch {precondition(!error.localizedDescription.contains("Ada"))}
        }
        let encoded=try StudioPortable.encode(paint.item,privateLabel:"Ada")
        precondition(!String(decoding:encoded,as:UTF8.self).contains("My kid"))
        let port=try StudioPortable.check(encoded,replyTo:nil,privateLabel:"Ada")
        precondition(port.steps==paint.item.steps)
        var stack=StudioImagineHistory()
        for step in [first,purple,swipe,book,paint] {stack.commit(step)}
        stack.undo();precondition(stack.current?.item==book.item)
        stack.redo();precondition(stack.current?.item==paint.item)
        stack.undo();stack.commit(first);precondition(!stack.canRedo)
        for _ in 0..<12 {stack.commit(first)}
        precondition(stack.versions.count<=8)
        stack.reset();precondition(stack.current==nil && !stack.canRedo)
        print("PASS native conversation, four moves, targeted edits, book and coloring, privacy, sound gates, history, private export")
    }
}
