import Foundation
import CoreGraphics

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
        let phrase: Int
        let gold: Bool
        var distance = 0.0
        var atRest = false
        var lane: Int { [0, 0, 1, 1, 2, 3, 3][pitch] }
    }

    struct Effect {
        let note: Note
        let time: TimeInterval
        let hit: Bool
    }

    enum Tap { case played(Int), wrong, ignored }

    // Use a common clock across phrase boundaries. The next melody is just
    // the next note on the roll, including the former untimed finale.
    private let songs: [NativeArcadeDifficulty.Song]
    private let pitches: [[Int]]
    private let beat, fall: TimeInterval
    private var phrase: Int
    private var next = 0
    private var untilBeat = 0.0
    private var lastHit: (lane: Int, time: TimeInterval)?
    private(set) var started = false
    private(set) var notes = [Note]()
    private(set) var effects = [Effect]()
    private(set) var elapsed = 0.0
    private(set) var glowAt = Array(repeating: -1.0, count: 4)
    private(set) var wrongAt = -1.0
    private(set) var streak = 0
    private(set) var longest = 0
    private(set) var flash: (text: String, time: TimeInterval)?
    private var untimed = false

    var song: NativeArcadeDifficulty.Song { songs[notes.first?.phrase ?? phrase] }

    init(song: NativeArcadeDifficulty.Song, stage: Int, level: Int = 1) {
        let playlist = NativeArcadeDifficulty.songs(level: level)
        songs = playlist
        pitches = playlist.map(\.notes)
        phrase = stage % playlist.count
        beat = song.beat
        fall = song.fall
        appendNote(atRest: true)
    }

    private mutating func appendNote(distance: Double = 0, atRest: Bool = false) {
        let line = pitches[phrase]
        notes.append(Note(pitch: line[next], phrase: phrase, gold: next == line.count - 1,
                          distance: distance, atRest: atRest))
        next += 1
        if next >= line.count {
            next = 0
            phrase = (phrase + 1) % songs.count
        }
    }

    mutating func resume(streak: Int, longest: Int) {
        self.streak = streak
        self.longest = longest
    }

    /// A run begins on the first correct key. Hold only for the first gesture
    /// or an accessibility setting, never because the microphone is active.
    mutating func tick(_ seconds: TimeInterval, layout: Layout, power: NativeArcadePowerEffect,
                       accessible: Bool) -> Note? {
        guard seconds >= 0, power.speed > 0 else { return nil }
        let dt = min(0.1, seconds)
        elapsed += dt
        effects.removeAll { elapsed - $0.time > 0.68 }
        if let flash, elapsed - flash.time > 0.75 { self.flash = nil }
        untimed = accessible
        guard started else { return nil }
        if untimed {
            if notes.isEmpty { appendNote(atRest: true) }
            notes[0].atRest = true
            return nil
        }
        if notes.first?.atRest == true { return nil }
        let step = dt * power.speed
        untilBeat -= step
        for index in notes.indices { notes[index].distance += step / fall }
        while untilBeat <= 0 {
            appendNote(distance: -untilBeat / fall)
            untilBeat += beat
        }
        guard let first = notes.first, layout.rect(first).minY >= layout.keysY + 70 else { return nil }
        return first
    }

    mutating func slip() {
        guard !notes.isEmpty else { return }
        streak = 0
        effects.append(Effect(note: notes.removeFirst(), time: elapsed, hit: false))
    }

    func ready(in lane: Int, layout: Layout) -> Int? {
        guard let first = notes.first, first.lane == lane else { return nil }
        let box = layout.rect(first)
        return box.maxY > layout.keysY - 96 && box.minY < layout.keysY + 70 ? 0 : nil
    }

    mutating func tap(_ lane: Int, layout: Layout, startingBest: Int) -> Tap {
        guard glowAt.indices.contains(lane) else { return .ignored }
        if let lastHit, lane == lastHit.lane && elapsed - lastHit.time < 0.08 { return .ignored }
        glowAt[lane] = elapsed
        guard let index = ready(in: lane, layout: layout) else {
            // Wrong taps break a streak. Only letting a tile fall past its
            // mark can cost a heart, so the same mistake can't cost twice.
            wrongAt = elapsed
            streak = 0
            return .wrong
        }
        let note = notes.remove(at: index)
        lastHit = (lane, elapsed)
        streak += 1
        longest = max(longest, streak)
        effects.append(Effect(note: note, time: elapsed, hit: true))
        if streak == startingBest + 1 && startingBest > 0 { flash = ("New best!", elapsed) }
        else if note.gold { flash = ("Golden note!", elapsed) }
        else if streak.isMultiple(of: 8) { flash = ("\(streak) in a row!", elapsed) }
        if !started || note.atRest {
            started = true
            if untimed {
                if notes.isEmpty { appendNote(atRest: true) }
                notes[0].atRest = true
            } else {
                // Queue enough notes that the next one arrives on beat two.
                let line = (layout.keysY + 2) / (layout.keysY + 90)
                for i in notes.indices { notes[i].distance = line - Double(i + 1) * beat / fall }
                untilBeat = Double(notes.count + 1) * beat - line * fall
                while untilBeat <= 0 {
                    appendNote(distance: -untilBeat / fall)
                    untilBeat += beat
                }
            }
        }
        return .played(note.pitch)
    }
}
