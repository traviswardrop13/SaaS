"""Offline regression checks. Optional path to an earlier family-ios checkout."""
import subprocess, sys, tempfile
from pathlib import Path
base = Path(__file__).resolve().parents[1]
src = (Path(sys.argv[1]) if len(sys.argv)>1 else base) / "SonaNativePreview/Sources"
effect = (src/'NativeArcadePowerBoard.swift').read_text().split("struct NativeArcadePowerEffect:")[1].split("private struct NativeArcadePowerEffectKey")[0]
assert "var live" in effect, "Listening still grants a shield in every game"
with tempfile.TemporaryDirectory() as temp:
    folder = Path(temp)
    check = folder/'daily.swift'
    check.write_text("import Foundation\nstruct NativeArcadePowerEffect:"+effect + r"""
@main struct TestDaily {
    static func main() throws {
        for hz in [30, 60, 120] {
            var early = ArcadePace()
            early.advance(to:0,active:true)
            early.boost()
            early.advance(to:0.2,active:true)
            precondition(abs(early.speed - 0.496) < 0.002, "Slow down from the first move")
            var pace = ArcadePace()
            var distance = 0.0
            for frame in 0...180*hz {
                let t = Double(frame)/Double(hz)
                pace.advance(to:t, active:true)
                if frame == 30*hz || frame == 31*hz { pace.boost() }
                if (32*hz...37*hz).contains(frame) {
                    let normal = 0.90 + 0.70 * (1 - exp(-t / 65))
                    let gentle = 0.90 + 0.34 * (1 - exp(-t / 85))
                    precondition(abs(pace.speed / normal - 0.55) < 0.0001, "Spoken rep should set 55% speed for six seconds")
                    precondition(abs(pace.speed(gentle:true) / gentle - 0.55) < 0.0001)
                }
                if frame == 37*hz + hz/2 { precondition(abs(pace.help - 0.5) < 0.001) }
                if frame == 38*hz { precondition(pace.speed > 1.18 && pace.help == 0 && pace.remaining == 0) }
                if frame == 60*hz { precondition(abs(pace.speed - 1.322) < 0.01) }
                distance += pace.speed / Double(hz)
            }
            precondition(pace.speed < 1.61 && distance > 230 && distance < 255)
            pace.boost()
            pace.advance(to:180.25,active:true)
            let slowed = pace.speed
            pace.advance(to:180.25,active:false)
            pace.advance(to:900,active:true)
            precondition(pace.speed == slowed)
        }
        for s in [0.0, 0.72, 1, 1.45] {
            let boost = NativeArcadePowerEffect(speed:s, suppressesAudio:true, revision:2, live:true, slowing:true)
            precondition(!boost.protectsHearts && !boost.earnedBoost)
        }
        let suite = "test.sona.daily.\(UUID())"
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        let first = ArcadeLedger(owner:"a", defaults:prefs)
        let second = ArcadeLedger(owner:"b", defaults:prefs)
        precondition(!first.joinsFamilyBoard && !second.joinsFamilyBoard)
        first.joinsFamilyBoard = true
        precondition(ArcadeLedger(owner:"a",defaults:prefs).joinsFamilyBoard && !second.joinsFamilyBoard)
        let d="2026-12-17"
        let id = UUID()
        precondition(first.board(d).total == 0)
        for game in ["glide","run","tiles","slice","rise","dino","bubbles","feed","soccer","hoops","stack","train"] {
            let one = first.start(game:game, id:id, day:d)
            precondition(one.number==1 && first.start(game:game,id:id,day:d)==one)
            first.update(one,reps:11)
            first.update(one,reps:8)
            let again = first.start(game:game,id:UUID(),day:d)
            first.update(again,reps:7)
            precondition(again.number==2)
            let practice=first.start(game:game,id:UUID(),day:d)
            precondition(practice.number == nil)
            first.update(practice,reps:200)
            precondition(first.board(d).best(game)==11)
        }
        let restored = ArcadeLedger(owner:"a",defaults:prefs)
        precondition(restored.board(d).total == 132 && second.board(d).total == 0)
        let midnight = restored.start(game:"glide",id:UUID(),day:"2026-12-18")
        precondition(midnight.number==1 && restored.board(d).total==132)
        let days:Set<String>=["2026-03-07","2026-03-08","2026-03-09"]
        precondition(ArcadeCalendar.streak(days,on:"2026-03-09")==3)
        precondition(ArcadeCalendar.streak(days,on:"2026-03-10")==3)
        precondition(ArcadeCalendar.streak(days,on:"2026-03-11")==0)
        precondition(ArcadeCalendar.streak(["2026-12-31","2027-01-01"],on:"2027-01-01")==2)
        let ranked = ArcadeStanding.ranked([("You",11),("Fox",12),("Owl",11),("Star",0)])
        precondition(ranked.map(\.rank) == [1,2,2])
        restored.erase()
        precondition(first.board(d).total==0 && !first.joinsFamilyBoard)
        print("PASS 12 boards, daily tries/replay/midnight, owner and deletion, streak, ties, motion at 30/60/120 Hz")
    }
}
""")
    subprocess.run(["swiftc","-module-cache-path",str(folder/"modules"),"-parse-as-library",str(src/'NativeArcadeRun.swift'),str(src/'DailyArcade.swift'),str(check),"-o",str(folder/"check")], check=True)
    subprocess.run([str(folder/"check")], check=True)
