#!/usr/bin/env python3
"""Exercise the real Studio editor's writer buttons and delivery gates without SwiftUI."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
src = root / "SonaNativePreview/Sources"
editor = (src / "StudioOriginalEditor.swift").read_text()

def between(a, b):
    start = editor.index(a)
    return editor[start:editor.index(b, start)]

probe = r'''
import Foundation
enum StudioJourneyLocalWriter {
    static var available = false
    static func supports(_ brief: StudioOriginalBrief) -> Bool {
        brief.previous == nil ? brief.length == 4 : brief.pageIndex != nil
    }
    static func make(_ brief: StudioOriginalBrief, privateLabel:String) async throws -> StudioActivity {
        throw StudioFailure.unavailable
    }
}
@MainActor final class Host {
    final class Access {
        var unlocked = true
        var transaction:String? = nil
        var onlineReady = false
        var checkingWriter = false
        func confirm(_ value:String) async throws { guard value == transaction else { throw StudioFailure.subscription } }
        func refresh() async {}
    }
    struct Catalog { func isCurrent() -> Bool { true } }
    final class Family { var context: Family? { self }; var owner = 1 }
    let family = Family()
    var journeyOwner: (library:Family, owner:Int)? { (family,1) }
    let project = StudioOriginalDocument()
    var defaultSound = "R", choices = ["R"], privateLabel = "SampleChild"
    var catalogSession: Catalog?
    let purchase = Access()
    var approval: Int? = nil, typing = false, sending = false, onDevice = false
    var saved = [StudioActivity]()
    var focus = StudioFocus(sound:"R",position:"i",assignedWords:[])
    let dictation = (busy:false, running:false)
    var checked = 0
    var sent = [StudioOriginalBrief]()
    func checkSound(_ word:String) async throws -> Bool { checked += 1; return word == "R" }
    func create(_ brief: StudioOriginalBrief,_ proof:String) async throws -> StudioOriginalBuild {
        guard purchase.onlineReady, proof == "test" else { fatalError("A local action sent a request") }
        sent.append(brief)
        let access = StudioImagineAccess(sounds:["R"], books:["R"], profileLabel:privateLabel)
        let built = try await access.build(brief, prior:nil)
        return StudioOriginalBuild(activity:built.item,usage:StudioOriginalUsage(inputTokens:10,outputTokens:10,estimatedMicros:1))
    }
''' + between('private enum Writer', '    #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)\n    private func imagine') + between('private var primaryWriter:', 'private var primaryTitle:') + between('private func localAction(', '\n}\n\n/// An explicit last look').replace('project.run {','project.run { [self] in').replace('return { theme in','return { [self] theme in').replace('return {\n','return { [self] in\n') + r'''
    static func checkVariety() async throws {
        let protected = Host()
        protected.privateLabel = "Rabbit"
        let sample = StudioOriginalBrief(kind:"book",sound:"R",length:4,idea:"A little dinosaur finds a map.")
        guard !StudioOriginal.words(protected.localBrief(sample)).contains("rabbit") else {
            print("FAIL reviewer selected a practice word matching the child's name"); exit(1)
        }
        var words = Set<String>()
        var history = [StudioActivity]()
        let builder = StudioImagineAccess(sounds:["R"], books:["R"], profileLabel:"SampleChild")
        for i in 0..<5 {
            let host = Host() // A new editor session, same profile's saved activities.
            host.saved = history
            host.project.kind = i.isMultiple(of:2) ? "game" : "book"
            host.project.idea = i.isMultiple(of:2) ? "A dinosaur race with swipe puzzles." : "A book about a puppy who solves a forest mystery."
            let request = try host.project.proposal(defaultSound:"R", choices:["R"], privateLabel:host.privateLabel)
            host.builderAction(request)!(nil)
            while host.project.busy { try await Task.sleep(nanoseconds:1_000_000) }
            guard let draft=host.project.current, draft.isValid, !host.project.reviewed else {
                print("FAIL no valid draft",host.project.error ?? ""); exit(1)
            }
            guard builder.checkedPlan(host.project.versions.last?.offlinePlan, for:draft) != nil else {
                print("FAIL could not reopen rotated draft"); exit(1)
            }
            let terms=draft.steps.map(\.word)
            if i == 1 || i == 2 {
                let remote = Host()
                remote.saved = history
                remote.project.kind = request.kind
                remote.project.idea = request.idea
                remote.purchase.onlineReady = true
                remote.purchase.transaction = "test"
                let reviewed = remote.localBrief(request)
                precondition(remote.primaryWriter == .review && reviewed.localSet != 0)
                remote.send(request, using:.online)
                precondition(remote.sent.isEmpty && !remote.project.busy)
                remote.send(request, using:.online, reviewed:request)
                precondition(remote.sent.isEmpty && !remote.project.busy)
                remote.send(request, using:.online, reviewed:reviewed)
                while remote.project.busy { try await Task.sleep(nanoseconds:1_000_000) }
                guard remote.sent == [reviewed],
                      remote.project.current?.steps.map(\.word) == terms,
                      remote.project.versions.last?.source == .server
                else { print("FAIL hosted writer did not receive reviewed words"); exit(1) }
            }
            if i == 1 {
                let original = StudioCatalog.shared.words["R"]!.map(\.word)
                host.focus = StudioFocus(sound:"R",position:"i",assignedWords:original)
                precondition(!host.compatible, "A new list must block editing or saving an ineligible book")
                let request = StudioOriginalBrief(kind:"book", sound:"R", length:4, idea:"A forest mystery.")
                let selected = StudioOriginal.words(host.localBrief(request))
                precondition(!selected.isEmpty && Set(selected).isSubset(of:Set(original)))
            }
            if let last=history.first, Set(last.steps.map(\.word)) == Set(terms) {
                print("FAIL consecutive drafts repeated", terms); exit(1)
            }
            words.formUnion(terms)
            history.insert(draft, at:0)
        }
        guard words.count >= 10 else { print("FAIL five R drafts had",words.count,"distinct words");exit(1) }
        print("PASS five R creations used",words.count,"different words")
    }
    func check(_ format: String) async throws {
        project.kind = format
        project.idea = "A dinosaur and robot race through space."
        let request = try project.proposal(defaultSound:defaultSound,choices:choices,privateLabel:privateLabel)
        guard paid, canReview, let build = builderAction(request) else {
            print("FAIL no local writer from the main Create button",format)
            exit(1)
        }
        precondition(localAction(request) == nil && primaryWriter == .builder)
        // A late readiness response must never turn a review tap into
        // an immediate local build or silently spend the family's allowance.
        purchase.checkingWriter = true
        guard primaryWriter == .review && builderAction(request) != nil else {
            print("FAIL the main button skipped review while checking the writer")
            exit(1)
        }
        purchase.checkingWriter = false
        purchase.onlineReady = true
        precondition(primaryWriter == .review)
        StudioJourneyLocalWriter.available = true
        guard primaryWriter == .review, localAction(request) != nil,
              builderAction(request) != nil, sent.isEmpty else {
            print("FAIL online writing is hidden behind the Apple-only action")
            exit(1)
        }
        StudioJourneyLocalWriter.available = false
        purchase.onlineReady = false
        StudioJourneyLocalWriter.available = true
        precondition(localAction(request) != nil && primaryWriter == .apple)
        StudioJourneyLocalWriter.available = false
        purchase.unlocked = false
        build(nil)
        precondition(project.current == nil && !project.busy)
        purchase.unlocked = true
        project.idea = "Different prompt"
        build(nil)
        precondition(project.current == nil && !project.busy)
        project.idea = request.idea
        project.error = nil
        build(nil)
        while project.busy { try await Task.sleep(nanoseconds:1_000_000) }
        guard let result = project.current else { print("No result",project.error ?? "");exit(1) }
        precondition(result.kind == format && result.isValid && !project.reviewed)
        precondition(result.sound == "R" && checked == (format == "game" ? 1 : 0))
        precondition(project.pages.count == (format == "game" ? 4 : 6))
        if format == "book" {
            for index in [0, 5] {
                var copy = StudioOriginal.manuscript(result)!
                let word = project.pages[index].word
                copy.pages[index].text = "Find the " + word + "'s hat."
                if let invalid = StudioOriginal.compile(request,copy) {
                    do {
                        try StudioOriginalDocument().accept(invalid, for:request,privateLabel:privateLabel)
                        print("FAIL the reader cannot highlight this target",index)
                        exit(1)
                    } catch StudioOriginalFailure.response {}
                }
                copy.pages[index].text = "Find the '" + word.capitalized + "'!"
                let valid = StudioOriginal.compile(request,copy)!
                try StudioOriginalDocument().accept(valid, for:request,privateLabel:privateLabel)
            }
        }
        project.idea = format == "game" ? "Make round two a swipe." : "Move the story to a castle."
        let change = try project.proposal(defaultSound: defaultSound, choices:choices, privateLabel: privateLabel)
        guard let revise = builderAction(change) else { fatalError("No revision path") }
        revise(nil)
        while project.busy { try await Task.sleep(nanoseconds:1_000_000) }
        precondition(project.versions.count == 2 && !project.reviewed)
        precondition(project.current?.id != result.id && project.current?.kind == format)
        precondition(project.versions.last?.offlinePlan != nil)
        project.revisionIndex = 1
        precondition(!canReview)
        StudioJourneyLocalWriter.available = true
        precondition(canReview)
        StudioJourneyLocalWriter.available = false
        project.clear()
        project.length = 6
        precondition(!canReview)
        purchase.onlineReady = true
        precondition(canReview)
    }
}
@main enum Main {
    @MainActor static func main() async throws {
        try await Host.checkVariety()
        for kind in ["game","book"] { try await Host().check(kind) }
        print("PASS primary editor creates and revises both formats offline, checks Premium, prompt identity and writer availability")
    }
}
'''
with tempfile.TemporaryDirectory() as temp:
    tmp = Path(temp)
    (tmp/"Host.swift").write_text(probe)
    (tmp/"Content").symlink_to(src.parent / "Content")
    modules = ["StudioModels","StudioLibrary","StudioPortable","StudioImagine","StudioImagineModel","StudioOriginalEditorModel"]
    for flags in [["-DDEBUG"], ["-DSONA_STUDIO","-DSONA_STUDIO_SALES","-DSONA_STUDIO_JOURNEYS"]]:
        subprocess.run(["swiftc","-swift-version","5",*flags,"-module-cache-path",tmp/"cache",
                        *[src/(name+".swift") for name in modules],tmp/"Host.swift","-o",tmp/"run"],check=True)
        subprocess.run([tmp/"run"],check=True,timeout=60)
