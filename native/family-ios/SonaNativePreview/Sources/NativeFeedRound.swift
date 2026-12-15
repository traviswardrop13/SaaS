import SwiftUI
import UIKit

/// Feed Echo's bespoke word-first board. The regular SayPlay overlay is not
/// involved: hearing one word unlocks its pictures; a correct pick then feeds.
struct NativeFeedRound: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.arcadeBuddy) private var buddy
    @State private var feedArt: [String: UIImage] = [:]
    @State private var heardBadge = false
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
        .background {
            Color(red: 0.80, green: 0.89, blue: 0.64)
                .overlay {
                    if let picnic = feedArt["picnic-game"] {
                        Image(uiImage: picnic).resizable().scaledToFill()
                    }
                }
                .clipped().ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
        }
        .onAppear { if scenePhase == .active && model.phase == .ready { model.start() } }
        .task(id: buddy) {
            for name in ["picnic-game", "buddy-\(buddy)-rest", "buddy-\(buddy)-cheer",
                         "echo-listen", "echo-think", "echo-wave"] {
                if let image = try? await NativeArtworkLoader.shared.image(path: "/assets/crafted/\(name).webp"),
                   !Task.isCancelled { feedArt[name] = image }
            }
        }
        .task(id: model.heard) {
            heardBadge = model.heard
            guard model.heard else { return }
            do { try await Task.sleep(nanoseconds: 1_400_000_000) } catch { return }
            heardBadge = false
        }
        .foregroundStyle(FeedPalette.ink)
        .preferredColorScheme(.light)
        .allowsHitTesting(!hasOverlay)
        .accessibilityHidden(hasOverlay)
        .overlay { if hasOverlay { startOverlay } }
        .onChange(of: scenePhase) { phase in
            model.setForeground(phase == .active)
            if phase == .active && model.phase == .ready { model.start() }
        }
        .nativeReminderAudioOwner(model) { await $0.close() }
        .onDisappear { Task { await model.close() } }
    }

    private func content(height: CGFloat) -> some View {
        let compact = height < 650
        return ScrollView {
            VStack(spacing: compact ? 9 : 12) {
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
            .padding(.horizontal, compact ? 12 : 16).padding(.vertical, compact ? 10 : 14).frame(maxWidth: 560)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .top)
        }
    }

    private var hasOverlay: Bool { [.permission, .farewell].contains(model.phase) }

    private var header: some View {
        HStack(spacing: 8) {
            Button { Task { await model.exit() } } label: {
                Image(systemName: "xmark").font(.system(size: 19, weight: .heavy))
                    .frame(width: 44, height: 44).background(FeedPalette.card, in: Circle())
                    .compositingGroup()
                    .shadow(color: FeedPalette.rim, radius: 0, y: 3)
            }.accessibilityLabel("Back home").accessibilityIdentifier("native-feed-close")
            Text("Feed Echo · \(model.selection.soundLabel) sound")
                .font(.system(.subheadline, design: .rounded).weight(.heavy))
                .minimumScaleFactor(0.8).padding(10).background(FeedPalette.paper.opacity(0.92), in: Capsule())
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("native-feed-title")
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Image(systemName: "star.fill").foregroundStyle(.orange)
                Text(String(model.heardCount)).monospacedDigit()
            }
            .font(.system(.headline, design: .rounded).weight(.heavy))
            .padding(.horizontal, 12).padding(.vertical, 9).background(FeedPalette.card, in: Capsule())
            .compositingGroup()
            .shadow(color: FeedPalette.rim, radius: 0, y: 3)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Echo heard you \(model.heardCount) times")
            .accessibilityIdentifier("native-feed-heard-count")
        }.buttonStyle(.plain)
    }

    private func board(compact: Bool, height: CGFloat) -> some View {
        let retry = model.phase == .waiting || model.phase == .paused
        let room = max(445, height - (retry ? 65 : 0))
        let echoRoom = min(212, max(86, room * 0.285 - 23))
        let picture = min(138, max(46, (room - echoRoom - (compact ? 302 : 342)) / 2))
        let gap: CGFloat = compact ? 9 : 12
        let columns = Array(repeating: GridItem(.flexible(), spacing: gap), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
        return VStack(spacing: gap) {
            bubble(compact: compact)
            if retry {
                let title = model.phase == .paused ? "Resume" : model.needsSaveRetry ? "Try again" : "Listen again"
                action(title, id: "native-feed-listen-again") { model.listenAgain() }
            }
            picnic(echoRoom: echoRoom, compact: compact)
            if let turn = shownTurn {
                let active = model.heard && model.phase == .choosing && scenePhase == .active
                let sleeping = FeedMatchPower.dimmedIndex(count: turn.choices.count,
                    target: turn.choices.firstIndex { $0.word == turn.target.word } ?? -1,
                    turn: model.fed, active: active)
                LazyVGrid(columns: columns, spacing: gap) {
                    ForEach(Array(turn.choices.enumerated()), id: \.offset) { index, word in
                        let target = word.word == turn.target.word
                        FeedCard(word: word, size: picture, sleeping: sleeping == index,
                                 glowing: target && active, eaten: target && celebrating,
                                 locked: !model.heard || !target) { model.pick(word) }
                            .disabled(model.phase == .feeding || sleeping == index)
                            .accessibilityHidden(sleeping == index)
                            .accessibilityLabel(word.word + (model.heard && target ? ", glowing picture" : ""))
                            .accessibilityIdentifier("native-feed-choice-\(index)")
                    }
                }
            }
        }
    }

    // The controller advances its durable index before the 900 ms munch.
    // Keep the completed board visible until the next word is actually asked.
    private var celebrating: Bool { model.phase == .feeding && !model.heard && model.fed > 0 }
    private var shownTurn: NativeFeedSelection.Turn? {
        celebrating ? model.selection.turns[model.fed - 1] : model.turn
    }

    private func bubble(compact: Bool) -> some View {
        VStack(spacing: 3) {
            if let turn = shownTurn, !celebrating {
                (Text("Where’s the ") + markedWord(turn).font(.system(.title, design: .rounded).weight(.heavy)) + Text("?"))
                    .font(.system(.title3, design: .rounded).weight(.heavy))
                    .accessibilityIdentifier("native-feed-ask")
                HStack(spacing: 6) {
                    if [.opening, .checking, .saving, .preparing].contains(model.phase) {
                        ProgressView().scaleEffect(0.7).frame(width: 18, height: 18)
                    }
                    Text(model.status).font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundStyle(FeedPalette.muted)
                        .accessibilityIdentifier("native-feed-status")
                }
            } else {
                Text(model.status).font(.system(.title, design: .rounded).weight(.heavy))
            }
        }
        .multilineTextAlignment(.center).padding(.horizontal, 18)
        .frame(minHeight: compact ? 66 : 78)
        .background(FeedPalette.card, in: RoundedRectangle(cornerRadius: 25))
        .background(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 3).fill(FeedPalette.paper)
                .frame(width: 18, height: 18).rotationEffect(.degrees(45)).offset(y: 7)
        }
        .compositingGroup()
        .shadow(color: FeedPalette.ink.opacity(0.2), radius: 5, y: 5)
    }

    private func picnic(echoRoom: CGFloat, compact: Bool) -> some View {
        VStack(spacing: -3) {
            HStack(alignment: .bottom, spacing: -6) {
                let buddySize = min(76, echoRoom * 0.48)
                let buddyName = "buddy-\(buddy)-" + (celebrating ? "cheer" : "rest")
                character(buddyName, fallback: "buddy-\(buddy)")
                    .frame(width: buddySize, height: buddySize)
                    .modifier(FeedMotion(beat: Double(model.fed), kind: .hop))
                    .accessibilityHidden(true)
                character(echoAsset, fallback: "echo-welcome")
                    .frame(width: echoRoom, height: echoRoom)
                    .scaleEffect(echoScale, anchor: .bottom)
                    .modifier(FeedMotion(beat: Double(model.fed), kind: .munch))
                    .accessibilityLabel("Echo")
                Color.clear.frame(width: buddySize, height: 1)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: model.fed)
            .compositingGroup()
            .shadow(color: FeedPalette.ink.opacity(0.2), radius: 6, y: 7)
            .overlay(alignment: .topTrailing) {
                if heardBadge && model.heard && !dynamicTypeSize.isAccessibilitySize {
                    Label("Echo heard you!", systemImage: "star.fill")
                        .font(.system(.caption, design: .rounded).weight(.heavy))
                        .padding(8).background(Color.yellow, in: Capsule())
                        .offset(y: compact ? 5 : 0)
                        .compositingGroup()
                        .shadow(color: FeedPalette.ink.opacity(0.18), radius: 1, y: 3)
                        .transition(reduceMotion ? .opacity : .scale)
                        .accessibilityHidden(true)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.25), value: heardBadge)
            HStack(spacing: compact ? 12 : 17) {
                ForEach(0..<model.selection.turns.count, id: \.self) { index in
                    Circle().fill(FeedPalette.rim.opacity(0.36))
                        .frame(width: compact ? 25 : 31, height: compact ? 25 : 31)
                        .overlay {
                            if model.fedPictures.indices.contains(index) {
                                let word = model.fedPictures[index]
                                DiscoveryWordPicture(word: word.word, emoji: word.emoji, size: compact ? 22 : 27)
                                    .transition(reduceMotion ? .identity : .scale(scale: 0.15).combined(with: .opacity))
                            }
                        }
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.58), value: model.fed)
            .padding(.horizontal, compact ? 25 : 29).padding(.vertical, 6)
            .background(FeedPalette.card, in: Ellipse())
            .compositingGroup()
            .shadow(color: FeedPalette.rim, radius: 0, y: 4)
            .shadow(color: FeedPalette.ink.opacity(0.22), radius: 5, y: 7)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(model.fed) of \(model.selection.turns.count) pictures fed")
            .accessibilityIdentifier("native-feed-plate")
        }
    }

    private func character(_ name: String, fallback: String) -> some View {
        Group {
            if let image = feedArt[name] { Image(uiImage: image).resizable().scaledToFit() }
            else { Image(UIImage(named: name) == nil ? fallback : name).resizable().scaledToFit() }
        }
    }

    private var startOverlay: some View {
        GeometryReader { bounds in
            ScrollView {
                startCard.frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }
        }
        .background(Color(red: 0.11, green: 0.11, blue: 0.17).opacity(0.54).ignoresSafeArea())
    }

    private var startCard: some View {
        VStack(spacing: 17) {
            character(model.phase == .permission ? "echo-listen" : "echo-think", fallback: "echo-welcome")
                .frame(width: 132, height: 132).accessibilityHidden(true)
            if model.phase == .permission {
                Text("Let Echo hear you!").font(.system(.title, design: .rounded).weight(.heavy))
                Text("Say each word to feed Echo.")
                action("Turn on Echo’s ears", id: "native-feed-permission-yes") { model.enableMicrophone() }
                Button("Not now") { model.notNow() }.font(.body.bold()).frame(minHeight: 44)
                    .accessibilityIdentifier("native-feed-permission-no")
            } else {
                Text("That’s okay!").font(.system(.title, design: .rounded).weight(.heavy))
                Text("Echo needs to hear you to eat. We’ll ask again next time you’re ready.")
                    .multilineTextAlignment(.center)
                Text("You can turn the microphone on here or in Settings.")
                    .font(.footnote).multilineTextAlignment(.center)
                action("Okay", id: "native-feed-not-now-exit") { Task { await model.exit() } }
            }
        }
        .padding(25).frame(maxWidth: 360)
        .background(FeedPalette.card, in: RoundedRectangle(cornerRadius: 30))
        .compositingGroup()
        .shadow(color: FeedPalette.ink.opacity(0.18), radius: 10, y: 10).padding(22)
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }

    private var finish: some View {
        VStack(spacing: 20) {
            ZStack(alignment: .bottom) {
                FeedNotes(reduceMotion: reduceMotion)
                Image("echo-cheer").resizable().scaledToFit().frame(height: 185)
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
        }.padding(20).background(FeedPalette.card, in: RoundedRectangle(cornerRadius: 30))
            .compositingGroup()
            .shadow(color: FeedPalette.ink.opacity(0.2), radius: 10, y: 10)
    }

    private var echoScale: CGFloat {
        let lifetime = CGFloat(min(max(0, model.lifetimeFed), 80)) * 0.004
        return min(1, (1 + lifetime) * (1 + CGFloat(model.fed) * 0.07) / 1.43)
    }
    private var echoAsset: String {
        if [.speaking, .preparing].contains(model.phase) { return "echo-talk" }
        if [.listening, .checking].contains(model.phase) { return "echo-listen" }
        if model.heard || model.phase == .feeding { return "echo-cheer" }
        return "echo-welcome"
    }

    private func action(_ title: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 53).padding(.horizontal, 12)
                .foregroundStyle(.white)
                .background(LinearGradient(colors: [Color(red: 0.06, green: 0.63, blue: 0.66), FeedPalette.teal],
                                           startPoint: .top, endPoint: .bottom), in: Capsule())
                .compositingGroup()
                .shadow(color: Color(red: 0.02, green: 0.36, blue: 0.4), radius: 0, y: 4)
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
    static let rim = Color(red: 0.80, green: 0.71, blue: 0.58)
    static let card = LinearGradient(colors: [Color(red: 1, green: 0.99, blue: 0.96), paper],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
    static let paper = Color(red: 1, green: 0.97, blue: 0.91)
    static let ink = Color(red: 0.29, green: 0.17, blue: 0.08)
    static let muted = Color(red: 0.48, green: 0.40, blue: 0.33)
    static let teal = Color(red: 0.04, green: 0.46, blue: 0.49)
    static let sound = Color(red: 0.86, green: 0.36, blue: 0.12)
}

private struct FeedCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nudges = 0
    let word: NativeFeedSelection.Word
    let size: CGFloat
    let sleeping, glowing, eaten, locked: Bool
    let onPick: () -> Void

    var body: some View {
        Button {
            if locked && !reduceMotion { withAnimation(.linear(duration: 0.4)) { nudges += 1 } }
            onPick()
        } label: {
            VStack(spacing: 3) {
                DiscoveryWordPicture(word: word.word, emoji: word.emoji, size: size).accessibilityHidden(true)
                Text(word.word).font(.system(.title3, design: .rounded).weight(.heavy))
                    .minimumScaleFactor(0.7).foregroundStyle(FeedPalette.ink)
            }
            .frame(maxWidth: .infinity).padding(8)
            .background(FeedPalette.card, in: RoundedRectangle(cornerRadius: 23))
            .overlay {
                RoundedRectangle(cornerRadius: 23).strokeBorder(glowing ? FeedPalette.teal : .white, lineWidth: glowing ? 4 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if sleeping || glowing {
                    Image(systemName: sleeping ? "moon.zzz.fill" : "bolt.fill")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(sleeping ? FeedPalette.muted : FeedPalette.ink)
                        .frame(width: 26, height: 26)
                        .background(sleeping ? Color.white : Color.yellow, in: Circle())
                        .padding(7).accessibilityHidden(true)
                }
            }
            .compositingGroup()
            .shadow(color: FeedPalette.rim.opacity(0.8), radius: 0, y: 4)
            .shadow(color: glowing ? .mint : FeedPalette.ink.opacity(0.16), radius: glowing ? 8 : 5, y: 5)
            .opacity(eaten ? 0 : sleeping ? 0.76 : 1)
            .scaleEffect(eaten && !reduceMotion ? 0.12 : 1)
            .offset(y: eaten && !reduceMotion ? -80 : 0)
            .animation(reduceMotion || !eaten ? nil : .easeIn(duration: 0.5), value: eaten)
            .modifier(FeedMotion(beat: Double(nudges), kind: .wobble))
            .contentShape(RoundedRectangle(cornerRadius: 23))
        }
        .buttonStyle(.plain)
    }
}

/// Each integer is a completed action. Only motion between those values
/// affects appearance, so an interruption never leaves a character tilted.
private struct FeedMotion: AnimatableModifier {
    enum Kind { case wobble, hop, munch }
    var beat: Double
    let kind: Kind
    var animatableData: Double {
        get { beat }
        set { beat = newValue }
    }

    func body(content: Content) -> some View {
        let wave = sin(beat * .pi * 2)
        let arc = abs(sin(beat * .pi))
        return content
            .rotationEffect(.degrees(kind == .wobble ? -2 * wave : -3 * arc))
            .scaleEffect(kind == .munch ? 1 + wave * 0.08 : 1, anchor: .bottom)
            .offset(x: kind == .wobble ? -7 * wave : 0, y: kind == .hop ? -16 * arc : 0)
    }
}

private struct FeedNotes: View {
    let reduceMotion: Bool
    @State private var lifting = false
    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                Image(systemName: index.isMultiple(of: 2) ? "music.note" : "music.note.list")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(index.isMultiple(of: 2) ? FeedPalette.teal : FeedPalette.sound)
                    .rotationEffect(.degrees(lifting ? 14 : -10))
                    .offset(x: CGFloat(index.isMultiple(of: 2) ? -1 : 1) * CGFloat(70 + index * 5),
                            y: reduceMotion ? CGFloat(48 - index * 18) : lifting ? -69 : 41)
                    .opacity(lifting && !reduceMotion ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: 1.6).repeatForever(autoreverses: false)
                        .delay(Double(index) * 0.24), value: lifting)
            }
        }
        .frame(height: 185)
        .onAppear { lifting = !reduceMotion }
        .accessibilityHidden(true)
    }
}
