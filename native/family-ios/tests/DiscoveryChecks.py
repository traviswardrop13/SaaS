"""Port checks against the original web game assets and native motor. Optional earlier project path."""
from pathlib import Path
import json
import re
import subprocess
import sys
import tempfile

project = Path(__file__).resolve().parents[1]
root = Path(sys.argv[1]) if len(sys.argv) > 1 else project
source = root / 'SonaNativePreview/Sources'
games = (source / 'DiscoveryGamesView.swift').read_text()
dino = (source / 'NativeDinoBoard.swift').read_text()
host = (source / 'NativeSayPlayRound.swift').read_text()
features = {
    'the host passes the current approved target': r'.environment(\.discoveryTarget,' in host,
    'painted basket and gold picture': 'bubbles-basket' in games and 'DiscoveryWordPicture' in games,
    'original room and door shuffle': 'monster-salon-v1' in games and 'DiscoveryShuffle' in games,
    'a dig starts on the first stroke': 'NativeArcadePowerBoardPreference.self' in dino and 'hasDug' in dino,
    'speech strengthens a brush independent of old word gates': 'power.slowing' in dino and 'progress.advance()' not in dino,
    'no repetitive brush toll': 'Brush next patch' not in dino,
    'hint can appear before a stroke': 'scene.hasDug || !scene.glow' in dino,
    'clear discovery and bone count': '"dino-bones-found"' in dino and '"dino-found"' in dino,
    'digging clears the painted texture': 'sand.clip' in dino and 'row+col' not in dino,
}
missing = [name for name, ok in features.items() if not ok]
assert not missing, missing
art = (source / 'DiscoveryWordPicture.swift').read_text()
web = (project / '../../public/crafted-words.js').read_text()
sheets = json.loads(re.search(r'var sheets = (.*?);', web, re.S)[1])
crops = json.loads(re.search(r'var crops = (.*?);', web)[1])
for number, sheet in enumerate(sheets, 1):
    assert (root / f'Artwork/crafted/words/feed-words-{number:02d}.webp').is_file()
    for word in sheet:
        box = [number, *crops[word][2:]]
        assert f'"{word}": ({", ".join(map(str, box))})' in art, word
