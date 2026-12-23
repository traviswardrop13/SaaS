#if DEBUG || SONA_STUDIO
import SwiftUI

/// NativeSayPlayRound owns every gate, including repeats and the speech
/// receipt. A puzzle is mounted only after that gate grants a move.
@MainActor struct StudioPlayBoard: View {
    let activity: StudioActivity
    let access: NativeReadingAccess
    let selection: NativeSpeechGameSelection
    @Binding var paints: StudioPaints
    let persist: @MainActor () -> Void
    let capture: (Int, StudioOriginal.State?) -> Void
    let onExit: @MainActor () -> Void
    @Environment(\.speechGameProgress) private var progress

    var body: some View {
        if let progress, progress.isMoveActive, let i = progress.wordIndex,
           activity.steps.indices.contains(i), access.isCurrent() {
            let simple = progress.isSimple || (activity.hasJourney && activity.worldDesign.difficulty == "easy")
            let volume: Float = selection.voiceOn ? selection.volume : 0
            if !["find", "match", "sequence"].contains(activity.route[i]) {
                StudioWorldTurn(activity: activity, index: i, simple: progress.isSimple, volume: volume,
                                fxVolume: selection.soundOn == true ? selection.volume : 0,
                                paints: $paints, onExit: {
                    if activity.route[i] == "color" { persist() }
                    onExit()
                }, onAdvance: {
                    guard access.isCurrent() else { return }
                    if activity.route[i] == "color" { persist() }
                    progress.advance()
                })
                .environment(\.studioScriptFinish, { capture(i, $0) })
                .id(i)
            } else {
                StudioTreasureTurn(activity: activity, index: i, simple: simple,
                                   volume: volume, onExit: onExit) {
                    if access.isCurrent() { progress.advance() }
                }.id(i)
            }
        }
    }
}

@MainActor struct StudioTreasureTurn: View {
    let activity: StudioActivity
    let index: Int
    let volume: Float
    let onExit: @MainActor () -> Void
    let onAdvance: @MainActor () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var voice = StudioPlayVoice()
    @State private var puzzle: StudioPlayPuzzle
    @State private var showing: Int?
    @State private var guiding: Bool
    @State private var guidePass = 0
    @State private var showHint = false

    init(activity: StudioActivity, index: Int, simple: Bool, volume: Float,
         onExit: @escaping @MainActor () -> Void, onAdvance: @escaping @MainActor () -> Void) {
        self.activity = activity
        self.index = index
        self.volume = volume
        self.onExit = onExit
        self.onAdvance = onAdvance
        _puzzle = State(initialValue: StudioPlayPuzzle(play: activity.route[index],
            item: activity.steps[index].item, items: activity.steps.map(\.item),
            index: index, simple: simple))
        _guiding = State(initialValue: activity.route[index] == "sequence")
    }

    private var step: StudioStep { activity.steps[index] }
    private var isPattern: Bool { puzzle.play == "sequence" }
    private var isMatching: Bool { puzzle.play == "match" }
    private var staticExample: Bool { reduceMotion || voiceOver || showHint }
    private var instruction: String {
        if isMatching { return puzzle.mismatch ? "Try another pair." : "Find the matching pairs." }
        if isPattern { return guiding ? "Watch the pattern." : "Tap in the same order." }
        return "Find the treasure  " + step.item
    }

