import Combine
import SwiftUI

/// Shared game controls. The board reports motor progress and never awards speech credit.
@MainActor
struct ArcadeRunSurface<Playfield: View>: View {
    let game: NativeGame
    let playing: Bool
    let hearts: Int
    let score: Int
    let onLoss: () -> Void
    let tick: (Double, NativeArcadePowerEffect) -> Void
    @ViewBuilder let playfield: () -> Playfield

    @Environment(\.guidedArcadeExit) private var close
    @Environment(\.arcadePowerEffect) private var power
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @StateObject private var frames = ArcadeFrameSource()
    @State private var ended = false

    private var active: Bool { scene == .active && power.speed > 0 && !ended }

    private var symbol: String {
        switch game {
        case .bubbles: return "circle.grid.2x2.fill"
        case .feed: return "fork.knife"
        case .soccer: return "sportscourt.fill"
        case .hoops: return "scope"
        case .stack: return "square.stack.3d.up.fill"
        case .train: return "tram.fill"
        default: return "star.fill"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ArcadeRunHeader(symbol: symbol, count: score, unit: game.scoreUnit,
                            hearts: hearts, close: { close?() })
            // Always the same height, so a new line never moves the board
            // under the child's finger.
            ArcadeBannerSlot()
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity).frame(height: 58)
            playfield()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .allowsHitTesting(active && hearts > 0)
        }
        .background(SonaPalette.paper.ignoresSafeArea())
        .overlay(ArcadeSlowGlow(on: power.slowing, reduceMotion: reduced))
        .preference(key: NativeArcadePowerBoardPreference.self,
                    value: NativeArcadePowerBoard(playing: playing, hearts: hearts, score: score))
        .onReceive(frames.timer) { _ in
            guard active else { return }
            if hearts == 0 {
                ended = true
                onLoss()
            } else {
                tick(frames.delta(), power)
            }
        }
        .onChange(of: active) { _ in frames.reset() }
        .onDisappear { frames.reset() }
    }
}

/// Keep the timer across redraws. Pausing or suspending cannot skip a turn.
private final class ArcadeFrameSource: ObservableObject {
    let timer = Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()
    private var previous: TimeInterval?

    func reset() { previous = nil }

    func delta() -> Double {
        let now = ProcessInfo.processInfo.systemUptime
        defer { previous = now }
        guard let previous else { return 0 }
        return min(1.0 / 20, max(0, now - previous))
    }
}
