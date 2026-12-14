import Foundation

#if DEBUG || STUDIO_LIFECYCLE_FIXTURES || !SONA_STUDIO || !SONA_STUDIO_SALES || !SONA_STUDIO_JOURNEYS
#error("Ship the subscription-gated creator and journeys without review fixtures.")
#endif

@main enum StudioReleaseChecks {
    static func checkEntitlement() {
        let now = Date()
        func proof(_ product: String = "com.speaksona.app.studio.monthly", group: String? = "22245134",
                   monthly: Bool = true, revoked: Bool = false, upgraded: Bool = false,
                   ttl: TimeInterval = 60, signed: String = "test") -> StudioCreatorProof? {
            StudioCreatorProof(product: product, group: group, autoRenewable: monthly,
                revoked: revoked, upgraded: upgraded, expiry: now.addingTimeInterval(ttl), signed: signed, now: now)
        }
        precondition(proof("full") == nil && proof("com.speaksona.app.monthly") == nil)
        precondition(proof(group: nil) == nil && proof(group: "other") == nil)
        precondition(proof(monthly: false) == nil && proof(revoked: true) == nil)
        precondition(proof(upgraded: true) == nil && proof(ttl: 0) == nil && proof(signed: "") == nil)
        precondition(proof()?.transaction(at: now) == "test")
        precondition(proof()?.transaction(at: now.addingTimeInterval(60)) == nil)
    }

    @MainActor static func checkPersonalization(_ item: StudioActivity) throws {
        let doc = StudioOriginalDocument()
        let focus = StudioFocus(sound: "R", position: "i", assignedWords: [],
            assignment: .init(id: "Homework", start: "2026-12-08", due: "2026-12-14"))
        func start(_ shelf: [StudioActivity], _ plan: StudioFocus, paid: Bool = true,
                   day: String = "2026-12-08", sounds: [String] = ["R"]) -> Bool {
            doc.personalize(item, shared: shelf, focus: plan, choices: sounds, today: day, canCreate: paid)
        }
        if item.isOriginal {
            doc.open(item)
            doc.approve(0)
            doc.revisionIndex = 0
        }
        doc.idea = "Keep this unsaved draft"
        let before = doc.tokenForReset
        let shelf = [item]
        precondition(!start(shelf, focus, paid: false))
        precondition(!start([], focus))
        precondition(!start(shelf, focus, day: "2026-12-07") && !start(shelf, focus, day: "2026-12-15"))
        precondition(!start(shelf, focus, sounds: ["S"]))
        precondition(!start(shelf, StudioFocus(sound: "S", position: "i", assignedWords: [])))
        if item.kind == "book" {
            precondition(!start(shelf, StudioFocus(sound: "R", position: "f", assignedWords: [])))
            let restricted = StudioFocus(sound: "R", position: "i", assignedWords: item.steps.map(\.word))
            if !restricted.allowsCreation(kind: "book", sound: "R") {
                precondition(restricted.shows(item) && !start(shelf, restricted))
            }
        }

        // A new version with the same ID is a different loan.
        var copy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as! [String: Any]
        copy["title"] = "Borrowed balloons"
        let replacement = try JSONDecoder().decode(StudioActivity.self, from: JSONSerialization.data(withJSONObject: copy))
        precondition(replacement.isValid && !start([replacement], focus))
        precondition(doc.tokenForReset == before && doc.idea == "Keep this unsaved draft")
        if item.isOriginal { precondition(doc.current == item && doc.approved == [0] && doc.revisionIndex == 0) }

        precondition(start(shelf, focus, day: "2026-12-14"))
        precondition(doc.current == nil && doc.future.isEmpty && doc.approved.isEmpty && !doc.reviewed)
        let idea = doc.idea
        if item.kind == "book" {
            precondition(idea.contains("page two") && idea.contains("ending"))
        } else if item.isOriginal {
            for (rule, move) in [("on tap ", "taps"), ("on drop ", "dragging"), ("on swipe ", "swipes")] {
                if item.steps.contains(where: { $0.script?.contains(rule) == true }) {
                    precondition(idea.contains(move))
                }
            }
        } else {
            precondition(idea.contains("matching pairs"))
        }
        doc.idea += " Set it in a cloud bakery."
        let brief = try doc.proposal(defaultSound: "S", choices: ["S", "R"], privateLabel: "PrivateStudent")
        precondition(brief.kind == item.kind && brief.length == item.steps.count && brief.sound == "R")
        precondition(brief.previous == nil && brief.pageIndex == nil && brief.idea == doc.idea)
        let data = try StudioAPI.originalRequest(brief, transaction: "test").httpBody!
        let request = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let project = request["original"] as! [String: Any]
        precondition(Set(project.keys) == ["idea", "length", "sound", "kind"])
        let captions = [item.title, item.id, "Homework", "PrivateStudent"] +
            (item.steps + (item.fork?.alternate ?? [])).map(\.text)
        precondition(!captions.contains(where: { brief.idea.contains($0) }))
        precondition(start([replacement], focus) == false && doc.idea == brief.idea)
        precondition(doc.personalize(replacement, shared: [replacement], focus: focus, choices: ["R"],
                                    today: "2026-12-09", canCreate: true) && doc.idea == idea)
    }

