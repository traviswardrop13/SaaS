"""Compile the live shelf/eligibility logic with the packaged catalog, offline."""
from pathlib import Path
from shutil import copyfile
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
src = root / 'SonaNativePreview/Sources'
access = root / 'modules/SonaFamilyAccess/Sources/SonaFamilyAccess'
enum = (src / 'GamesView.swift').read_text().split('struct GamesView:')[0].replace('import SwiftUI', '')
family = (src / 'FamilyConnectionStore.swift').read_text().split('struct FamilyLibraryAccess {')[1].split('@MainActor')[0]
policy = (access / 'FamilyAccessPolicy.swift').read_text().replace('import SonaFamilyMigration', '').replace('Bundle.module', 'Bundle.main')
# No migration, StoreKit, network or family data. Use the real entitlement
# decisions and catalog, with only the unrelated legacy input types stubbed.
shelf = (src / 'GamesView.swift').read_text().split('private var games: [NativeGame] {')[1].split('    private var columns:')[0]
road = (src / 'NativeArcadeLevelViews.swift').read_text().split('struct NativeArcadeLevelsRoadSection:')[1]
road = road[road.index('let games = '):road.index('VStack(alignment:')]
unlocks = (src / 'ArcadeUnlocks.swift').read_text()
source = policy + unlocks + """
public struct LegacyPromiseCompatibility {
    let hasFreeEraPromise = false, hasFoundingPromise = false, keepsFreeVersion = false
    let storage: [String:String] = [:]
}
public struct FamilyStoreProducts: Codable, Sendable {}
struct FamilyLink { let coverageCheckedAt: Date?; let covered: Bool }
""" + enum + 'struct FamilyLibraryAccess {' + family + r'''
struct Shelf {
    let access: FamilyLibraryAccess
    let preferredGameIDs: Set<String>
    var quietOnly = false
    var games: [NativeGame] {
''' + shelf + r'''
}
struct Road {
    struct Game {
        let key: String
        var allowed = true
        var info: Self { self }
        let levels = [1]
    }
    // A stale catalog can include retired games and still mark them open.
    let games = NativeGame.allCases.map { Game(key: $0.shippingID) }
    func canOpen(_ key: String) -> Bool { true }
    func shown() -> [String] {
        let catalog = self, access = self
''' + road + r'''
        return games.map(\.key)
    }
}
let ids = ["glide", "run", "tiles", "slice", "rise", "dino", "bubbles", "feed", "soccer", "hoops", "stack", "train"]
precondition(NativeGame(rawValue:"rise") == .rise, "Old saves must stay readable")
precondition(NativeGame.featured.contains(.rise), "Rise Up must be offered")
precondition(Road().shown() == ids, "Trophy Road must use the featured list even with stale records")
precondition(NativeGame.featured.map(\.shippingID) == ids)
precondition(NativeGame.sprint.rawValue == "sprint")
precondition(NativeGame.featured.filter(\.gentle) == [.dino, .feed])
var paid = FamilyEntitlementState()
paid.grants.insert(.apple)
let premium = FamilyLibraryAccess(link:nil, state:paid, canSellHere:true)
let locked = FamilyLibraryAccess(link:nil, canSellHere:true)
let noStore = FamilyLibraryAccess(link:nil, canSellHere:false)
precondition(premium.selectedGameCount == nil && premium.firstGame == .slice)
precondition(locked.offersLockedContent && locked.firstGame == nil)
precondition(noStore.firstGame == .slice && noStore.allows(.tiles))
for access in [locked, premium] {
    let ordered = Shelf(access:access, preferredGameIDs:["rise", "dino", "bubbles", "feed", "soccer", "hoops", "stack", "train"]).games
    precondition(ordered.first == .rise && Set(ordered.map(\.shippingID)) == Set(ids))
}
for game in NativeGame.allCases {
    let visible = ids.contains(game.shippingID)
    precondition(premium.shows(game) == visible && premium.allows(game) == visible)
    precondition(locked.shows(game) == visible && !locked.allows(game))
    precondition(noStore.allows(game) == [.tiles,.slice,.bubbles,.feed].contains(game))
    precondition(noStore.shows(game) == noStore.allows(game), "A locked tile cannot open on a device without sales")
    precondition(game.guidedPracticeFile == (visible ? "arcade-\(game.shippingID).html" : nil))
    let single = FamilyLibraryAccess(link:nil, state:paid, games:["rocket", game.shippingID, game.shippingID])
    precondition(single.selectedGameCount == (visible ? 1 : 0))
    precondition(single.firstGame == (visible ? game : nil))
    precondition(NativeGame.allCases.filter(single.allows) == (visible ? [game] : []))
}
for legacy in [[], ["peekaboo","rocket"], ["removed","parked"]] {
    let limited = FamilyLibraryAccess(link:nil, state:paid, games:legacy)
    precondition(limited.selectedGameCount == 0 && limited.firstGame == nil)
    precondition(!NativeGame.allCases.contains(where: limited.shows))
    precondition(limited.allowsStory && limited.allowsPractice && limited.allowsBook(named:"Rory and the Rainbow"))
}
let mixed = FamilyLibraryAccess(link:nil, games:["rise","rocket","tiles"])
precondition(mixed.selectedGameCount == 2 && mixed.firstGame == .tiles && !mixed.allows(.rise))
let start = ArcadeUnlocks(reps: 0)
precondition(!ArcadeUnlocks.on, "Every game is open for now")
precondition(NativeGame.featured.filter { !start.isOpen($0) } == [.rise, .dino], "With the locks on, only two games are earned")
precondition(start.left(.rise) == 30 && start.left(.dino) == 60)
let day = ArcadeUnlocks(reps: 30)
precondition(day.isOpen(.rise) && day.left(.dino) == 30, "A day at the goal opens one game")
precondition(!ArcadeUnlocks(reps: 29).isOpen(.rise) && ArcadeUnlocks(reps: 60).isOpen(.dino))
precondition(NativeGame.allCases.allSatisfy(ArcadeUnlocks().isOpen), "Nothing is locked before the reps are read")
let had = ArcadeUnlocks(reps: 3, kept: ["dino", "run"])
precondition(had.isOpen(.dino) && !had.isOpen(.rise), "A game already played or assigned is never taken away")
print("PASS twelve featured games, preferred picks, Trophy Road, all historical IDs, blocked/paid/free, mixed and empty assignments")
'''
with tempfile.TemporaryDirectory(prefix='sona-curation-') as tmp:
    folder = Path(tmp)
    check = folder / 'main.swift'
    check.write_text(source)
    copyfile(access / 'Resources/FamilyAccessCatalog.json', folder / 'FamilyAccessCatalog.json')
    for files in [[check], [src/'NativeSetupFlow.swift', root/'tests/SetupFlowChecks.swift']]:
        subprocess.run(['swiftc', '-module-cache-path', folder/'modules', *files, '-o', folder/'test'], check=True)
        subprocess.run([folder/'test'], check=True)
