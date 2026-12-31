import SwiftUI
import SonaSpeechCore

@MainActor struct GuidedPracticeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model: GuidedPracticeController

    private let game: NativeGame?
    private let pieces: (String) -> [(text: String, marked: Bool)]

    init(plan: GuidedPracticePlan?, game: NativeGame? = nil,
         pieces: @escaping (String) -> [(text: String, marked: Bool)] = { _ in [] }, isCurrent: @escaping @MainActor () -> Bool,
         apply: @escaping @MainActor (PracticeFlowMachine.Effect) async throws -> Void,
         onReady: @escaping @MainActor (PracticeFlowMachine.Ready) -> Void) {
        self.game = game
        self.pieces = pieces
        _model = StateObject(wrappedValue: GuidedPracticeController(plan: plan, arcadeGameID: game?.shippingID, isCurrent: isCurrent, apply: apply, onReady: onReady))
    }

    var body: some View {
        Group {
            if let game, model.presentation != .unavailable {
                ArcadeChargeScene(game: game, target: model.targetText, pieces: pieces(model.targetText), reps: model.reps, total: model.requiredReps,
                    phase: model.presentation, status: model.status, echo: echoArt, canReplay: model.canReplay,
                    close: { Task { await model.close(); dismiss() } }, pause: { model.pause() },
                    replay: { model.replay(slow: $0) }) { controls }
            } else { standardPractice }
        }
        .onAppear {
            if scenePhase == .active && model.presentation == .ready { model.startAfterConsent() }
        }
        .preferredColorScheme(.light)
        .onChange(of: scenePhase) { phase in
            model.setForeground(phase == .active)
            if phase == .active && model.presentation == .ready { model.startAfterConsent() }
        }
        .nativeReminderAudioOwner(model) { await $0.close() }
        .onDisappear { Task { await model.close() } }
        .accessibilityIdentifier("guided-practice")
    }

    private var standardPractice: some View {
        ScrollView {
            VStack(spacing: 22) {
                HStack {
                    Button {
                        Task { await model.close(); dismiss() }
                    } label: {
                        Image(systemName: "xmark").font(.body.weight(.bold))
                            .frame(width: 46, height: 46).background(.white, in: Circle())
                    }
                    .accessibilityLabel("Back to games")
                    .accessibilityIdentifier("guided-close")
                    Spacer()
                    Text("Practice")
                        .font(.system(.headline, design: .rounded))
                    Spacer()
                    Button { model.pause() } label: {
                        Image(systemName: "pause.fill").frame(width: 46, height: 46)
                    }
                    .accessibilityLabel("Pause practice")
                    .disabled([.ready, .unavailable, .paused, .closed, .finished].contains(model.presentation))
                    .accessibilityIdentifier("guided-pause")
                }

                if model.presentation != .unavailable {
                    NativeSetupArtworkImage(path: "/assets/crafted/\(echoArt).webp").frame(height: 160)
                        .accessibilityHidden(true)
                    VStack(spacing: 10) {
                        Text("Say")
                            .font(.system(.title3, design: .rounded).weight(.semibold))
                        Text(model.targetText, pieces: pieces(model.targetText), orange: Color(red: 0.78, green: 0.34, blue: 0.15))
                            .font(.system(size: model.targetText.count > 20 ? 30 : 56, weight: .heavy, design: .rounded))
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("guided-target")
                        Text("\(model.reps) of \(model.requiredReps)")
                            .font(.system(.title2, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .accessibilityLabel("\(model.reps) of \(model.requiredReps) sayings heard in this turn")
                            .accessibilityIdentifier("guided-count")
                        ProgressView(value: Double(model.reps), total: Double(model.requiredReps))
                            .tint(Color(red: 0.067, green: 0.498, blue: 0.518))
                    }
                    .frame(maxWidth: .infinity).padding(24)
                    .background(.white, in: RoundedRectangle(cornerRadius: 27))
                }

                Text(model.status)
                    .font(.system(.headline, design: .rounded))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("guided-status")

                controls
            }
            .padding(22)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color(red: 0.153, green: 0.137, blue: 0.216))
        .background(Color(red: 1, green: 0.961, blue: 0.914).ignoresSafeArea())
    }

    @ViewBuilder private var controls: some View {
        switch model.presentation {
        case .ready:
            EmptyView()
        case .paused:
            action("Resume", icon: "play.fill") { model.resumeAfterTap() }
                .accessibilityIdentifier("guided-resume")
        case .failure:
            action("Try again", icon: "arrow.clockwise") { model.resumeAfterTap() }
                .accessibilityIdentifier("guided-retry")
        case .quiet:
            Text(model.quietMessage.body).font(.body).multilineTextAlignment(.center)
            action(model.quietMessage.retryTitle, icon: "arrow.clockwise") { model.retryQuietAfterTap() }
                .accessibilityIdentifier("guided-retry")
            Button(model.quietMessage.laterTitle) { Task { await model.close(); dismiss() } }
                .frame(minHeight: 44)
        case .unavailable:
            Text("Go back to pick a game. This step will stay closed until its original practice rules are ready.")
                .font(.body).multilineTextAlignment(.center)
            Button("Back to games") { Task { await model.close(); dismiss() } }.frame(minHeight: 44)
        default:
            HStack(spacing: 12) {
                action("Hear again", icon: "speaker.wave.2.fill") { model.replay(slow: false) }
                    .accessibilityIdentifier("guided-replay")
                action("Slower", icon: "tortoise.fill") { model.replay(slow: true) }
                    .accessibilityIdentifier("guided-slow")
            }
            .disabled(!model.canReplay)
            .opacity(model.canReplay ? 1 : 0.45)
        }
    }

    private var echoArt: String {
        switch model.presentation {
        case .speaking: return "echo-talk"
        case .listening: return "echo-listen"
        case .checking, .quiet, .paused, .failure: return "echo-think"
        case .launching, .finished: return "echo-cheer"
        default: return "echo-welcome"
        }
    }

    private func action(_ title: String, icon: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: icon)
                .font(.system(.body, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.horizontal, 10)
                .modifier(EchoAction())
        }
        .buttonStyle(.plain)
    }
}

/// Keeps the game a child chose visible during its existing speech turns.
struct GamePracticeArtwork: View {
    let game: NativeGame
    let echoArt: String
    let height: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: height)
                .overlay(Image(game.cover).resizable().scaledToFill())
                .clipped().accessibilityHidden(true)
            HStack(spacing: 8) {
                NativeSetupArtworkImage(path: "/assets/crafted/\(echoArt).webp").frame(width: 34, height: 34)
                    .accessibilityHidden(true)
                Text(game.title).font(.system(.headline, design: .rounded).weight(.bold))
                    .accessibilityIdentifier("practice-game-title")
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 3)
            .foregroundStyle(SonaPalette.ink).background(.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 19))
    }
}