    @MainActor static func main() async throws {
        checkEntitlement()
        try await checkCatalog()
        let access = StudioImagineAccess(sounds: ["R"], books: ["R"], profileLabel: "PrivateStudent")
        let doc = StudioOriginalDocument()
        func proposal() throws -> StudioOriginalBrief {
            try doc.proposal(defaultSound: "R", choices: ["R"], privateLabel: access.profileLabel)
        }
        for kind in ["game", "book"] {
            doc.clear()
            doc.kind = kind
            doc.idea = kind == "game" ? "Make a dinosaur race in space" : "Make a mystery book about a robot"
            let fresh = try proposal()
            precondition(fresh.previous == nil && fresh.kind == kind && StudioJourneyLocalWriter.supports(fresh))
            var longer = fresh
            longer.length = 6
            precondition(!StudioJourneyLocalWriter.supports(longer))
            let first = try await access.create(doc.idea, prior: nil, sound: "R", useModel: false)
            try checkPersonalization(first.item)
            let guided = StudioSamples.make(StudioBrief(kind: kind, sound: "R", interests: ["space"],
                tone: "adventure", length: 6, play: kind == "game" ? "match" : "find", revision: 0))
            precondition(guided.isValid && !guided.isOriginal)
            try checkPersonalization(guided)
            try doc.accept(first.item, for: fresh, privateLabel: access.profileLabel)
            precondition(doc.current?.kind == kind && !doc.reviewed)
            for i in doc.pages.indices { doc.approve(i) }
            precondition(doc.reviewed)
            doc.idea = "Change the whole project."
            let whole = try proposal()
            precondition(!StudioJourneyLocalWriter.supports(whole))
            doc.revisionIndex = kind == "game" ? 1 : doc.pages.count - 1
            doc.idea = "Add a little surprise."
            let revision = try proposal()
            precondition(StudioJourneyLocalWriter.supports(revision))
            let index = revision.pageIndex!
            var edited = revision.previous!
            edited.pages[index].text += " Surprise!"
            guard let changed = StudioOriginal.compile(revision, edited) else { fatalError("Revision invalid") }
            do {
                try doc.accept(first.item, for: revision, privateLabel: access.profileLabel)
                fatalError("Accepted an unchanged revision")
            } catch StudioOriginalFailure.response {}
            precondition(doc.current == first.item && doc.reviewed && doc.idea == revision.idea)
            try doc.accept(changed, for: revision, privateLabel: access.profileLabel,
                           usage: StudioOriginalUsage(inputTokens: 10, outputTokens: 100, estimatedMicros: 1))
            precondition(!doc.reviewed && doc.versions.count == 2 && doc.current == changed)
            doc.undo()
            precondition(doc.current == first.item)
            doc.redo()
            precondition(doc.current == changed)
            let body = try StudioAPI.originalRequest(revision, transaction: "test").httpBody!
            let fields = try JSONSerialization.jsonObject(with: body) as! [String: Any]
            precondition(Set(fields.keys) == ["original", "transaction"])
            precondition(!String(decoding: body, as: UTF8.self).contains(access.profileLabel))
            do {
                _ = try StudioAPI.originalRequest(revision, transaction: "")
                fatalError("A creator request must have a proof")
            } catch StudioFailure.subscription {}
        }
        let request = try StudioAPI.familyRequest(.init(ticket: "family", code: "practice"))
        let keys = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
        precondition(Set(keys.keys) == ["ticket", "code"])
        print("PASS Independent ideas from shared games and books, eligibility, stale shares and private content boundaries")
        print("PASS Release creator conditions, separate entitlement, expiration, games, branching books, revisions, review and free assignment requests")
    }
}
