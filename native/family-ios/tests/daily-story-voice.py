#!/usr/bin/env python3
"""Exercise the 12 Daily Adventure pages offline through the real Swift reader."""
from pathlib import Path
import subprocess
import sys
import tempfile

tests = Path(__file__).resolve().parent
project = Path(sys.argv[1]) if len(sys.argv) > 1 else tests.parent
app = project / "SonaNativePreview/Sources"
core = project / "modules/SonaSpeechCore/Sources/SonaSpeechCore"

# Reuse the same isolated URL protocol and audio hardware double as the book
# verifier. Neither the production narrator nor the word checker are stubbed.
audio = (tests / "GameVoiceChecks.swift").read_text().split("    func feed(_ selection:")[0] + "}\n"
types = (app / "NativeReadingPlayback.swift").read_text().split("/// The narrator owns")[0]
fixture = types + audio + r"""
enum NativeGame: String, CaseIterable {
    case glide, sprint, tiles, slice, rise, dino, other
    static var featured: [Self] { allCases.filter { $0 != .other } }
    var shippingID: String { self == .sprint ? "run" : rawValue }
}

@MainActor private final class Visit {
    let audio = Audio()
    let story = DailyStory(day: "2026-12-17", sound: "R", game: .glide)
    var current = true, consent = false, muted = false
    var permitCount = 0
    lazy var access = NativeReadingAccess(selection: { [unowned self] page in
        .init(word: page.word, sound: page.sound, position: "", voiceID: "voice",
              sayings: 2, voiceOn: !self.muted, volume: 0.6, promptPieces: [], captionPieces: [])
    }, isCurrent: { [unowned self] in self.current },
       consent: { [unowned self] in self.consent ? .allowed : .ask },
       rememberPermission: { [unowned self] in self.consent = true; self.permitCount += 1 },
       credit: { [unowned self] value in
           precondition(!self.audio.opened && self.current)
           try await self.audio.credit(value)
       })

    func makeVoice() -> DailyStoryVoice {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReaderTransport.self]
        let voice = GameSpeechNarration(session: URLSession(configuration: config))
        return DailyStoryVoice(story: story, access: access, voice: voice, driver: audio)
    }
}

@main @MainActor private struct DailyChecks {
    static func wait(_ label: String, _ condition: () -> Bool) async {
        let deadline = ProcessInfo.processInfo.systemUptime + 4
        while !condition() {
            precondition(ProcessInfo.processInfo.systemUptime < deadline, "Timed out at " + label)
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }
    static func ready(_ model: DailyStoryVoice, _ audio: Audio) async {
        await wait("microphone open") { audio.opened }
        // The standard reader carries a 200 ms quiet gap between sayings.
        audio.quiet()
        await wait("on-device word recognition") { model.phase == .listening }
    }

    static func main() async {
        let visit = Visit(), model = visit.makeVoice(), audio = visit.audio
        model.start(page: 0)
        await wait("primer") { model.phase == .primer }
        precondition(audio.requests == 0 && !audio.opened && audio.spoken == [visit.story.pages[0].text])
        audio.permission = false
        model.allowMicrophone()
        await wait("permission denied") { model.phase == .denied }
        precondition(!audio.opened && !visit.consent && audio.receipts.isEmpty)
        audio.permission = true
        audio.available = false
        model.retry()
        await wait("permission asked again") { model.phase == .primer }
        model.allowMicrophone()
        await wait("unavailable word check") { model.phase == .unavailable && !audio.opened }
        precondition(visit.consent && audio.receipts.isEmpty)
        audio.available = true
        model.retry()
        await ready(model, audio)
        audio.say("banana")
        await wait("wrong word") { model.phase == .retry && !audio.opened }
        model.retry()
        await ready(model, audio)
        let prior = audio.frame
        model.pause()
        await wait("paused") { model.phase == .paused && !audio.opened }
        model.resume()
        await ready(model, audio)
        let active = audio.frame
        audio.frame = prior
        audio.say(visit.story.pages[0].word)
        audio.frame = active
        precondition(audio.receipts.isEmpty && model.phase == .listening)
        audio.interrupt?()
        await wait("interruption") { model.phase == .paused && !audio.opened }
        model.resume()
        await ready(model, audio)
        let previousOpens = audio.opens
        model.replay()
        await wait("replay restart") { audio.opens == previousOpens + 1 }
        await ready(model, audio)
        precondition(audio.receipts.isEmpty)
        var extraDelay = 0.0
        for (index, page) in visit.story.pages.enumerated() {
            if index > 0 { model.start(page: index); await ready(model, audio) }
            let expected = [page.text, "Can you say... " + page.word + "."]
            precondition(Array(audio.spoken.suffix(2)) == expected, "Incorrect story narration or request")
            precondition(audio.receipts.count == index && model.phase == .listening)
            audio.failNextSave = index == 0
            audio.say(page.word)
            if index == 0 {
                await wait("pending save") { model.phase == .retry && model.needsToSave }
                precondition(audio.receipts.isEmpty && !audio.opened)
                model.retry()
            }
            await wait("persisted " + page.word) { audio.receipts.count == index + 1 }
            let saved = ProcessInfo.processInfo.systemUptime
            await wait("saved " + page.word) { model.phase == .accepted }
            extraDelay += ProcessInfo.processInfo.systemUptime - saved
            precondition(!audio.opened && audio.receipts.count == index + 1)
            let event = audio.receipts[index]
            precondition(event.sequence == 1 && event.word == page.word &&
                         event.sound == "R" && event.gameID == "talkingStory")
            if index == 7 {
                await model.close()
                precondition(!audio.opened && audio.interrupt == nil)
            }
        }
        await model.close()
        print("Total post-save wait for twelve pages", extraDelay, "s")
        precondition(extraDelay < 2, "Redundant reader delays after saving " + String(extraDelay))
        precondition(Set(audio.receipts.map(\.gateID)).count == 12 && audio.checks == 13)
        let count = audio.spoken.count
        visit.muted = true
        let muted = visit.makeVoice()
        muted.start(page: 0)
        await ready(muted, audio)
        precondition(audio.spoken.count == count)
        visit.current = false
        audio.say(visit.story.pages[0].word)
        await wait("profile change") { !audio.opened }
        await muted.close()
        precondition(audio.receipts.count == 12)
        print("PASS DailyStoryVoice 12 spoken prompts, 12 unique saved reps, game handoff after page 8, denial, wrong word, stale frames, interruption, replay, save retry, mute and profile isolation")
    }
}
"""

