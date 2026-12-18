"""Deterministic frame-level tests for continuous Piano Tiles with the actual roll."""
from pathlib import Path
import subprocess
import sys
import tempfile

src = (Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]) / "SonaNativePreview/Sources"
power = (src / "NativeArcadePowerBoard.swift").read_text().split("struct NativeArcadePowerEffect:")[1].split("private struct NativeArcadePowerEffectKey")[0]
checks = r"""
import CoreGraphics
@main struct MedleyCheck {
    static func main() {
        let songs = NativeArcadeDifficulty.songs(level: 1)
        let phrase = songs.flatMap { $0.notes }
        for size in [CGSize(width:320,height:480), CGSize(width:390,height:755), CGSize(width:834,height:1140)] {
            let layout = PianoRoll.Layout(size)
            for hz in [30,60,120] {
                var roll = PianoRoll(song:songs[0],stage:0)
                var pace = ArcadePace()
                var played = 0
                var peak = 0
                for tick in 0..<(185 * hz) {
                    let t = Double(tick) / Double(hz)
                    pace.advance(to:t, active:true)
                    if tick == hz*30 || tick == hz*92 { pace.boost() }
                    let effect = NativeArcadePowerEffect(speed:pace.speed, live:true, slowing:pace.remaining > 0)
                    let dropped = roll.tick(1/Double(hz), layout:layout,power:effect,accessible:false)
                    precondition(dropped == nil, "Correct play should never miss")
                    peak = max(peak,roll.notes.count)
                    guard let n = roll.notes.first, layout.rect(n).maxY >= layout.keysY else {continue}
                    guard case let .played(pitch) = roll.tap(n.lane,layout:layout,startingBest:500) else {fatalError("A consecutive hit was blocked")}
                    precondition(pitch == phrase[played % phrase.count], "Unexpected pitch at medley boundary")
                    played += 1
                }
                guard played > phrase.count * 3, roll.longest == played, peak <= 8 else {
                    print("FAIL medley ended after", played, "notes")
                    exit(1)
                }
                print(Int(size.width), hz, "Hz · 185 s ·", played, "notes · peak", peak)
            }
            var normal = PianoRoll(song:songs[0],stage:0)
            for _ in 0..<240 { _ = normal.tick(1/60,layout:layout,power:.init(),accessible:false) }
            guard case .played(0) = normal.tap(0,layout:layout,startingBest:0) else {fatalError("First tap")}
            _ = normal.tick(1/60,layout:layout,power:.init(),accessible:false)
            var eased = normal
            let start = normal.notes.first!.distance
            for _ in 0..<12 {
                _ = normal.tick(1/60,layout:layout,power:.init(),accessible:false)
                _ = eased.tick(1/60,layout:layout,power:.init(speed:ArcadePace.slowedFraction,revision:1,live:true,slowing:true),accessible:false)
            }
            let ratio = (eased.notes[0].distance-start)/(normal.notes[0].distance-start)
            precondition(abs(ratio - 0.55) < 0.001)
            print("Mid-fall movement ratio",ratio)
            let snapshot = eased.notes[0].distance
            for _ in 0..<240 { _ = eased.tick(1/60,layout:layout,power:.init(speed:0),accessible:false) }
            precondition(eased.notes[0].distance == snapshot)
        }
    }
}
"""
with tempfile.TemporaryDirectory() as tmp:
    tmp = Path(tmp)
    file = tmp / "Keys.swift"
    file.write_text((src/"NativeArcadeRun.swift").read_text()+"\n"+(src/"NativeArcadeDifficulty.swift").read_text()+"\nstruct NativeArcadePowerEffect:"+power+"\n"+(src/"PianoRoll.swift").read_text()+checks)
    subprocess.run(["xcrun","swiftc","-parse-as-library","-module-cache-path",str(Path(tempfile.gettempdir())/"sona-keys-cache"),str(file),"-o",str(tmp/"test")],check=True)
    sys.exit(subprocess.run([str(tmp/"test")]).returncode)
