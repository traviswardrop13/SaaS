import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Each chapter starts on its first unread page. Only the voice controller's
/// durable acceptance can turn a page. Transitions just present that result.
@MainActor struct DailyStoryView: View {
    let story: DailyStory
    private let access: NativeReadingAccess
    private let onPageComplete: (Int) -> Void
    private let onGame, onFinish, onExit: () -> Void
    @StateObject private var voice: DailyStoryVoice
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var index: Int
    @State private var started = false
    @State private var accepted: Int?
    @State private var suspended = false
    @State private var turningChapter = false
    @State private var leaving = false
    private let color = NativeSetupArtworkStyle.color

    init(story: DailyStory, startIndex: Int, access: NativeReadingAccess,
         onPageComplete: @escaping (Int) -> Void, onGame: @escaping () -> Void,
         onFinish: @escaping () -> Void, onExit: @escaping () -> Void) {
        self.story = story
        self.access = access
        self.onPageComplete = onPageComplete
        self.onGame = onGame
        self.onFinish = onFinish
        self.onExit = onExit
        _index = State(initialValue: startIndex)
        _voice = StateObject(wrappedValue: DailyStoryVoice(story: story, access: access))
    }

    private var paused: Bool { suspended || voice.phase == .paused }
    private var atGame: Bool { index + 1 == DailyStory.gameBreak }
    private var atEnd: Bool { index + 1 == story.pages.count }
    private var pendingTurn: Int? {
        scene == .active && !paused && !leaving ? accepted : nil
    }
    private var transition: Animation? { reduced ? nil : .easeInOut(duration: 0.32) }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 640 || proxy.size.width < 360
            ZStack {
                color(0xfff8e9).ignoresSafeArea()
                if story.pages.indices.contains(index) {
                    Group {
                        if typeSize.isAccessibilitySize || proxy.size.height < 440 {
                            ScrollView {
                                leaf(compact: compact, minimumHeight: 280)
                                    .frame(minHeight: proxy.size.height)
                            }
                        } else {
                            leaf(compact: compact, minimumHeight: 110)
                        }
                    }
                    .accessibilityHidden(paused || turningChapter)
                    .allowsHitTesting(!paused && !turningChapter && !leaving)
                    if turningChapter {
                        interlude
                            .transition(reduced ? .opacity : .opacity.combined(with: .scale(scale: 1.06)))
                            .accessibilityHidden(paused)
                            .allowsHitTesting(!paused && !leaving)
                    }
                    if paused { pauseSheet }
                } else {
                    Button("Back to Home", action: exit).frame(minHeight: 48)
                }
            }
        }
        .preferredColorScheme(.light)
        .buttonStyle(.plain)
        .foregroundStyle(color(0x30233c))
        .accessibilityIdentifier("daily-story")
        .onAppear { begin() }
        .onChange(of: scene) { phase in
            if phase == .active { begin() }
            else if phase == .background || !voice.isRequestingPermission { pause() }
        }
        .onChange(of: voice.phase) { phase in
            guard phase == .accepted, started, !leaving, accepted == nil, access.isCurrent() else { return }
            accepted = index
            onPageComplete(index)
        }
        .task(id: pendingTurn) {
            guard let page = pendingTurn else { return }
            await turn(after: page)
        }
        .nativeReminderAudioOwner(voice) { await $0.close() }
        .onDisappear { leaving = true; voice.stop() }
    }

    private func begin() {
        guard !started, scene == .active, !leaving, story.pages.indices.contains(index),
              access.isCurrent() else { return }
        started = true
        voice.start(page: index)
    }

    private func pause() {
        guard started, !leaving else { return }
        suspended = true
        if accepted == nil { voice.pause() }
    }

    private func resume() {
        guard scene == .active, !leaving, access.isCurrent() else { return }
        suspended = false
        if accepted == nil { voice.resume() }
    }

    private func exit() {
        guard !leaving else { return }
        leaving = true
        Task { @MainActor in
            await voice.close()
            onExit()
        }
    }

    private func turn(after page: Int) async {
        do {
            try await Task.sleep(nanoseconds: reduced ? 300_000_000 : 590_000_000)
            guard page == pendingTurn, access.isCurrent() else { return }
            if atGame || atEnd {
                withAnimation(transition) { turningChapter = true }
                try await Task.sleep(nanoseconds: atGame ? 2_300_000_000 : 1_650_000_000)
                guard page == pendingTurn, access.isCurrent() else { return }
                await voice.close()
                guard !Task.isCancelled, page == pendingTurn, access.isCurrent() else { return }
                leaving = true
                if atGame { onGame() } else { onFinish() }
            } else {
                withAnimation(transition) {
                    index = page + 1
                    accepted = nil
                }
                voice.start(page: page + 1)
            }
        } catch { return } // Pausing or leaving cancels the visual transition.
    }

    private func leaf(compact: Bool, minimumHeight: CGFloat) -> some View {
        let page = story.pages[index]
        return VStack(spacing: 0) {
            Color.clear
                .frame(minHeight: minimumHeight)
                .background {
                    DailyStoryPainting(path: page.art, reduced: reduced)
                        .id(index)
                        .transition(.opacity)
                        .ignoresSafeArea(edges: .top)
                }
                .overlay(alignment: .top) { header(compact: compact) }
            VStack(spacing: compact ? 10 : 16) {
                progress
                Text(highlight(page))
                    .font(.system(compact ? .title3 : .title2, design: .rounded).weight(.bold))
                    .multilineTextAlignment(.center)
                    .lineSpacing(compact ? 2 : 4)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(index)
                    .accessibilityLabel(Text(verbatim: page.text))
                    .accessibilityIdentifier("daily-story-text")
                prompt(page)
            }
            .padding(.horizontal, compact ? 16 : 23)
            .padding(.top, compact ? 7 : 12)
            .padding(.bottom, compact ? 10 : 15)
            .frame(maxWidth: 590)
            .frame(maxWidth: .infinity)
            .background {
                DailyStoryPaper()
                    .fill(color(0xfff8e9))
                    .shadow(color: color(0x39223e).opacity(0.18), radius: 8, y: -3)
                    .ignoresSafeArea(edges: .bottom)
            }
        }
    }

    /// Match complete words, including a capitalized first word or a word
    /// adjacent to quotation marks. The narrator speaks the untouched sentence.
    private func highlight(_ page: DailyStory.Page) -> AttributedString {
        var result = AttributedString(page.text)
        let term = NSRegularExpression.escapedPattern(for: page.word)
        let pattern = "(?i)\\b\(term)\\b"
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let full = NSRange(page.text.startIndex..., in: page.text)
            for match in regex.matches(in: page.text, range: full) {
                if let source = Range(match.range, in: page.text), let range = Range(source, in: result) {
                    result[range].foregroundColor = color(0xa6370a)
                    result[range].backgroundColor = color(0xffe595)
                }
            }
        }
        return result
    }

    private func header(compact: Bool) -> some View {
        HStack(spacing: 9) {
            circle("xmark", action: exit)
                .accessibilityLabel("Leave story").accessibilityIdentifier("daily-story-close")
            Text(story.title)
                .font(.system(size: compact ? 18 : 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.74)
                .shadow(color: .black.opacity(0.65), radius: 3, y: 2)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            circle("pause.fill", action: pause)
                .accessibilityLabel("Pause story").accessibilityIdentifier("daily-story-pause")
        }
        .padding(.horizontal, 14).padding(.top, 7).padding(.bottom, 32)
        .background {
            LinearGradient(colors: [color(0x251b38).opacity(0.82), color(0x251b38).opacity(0.50), .clear],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .top)
        }
    }

    private func circle(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .bold))
                .frame(width: 44, height: 44)
                .background(color(0xfff9eb), in: Circle())
                .shadow(color: .black.opacity(0.2), radius: 3, y: 3)
        }
    }

    private var progress: some View {
        let done = index + (accepted == index ? 1 : 0)
        return HStack(spacing: 10) {
            Text("Page \(index + 1) of \(story.pages.count)")
                .font(.system(.footnote, design: .rounded).bold()).monospacedDigit()
                .foregroundStyle(color(0x695a69)).fixedSize()
            HStack(spacing: 3) {
                ForEach(story.pages) { page in
                    if page.id == DailyStory.gameBreak {
                        Image(systemName: "gamecontroller.fill").font(.system(size: 17, weight: .bold))
                            .foregroundStyle(index >= DailyStory.gameBreak ? color(0x007c77) : color(0x705885))
                    }
                    Capsule()
                        .fill(page.id < done ? color(0x00847e) : page.id == index ? color(0xef9938) : color(0xe3d5bc))
                        .frame(height: 7)
                }
                Image(systemName: "star.fill").font(.system(size: 16))
                    .foregroundStyle(color(0xe5992d))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(index + 1) of \(story.pages.count). \(index < DailyStory.gameBreak ? "\(story.game.title) after page \(DailyStory.gameBreak)." : "Story ending.")")
        .accessibilityIdentifier("daily-story-progress")
    }

    @ViewBuilder private func prompt(_ page: DailyStory.Page) -> some View {
        switch voice.phase {
        case .primer:
            VStack(spacing: 9) {
                Text("Echo needs the microphone to hear your word.")
                    .font(.callout.bold()).multilineTextAlignment(.center)
                action("Use microphone", icon: "mic.fill") { voice.allowMicrophone() }
                    .accessibilityIdentifier("daily-story-permission")
            }
        case .denied, .unavailable:
            VStack(spacing: 8) {
                Text(voice.phase == .denied ? "Allow microphone access in Settings so Echo can listen." :
                        "Echo couldn’t listen. Check microphone and speech recognition in Settings.")
                    .font(.callout.bold()).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    action("Settings", icon: "gearshape.fill") {
                        #if os(iOS)
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                        #endif
                    }
                    .accessibilityIdentifier("daily-story-settings")
                    action("Try again", icon: "arrow.clockwise") { voice.retry() }
                        .accessibilityIdentifier("daily-story-retry")
                }
            }
        case .retry:
            HStack(spacing: 10) {
                action(voice.needsToSave ? "Try saving again" : "Try again",
                       icon: "arrow.clockwise") { voice.retry() }
                    .accessibilityIdentifier("daily-story-retry")
                if !voice.needsToSave { replay }
            }
        default:
            HStack(spacing: 9) {
                DailyStorySignal(phase: voice.phase)
                VStack(alignment: .leading, spacing: 0) {
                    Text(status)
                        .font(.system(.footnote, design: .rounded).bold())
                        .foregroundStyle(color(0x5f5064))
                        .accessibilityIdentifier("daily-story-status")
                    Text(verbatim: cue(page.word))
                        .font(.system(.title3, design: .rounded).weight(.heavy))
                        .foregroundStyle(color(0x006b69))
                        .minimumScaleFactor(0.7)
                        .accessibilityIdentifier("daily-story-word")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if voice.phase != .accepted && voice.phase != .checking { replay }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(color(0xe2f3e9), in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private var status: String {
        switch voice.phase {
        case .listening: return "Your turn"
        case .asking: return "Listen to Echo"
        case .checking: return "Checking…"
        case .accepted: return "You said it!"
        default: return "Echo is reading"
        }
    }

    private func cue(_ word: String) -> String {
        voice.phase == .listening || voice.phase == .asking ? "Say “\(word)”" : word
    }

    private var replay: some View {
        Button { voice.replay() } label: {
            VStack(spacing: 3) {
                Image(systemName: "speaker.wave.2.fill").font(.headline)
                Text("Hear again").font(.system(.caption, design: .rounded).bold())
            }
            .padding(.horizontal, 10).frame(minWidth: 60, minHeight: 50)
            .foregroundStyle(color(0x006b69))
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: color(0x007570).opacity(0.18), radius: 0, y: 2)
        }
        .accessibilityIdentifier("daily-story-replay")
    }

    private func action(_ title: String, icon: String, task: @escaping () -> Void) -> some View {
        Button(action: task) {
            Label(title, systemImage: icon)
                .font(.system(.headline, design: .rounded).bold())
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(.white)
                .background(color(0x007771), in: RoundedRectangle(cornerRadius: 18))
                .shadow(color: color(0x004f4d), radius: 0, y: 3)
        }
    }

    private var pauseSheet: some View {
        ZStack {
            color(0x241834).opacity(0.69).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "bookmark.fill").font(.title).foregroundStyle(color(0xc85826))
                Text("Story paused").font(.system(.title, design: .rounded).bold())
                Text("Page \(index + 1) of \(story.pages.count)").font(.headline)
                action("Resume", icon: "play.fill", task: resume)
                    .accessibilityIdentifier("daily-story-resume")
                Button("Leave story", action: exit).frame(minHeight: 44)
            }
            .padding(24).frame(maxWidth: 350)
            .background(color(0xfff8e9), in: RoundedRectangle(cornerRadius: 28))
            .padding(18)
        }
        .accessibilityAddTraits(.isModal)
    }

    private var interlude: some View {
        ZStack {
            DailyStoryPainting(path: story.pages[index].art, reduced: true)
                .ignoresSafeArea()
            LinearGradient(colors: [color(0x25144f).opacity(atGame ? 0.7 : 0.15), color(0x1b1737).opacity(0.93)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 16) {
                Spacer(minLength: 54)
                if atGame && !typeSize.isAccessibilitySize {
                    Image(story.game.cover).resizable().scaledToFill()
                        .frame(width: 192, height: 161).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 32))
                        .overlay(RoundedRectangle(cornerRadius: 32).stroke(Color.white, lineWidth: 5))
                        .shadow(color: color(0xffcf66).opacity(0.46), radius: 28)
                        .rotationEffect(.degrees(-4))
                        .padding(.bottom, 10)
                        .accessibilityHidden(true)
                }
                if !typeSize.isAccessibilitySize {
                    Image(systemName: atGame ? "gamecontroller.fill" : "sparkles")
                        .font(.largeTitle).foregroundStyle(color(0xffda77))
                }
                Text(atGame ? story.game.title : "The end")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .lineLimit(3).minimumScaleFactor(0.72)
                Text(atGame ? DailyStoryMission.instruction(story.game) : story.title)
                    .font(.system(.title3, design: .rounded).bold())
                    .lineLimit(4).minimumScaleFactor(0.72)
                if atGame { Spacer(minLength: 20) }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .frame(maxWidth: 500)
            .padding(.horizontal, 24).padding(.bottom, 32)
            .accessibilityIdentifier(atGame ? "daily-story-game" : "daily-story-ending")
            VStack {
                header(compact: true)
                Spacer()
            }
        }
    }
}

/// The curved top overlaps the artwork slightly, like the pages of an open book.
private struct DailyStoryPaper: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY - 12))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY),
                          control: CGPoint(x: rect.width * 0.26, y: rect.minY - 28))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY - 12),
                          control: CGPoint(x: rect.width * 0.74, y: rect.minY - 28))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct DailyStoryPainting: View {
    let path: String
    let reduced: Bool
    @State private var closeUp = false

    var body: some View {
        GeometryReader { bounds in
            NativeSetupArtworkImage(path: path, contentMode: .fill)
                .frame(width: bounds.size.width, height: bounds.size.height)
                .scaleEffect(closeUp && !reduced ? 1.04 : 1)
                .clipped()
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onAppear {
            guard !reduced else { return }
            withAnimation(.easeInOut(duration: 8)) { closeUp = true }
        }
    }
}

private struct DailyStorySignal: View {
    let phase: DailyStoryVoice.Phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var breathing = false
    private var listening: Bool { phase == .listening }

    private var symbol: String {
        switch phase {
        case .checking: return "ellipsis"
        case .accepted: return "checkmark"
        case .listening: return "mic.fill"
        default: return "waveform"
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(NativeSetupArtworkStyle.color(0x007771))
            Image(systemName: symbol).font(.system(size: 21, weight: .heavy))
                .foregroundStyle(.white)
        }
        .frame(width: 46, height: 46)
        .overlay(Circle().stroke(NativeSetupArtworkStyle.color(0x00a67e).opacity(0.32), lineWidth: 3)
            .scaleEffect(breathing && !reduced ? 1.2 : 1))
        .accessibilityHidden(true)
        .onChange(of: listening) { active in
            if active && !reduced {
                withAnimation(.easeInOut(duration: 0.86).repeatForever(autoreverses: true)) { breathing = true }
            } else { breathing = false }
        }
    }
}
