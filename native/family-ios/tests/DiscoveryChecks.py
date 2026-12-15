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
checks = """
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
"""
with tempfile.TemporaryDirectory() as directory:
    script = Path(directory) / 'main.swift'
    script.write_text((source / 'DiscoveryMotion.swift').read_text() + checks)
    subprocess.run(['swift', '-module-cache-path', '/tmp/sona-discovery-cache', str(script)], check=True)
