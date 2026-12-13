import SwiftUI
import UIKit

/// Feed Echo's bespoke word-first board. The regular SayPlay overlay is not
/// involved: hearing one word unlocks its pictures; a correct pick then feeds.
struct NativeFeedRound: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var model: NativeFeedController
    @State private var concertStrum = false

    init(selection: NativeFeedSelection, isCurrent: @escaping @MainActor () -> Bool,
         credit: @escaping @MainActor (GameSayingCredit) async throws -> Void,
         onFeed: @escaping @MainActor (UUID) async throws -> Int,
         onFinish: @escaping @MainActor () -> Void,
         onReplay: @escaping @MainActor () -> Void, onExit: @escaping @MainActor () -> Void) {
        _model = StateObject(wrappedValue: NativeFeedController(selection: selection, isCurrent: isCurrent,
            credit: credit, onFeed: onFeed, onFinish: onFinish, onReplay: onReplay, onExit: onExit))
    }

    var body: some View {
        GeometryReader { bounds in
            content(height: bounds.size.height)
        }
        .background(FeedPalette.paper.ignoresSafeArea())
        .foregroundStyle(FeedPalette.ink)
        .preferredColorScheme(.light)
        .allowsHitTesting(!hasOverlay)
        .accessibilityHidden(hasOverlay)
        .overlay { if hasOverlay { startOverlay } }
        .onChange(of: scenePhase) { model.setForeground($0 == .active) }
        .nativeReminderAudioOwner(model) { await $0.close() }
        .onDisappear { Task { await model.close() } }
    }

    private func content(height: CGFloat) -> some View {
        let compact = height < 740
        return ScrollView {
            VStack(spacing: compact ? 8 : 16) {
                header
                if model.phase == .finished {
                    finish
                } else if model.phase == .unavailable || model.phase == .closed {
                    if let issue = model.audioIssue, model.phase == .unavailable {
                        Text(model.status).font(.headline)
                        Text(issue.help).font(.body)
                            .multilineTextAlignment(.center)
                        action("Try again", id: "native-feed-audio-retry") { model.listenAgain() }
                        Button("Back home") { Task { await model.exit() } }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("native-feed-unavailable-exit")
                    } else {
                        Text("Feed Echo couldn’t open.").font(.headline)
                        action("Back home", id: "native-feed-unavailable-exit") { Task { await model.exit() } }
                    }
                } else {
                    board(compact: compact, height: height)
                }
            }
            .padding(compact ? 10 : 18).frame(maxWidth: 580)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .top)
        }
    }

    private var hasOverlay: Bool { [.ready, .permission, .farewell].contains(model.phase) }

    private var header: some View {
        HStack(spacing: 12) {
            Button { Task { await model.exit() } } label: {
                Image(systemName: "xmark").font(.body.bold()).frame(width: 46, height: 46)
                    .background(.white, in: Circle())
            }.accessibilityLabel("Back home").accessibilityIdentifier("native-feed-close")
            Text("Feed Echo · \(model.selection.soundLabel) sound")
                .font(.system(.headline, design: .rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("native-feed-title")
            Spacer(minLength: 0)
            Label(String(model.heardCount), systemImage: "star.fill")
                .font(.subheadline.bold()).foregroundStyle(FeedPalette.teal)
                .accessibilityLabel("Echo heard you \(model.heardCount) times")
                .accessibilityIdentifier("native-feed-heard-count")
        }.buttonStyle(.plain)
    }

    private func board(compact: Bool, height: CGFloat) -> some View {
        let retry = model.phase == .waiting || model.phase == .paused
        let echoRoom = min(compact ? 175 : 195, max(58, height - (compact ? 426 : 548) - (retry ? 72 : 0)))
        let gap: CGFloat = compact ? 8 : 12
        let columns = Array(repeating: GridItem(.flexible(), spacing: gap), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
        return VStack(spacing: compact ? 8 : 17) {
            VStack(spacing: compact ? 4 : 8) {
                if let turn = model.turn, model.phase != .feeding {
                    (Text("Where’s the ") + markedWord(turn) + Text("?"))
                        .font(.system(.title2, design: .rounded).weight(.heavy))
                        .accessibilityIdentifier("native-feed-ask")
                } else {
                    Text(model.status).font(.system(.title2, design: .rounded).weight(.heavy))
                }
                if model.phase != .feeding, model.turn != nil {
                    Text(model.status).font(.subheadline.weight(.semibold))
                        .foregroundStyle(FeedPalette.muted).multilineTextAlignment(.center)
                        .accessibilityIdentifier("native-feed-status")
                }
            }
            .multilineTextAlignment(.center)
            .padding(compact ? 8 : 15).frame(maxWidth: .infinity)
            .background(.white, in: RoundedRectangle(cornerRadius: 22))

            // Keep the recovery action in sight even on a short phone.
            if retry {
                let title = model.phase == .paused ? "Resume" : model.needsSaveRetry ? "Try again" : "Listen again"
                action(title, id: "native-feed-listen-again") { model.listenAgain() }
            }

            VStack(spacing: 0) {
                // Reserve the full growth area so Echo never covers the word.
                Image(echoAsset).resizable().scaledToFit().frame(height: echoRoom)
                    .scaleEffect(reduceMotion ? 1 : echoScale, anchor: .bottom)
                    .animation(reduceMotion ? nil : .spring(response: 0.35), value: model.fed)
                    .accessibilityLabel("Echo")
                HStack(spacing: 10) {
                    ForEach(0..<model.selection.turns.count, id: \.self) { index in
                        ZStack {
                            Circle().fill(FeedPalette.paper).frame(width: compact ? 28 : 35, height: compact ? 28 : 35)
                            if model.fedPictures.indices.contains(index) {
                                Text(model.fedPictures[index].emoji).font(.system(size: compact ? 20 : 25))
                            }
                        }.accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, compact ? 6 : 10)
                .background(.white, in: Capsule())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(model.fed) of \(model.selection.turns.count) pictures fed")
                .accessibilityIdentifier("native-feed-plate")
            }

            if let turn = model.turn {
                let active = model.heard && model.phase == .choosing && scenePhase == .active
                let sleeping = FeedMatchPower.dimmedIndex(count: turn.choices.count,
                    target: turn.choices.firstIndex { $0.word == turn.target.word } ?? -1,
                    turn: model.fed, active: active)
                LazyVGrid(columns: columns, spacing: gap) {
                    ForEach(Array(turn.choices.enumerated()), id: \.offset) { index, word in
                        Button { model.pick(word) } label: {
                            VStack(spacing: compact ? 4 : 9) {
                                Text(word.emoji).font(.system(size: compact ? 39 : 48)).accessibilityHidden(true)
                                Text(word.word).font(.system(.headline, design: .rounded).weight(.bold))
                                    .foregroundStyle(FeedPalette.ink)
                            }
                            .frame(maxWidth: .infinity, minHeight: compact ? 80 : 115).padding(compact ? 4 : 6)
                            .background(.white, in: RoundedRectangle(cornerRadius: 21))
                            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(
                                model.heard && word.word == turn.target.word ? FeedPalette.teal : .clear, lineWidth: 4))
                            .opacity(sleeping == index ? 0.46 : model.heard ? 1 : 0.82)
                            .overlay(alignment: .topTrailing) {
                                if active && (sleeping == index || word.word == turn.target.word) {
                                    Image(systemName: sleeping == index ? "moon.zzz.fill" : "bolt.fill")
                                        .font(.system(size: 14, weight: .heavy))
                                        .foregroundStyle(sleeping == index ? FeedPalette.muted : FeedPalette.ink)
                                        .frame(width: 26, height: 26)
                                        .background(sleeping == index ? Color.white : SonaPalette.yellow, in: Circle())
                                        .padding(6).accessibilityHidden(true)
                                }
                            }
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: sleeping)
                            .contentShape(RoundedRectangle(cornerRadius: 21))
                        }
                        .buttonStyle(.plain).disabled(model.phase == .feeding || sleeping == index)
                        .accessibilityHidden(sleeping == index)
                        .accessibilityLabel(word.word + (model.heard && word.word == turn.target.word ? ", glowing picture" : ""))
                        .accessibilityIdentifier("native-feed-choice-\(index)")
                    }
                }
            }
            if [.opening, .checking, .saving, .preparing].contains(model.phase) {
                ProgressView().accessibilityLabel(model.status)
            }
        }
    }

    private var startOverlay: some View {
        GeometryReader { bounds in
            ScrollView {
                startCard.frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }
        }
        .background(Color.black.opacity(0.30).ignoresSafeArea())
    }

    private var startCard: some View {
        VStack(spacing: 17) {
            Image(model.phase == .permission ? available("echo-listen") : available("echo-welcome"))
                .resizable().scaledToFit().frame(width: 100, height: 100).accessibilityHidden(true)
            if model.phase == .ready {
                Text("Feed Echo").font(.system(.title, design: .rounded).weight(.heavy))
                    .accessibilityIdentifier("native-feed-start-title")
                Text("Say the word, then feed Echo the picture!").multilineTextAlignment(.center)
                Text("Today’s sound: \(model.selection.soundLabel)").font(.subheadline)
                action("Let’s play", id: "native-feed-start") { model.start() }
                Button("Back to games") { Task { await model.exit() } }
                    .font(.body.bold()).frame(minHeight: 44)
                    .accessibilityIdentifier("native-feed-start-exit")
            } else if model.phase == .permission {
                Text("Let Echo hear you!").font(.system(.title, design: .rounded).weight(.heavy))
                Text("Say each word to feed Echo.")
                Text(model.selection.microphonePromise).font(.footnote).multilineTextAlignment(.center)
                action("Turn on Echo’s ears", id: "native-feed-permission-yes") { model.enableMicrophone() }
                Button("Not now") { model.notNow() }.font(.body.bold()).frame(minHeight: 44)
                    .accessibilityIdentifier("native-feed-permission-no")
            } else {
                Text("That’s okay!").font(.system(.title, design: .rounded).weight(.heavy))
                Text("Echo needs to hear you to eat. We’ll ask again next time you’re ready.")
                    .multilineTextAlignment(.center)
                Text("Grown-ups: you can turn the microphone on whenever you like, from this screen or your phone’s Settings.")
                    .font(.footnote).multilineTextAlignment(.center)
                action("Okay", id: "native-feed-not-now-exit") { Task { await model.exit() } }
            }
        }
        .padding(25).frame(maxWidth: 360)
        .background(FeedPalette.paper, in: RoundedRectangle(cornerRadius: 28)).padding(24)
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }

    private var finish: some View {
        VStack(spacing: 20) {
            ZStack(alignment: .bottom) {
                Image(available("echo-cheer")).resizable().scaledToFit().frame(height: 195)
                Image("feed-ukulele").resizable().scaledToFit().frame(width: 50, height: 50)
                    .rotationEffect(.degrees(reduceMotion ? 0 : concertStrum ? 8 : -8), anchor: .bottomLeading)
                    .offset(x: 29, y: -8)
            }
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.3).repeatForever(autoreverses: true)) { concertStrum = true }
            }
            Text("Yum! You fed Echo!").font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .multilineTextAlignment(.center).accessibilityIdentifier("native-feed-complete")
            Text("Five tasty discoveries. Concert time!").font(.body).multilineTextAlignment(.center)
            action("Play again", id: "native-feed-replay") { Task { await model.replay() } }
            Button("Back home") { Task { await model.exit() } }.font(.body.bold()).frame(minHeight: 44)
                .accessibilityIdentifier("native-feed-home")
        }.padding(.vertical, 28)
    }

    private var echoScale: CGFloat {
        let lifetime = CGFloat(min(max(0, model.lifetimeFed), 80)) / 80
        return min(1, 0.84 + lifetime * 0.06 + CGFloat(model.fed) * 0.02)
    }
    private var echoAsset: String {
        if [.speaking, .preparing].contains(model.phase) { return available("echo-talk") }
        if [.listening, .checking].contains(model.phase) { return available("echo-listen") }
        if model.heard || model.phase == .feeding { return available("echo-cheer") }
        return available("echo-welcome")
    }
    private func available(_ name: String) -> String { UIImage(named: name) == nil ? "echo-welcome" : name }

    private func action(_ title: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 53).padding(.horizontal, 12)
                .foregroundStyle(.white).background(FeedPalette.teal, in: Capsule())
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private func markedWord(_ turn: NativeFeedSelection.Turn) -> Text {
        let html = turn.markedWord
        guard let regex = try? NSRegularExpression(pattern: #"<b class="snd">([\s\S]*?)</b>"#) else { return Text(turn.target.word) }
        let source = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return Text(turn.target.word) }
        var text = Text(""), cursor = 0
        for match in matches {
            if match.range.location > cursor { text = text + Text(source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))) }
            text = text + Text(source.substring(with: match.range(at: 1))).foregroundColor(FeedPalette.sound)
            cursor = NSMaxRange(match.range)
        }
        if cursor < source.length { text = text + Text(source.substring(from: cursor)) }
        return text
    }
}

/// The target and at least one other choice stay playable. A retry never
/// reshuffles the pictures, and a tap still goes through the same controller.
enum FeedMatchPower {
    static func dimmedIndex(count: Int, target: Int, turn: Int, active: Bool) -> Int? {
        guard active, count >= 3, (0..<count).contains(target), turn >= 0 else { return nil }
        let candidate = turn % (count - 1)
        return candidate < target ? candidate : candidate + 1
    }
}

private enum FeedPalette {
    static let paper = Color(red: 1, green: 0.97, blue: 0.91)
    static let ink = Color(red: 0.29, green: 0.17, blue: 0.08)
    static let muted = Color(red: 0.48, green: 0.40, blue: 0.33)
    static let teal = Color(red: 0.04, green: 0.46, blue: 0.49)
    static let sound = Color(red: 0.86, green: 0.36, blue: 0.12)
}
