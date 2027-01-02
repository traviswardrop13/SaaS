import AVFoundation
import Combine
import SwiftUI
import UIKit

/// Plays a moving game's cue and its tap in the hand. The buzz always comes;
/// the sound only when the listener says it is not hearing a voice.
@MainActor final class ArcadeCuePlayer: ObservableObject {
    private var players: [ArcadeCue: AVAudioPlayer] = [:]
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)

    /// Name the cues a game uses, and no other can play in it.
    func prepare(_ cues: [ArcadeCue] = ArcadeCue.all) async {
        light.prepare()
        guard players.isEmpty else { return }
        let waves = await Task.detached(priority: .utility) {
            cues.map { ($0, $0.wave) }
        }.value
        guard !Task.isCancelled else { return }
        for (cue, wave) in waves where players[cue] == nil {
            players[cue] = try? AVAudioPlayer(data: wave)
            players[cue]?.prepareToPlay()
        }
    }

    /// A tap is felt in the hand and makes no sound.
    func tap() { light.impactOccurred(intensity: 0.4) }

    func play(_ cue: ArcadeCue, volume: Float?, allowed: @MainActor (TimeInterval) -> Bool) {
        switch cue {
        case .bump: medium.impactOccurred()
        case .push, .gold: light.impactOccurred(intensity: 0.65)
        case .star: light.impactOccurred(intensity: 0.4)
        case .slash, .slow, .cheer: break
        }
        // Not ready yet means no sound this time. Asking the listener to
        // stop for a sound that never comes would only cost the child a try.
        guard let volume, volume.isFinite, volume > 0, let player = players[cue],
              allowed(cue.duration) else { return }
        player.currentTime = 0
        player.volume = min(1, volume)
        player.play()
    }
}

private struct ArcadeCueGateKey: EnvironmentKey {
    static let defaultValue: @MainActor (TimeInterval) -> Bool = { _ in true }
}

extension EnvironmentValues {
    /// Asked before each cue: how long it is.
    var mayPlayArcadeCue: @MainActor (TimeInterval) -> Bool {
        get { self[ArcadeCueGateKey.self] }
        set { self[ArcadeCueGateKey.self] = newValue }
    }
}

/// A gold edge around the game for as long as the child's sound is slowing it.
struct ArcadeSlowGlow: View {
    let on: Bool
    let reduceMotion: Bool

    var body: some View {
        let gold = Color(red: 1, green: 0.86, blue: 0.35)
        ZStack {
            // No blur: redrawing one over the whole moving board costs frames.
            Rectangle().strokeBorder(gold.opacity(0.18), lineWidth: 18)
            Rectangle().strokeBorder(gold.opacity(0.32), lineWidth: 11)
            Rectangle().strokeBorder(gold, lineWidth: 5)
        }
        .opacity(on ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: on)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
