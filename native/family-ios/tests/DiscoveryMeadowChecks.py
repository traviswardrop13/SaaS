"""Meadow parity checks. Pass the prior Swift project directory to compare."""
from pathlib import Path
import re, sys, subprocess, tempfile
root = Path(__file__).resolve().parents[1]
project = Path(sys.argv[1]) if len(sys.argv) > 1 else root
s = (project/'SonaNativePreview/Sources/MeadowGamesView.swift').read_text()
missing = [key for key in ['meadow-train-passenger','MeadowPiping','MeadowSkyDeck'] if key not in s]
assert not missing, missing
stars = (root/'../../public/stars.js').read_text()
web = re.findall(r'name:"(\w+)",label:"[^"]+",tier:\d,points:\[(.*)\]}',stars)
assert len(web)==12
for (name, path) in web:
    for x,y in re.findall(r'\[(\.\d+),(\.\d+)\]',path):
        assert f'.init(x: 0{x},y: 0{y})' in s, name
swift = 'import Foundation\nimport CoreGraphics\n' + s.split('// BEGIN MEADOW_MOTORS')[1].split('// END MEADOW_MOTORS')[0]
swift += '''
for _ in 0..<100 {
    let deck = MeadowSkyDeck.draw()
    precondition(Set(deck).count == 5)
    precondition(deck.map { $0 < 3 ? 1 : $0 < 8 ? 2 : 3 } == [1,1,2,2,3])
}
for index in 0..<4 {
    var bag = MeadowPiping(pattern: index)
    for count in 0..<6 {
        let size = CGSize(width: 320, height: 480)
        let target = bag.points(in: size)[count]
        for _ in 0..<20 { bag.pipe(at: .zero, in: size, dt: 0.05, color: 0, helped: false) }
        precondition(bag.finished == count)
        for _ in 0..<15 { bag.pipe(at: target, in: size, dt: 0.05, color: count % 3, helped: false) }
        precondition(bag.finished == count + 1)
        precondition(bag.colors[count] == count % 3)
    }
}
print("Passed all 12 constellations, 100 tiered draws and 24 icing placements")
'''
with tempfile.TemporaryDirectory() as folder:
    src=Path(folder)/'meadow.swift'
    src.write_text(swift)
    subprocess.run(['swift','-module-cache-path','/tmp/sona-discovery-cache',str(src)],check=True)
