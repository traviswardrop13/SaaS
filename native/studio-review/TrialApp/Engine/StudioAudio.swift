#if DEBUG || SONA_STUDIO
import SwiftUI
import AVFoundation

/// The enclosing turn owns the sound so it can stop every tone synchronously
/// before the narrator or the next practice turn starts. No session mutation.
@MainActor final class StudioQuestSound: ObservableObject {
    private var active: [AVAudioPlayer] = []
    private var cache: [Int:Data] = [:]
    private(set) var generation = 0

    func play(_ note: QuestBand.Note, volume: Float?, generation expected: Int) {
        guard generation == expected, let volume, volume.isFinite, volume > 0 else { return }
        active.removeAll { !$0.isPlaying }
        if active.count >= 4 { active.removeFirst().stop() }
        let id = note.instrument * 5 + note.key
        let bytes = cache[id] ?? StudioQuestSynth.wave(voice:note.instrument,key:note.key)
        cache[id] = bytes
        guard let tone = try? AVAudioPlayer(data:bytes) else { return }
        tone.volume = min(volume,1) * 0.72
        if tone.play() { active.append(tone) }
    }

    func stop() {
        generation &+= 1
        active.forEach { $0.stop() }
        active.removeAll()
    }
}

private struct QuestSoundKey: EnvironmentKey { static let defaultValue: StudioQuestSound? = nil }
private struct QuestVolumeKey: EnvironmentKey { static let defaultValue: Float? = nil }
extension EnvironmentValues {
    var studioQuestSound: StudioQuestSound? {
        get { self[QuestSoundKey.self] }
        set { self[QuestSoundKey.self] = newValue }
    }
    var studioQuestVolume: Float? {
        get { self[QuestVolumeKey.self] }
        set { self[QuestVolumeKey.self] = newValue }
    }
}

struct QuestBand {
    struct Note: Equatable {
        let key: Int
        let instrument: Int
        let duration: Double
    }


}
#endif
