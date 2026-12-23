import SwiftUI

/// A native move boundary. The host enables the board only after the
/// current spoken turn has been accepted and persisted.
struct NativeSpeechGameProgress {
    let count: Int
    let advance: () -> Void
    let isHelpActive: Bool
    private let enabled: Bool
    private let stillCurrent: () -> Bool
    // Gesture callbacks may run twice before SwiftUI updates the environment.
    var isMoveActive: Bool { enabled && stillCurrent() }
    // Preview boards can enable interaction without having a spoken turn.
    // Recheck the live owner on every read, including delayed gestures.
    private let voicePower: () -> Bool
    var hasVoicePower: Bool { isMoveActive && !isHelpActive && voicePower() }
    let wordIndex: Int?
    let isSimple: Bool
    let effectsVolume: Float?
    /// true only after the full same-word ask, false after cleanup/return.
    let requestHelp: ((@escaping (Bool) -> Void) -> Bool)?

    init(count: Int, advance: @escaping () -> Void, isHelpActive: Bool = false, isMoveActive: Bool = true, wordIndex: Int? = nil,
         isSimple: Bool = false, effectsVolume: Float? = nil,
         voicePower: @escaping () -> Bool = { false },
         stillCurrent: @escaping () -> Bool = { true },
         requestHelp: ((@escaping (Bool) -> Void) -> Bool)? = nil) {
        self.count = count; self.advance = advance
        self.isHelpActive = isHelpActive; self.enabled = isMoveActive
        self.voicePower = voicePower
        self.stillCurrent = stillCurrent
        self.wordIndex = wordIndex; self.isSimple = isSimple
        self.effectsVolume = effectsVolume; self.requestHelp = requestHelp
    }
}

private struct NativeSpeechGameKey: EnvironmentKey {
    static let defaultValue: NativeSpeechGameProgress? = nil
}

extension EnvironmentValues {
    var speechGameProgress: NativeSpeechGameProgress? {
        get { self[NativeSpeechGameKey.self] }
        set { self[NativeSpeechGameKey.self] = newValue }
    }
}