    var body: some View {
        GeometryReader { box in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 13) {
                        StudioPlayHeader(activity: activity, index: index + (puzzle.solved ? 1 : 0)) {
                            voice.stop()
                            onExit()
                        }
                        StudioPlayScene(activity: activity, index: index, celebrating: puzzle.solved)
                            .frame(height: min(240, max(116, box.size.height * 0.24)))
                        HStack(spacing: 8) {
                            Text(step.text)
                                .font(.system(.body, design: .rounded).weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.center)
                            if volume > 0 && !puzzle.solved {
                                Button {
                                    if voice.speaking { voice.stop() }
                                    else { guidePass += 1 }
                                } label: {
                                    Image(systemName: voice.speaking ? "stop.fill" : "speaker.wave.2.fill")
                                        .frame(width: 44, height: 44).background(.white, in: Circle())
                                }
                                .accessibilityLabel(voice.speaking ? "Stop narration" : "Read aloud")
                            }
                        }
                        if puzzle.solved {
                            reward.id("reward")
                        } else {
                            Text(instruction).font(.system(.title3, design: .rounded).weight(.heavy))
                                .multilineTextAlignment(.center)
                                .accessibilityAddTraits(.isHeader)
                            if isPattern { pattern }
                            tiles
                            assistance
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .frame(maxWidth: 610).frame(maxWidth: .infinity)
                }
                .onChange(of: puzzle.solved) { solved in
                    if solved { proxy.scrollTo("reward", anchor: .bottom) }
                }
            }
        }
        .buttonStyle(SonaPressStyle())
        .task(id: guidePass) { await demonstrate() }
        .task(id: puzzle.mismatch && !voiceOver) {
            guard puzzle.mismatch, !voiceOver else { return }
            try? await Task.sleep(nanoseconds: 1_050_000_000)
            if !Task.isCancelled { puzzle.clearMismatch() }
        }
        .nativeReminderAudioOwner(voice) { $0.stop() }
        .onDisappear { voice.stop() }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                voice.stop()
                if guiding { showHint = true; showing = nil; guiding = false }
            }
        }
    }

    private var reward: some View {
        VStack(spacing: 18) {
            Label("You found \(step.item)!", systemImage: "star.fill")
                .font(.system(.title, design: .rounded).weight(.heavy))
                .foregroundStyle(SonaPalette.teal)
                .accessibilityAddTraits(.isHeader)
            Button {
                voice.stop()
                onAdvance()
            } label: {
                Label(activity.hasJourney ? "Next stop" :
                      (index + 1 == activity.steps.count ? "Open the chest" : "Next treasure"),
                      systemImage: "arrow.right").studioPrimary()
            }
            .accessibilityIdentifier("studio-next-treasure")
        }
        .padding(.vertical, 14)
        .transition(reduceMotion ? .identity : .scale(scale: 0.94).combined(with: .opacity))
    }

    private var pattern: some View {
        HStack(spacing: 7) {
            ForEach(puzzle.order.indices, id: \.self) { i in
                let visible = staticExample || i < puzzle.cursor || showing == puzzle.order[i]
                Text(visible ? puzzle.cards[puzzle.order[i]] : "·")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .frame(width: 46, height: 46)
                    .background(i < puzzle.cursor ? SonaPalette.mint : Color.white, in: Circle())
                    .accessibilityLabel(visible ? "Step \(i + 1), \(puzzle.cards[puzzle.order[i]])" : "Step \(i + 1)")
            }
        }.accessibilityElement(children: .combine)
    }

    private var tiles: some View {
        let columns = puzzle.cards.count == 4 ? 2 : 3
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), spacing: 12) {
            ForEach(puzzle.cards.indices, id: \.self) { slot in
                tile(slot)
            }
        }
        .frame(maxWidth: columns == 2 ? 310 : 445)
    }

    private func tile(_ slot: Int) -> some View {
        let matched = puzzle.matched.contains(slot)
        let revealed = !isMatching || showHint || matched || puzzle.opened.contains(slot)
        let highlighted = showing == slot || (showHint && !isPattern && !isMatching && puzzle.cards[slot] == step.item)
        let outline = puzzle.missed == slot ? SonaPalette.lavender : SonaPalette.yellow
        let fill = matched ? SonaPalette.mint : (highlighted ? SonaPalette.yellow : (revealed ? Color.white : SonaPalette.teal))
        return Button {
            guard scenePhase == .active else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.74)) {
                puzzle.tap(slot)
                if isPattern && puzzle.missed != nil { showHint = true }
            }
            if puzzle.solved { voice.stop() }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 20).fill(fill)
                    .shadow(color: SonaPalette.ink.opacity(0.14), radius: 0, y: 4)
                if revealed {
                    Text(puzzle.cards[slot]).font(.system(size: 38))
                } else {
                    Image(systemName: "sparkles").font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                }
                if matched {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(SonaPalette.teal)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(6)
                }
            }
            .frame(height: puzzle.cards.count > 6 ? 65 : 76)
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(
                highlighted || puzzle.missed == slot ? outline : Color.clear, lineWidth: 4))
            .scaleEffect(!reduceMotion && highlighted ? 1.045 : 1)
        }
        .accessibilityLabel(revealed ? puzzle.cards[slot] : "Hidden card \(slot + 1)")
        .accessibilityValue(matched ? "Matched" : "")
        .accessibilityIdentifier("studio-puzzle-\(slot)")
        .disabled(guiding || puzzle.mismatch || matched || puzzle.opened.contains(slot))
    }

    @ViewBuilder private var assistance: some View {
        if isMatching && puzzle.mismatch && voiceOver {
            Button("Turn cards back") { puzzle.clearMismatch() }.frame(minHeight: 48)
        } else if !guiding {
            HStack(spacing: 18) {
                if isPattern && !reduceMotion && !voiceOver {
                    Button { showHint = false; guiding = true; guidePass += 1 } label: {
                        Label("Watch again", systemImage: "arrow.clockwise").frame(minHeight: 48)
                    }
                }
                if !isPattern || (!reduceMotion && !voiceOver) {
                    Button { showHint.toggle() } label: {
                        Text(showHint ? "Hide hint" : "Show hint").frame(minHeight: 48)
                    }
                }
            }
            .font(.system(.body, design: .rounded).weight(.bold))
            .foregroundStyle(SonaPalette.teal)
        }
    }

    /// A timed demonstration can change only the example. It never supplies
    /// the child's answer, moves to another word or increments practice.
    private func demonstrate() async {
        if (guidePass == 0 || !guiding) && !puzzle.solved {
            await voice.read(step.text, volume: volume)
        }
        guard guiding, !Task.isCancelled else { return }
        if !staticExample {
            for slot in puzzle.order {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard guiding, !Task.isCancelled else { return }
                showing = slot
                try? await Task.sleep(nanoseconds: 800_000_000)
                guard guiding, !Task.isCancelled else { return }
                showing = nil
            }
        }
        guiding = false
    }
}
#endif
