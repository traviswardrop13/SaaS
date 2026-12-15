// swiftc -DDEBUG SonaNativePreview/Sources/StudioRideLogic.swift tests/StudioRideChecks.swift -o /tmp/sona-ride && /tmp/sona-ride
import Foundation

@main struct StudioRideChecks {
    static func main() throws {
        for level in 0...2 {
            for iteration in 0..<250 {
                let stage = iteration % 6
                var kit = StudioRideKit(level: level, stage: stage)
                precondition(kit.count <= (level == 0 ? 2 : 6))
                precondition(!kit.solved && kit.tray.sorted() == Array(0..<kit.count))
                precondition(kit.tray != kit.tray.sorted())
                for i in kit.tray {
                    kit.put(i, at: i - 1)
                    precondition(!kit.placed.contains(i))
                    kit.put(i, at: i)
                    precondition(kit.placed.contains(i))
                }
                precondition(kit.solved)
                var trail = StudioRideTrail(level: level, stage: stage)
                precondition(!trail.solved && Set(trail.stations).count == level + 2)
                precondition(trail.blocked.isDisjoint(with: trail.stations))
                let home = trail.current
                trail.walk(-1)
                trail.walk(100)
                precondition(trail.current == home)
                trail.walk(trail.hint!)
                trail.undo()
                precondition(trail.current == home && trail.earned == 0)
                for _ in 0..<40 {
                    if trail.solved { break }
                    trail.walk(trail.neighbors(of: trail.current).randomElement()!)
                }
                for _ in 0..<100 {
                    if trail.solved { break }
                    guard let hint = trail.hint else { fatalError("Dead end") }
                    let last = trail.current
                    trail.walk(hint)
                    precondition(trail.current != last)
                }
                precondition(trail.solved && trail.earned == level + 2)
                let final = trail.route
                trail.undo()
                precondition(final == trail.route)
                var race = StudioRideRace(level: level, stage: stage)
                precondition(race.goals.count <= 5 && race.goals.count >= 3)
                precondition(race.goals.first != 1)
                precondition(zip(race.goals.dropFirst(), race.goals).allSatisfy { $0 != $1 })
                for _ in 0..<300 { race.tick(0.1) }
                precondition(race.collected == 0)
                race.steer(-1, instant: true)
                race.steer(5, instant: true)
                precondition(race.lane == 1)
                for n in 0..<race.goals.count {
                    let target = race.goals[n]
                    precondition(target != race.lane)
                    race.steer((target + 1) % 3, instant: false)
                    let before = race.distance
                    race.tick(.infinity)
                    race.tick(.nan)
                    race.tick(-1)
                    precondition(race.distance == before)
                    for _ in 0..<500 { race.tick(0.05) }
                    precondition(race.collected == n && race.progress == 1)
                    race.steer(target, instant: false)
                    for _ in 0..<500 { race.tick(0.05) }
                    precondition(race.collected == n + 1)
                }
                precondition(race.solved)
                var calm = StudioRideRace(level: level, stage: stage)
                for i in calm.goals { calm.steer(i, instant: true) }
                precondition(calm.solved)
            }
        }
        let code = try String(contentsOfFile: "SonaNativePreview/Sources/StudioRideBoard.swift", encoding: .utf8)
        for forbidden in ["gameRep", "progress.advance", "URLSession", "openMicrophone", ".credit("] {
            precondition(!code.contains(forbidden))
        }
        print("PASS 750 builds, 750 traversable maps and 1,500 driving games including reduced motion")
    }
}
