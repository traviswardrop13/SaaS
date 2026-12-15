"""Check playable areas for the game-specific locations in the port."""
import subprocess
import sys
import tempfile
from pathlib import Path
source = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "SonaNativePreview/Sources/MeadowGamesView.swift"
body = source.read_text()
layout = body.split("private enum MeadowBoardLayout {")[1].split("private struct MeadowSnowman:")[0]
assert 'static func partyRing' in layout, 'Balloon still sends every balloon to one fixed ring'
assert 'water.amounts.indices' not in body, 'One garden bed must carry the same flower between turns'
for asset in ['hat-party', 'hat-crown', 'snowman-scarf-v1', 'snowman-carrot-v1', 'snowman-twig-arms-v1', 'rocket-planet-mint-v1',
              'rocket-planet-lavender-v1', 'space-planet-ring', 'rocket-flame', 'flower-can-dry-v1', 'pizza-kitchen-v1']:
    assert asset in body, asset
swift = "import Foundation\nenum MeadowBoardLayout {" + layout + """
for (w,h) in [(290,310), (320,424), (390,635), (430,770), (700,970)] {
    let size = CGSize(width:CGFloat(w),height:CGFloat(h))
    let start = MeadowBoardLayout.launchPoint(size)
    var positions = Set<CGFloat>()
    for i in 0..<5 {
        let ring = MeadowBoardLayout.partyRing(i, size:size)
        positions.insert(ring.x)
        for drift:CGFloat in [-1,0,1] {
            let center = MeadowBoardLayout.partyRing(i, size:size, sway:drift)
            let radius = MeadowBoardLayout.partyRadius(size)*1.3
            precondition(center.x-radius >= 0 && center.x+radius <= size.width)
            precondition(center.y-radius >= 52 && center.y+radius < size.height*0.65)
            for direction: CGFloat in [-1,1] {
                let planet = MeadowBoardLayout.planet(i,size:size,direction:direction,drift:drift)
                let dx = (start.x-planet.x)/3.5
                let dy = min(100,(start.y-planet.y)/4.2)
                precondition(abs(dx) <= 75 && dy > 18 && start.y+dy < size.height)
                precondition(planet.x > 46 && planet.x < size.width-46 && planet.y >= 96)
            }
        }
    }
    precondition(positions.count == 5)
}
print("Passed 75 ring positions and 150 rocket launches across phone and tablet layouts")
"""
snow = body.split("private struct MeadowSnowman: View {")[1].split("private struct MeadowSnowPiece: View")[0]
place = snow[snow.index("private func place(_ part:"):].replace("private func place", "func place")
swift += """
enum MeadowStyle { static func tick() {} }
enum Phase { case active, paused }
struct Speech { var isMoveActive = true }
struct Power { func touch() {} }
final class Build {
    var power = Power(), goal = 5, moves = 0, wins = 0, stacked = 3
    var face = Set<String>(), clothes = Set<String>()
    var scenePhase = Phase.active, speechGameProgress: Speech? = Speech()
    func onMove() { moves += 1; speechGameProgress?.isMoveActive = false }
    func onComplete() { wins += 1 }
""" + place + """
for hat in ["party", "crown", "hat"] {
    for neck in ["scarf", "bow"] {
        let snow = Build()
        snow.scenePhase = .paused
        snow.place("nose")
        precondition(snow.face.isEmpty)
        snow.scenePhase = .active
        snow.place("nose"); snow.place("nose"); snow.place("coal")
        snow.place(hat)
        precondition(snow.moves == 1 && snow.clothes.isEmpty)
        snow.speechGameProgress?.isMoveActive = true
        snow.place(neck); snow.place("arms"); snow.place(hat)
        snow.place("party"); snow.place("arms")
        precondition(snow.clothes == [hat])
        snow.place(neck); snow.place("arms"); snow.place("arms")
        precondition(snow.clothes == [hat,neck,"arms"] && snow.moves == 2 && snow.wins == 1)
    }
}
print("Passed all six snowman outfits, including paused, duplicate and out-of-turn placement")
"""
with tempfile.TemporaryDirectory() as folder:
    source = Path(folder)/'check.swift'
    source.write_text(swift)
    subprocess.run(['swift','-module-cache-path',folder+'/cache',str(source)],check=True)
