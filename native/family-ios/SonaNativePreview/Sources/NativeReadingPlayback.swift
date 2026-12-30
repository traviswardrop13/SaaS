import SwiftUI
import SonaSpeechCore

struct NativeReadingPageInput: Equatable {
    let title, sound, caption: String
    let word: String?
    var captions: [String] = []
    var position: String?
}

struct NativeReadingSelection: Decodable {
    let word: String?
    let sound, position, voiceID: String
    let sayings: Int
    let voiceOn: Bool
    let volume: Float
    let promptPieces, captionPieces: [NativeSpeechEmphasis]
}

struct NativeSpeechEmphasis: Decodable {
    let text: String
    let marked: Bool
    let key: Bool?

    static func formatted(_ pieces: [Self], fallback: String) -> AttributedString {
        guard !pieces.isEmpty else { return AttributedString(fallback) }
        return pieces.reduce(into: AttributedString()) { result, piece in
            var run = AttributedString(piece.text)
            if piece.key == true || piece.marked { run.inlinePresentationIntent = .stronglyEmphasized }
            if piece.marked { run.foregroundColor = Color(red: 0.64, green: 0.25, blue: 0.03) }
            result += run
        }
    }
}

struct NativeReadingAccess {
    let selection: @MainActor (NativeReadingPageInput) async throws -> NativeReadingSelection
    let isCurrent: @MainActor () -> Bool
    let consent: @MainActor () -> ReadingSpeechConsent
    let rememberPermission: @MainActor () -> Void
    let credit: @MainActor (GameSayingCredit) async throws -> Void
}

/// The narrator owns speaker output only. The reader mounts the separate
/// microphone view after the caption's output has finished.
@MainActor final class NativeReadingPlayback: ObservableObject {
    enum Mode { case book, talkingStory }
    @Published private(set) var moment: ReadingSpeechMomentPlan?
    @Published private(set) var captionPieces: [NativeSpeechEmphasis] = []
    @Published private(set) var needsResume = false
    @Published private(set) var canReplayCaption = false
    @Published private(set) var promptPieces: [NativeSpeechEmphasis] = []
    let acousticCarry = ReadingSpeechAcousticCarry()
    private let driver = ApplePracticeAudioDriver()
    let narration = GameSpeechNarration()
    private var generation = UUID()
    private var preparing = false
    @Published private(set) var narrating = false

    init() {
        driver.setInterruptionHandler { [weak self] in self?.pauseNarration() }
    }

    /// Warm only the opening line of a bundled story. Looking at a cover
    /// must never start output, ask permission or open a listening turn.
    func prepareCover(_ first: NativeReadingPageInput, using access: NativeReadingAccess) async {
        let current = generation
        guard !first.caption.isEmpty, access.isCurrent(), !Task.isCancelled,
              let selection = try? await access.selection(first),
              current == generation, access.isCurrent(), !Task.isCancelled,
              selection.voiceOn, selection.volume > 0 else { return }
        narration.preload(first.caption, voice: selection.voiceID)
    }

    func prepare(_ page: NativeReadingPageInput, using access: NativeReadingAccess,
                 mode: Mode, readOnly: Bool, nextCaption: String? = nil) async {
        stop()
        let current = generation
        preparing = true
        defer { if generation == current { preparing = false } }
        guard let selection = try? await access.selection(page), current == generation, access.isCurrent(), !Task.isCancelled else { return }
        captionPieces = selection.captionPieces
        promptPieces = selection.promptPieces
        canReplayCaption = selection.voiceOn && selection.volume > 0 && !page.caption.isEmpty
        let nextMoment = selection.word.flatMap { word -> ReadingSpeechMomentPlan? in
            guard !readOnly else { return nil }
            return ReadingSpeechMomentPlan(kind: mode == .book ? .book : .talkingStory,
                sound: selection.sound, word: word, position: selection.position, sayTimes: selection.sayings,
                consent: access.consent(), voiceID: selection.voiceID, volume: selection.volume,
                voiceOn: selection.voiceOn, replayCaption: page.caption)
        }
        if canReplayCaption {
            do {
                let prompt = try await narration.authoredPrompt(page.caption, voice: selection.voiceID, volume: selection.volume, timeout: 2.4)
                guard current == generation, access.isCurrent(), !Task.isCancelled else { return }
                if let nextMoment, nextMoment.isSupported {
                    narration.preload(nextMoment.ask(again: false), voice: selection.voiceID)
                }
                if let nextCaption { narration.preload(nextCaption, voice: selection.voiceID) }
                narrating = true
                try await driver.playPrompt(prompt)
            } catch is CancellationError {
                if current == generation && !Task.isCancelled { pauseNarration() }
                return
            } catch {
                // The printed page is available when the authored voice is offline.
            }
            if current == generation { narrating = false }
        }
        guard let nextMoment, current == generation, access.isCurrent(), !Task.isCancelled else { return }
        moment = nextMoment
    }

    func leaveReader() {
        narration.cancelPreloads()
        stop()
    }

    func stop(keepCaptionReplay: Bool = false) {
        generation = UUID()
        preparing = false
        narrating = false
        driver.stopPlayback()
        moment = nil
        needsResume = false
        guard !keepCaptionReplay else { return }
        captionPieces = []
        promptPieces = []
        canReplayCaption = false
    }

    func pauseNarration() {
        narration.cancelPreloads()
        guard preparing || narrating else { return }
        generation = UUID()
        preparing = false
        narrating = false
        driver.stopPlayback()
        needsResume = true
    }
}

struct ReadingEchoTurn: View {
    let speaking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Image(speaking ? "echo-talk" : "echo-welcome")
                .resizable().scaledToFit().frame(width: 48, height: 48)
                .accessibilityHidden(true)
            Text(speaking ? "Listen to Echo" : "Echo’s turn")
                .font(.system(.headline, design: .rounded).weight(.bold))
            if speaking {
                TimelineView(.animation(minimumInterval: 1.0/12, paused: reduceMotion)) { frame in
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { i in
                            let time = reduceMotion ? 0 : frame.date.timeIntervalSinceReferenceDate
                            let bar = abs(sin(Double(i) * 0.75 + time * 5))
                            Capsule().fill(SonaPalette.teal).frame(width: 4, height: 6 + 14 * CGFloat(bar))
                        }
                    }.frame(height: 24)
                }.accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 18).frame(minHeight: 52)
        .foregroundStyle(SonaPalette.ink)
        .background(.white, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}
