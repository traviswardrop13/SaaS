"""Run the shipped drag-to-topping math with original spot rotations and touch widths."""
import subprocess, sys, tempfile
from pathlib import Path
root = Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]
src = (root/'SonaNativePreview/Sources/MakerGamesView.swift').read_text()
assert 'enum PizzaTray {' in src, 'Pizza currently only responds to taps, without tray drags'
stage = src[src.index('enum PizzaTray {'):].split('\n}')[0]+'\n}'
with tempfile.TemporaryDirectory() as d:
    swift = Path(d)/'main.swift'
    swift.write_text('import Foundation\n'+stage+r'''
for rotation in 0..<36 {
    for flip in [1.0,-1.0] {
        let spots = PizzaTray.spots(rotation: Double(rotation)*Double.pi/18, flip:flip)
        precondition(spots.count == 9)
        for width in [172.0,280,360,510] {
            for (i, point) in spots.enumerated() {
                precondition(hypot(point.x-0.5,point.y-0.5) < 0.32)
                for (j,other) in spots.enumerated() where i != j {
                    precondition(hypot(point.x-other.x,point.y-other.y) > 0.12)
                }
                let touch = CGPoint(x:width*point.x+4, y:width*point.y+5)
                let group = i / 3
                precondition(PizzaTray.nearest(touch, side:width, group:group, spots:spots, used:[], misses:0) == i)
                precondition(PizzaTray.nearest(touch, side:width, group:group, spots:spots, used:[i], misses:4) != i)
                precondition(PizzaTray.nearest(CGPoint(x:width+35,y:width+65), side:width, group:group, spots:spots, used:[], misses:0) == nil)
                precondition(PizzaTray.nearest(touch, side:width, group:group, spots:spots, used:Set(0..<9), misses:4) == nil)
            }
        }
    }
}
print("Pizza Chef passed 2,592 drops, occupied targets, missed tray and finished groups")
''')
    subprocess.run(['xcrun','swiftc','-module-cache-path', d+'/cache',str(swift),'-o',d+'/test'],check=True)
    subprocess.run([d+'/test'],check=True)