sources = ["DailyStoryVoice", "ReadingSpeechMomentController", "ReadingSpeechMomentPlan",
           "GameSpeechGatePlan", "GameSpeechNarration", "GuidedPracticePlan", "GuidedPracticeNarration",
           "PracticeDialogueCatalog", "NativePracticeOccurrence", "NativeFeedController", "NativeFeedSelection", "GameSpeechGateController", "DailyStory"]
with tempfile.TemporaryDirectory(prefix="sona-daily-story-voice-") as temp:
    root = Path(temp)
    script = root / "Checks.swift"
    script.write_text(fixture)
    resources = root / "Resources.swift"
    resources.write_text("import Foundation\nextension Bundle { static let module = Bundle.main }\n")
    (root / "PracticeSyllableTables.json").symlink_to(core / "Resources/PracticeSyllableTables.json")
    swift = ["swiftc", "-Xfrontend", "-disable-sandbox", "-module-cache-path", root / "modules", "-j", "3"]
    subprocess.run([*swift, "-emit-module", "-module-name", "SonaSpeechCore", "-emit-library", "-static",
                    "-emit-module-path", root / "SonaSpeechCore.swiftmodule",
                    *sorted(core.glob("*.swift")), resources, "-o", root / "libSonaSpeechCore.a"], check=True)
    binary = root / "test"
    subprocess.run([*swift, "-I", root, "-L", root, "-lSonaSpeechCore",
                    *(app / (name + ".swift") for name in sources), script, "-o", binary], check=True)
    subprocess.run([binary], check=True, timeout=80)
