#!/usr/bin/env python3
"""Run the Swift arcade session, pace and daily ledger without a microphone or UI."""
from pathlib import Path
import subprocess
import sys
import tempfile

project = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
sources = project / "SonaNativePreview/Sources"


def extract(name, start, end):
    source = (sources / (name + ".swift")).read_text()
    return source[source.index(start):source.index(end, source.index(start))]


# Compile the private class in the same Swift file as its tests. These excerpts
# include the actual event and preference types sent by the ear and the board.
host = "import Foundation\nimport Combine\n"
host += extract("GamesView", "enum NativeGame:", "struct GamesView:")
host += extract("NativeGuidedArcadeView", "struct DailyStoryMission {", "private struct DailyStoryMissionKey:")
host += extract("NativeGuidedArcadeView", "@MainActor private final class ArcadeSession:",
                "@MainActor struct NativeGuidedArcadeView")
clock = "ProcessInfo.processInfo.systemUptime }"
assert host.count(clock) == 1
host = host.replace(clock, "ProcessInfo.processInfo.systemUptime + skipped }") + "\nnonisolated(unsafe) var skipped = 0.0\n"
host += extract("NativeArcadePowerBoard", "struct NativeArcadePowerBoard:",
                "struct NativeArcadePowerBoardPreference:")
