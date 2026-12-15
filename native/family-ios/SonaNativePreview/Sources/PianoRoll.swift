import Foundation

/// The four lanes of arcade-tiles play all seven pitches. Keep distance in
/// fractions of one fall so the tempo survives rotation and iPad resizing.
struct PianoRoll {
    struct Layout {
        let width, height, laneWidth, keysY, tileWidth, tileHeight: Double

        init(_ size: CGSize) {
            width = max(80, size.width)
            height = max(220, size.height)
            laneWidth = width / 4
            keysY = height - min(140, height * 0.32)
            tileHeight = max(88, min(((laneWidth - 8) * 1.35).rounded(), ((keysY + 90) * 0.2).rounded()))
            tileWidth = min(laneWidth - 8, (tileHeight / 1.35).rounded())
        }

        func rect(_ note: Note) -> CGRect {
            let bottom = note.atRest ? keysY + 40 : note.distance * (keysY + 90) - 2
            return CGRect(x: (Double(note.lane) + 0.5) * laneWidth - tileWidth / 2,
                          y: bottom - tileHeight, width: tileWidth, height: tileHeight)
        }
    }

    struct Note {
        let pitch: Int
        let gold: Bool
        var wait: Bool
        var distance = 0.0
        var atRest = false
        var protected = false
        var star = false
        var lane: Int { [0, 0, 1, 1, 2, 3, 3][pitch] }
    }

    struct Effect {
        let note: Note
        let time: TimeInterval
        let hit: Bool
    }

    enum Tap { case played(Int), wrong, ignored }

    let song: NativeArcadeDifficulty.Song
    private let slower: NativeArcadeDifficulty.Song
    private let stage: Int
    var stageNumber: Int { stage + 1 }
    private let pitches: [Int]
    var noteCount: Int { pitches.count }
    private var next = 0
    private var untilBeat = 0.9
    private var lastHit: (lane: Int, time: TimeInterval)?
    private(set) var notes = [Note]()
    private(set) var elapsed = 0.0
    private(set) var effects = [Effect]()
    private(set) var glowAt = Array(repeating: -1.0, count: 4)
    private(set) var wrongAt = -1.0
    private(set) var streak = 0
    private(set) var longest = 0
    private(set) var pace = 1.0
    private(set) var helped = false
    private(set) var flash: (text: String, time: TimeInterval)?

    init(song: NativeArcadeDifficulty.Song, stage: Int) {
        self.song = song
        self.stage = stage
        pitches = song.notes
        slower = NativeArcadeDifficulty.songs(level: 1)[stage]
    }

    mutating func resume(streak: Int, longest: Int) {
        self.streak = streak
        self.longest = longest
    }

    /// A slip is resolved by the host's existing heart gate. Only the first
    /// expired tile is returned per frame, so a life prompt can pause the rest.
    mutating func tick(_ seconds: TimeInterval, layout: Layout, power: NativeArcadePowerEffect,
                       accessible: Bool) -> Note? {
        guard seconds >= 0, power.speed > 0 else { return nil }
        let dt = min(0.1, seconds)
        elapsed += dt
        effects.removeAll { elapsed - $0.time > 0.68 }
        if let flash, elapsed - flash.time > 0.75 { self.flash = nil }
        let timing = helped ? slower : song
        let step = dt * power.speed
        let hold = accessible || power.earnedBoost
        if !notes.contains(where: { $0.wait }) && !hold {
            untilBeat -= step
        }
        if next < pitches.count && (hold ? notes.isEmpty : untilBeat <= 0) {
            let gold = !song.finale && stage > 0 && next >= 2 && Double.random(in: 0..<1) < 0.12
            notes.append(Note(pitch: pitches[next], gold: gold, wait: song.finale || (stage == 0 && next < 3)))
            next += 1
            untilBeat = timing.beat / pace
        }
        guard !notes.isEmpty else { return nil }
        if hold {
            // Lighting a star makes this key playable immediately. A held
            // key stays lit even if the boost ends while the child considers.
            notes[0].wait = true
            notes[0].atRest = true
            if power.earnedBoost { notes[0].star = true }
        }
        if notes[0].atRest { return nil }
        for index in notes.indices {
            notes[index].distance += step * pace / timing.fall
            if notes[index].wait && layout.rect(notes[index]).maxY >= layout.keysY + 40 {
                notes[index].atRest = true
            }
        }
        if !notes[0].wait && layout.rect(notes[0]).minY >= layout.keysY + 70 {
            return notes[0]
        }
        return nil
    }

    mutating func slip(lostHeart: Bool, outOfHearts: Bool) {
        guard !notes.isEmpty else { return }
        streak = 0
        if lostHeart {
            helped = true
            pace = max(1, pace - 0.12)
            for index in notes.indices { notes[index].protected = true }
        }
        if outOfHearts {
            // A revive must resume with a playable board, even on the last
            // note. The life prompt never advances the song by itself.
            notes[0].wait = true
            notes[0].atRest = true
        } else {
            effects.append(Effect(note: notes.removeFirst(), time: elapsed, hit: false))
        }
    }

    func ready(in lane: Int, layout: Layout) -> Int? {
        notes.firstIndex { note in
            guard note.lane == lane else { return false }
            let box = layout.rect(note)
            return box.maxY > layout.keysY - 96 && box.minY < layout.keysY + 70
        }
    }

    mutating func tap(_ lane: Int, layout: Layout, startingBest: Int) -> Tap {
        guard glowAt.indices.contains(lane) else { return .ignored }
        glowAt[lane] = elapsed
        if let lastHit, lane == lastHit.lane && elapsed - lastHit.time < 0.3 { return .ignored }
        guard let index = ready(in: lane, layout: layout) else {
            wrongAt = elapsed
            streak = 0
            return .wrong
        }
        let note = notes.remove(at: index)
        lastHit = (lane, elapsed)
        streak += 1
        longest = max(longest, streak)
        if !song.finale { pace = min(1.35, pace + 0.015 + min(0.005, Double(startingBest) * 0.0001)) }
        effects.append(Effect(note: note, time: elapsed, hit: true))
        if streak == startingBest + 1 && startingBest > 0 { flash = ("New best!", elapsed) }
        else if note.gold { flash = ("GOLDEN NOTE!", elapsed) }
        else if streak.isMultiple(of: 8) { flash = ("\(streak) in a row!", elapsed) }
        return .played(note.pitch)
    }
}
