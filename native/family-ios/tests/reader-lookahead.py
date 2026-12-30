#!/usr/bin/env python3
"""Run the real reader with a simulated audio driver. No microphone or network."""
from pathlib import Path
import tempfile, subprocess, sys
src = (Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]) / 'SonaNativePreview/Sources'
for name in ('BookShelfView','AdventureView'):
    view = (src / (name + '.swift')).read_text()
    assert 'Opening the page' not in view, name + ' covers the whole caption in a loading state'
    assert 'playback.prepareCover(' in view, name + ' does not warm the opening caption'
    assert 'nextCaption:' in view and 'voice: playback.narration' in view
    assert 'NativeArtworkLoader.shared.image(path: next.art)' in view or 'NativeArtworkLoader.shared.image(path: line.art' in view
reading = (src/'NativeReadingPlayback.swift').read_text().split('struct ReadingEchoTurn:')[0].replace('import SonaSpeechCore','')
plan = (src/'ReadingSpeechMomentPlan.swift').read_text().replace('import SonaSpeechCore','')
tests = r'''
struct GameSayingCredit {}
struct FixturePrompt { let text: String }
@MainActor final class GameSpeechNarration {
    var queued: [String] = []
    var cancelled = false
    func preload(_ text: String, voice: String) { queued.append(text) }
    func cancelPreloads() { cancelled = true }
    func authoredPrompt(_ text: String, voice: String, volume: Float, timeout: TimeInterval = 8) async throws -> FixturePrompt {
        precondition(timeout < 3)
        return FixturePrompt(text: text)
    }
}
@MainActor final class ApplePracticeAudioDriver {
    static var output: [String] = []
    static var hold = true
    func setInterruptionHandler(_ handler: @escaping () -> Void) {}
    func playPrompt(_ prompt: FixturePrompt) async throws {
        Self.output.append(prompt.text)
        while Self.hold { try await Task.sleep(nanoseconds: 1_000_000) }
    }
    func stopPlayback() {}
}
@main struct Check {
    @MainActor static func main() async {
        let playback = NativeReadingPlayback()
        let caption = NativeReadingPageInput(title:"Story",sound:"R",caption:"A rocket flies.", word:"rocket")
        var sound = true
        let owner = NativeReadingAccess(selection: { page in
            .init(word:page.word,sound:"R",position:"i",voiceID:"fixture",sayings:2,voiceOn:sound,
                volume:1,promptPieces:[],captionPieces:[])
        },isCurrent:{true},consent:{.allowed},rememberPermission:{},credit:{ _ in })
        let next = "The sun is bright."
        await playback.prepareCover(caption, using: owner)
        precondition(playback.moment == nil && !playback.narrating && ApplePracticeAudioDriver.output.isEmpty)
        precondition(playback.narration.queued == [caption.caption])
        playback.narration.queued = []
        let t = Task { @MainActor in
            await playback.prepare(caption,using:owner,mode:.book,readOnly:false,nextCaption:next)
        }
        for _ in 0..<200 where !playback.narrating { try? await Task.sleep(nanoseconds:1_000_000) }
        precondition(playback.narrating && playback.moment == nil)
        precondition(playback.narration.queued == ["Can you say... rocket.", next])
        precondition(ApplePracticeAudioDriver.output == [caption.caption])
        ApplePracticeAudioDriver.hold = false
        await t.value
        precondition(!playback.narrating && playback.moment?.sayTimes == 2)
        playback.stop()
        ApplePracticeAudioDriver.hold = true
        let interrupted = Task { @MainActor in
            await playback.prepare(caption,using:owner,mode:.talkingStory,readOnly:false,nextCaption:next)
        }
        for _ in 0..<200 where !playback.narrating { try? await Task.sleep(nanoseconds:1_000_000) }
        playback.pauseNarration()
        ApplePracticeAudioDriver.hold = false
        await interrupted.value
        precondition(playback.moment == nil && playback.needsResume && playback.narration.cancelled)
        playback.narration.queued = []
        await playback.prepare(caption,using:owner,mode:.talkingStory,readOnly:true,nextCaption:next)
        precondition(playback.moment == nil && playback.narration.queued == [next])
        sound = false
        playback.narration.queued = []
        await playback.prepareCover(caption, using: owner)
        precondition(playback.narration.queued.isEmpty)
        await playback.prepare(caption,using:owner,mode:.book,readOnly:false,nextCaption:next)
        precondition(playback.moment?.word == "rocket" && playback.narration.queued.isEmpty)
        playback.leaveReader()
        precondition(playback.moment == nil && !playback.narrating)
        print("Reader passed narration order, warm next page, interruption, read-only and voice-off checks")
    }
}
'''
with tempfile.TemporaryDirectory() as d:
    path = Path(d)
    swift = path/'Reader.swift'
    swift.write_text(reading+'\n'+plan+'\n'+tests)
    subprocess.run(['xcrun','swiftc','-parse-as-library','-Xfrontend','-disable-sandbox','-module-cache-path',d+'/cache',str(swift),'-o',d+'/reader'],check=True)
    subprocess.run([d+'/reader'],check=True)
