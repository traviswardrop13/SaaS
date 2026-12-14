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

    @MainActor static func main() async throws {
        checkEntitlement()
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
        print("PASS Release creator conditions, separate entitlement, expiration, games, branching books, revisions, review and free assignment requests")
    }
}