host += extract("GameSpeechGatePlan", "struct GameSayingCredit:", "@MainActor protocol GameSpeechPromptProviding")
host += r"""
struct NativeArcadeCheckpointSelection {
    let gameID: String
    var isSupported = true
    var volume: Float = 0.75
}

// Hold a specific await open so race coverage never depends on a sleep.
@MainActor final class Hold {
    var blocked: CheckedContinuation<Void, Never>?
    func wait() async { await withCheckedContinuation { blocked = $0 } }
    func release() { blocked!.resume(); blocked = nil }
}

@MainActor final class NativeArcadePowerController {
    let isCurrent: () -> Bool
    let credit: (GameSayingCredit) async throws -> Bool
    var installs = 0, starts = 0, interrupts = 0
    var listening = false
    var cues = 0
    var prepared = 0, asked = 0, said = 0
    var free = true
    var speedUpReady = true
    func prepareSpeedUp() { prepared += 1 }
    func saySpeedUp() -> Bool { asked += 1; if free { said += 1 }; return free }
    var shutdown: Hold?
    init(isCurrent: @escaping () -> Bool, credit: @escaping (GameSayingCredit) async throws -> Bool) {
        self.isCurrent = isCurrent
        self.credit = credit
    }
    func install(_ selection: NativeArcadeCheckpointSelection) { installs += 1 }
    func poll(playing: Bool) {
        if playing && !listening && installs > 0 && isCurrent() { starts += 1; listening = true }
    }
    func cancel() { listening = false }
    func interrupt() async { interrupts += 1; cancel(); await shutdown?.wait() }
    // Deliver even stale callbacks. The session must reject them independently.
    func send(_ n: Int, _ gate: UUID, game: String = "glide") async throws {
        if try await credit(.init(gateID: gate, sequence: n, gameID: game,
                                 sound: "R", word: "rrrr", position: "")) { cues += 1 }
    }
}

@MainActor private final class Owner {
    let prefs: UserDefaults
    var current = true, accept = true
    var pending: Hold?
    var requests = [GameSayingCredit]()
    var finishes = 0, leaves = 0
    var game = "glide"
    init(_ prefs: UserDefaults) { self.prefs = prefs }
    var ledger: ArcadeLedger { .init(owner: "one", defaults: prefs) }
    func session() -> ArcadeSession {
        ArcadeSession(game: NativeGame.featured.first { $0.shippingID == game }!, ledger: ledger, isCurrent: { self.current }) { saying in
            self.requests.append(saying)
            await self.pending?.wait()
            return self.accept
        }
    }
}

@main @MainActor private struct Checks {
    static var checks = 0
    static var failed = 0
    static func check(_ ok: Bool, _ message: String) {
        checks += 1
        if !ok { failed += 1; print("FAIL", message) }
    }
    static func until(_ ready: () -> Bool) async {
        let limit = ProcessInfo.processInfo.systemUptime + 3
        while !ready() {
            precondition(ProcessInfo.processInfo.systemUptime < limit, "Timed out waiting for host callback")
            await Task.yield()
        }
    }

    static func firstRun(_ player: Owner) async throws {
        let run = player.session(), ear = run.ear, gate = UUID()
        await run.install { .init(gameID: "run") }
        check(run.loadFailed && ear.installs == 0, "wrong game cannot own the microphone")
        await run.install { .init(gameID: "glide") }
        run.observe(.init())
        run.pause()
        run.observe(.init(playing: true))
        run.resume()
        try await ear.send(1, gate)
        check(run.state == .ready && run.ticket == nil && player.ledger.history.isEmpty,
              "no ticket before a real gesture")
        check(!run.loadFailed && run.volume == 0.75 && !ear.listening && player.requests.isEmpty,
              "retry installs without listening early")
        run.observe(.init(playing: true))
        let ticket = run.ticket!
        run.observe(.init(playing: true, score: 8))
        run.observe(.init(playing: true, score: 3))
        check(run.state == .playing && ticket.number == 1 && run.ticket == ticket && ear.starts == 1,
              "only the first playing report starts the mic and consumes a try")
        check(run.total == 5 && player.ledger.board(ticket.day).best("glide") == 5 && run.score == 8,
              "opening reps stay separate from the board high score")
        player.accept = false
        try await ear.send(1, gate, game: "run")
        try await ear.send(1, gate)
        player.accept = true
        try await ear.send(1, gate)
        check(player.requests.count == 1 && run.liveReps == 0 && run.pace.remaining == 0 && ear.cues == 0,
              "wrong game, rejected receipt and duplicate give no boost")
        try await ear.send(2, gate)
        try await ear.send(2, gate)
        check(player.requests.count == 2 && run.liveReps == 1 && run.pace.remaining > 0,
              "one accepted receipt produces one rep and a boost")
        run.pause()
        let elapsed = run.pace.elapsed
        run.tick()
        run.observe(.init(playing: true, score: 900))
        run.finish { player.finishes += 1 }
        try await ear.send(3, gate)
        check(run.state == .paused && !ear.listening && player.requests.count == 2 &&
              run.score == 8 && run.pace.elapsed == elapsed && player.finishes == 0,
              "paused session ignores movement, game over, sayings and clock ticks")
        run.resume()
        run.resume()
        try await ear.send(1, UUID())
        check(run.ticket == ticket && ear.starts == 2 && run.total == 7 && ear.cues == 1,
              "new capture can start a new sequence without spending another try")
        run.finish { player.finishes += 1 }
        run.finish { player.finishes += 1 }
        run.observe(.init(playing: true, score: 1000))
        try await ear.send(4, gate)
        check(!ear.listening && !ear.isCurrent() && player.finishes == 1 && run.state == .results &&
              run.total == 7 && player.requests.count == 3 && run.score == 8,
              "results freeze both scores and resolve only once")
        let close = Hold()
        ear.shutdown = close
        for _ in 0..<2 { run.leave { player.leaves += 1 } }
        await until { close.blocked != nil }
        check(player.leaves == 0 && run.state == .leaving && ear.interrupts == 1,
              "one navigation waits for microphone teardown")
        close.release()
        await until { player.leaves == 1 }
        check(run.state == .results, "failed replay can return to the previous result")
    }

    static func replay(_ player: Owner) async throws {
        let run = player.session()
        run.observe(.init(playing: true))
        await run.install { .init(gameID: "glide") }
        let ticket = run.ticket!
        check(run.ear.listening && ticket.number == 2 && run.liveReps == 0 && run.score == 0 &&
              player.ledger.board(ticket.day).best("glide") == 7,
              "load after a gesture starts listening and retry preserves the saved best")
        let gate = UUID(), save = Hold()
        player.pending = save
        let inFlight = Task { try await run.ear.send(1, gate) }
        await until { save.blocked != nil }
        try await run.ear.send(1, gate)
        run.pause()
        save.release()
        try await inFlight.value
        player.pending = nil
        check(run.total == 6 && run.pace.remaining == 0 && player.requests.count == 4,
              "an in-flight duplicate is ignored and a successful write while paused only adds a rep")
        run.resume()
        let load = Hold()
        let lateLoad = Task { await run.install { await load.wait(); return .init(gameID: "glide", volume: 0) } }
        await until { load.blocked != nil }
        player.pending = save
        let last = Task { try await run.ear.send(2, gate) }
        await until { save.blocked != nil }
        run.finish { player.finishes += 1 }
        load.release()
        save.release()
        await lateLoad.value
        try await last.value
        player.pending = nil
        check(!run.ear.listening && run.ear.installs == 1 && run.volume == 0.75,
              "late target cannot replace the finished session's audio state")
        check(run.total == 7 && run.pace.remaining == 0 && player.finishes == 2,
              "a saying submitted before the loss can settle without boosting results")
        let scores = player.ledger.board(ticket.day).games["glide"] ?? []
        check(scores.map(\.reps) == [7, 7] && scores.last?.id == ticket.id,
              "both tries retain the opening five and two accepted live reps each")
        let practice = player.session()
        await practice.install { .init(gameID: "glide") }
        practice.observe(.init(playing: true, score: 19))
        let practiceGate = UUID()
        for n in 1...5 { try await practice.ear.send(n, practiceGate) }
        let board = player.ledger.board(ticket.day)
        check(practice.ticket != nil && practice.ticket?.number == nil && practice.total == 10 &&
              practice.ear.listening && practice.pace.remaining > 0 && player.requests.count == 10,
              "practice still counts real reps after two record tries")
        check(board.left("glide") == 0 && board.best("glide") == 7 && board.total == 7,
              "a stronger practice run leaves ranked scores untouched")
        practice.leave { player.leaves += 1 }
        await until { player.leaves == 2 }
        check(!practice.ear.listening && player.finishes == 2, "early exit is not a game result")
    }

    static func stale(_ player: Owner) async throws {
        player.game = "rise"
        let run = player.session(), gate = UUID(), save = Hold()
        await run.install { .init(gameID: "rise") }
        run.observe(.init(playing: true))
        player.pending = save
        let send = Task { try await run.ear.send(1, gate, game: "rise") }
        await until { save.blocked != nil }
        player.current = false
        save.release()
        try await send.value
        player.pending = nil
        let before = player.requests.count
        try await run.ear.send(2, gate, game: "rise")
        run.finish { player.finishes += 1 }
        run.pause()
        run.resume()
        run.observe(.init(playing: true, score: 55))
        let oldDay = run.ticket!.day
        let sibling = ArcadeLedger(owner: "two", defaults: player.prefs)
        check(!run.ear.isCurrent() && !run.ear.listening && run.state == .paused &&
              run.score == 0 && run.liveReps == 0 && run.pace.remaining == 0 &&
              player.requests.count == before && player.finishes == 2,
              "profile change rejects pending and future updates")
        check(player.ledger.board(oldDay).best("rise") == 5 && sibling.history.isEmpty,
              "neither player inherits an unverified late result")
    }

    /// Echo says the game is getting faster at 15 seconds, then every other
    /// speed-up, never while the child's sound is slowing it.
    static func speedUps(_ prefs: UserDefaults) async throws {
        func play(_ run: ArcadeSession, _ seconds: Double) {
            for _ in 0..<Int(seconds * 4) { skipped += 0.25; run.tick() }
        }
        let player = Owner(prefs), run = player.session(), gate = UUID()
        await run.install { .init(gameID: "glide") }
        check(run.ear.prepared == 1, "the line is fetched before it is needed")
        play(run, 20)
        check(run.ear.asked == 0, "nothing is said before the first move")
        run.observe(.init(playing: true))
        play(run, 14)
        check(run.ear.said == 0, "nothing before the first speed-up")
        play(run, 2)
        check(run.ear.said == 1, "said at the first speed-up")
        play(run, 27)
        check(run.ear.said == 1, "and not at every one")
        try await run.ear.send(1, gate)
        play(run, 5)
        check(run.pace.remaining > 0 && run.ear.asked == 1, "never while the sound is slowing the game")
        play(run, 4)
        check(run.ear.said == 2, "said once the slowdown is over")
        run.ear.free = false
        play(run, 28)
        let tries = run.ear.asked
        check(run.ear.said == 2 && tries > 2, "it waits for a quiet moment")
        run.pause(); play(run, 60)
        check(run.ear.asked == tries, "a paused game says nothing")
        run.resume(); run.ear.free = true; play(run, 1)
        check(run.ear.said == 3, "and says it then")
        play(run, 400)
        let last = run.ear.said
        check(last > 5 && !run.pace.climbing, "it keeps saying so while the speed climbs")
        play(run, 200)
        check(run.ear.said == last, "and stops once the speed does")
        run.finish {}
        play(run, 60)
        check(run.ear.said == last, "nothing after the game is over")
        // A line that loads late waits for the next real speed-up.
        let slow = player.session()
        slow.ear.speedUpReady = false
        await slow.install { .init(gameID: "glide") }
        slow.observe(.init(playing: true))
        play(slow, 25)
        slow.ear.speedUpReady = true
        play(slow, 4)
        check(slow.ear.said == 0, "a late line is not said mid-step")
        play(slow, 2)
        check(slow.ear.said == 1 && slow.pace.steppedUp, "it is said as the game next speeds up")
        play(slow, 27)
        check(slow.ear.said == 1, "then every other speed-up, as before")
        play(slow, 3)
        check(slow.ear.said == 2, "and on time")
        let soon = player.session()
        soon.ear.speedUpReady = false
        await soon.install { .init(gameID: "glide") }
        soon.observe(.init(playing: true))
        play(soon, 16)
        soon.ear.speedUpReady = true
        play(soon, 1)
        check(soon.ear.said == 1, "a line that lands just after the speed-up is still said")
        player.game = "dino"
        let dig = player.session()
        await dig.install { .init(gameID: "dino") }
        dig.observe(.init(playing: true))
        play(dig, 90)
        check(dig.ear.prepared == 0 && dig.ear.asked == 0, "Dino Dig never speeds up")
    }

    static func restoredGames(_ prefs: UserDefaults) async throws {
        let player = Owner(prefs)
        player.ledger.erase()
        for game in [NativeGame.bubbles, .feed, .soccer, .hoops, .stack, .train] {
            let id = game.shippingID
            player.game = id
            let run = player.session(), gate = UUID()
            await run.install { .init(gameID: id) }
            run.observe(.init(playing: false, hearts: 3, score: 0))
            check(run.ticket == nil && !run.ear.listening, "\(id) spends no try before input")
            run.observe(.init(playing: true, hearts: 3, score: 1))
            let ticket = run.ticket!
            run.observe(.init(playing: true, hearts: 2, score: 12))
            check(run.ear.listening && run.score == 12 && run.total == 5 && run.pace.remaining == 0,
                  "\(id) motor success never adds speech credit")
            try await run.ear.send(1, gate, game: "glide")
            check(run.liveReps == 0, "\(id) rejected an unrelated sound receipt")
            try await run.ear.send(1, gate, game: id)
            try await run.ear.send(1, gate, game: id)
            check(run.liveReps == 1 && run.pace.remaining > 0, "\(id) boosts once per accepted receipt")
            run.pause()
            try await run.ear.send(2, gate, game: id)
            check(!run.ear.listening && run.liveReps == 1, "\(id) pause suspends the microphone")
            run.resume()
            try await run.ear.send(3, gate, game: id)
            check(run.ticket == ticket && run.total == 7 && run.ear.cues == 1,
                  "\(id) refreshes help without taking a second try or replaying audio")
            var endings = 0
            run.observe(.init(playing: true, hearts: 0, score: 12))
            run.finish { endings += 1 }
            run.finish { endings += 1 }
            try await run.ear.send(4, gate, game: id)
            check(endings == 1 && !run.ear.listening && run.total == 7 &&
                  player.ledger.board(ticket.day).best(id) == 7, "\(id) closes once and ignores late callbacks")
        }
    }

    static func stories(_ prefs: UserDefaults) async throws {
        let player = Owner(prefs)
        player.ledger.erase()
        let goals: [(NativeGame, Int)] = [(.glide, 3), (.sprint, 3), (.rise, 4), (.tiles, 5), (.slice, 4), (.dino, 8)]
        check(Set(goals.map { $0.0 }) == Set(NativeGame.featured.filter { DailyStoryMission.goal($0) > 0 }),
              "every playable story has a supported mission")
        for (game, goal) in goals {
            player.game = game.shippingID
            let run = player.session()
            var events = [String]()
            let mission = DailyStoryMission(game: game) { events.append("story") }
            let wrong = DailyStoryMission(game: game == .glide ? .rise : .glide) { events.append("wrong") }
            let complete = { (won: Bool) in events.append(won ? "win" : "lost") }
            check(DailyStoryMission.goal(game) == goal && DailyStoryMission.instruction(game).contains(String(goal)),
                  "\(game) missing or incorrect mission")
            await run.install { .init(gameID: game.shippingID) }
            run.observe(.init(playing: true, score: 100), mission: wrong)
            run.observe(.init(score: 100), mission: mission)
            run.observe(.init(playing: true, hearts: 0, score: 100), mission: mission)
            run.boardCompleted { complete(true) }
            check(run.state == .ready && run.score == 0 && run.ticket == nil && run.repCount(for: mission) == 0 &&
                  events.isEmpty && !run.ear.listening, "\(game) wrong or inactive board cannot start a mission")
            run.observe(.init(playing: true, score: 1), mission: mission)
            let ticket = run.ticket!
            check(run.total == 0 && ticket.number == nil && run.ear.listening && player.ledger.history.isEmpty,
                  "\(game) no unearned charge or ranked try for a story")
            let gate = UUID()
            for n in 1...8 { try await run.ear.send(n, gate, game: game.shippingID) }
            try await run.ear.send(8, gate, game: game.shippingID)
            run.observe(.init(playing: true, score: goal - 1), mission: mission)
            run.boardCompleted { complete(true) }
            run.observe(.init(playing: true, score: goal))
            run.observe(.init(playing: true, score: goal), mission: wrong)
            run.pause()
            run.observe(.init(playing: true, score: goal), mission: mission)
            run.resume()
            check(run.state == .playing && run.score == goal - 1 && run.total == 8 && events.isEmpty &&
                  player.ledger.board(ticket.day).left(game.shippingID) == 2 && player.ledger.history.isEmpty,
                  "\(game) no win from speech, pause, stale preference or early callback")
            run.observe(.init(playing: true, score: goal), mission: mission)
            if game == .dino {
                check(run.state == .playing && events.isEmpty, "Dino must finish its save and roar")
                run.boardCompleted { complete(true) }
            }
            run.finish { complete(false) }
            run.boardCompleted { complete(true) }
            run.observe(.init(playing: true, score: 100), mission: mission)
            run.leave { events.append("leave") }
            try await run.ear.send(9, gate, game: game.shippingID)
            check(run.state == .storyWon && run.total == 8 && run.score == goal && !run.ear.listening &&
                  !run.ear.isCurrent() && events.isEmpty, "\(game) win freezes before any result or extra score")
            let close = Hold()
            run.ear.shutdown = close
            let task = Task {
                await run.handOffStory(flush: { events.append("flush") }, onFinish: complete)
            }
            await until { close.blocked != nil }
            await run.handOffStory(flush: { events.append("duplicate") }, onFinish: complete)
            check(events.isEmpty && run.ear.interrupts == 1, "\(game) handoff waits for one microphone shutdown")
            close.release()
            await task.value
            await run.handOffStory(flush: { events.append("duplicate") }, onFinish: complete)
            check(events == ["flush", "win", "story"] && player.ledger.history.isEmpty,
                  "\(game) flush, finish, and continue story exactly once")
        }

        player.game = "glide"
        var wins = 0, losses = 0, replays = 0
        let mission = DailyStoryMission(game: .glide) { wins += 1 }
        let loss = player.session()
        loss.observe(.init(playing: true, score: 2), mission: mission)
        loss.observe(.init(playing: false, hearts: 0, score: 3), mission: mission)
        for _ in 0..<2 { loss.finish { losses += 1 } }
        loss.observe(.init(playing: true, score: 3), mission: mission)
        await loss.handOffStory(flush: {}, onFinish: { _ in wins += 1 })
        check(loss.state == .results && wins == 0 && losses == 1 && loss.score == 2,
              "loss never advances the story")
        loss.leave { replays += 1 }
        await until { replays == 1 }
        let retry = player.session()
        retry.observe(.init(playing: true), mission: mission)
        check(retry.total == 0 && retry.score == 0 && retry.ticket != loss.ticket, "fresh story retry")
        retry.observe(.init(playing: true, score: 3), mission: mission)
        let flush = Hold()
        let handoff = Task { await retry.handOffStory(flush: { await flush.wait() }, onFinish: { _ in wins += 1 }) }
        await until { flush.blocked != nil }
        player.current = false
        flush.release()
        await handoff.value
        check(wins == 0 && player.ledger.history.isEmpty, "stale player cannot finish or advance after flush")
        player.current = true
        let ordinary = player.session()
        ordinary.observe(.init(playing: true, score: 10))
        check(ordinary.state == .playing && ordinary.total == 5 && ordinary.ticket?.number == 1,
              "normal game still counts its charge, reserves first try and runs past story goal")
        player.game = "dino"
        let dino = player.session()
        dino.observe(.init(playing: true, score: 8))
        dino.boardCompleted { wins += 1 }
        check(dino.state == .results && wins == 1, "ordinary Dino completion keeps the result screen")
    }

    static func main() async throws {
        let suite = "test.sona.session.\(UUID())"
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let owner = Owner(prefs)
        try await firstRun(owner)
        try await replay(owner)
        try await stale(owner)
        try await restoredGames(prefs)
        try await stories(prefs)
        try await speedUps(prefs)
        print("ArcadeSession", checks, "checks,", failed, "failures")
        if failed > 0 { exit(1) }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="sona-arcade-session-") as folder:
    tmp = Path(folder)
    fixture = tmp / "Session.swift"
    fixture.write_text(host)
    binary = tmp / "test"
    subprocess.run(["swiftc", "-module-cache-path", tmp / "modules", "-parse-as-library",
                    sources / "DailyArcade.swift", sources / "NativeArcadeRun.swift", fixture,
                    "-o", binary], check=True)
    subprocess.run([binary], check=True, timeout=30)