print(f'{len(crops)} original word crops in {len(sheets)} sheets')
checks = r"""
import Foundation
for round in 0..<6 {
    var order = [0, 1, 2]
    for turn in 0..<5 {
        let plan = DiscoveryShuffle(turn: turn, round: round)
        let hidden = order[plan.start]
        precondition(plan.swaps.count == [1, 1, 2, 2, 3][turn])
        for (i, swap) in plan.swaps.enumerated() {
            precondition(swap.a < swap.b)
            let movesPicture = [order[swap.a], order[swap.b]].contains(hidden)
            precondition(movesPicture == !(turn == 4 && i == 1))
            order.swapAt(swap.a, swap.b)
        }
        precondition(order[plan.start] != hidden)
        for count in [3, 6, 7, 8] {
            let cloud = DiscoveryCloud(wave: turn, count: count, bonus: count == 3)
            precondition(cloud.spots.count == count)
            precondition(cloud.spots.filter { $0.gold }.count == (count == 3 ? 0 : 1))
            precondition(cloud.hit(.zero, popped: [], age: 0, calm: false) == nil)
            precondition(cloud.hit(.zero, popped: [], age: 5, calm: false) == nil)
            precondition(cloud.hit(.zero, popped: [], age: 16, calm: false) != nil)
            precondition(cloud.hit(.zero, popped: Set(0..<count), age: 16, calm: false) == nil)
            for i in cloud.spots.indices {
                let spot = cloud.position(i, age: 5, calm: true)
                precondition(spot.center.x >= spot.radius && spot.center.x + spot.radius <= 440)
                precondition(spot.center.y >= spot.radius && spot.center.y + spot.radius <= 372)
                precondition(cloud.hit(spot.center, popped: [], age: 5, calm: true) == i)
                precondition(cloud.hit(spot.center, popped: [i], age: 5, calm: true) == nil)
            }
        }
    }
}
print("Passed all five shuffles on six rounds, and each wave and bonus layout")
let catalog = try JSONDecoder().decode(NativeDinoCatalog.self, from:Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
precondition(catalog.dinos.map(\.name) == ["T. rex", "Triceratops", "Stegosaurus", "Brontosaurus"])
var hinted = NativeDinoDig(catalog: catalog, level: 3)
precondition(hinted.earnBrush())
for cell in hinted.boneCells {
    let x = hinted.pit.minX + (Double(cell % NativeDinoDig.columns) + 0.5) / Double(NativeDinoDig.columns) * hinted.pit.width
    let y = hinted.pit.minY + (Double(cell / NativeDinoDig.columns) + 0.5) / Double(NativeDinoDig.rows) * hinted.pit.height
    hinted.rub(at: CGPoint(x:x, y:y))
    if hinted.revealed >= 0.6 { break }
}
precondition(hinted.revealed < hinted.need)
hinted.endStroke()
for _ in 0..<180 { _ = hinted.advanceExcavation(seconds:0.05) }
precondition(hinted.revealed >= hinted.need && hinted.phase == .ready && hinted.found == 0)
for width in [265.0, 350.0, 680.0] {
    for level in 1...3 {
        var collection = NativeDinoCollection.empty
        for round in 0...catalog.dinos.count {
            var site = NativeDinoDig(catalog: catalog, collection: collection, level: level)
            site.resize(CGSize(width: width, height: width * 1.03))
            precondition(site.dino.id == catalog.dinos[round % catalog.dinos.count].id)
            precondition(site.earnBrush() && !site.hasDug)
            let untouched = site
            for _ in 0..<220 { _ = site.advance(seconds: 0.05) }
            precondition(site.found == 0 && site.cleared.isEmpty && !site.hasDug && site.glow)
            site.rub(at: .zero, powered: true)
            precondition(!site.hasDug && site.cleared.isEmpty)
            site = untouched
            var completions = 0
            for bone in 1...8 {
                precondition(site.phase == .ready)
                let center = CGPoint(x:site.digRect.midX, y:site.digRect.midY)
                let plain = site.brushRadius(powered:false)
                let full = site.brushRadius(powered:true)
                let fading = site.brushRadius(powered:true, strength:0.5)
                precondition(plain < fading && fading < full)
                precondition(site.brushRadius(powered:true, strength:0) == plain)
                precondition(site.brushRadius(powered:true, strength:2) == full)
                var wide = site
                wide.rub(at:center, powered:true)
                site.rub(at:center)
                precondition(site.hasDug && wide.cleared.count > site.cleared.count)
                precondition(site.phase == .ready)
                let elapsed = site.clock
                _ = site.advance(seconds:60,active:false)
                precondition(elapsed == site.clock && site.phase == .ready)
                site.endStroke()
                if bone % 2 == 0 { site.accessibleBrush() }
                else {
                    let rect = site.digRect
                    let radius = site.brushRadius(powered:false)
                    for row in stride(from:rect.minY,through:rect.maxY+radius/2,by:radius*0.6) {
                        site.rub(at:.init(x:rect.minX, y:row))
                        site.rub(at:.init(x:rect.maxX, y:row))
                        site.endStroke()
                    }
                }
                var moves = 0, announcements = 0
                for _ in 0..<90 {
                    guard let event = site.advanceExcavation(seconds:0.05) else { continue }
                    if case .boneFound = event {
                        announcements += 1
                        precondition(site.bonesDiscovered == bone && site.found == bone - 1)
                    }
                    if case .flying = event { precondition(site.bonesDiscovered == bone) }
                    if case .placed = event { precondition(site.bonesDiscovered == site.found && site.found == bone) }
                    if case .moveCompleted(let final) = event {
                        moves += 1
                        precondition(final == (bone == 8))
                        if final {
                            let finish = site.wake()!
                            collection = finish.collection
                            precondition(site.wake() == nil)
                        }
                    }
                    if case .roundCompleted = event { completions += 1 }
                }
                precondition(site.found == bone && moves == 1 && announcements == 1 && site.hasDug)
            }
            precondition(site.phase == .complete && completions == 1)
            precondition(collection.got.count == min(round+1, catalog.dinos.count))
            precondition(NativeDinoDig(catalog:catalog).collection.got.isEmpty)
        }
    }
}
print("Passed 360 fossil reveals with real drag and accessible brush, pause, all levels, collection rotation and replay")
"""
with tempfile.TemporaryDirectory() as directory:
    script = Path(directory) / 'main.swift'
    script.write_text((source / 'DiscoveryMotion.swift').read_text() + '\n' + (source / 'NativeDinoDig.swift').read_text() + checks)
    subprocess.run(['swift', '-module-cache-path', '/tmp/sona-discovery-cache', str(script), str(root / 'SonaNativePreview/Resources/ArcadeDino/dino-catalog.json')], check=True)
