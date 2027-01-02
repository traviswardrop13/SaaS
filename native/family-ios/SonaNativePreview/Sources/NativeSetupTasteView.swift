#if canImport(UIKit)
import Combine
import SwiftUI
import SonaSpeechCore

/// The one try in setup: the child says their sound and a watermelon splits.
/// It uses the games' own ear and its rules. Nothing said here is a rep, is
/// saved or leaves the phone, and no answer is ever needed to go on.
@MainActor final class NativeSetupTaste: ObservableObject {
    enum Phase: Equatable { case waiting, opening, listening, heard, blocked }
    @Published private(set) var phase = Phase.waiting
    /// The sound as a child says it, such as "rrrr".
    @Published private(set) var text = ""
    /// Nobody has been heard for a while.
    @Published private(set) var slow = false
    private var selection: NativeArcadeCheckpointSelection?
    private var ear: NativeArcadePowerController?
    private var watching: AnyCancellable?
    private var helper: Task<Void, Never>?
    private var visit = UUID()
    private var live = false

    /// Called each time the page opens: the parent may have changed the sound.
    func open(load: @escaping () async throws -> NativeArcadeCheckpointSelection) {
        close()
        phase = .waiting; selection = nil
        let token = visit
        Task { [weak self] in
            let found = try? await load()
            guard let self, self.visit == token else { return }
            self.selection = found
            self.text = found?.bare.text ?? ""
            if found == nil { self.phase = .blocked }
        }
    }

    /// Only ever from the grown-up's tap on the microphone.
    func listen() {
        guard phase == .waiting || phase == .blocked, let selection else { return }
        phase = .opening; slow = false; live = true
        let token = visit, old = ear
        let ear = NativeArcadePowerController(
            isCurrent: { [weak self] in self?.live == true && self?.visit == token },
            credit: { [weak self] _ in self?.heardIt(token); return false },
            speedUpLine: { choice in NativeArcadeCheckpointAudio().bareTake(selection: choice).map { [$0] } ?? [] })
        self.ear = ear
        watching = ear.$phase.dropFirst().sink { [weak self] next in
            Task { @MainActor in self?.earChanged(next, token) }
        }
        Task { [weak self] in
            await old?.interrupt()
            guard let self, self.live, self.visit == token else { return }
            ear.install(selection)
            ear.poll(playing: true)
        }
    }

    private func earChanged(_ next: NativeArcadePowerController.Phase, _ token: UUID) {
        guard visit == token, live, phase != .heard else { return }
        switch next {
        case .listening where phase == .opening:
            phase = .listening
            helper = Task { [weak self] in
                // Rachel's own recording first, so the child has a sound to copy.
                self?.ear?.prepareSpeedUp()
                for _ in 0..<12 {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    guard !Task.isCancelled, let ear = self?.ear else { return }
                    if ear.saySpeedUp() { break }
                }
                try? await Task.sleep(nanoseconds: 7_000_000_000)
                guard !Task.isCancelled, self?.phase == .listening else { return }
                self?.slow = true
            }
        case .unavailable: stop(.blocked)
        case .interrupted: stop(.waiting)
        default: break
        }
    }

    private func heardIt(_ token: UUID) {
        guard visit == token, live, phase != .heard else { return }
        // Let the ear finish this answer before it is closed.
        Task { [weak self] in
            guard let self, self.visit == token, self.live else { return }
            self.stop(.heard)
        }
    }

    private func stop(_ next: Phase) {
        live = false; slow = false
        helper?.cancel(); helper = nil
        watching = nil
        ear?.cancel()
        phase = next
    }

    /// Leaving the page, or the app going to the background.
    func close() {
        let won = phase == .heard
        visit = UUID()
        stop(won ? .heard : .waiting)
    }
    func interrupt() async {
        close()
        await ear?.interrupt()
    }

    #if DEBUG
    /// For review pictures only.
    func show(_ phase: Phase, text: String) { self.phase = phase; self.text = text }
    #endif
}

