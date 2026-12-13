"""Check every selectable game and non-reading adventure against the native guide."""
from pathlib import Path
import sys, subprocess, tempfile, json
root=Path(sys.argv[1]).resolve() if len(sys.argv)>1 else Path(__file__).resolve().parents[1]
app=root/'SonaNativePreview'
p=app/'Sources/VoicePowers.swift'
if not p.exists(): sys.exit("No voice powers for the game library")
catalog=p.read_text().split('struct VoicePowerSeal:')[0].replace('import SwiftUI','import Foundation')
games=(app/'Sources/GamesView.swift').read_text().split('struct GamesView:')[0].replace('import SwiftUI','')
stories=json.loads((app/'Content/Adventures.json').read_text())['stories']
ids=sorted({story['game'] for story in stories if not story['talk']})
source=catalog+games+'''
let games = NativeGame.allCases.map { $0.shippingID }
let chapters = '''+json.dumps(ids)+'''
let all = games + chapters
precondition(all.count == 39 && Set(all).count == 39)
precondition(Set(VoicePower.guide.keys) == Set(all))
precondition(Set(VoicePower.guide.values.map { $0.name }).count == 39)
for id in all {
    let power = VoicePower.guide[id]!
    precondition(!power.name.isEmpty && !power.effect.isEmpty && !power.symbol.isEmpty)
    print([id, power.name, power.effect].joined(separator:" | "))
}
print("39 unique powers, including run and all 14 playable adventure IDs.")
'''
with tempfile.TemporaryDirectory() as d:
    f=Path(d)/'main.swift'; f.write_text(source)
    subprocess.run(['xcrun','swiftc','-module-cache-path',str(Path(tempfile.gettempdir())/'sona-fruit-cache'),str(f),'-o',d+'/test'],check=True)
    sys.exit(subprocess.run([d+'/test']).returncode)
