#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI
import AVFoundation

/// Speech is opt-in for each page. A stale delegate callback cannot move the
/// highlight into another sentence, turn a page or complete an activity.
struct JourneyReaderCue {
    let text: String
    let target: String

    func caption(highlight: NSRange?) -> AttributedString {
        var value = AttributedString(text)
        let accented = Color(red:0.02,green:0.35,blue:0.36)
        var offset = text.startIndex
        while offset < text.endIndex,
              let hit = text.range(of:target,options:.caseInsensitive,range:offset..<text.endIndex),
              !hit.isEmpty {
            let whole = (hit.lowerBound == text.startIndex || !text[text.index(before:hit.lowerBound)].isLetter)
                && (hit.upperBound == text.endIndex || !text[hit.upperBound].isLetter)
            if whole, let r = Range(hit,in:value) {
                value[r].foregroundColor = accented
                value[r].underlineStyle = .single
            }
            offset = hit.upperBound
        }
        if let highlight, let r = validated(highlight), let hit = Range(r,in:value) {
            value[hit].foregroundColor = Color(red:0.12,green:0.16,blue:0.25)
            value[hit].backgroundColor = Color(red:1,green:0.84,blue:0.35)
        }
        return value
    }

    func validated(_ r: NSRange) -> Range<String.Index>? {
        guard r.length>0, r.location>=0, r.location<text.utf16.count,
              r.length<=text.utf16.count-r.location else { return nil }
        return Range(r,in:text)
    }
}

@MainActor final class JourneyReaderVoice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    enum Phase { case quiet, speaking, paused }
    enum Pace: String, CaseIterable {
        case slow = "Slow", natural = "Natural", brisk = "Brisk"
        var rate: Float {
            switch self {case .slow:return 0.39; case .natural:return 0.46; case .brisk:return 0.53}
        }
    }

    @Published private(set) var phase = Phase.quiet
    @Published private(set) var range: NSRange?
    @Published private(set) var issue: String?
    @Published var pace = Pace.natural
    private var player: AVSpeechSynthesizer?
    @Published var speakerID = ""
    private var waitForStart: Task<Void,Never>?

    var label: String {
        switch phase {
        case .quiet: return "Read aloud"
        case .speaking: return "Pause"
        case .paused: return "Resume"
        }
    }

    // Apple also lists sound effects and novelty voices as English
    // narrators. Prefer the best installed natural English voice.
    private(set) lazy var voices = AVSpeechSynthesisVoice.speechVoices().filter { v in
        v.language.hasPrefix("en-") && (v.identifier.hasPrefix("com.apple.voice.")
            || v.identifier.hasPrefix("com.apple.ttsbundle.")
            || v.identifier=="com.apple.speech.synthesis.voice.Alex")
    }.sorted { lhs,rhs in
        if (lhs.language=="en-US") != (rhs.language=="en-US") { return lhs.language=="en-US" }
        if lhs.quality != rhs.quality { return lhs.quality.rawValue > rhs.quality.rawValue }
        if (lhs.name=="Samantha") != (rhs.name=="Samantha") {return lhs.name=="Samantha"}
        return lhs.name < rhs.name
    }

    var selected: AVSpeechSynthesisVoice? {
        voices.first {$0.identifier==speakerID} ?? voices.first
    }

    func toggle(_ line: String) {
        switch phase {
        case .speaking:
            if player?.pauseSpeaking(at:.immediate) == true {phase = .paused}
            else {stop()}
        case .paused:
            if player?.continueSpeaking() == true {phase = .speaking}
            else {stop()}
        case .quiet:
            guard !line.isEmpty else {return}
            guard let voice = selected else {
                issue = "An English voice isn’t available on this device. You can still turn the pages."
                return
            }
            let narrator = AVSpeechSynthesizer()
            narrator.delegate = self
            let speech = AVSpeechUtterance(string:line)
            speech.voice = voice
            speech.rate = pace.rate
            player = narrator
            issue = nil
            range = nil
            phase = .speaking
            waitForStart = Task { @MainActor [weak self, weak narrator] in
                do {try await Task.sleep(nanoseconds:8_000_000_000)} catch {return}
                guard let self,let narrator,self.player === narrator,self.phase == .speaking else {return}
                self.stop()
                self.issue = "The narrator couldn’t start. Try another voice or read together."
            }
            narrator.speak(speech)
        }
    }

    func stop() {
        waitForStart?.cancel()
        waitForStart=nil
        let narrator=player
        player=nil
        narrator?.delegate=nil
        narrator?.stopSpeaking(at:.immediate)
        phase = .quiet
        range = nil
        issue = nil
    }

    private func update(_ narrator:AVSpeechSynthesizer,highlight:NSRange?=nil,end:Bool=false) {
        guard player === narrator else {return}
        waitForStart?.cancel()
        waitForStart=nil
        if end {
            narrator.delegate=nil
            player=nil
            range=nil
            phase = .quiet
        } else if let highlight,phase == .speaking { range=highlight }
    }

    nonisolated func speechSynthesizer(_ synthesizer:AVSpeechSynthesizer,didStart utterance:AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.update(synthesizer) }
    }
    nonisolated func speechSynthesizer(_ synthesizer:AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange:NSRange, utterance:AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.update(synthesizer,highlight:characterRange) }
    }
    nonisolated func speechSynthesizer(_ synthesizer:AVSpeechSynthesizer, didFinish utterance:AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.update(synthesizer,end:true) }
    }
    nonisolated func speechSynthesizer(_ synthesizer:AVSpeechSynthesizer, didCancel utterance:AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.update(synthesizer,end:true) }
    }
}
#endif