struct NativeSetupTasteView: View {
    @ObservedObject var taste: NativeSetupTaste
    let childName: String
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.setupZoom) private var zoom
    @State private var pulse = false

    private var heard: Bool { taste.phase == .heard }
    private var title: String { heard ? "\(childName)’s voice\ndid that!" : "Try it together!" }
    private var line: String {
        switch taste.phase {
        case .blocked: return "Turn on the microphone in your phone’s Settings, or skip this."
        case .listening: return taste.slow ? "Say it a little longer: \(taste.text)" : "Your turn! Say \(taste.text)"
        case .heard: return " "
        default: return "Say the sound to slice the fruit."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SetupTitle(text: title, compact: compact)
            Text(line).font(.system(.title3, design: .rounded).weight(.bold))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
                .accessibilityAddTraits(.updatesFrequently).accessibilityIdentifier("setup-taste-status")
            fruit.frame(maxHeight: .infinity)
            HStack(alignment: .bottom, spacing: 4) {
                SetupPicture(name: heard ? "echo-cheer" : "echo-talk")
                    .frame(maxWidth: zoom * (compact ? 138 : 190))
                if !heard {
                    VStack(spacing: zoom * (compact ? 20 : 28)) {
                        if !taste.text.isEmpty { SetupBubble(text: taste.text, size: compact ? 42 : 54) }
                        microphone
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundColor(.white)
        .animation(still ? nil : .spring(response: 0.5, dampingFraction: 0.7), value: taste.phase)
    }

    private var fruit: some View {
        GeometryReader { area in
            let side = max(60, min(area.size.width * 0.72, area.size.height * 0.92))
            ZStack {
                half(top: true, side: side)
                half(top: false, side: side)
                if heard {
                    Capsule().fill(Color.white).frame(width: area.size.width * 1.15, height: 7)
                        .rotationEffect(.degrees(-29)).shadow(color: .white, radius: 8)
                        .transition(.scale(scale: 0.05, anchor: .leading).combined(with: .opacity))
                    Image("flying-star").resizable().scaledToFit().frame(width: side * 0.24)
                        .offset(x: -side * 0.6, y: side * 0.3).transition(.scale)
                    Image("flying-star").resizable().scaledToFit().frame(width: side * 0.19)
                        .offset(x: side * 0.6, y: -side * 0.34).transition(.scale)
                }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
        .accessibilityHidden(true)
    }

    private func half(top: Bool, side: CGFloat) -> some View {
        Image("fruit-watermelon").resizable().scaledToFit().frame(width: side, height: side)
            .clipShape(FruitHalf(top: top))
            .shadow(color: SetupStage.ink.opacity(0.28), radius: 9, y: 8)
            .offset(x: heard ? (top ? -16 : 16) : 0, y: heard ? (top ? -24 : 24) : 0)
            .rotationEffect(.degrees(heard ? (top ? -5 : 5) : 0))
    }

    private struct FruitHalf: Shape {
        let top: Bool
        func path(in rect: CGRect) -> Path {
            let left = CGPoint(x: 0, y: rect.height * 0.78), right = CGPoint(x: rect.width, y: rect.height * 0.22)
            var path = Path()
            path.move(to: left); path.addLine(to: right)
            path.addLine(to: CGPoint(x: rect.width, y: top ? 0 : rect.height))
            path.addLine(to: CGPoint(x: 0, y: top ? 0 : rect.height))
            path.closeSubpath()
            return path
        }
    }

    private var microphone: some View {
        let side: CGFloat = zoom * (compact ? 76 : 92)
        let listening = taste.phase == .listening
        return Button { taste.listen() } label: {
            Image(systemName: "mic.fill").font(.system(size: side * 0.42, weight: .bold)).foregroundColor(.white)
                .frame(width: side, height: side)
                .background(Circle().fill(SetupStage.color(0xf25a34)))
                .background(Circle().fill(Color.white.opacity(0.55)).padding(-11))
                .background(Circle().fill(Color.white.opacity(0.28)).padding(-24)
                    .scaleEffect(listening && pulse ? 1.16 : 1))
        }
        .buttonStyle(.plain)
        .disabled(taste.phase == .opening || listening)
        .padding(.bottom, 22)
        .onChange(of: listening) { on in
            guard !still else { return }
            if on { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulse = true } }
            else { withAnimation(.default) { pulse = false } }
        }
        .accessibilityLabel(listening ? "Echo is listening" : "Turn on the microphone and try it")
        .accessibilityIdentifier("setup-taste-microphone")
    }
}
#endif
