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
source = policy + """
public struct LegacyPromiseCompatibility {
    let hasFreeEraPromise = false, hasFoundingPromise = false, keepsFreeVersion = false
    let storage: [String:String] = [:]
}
public struct FamilyStoreProducts: Codable, Sendable {}
struct FamilyLink { let coverageCheckedAt: Date?; let covered: Bool }
""" + enum + 'struct FamilyLibraryAccess {' + family + r'''
let ids = ["glide", "run", "tiles", "slice", "rise", "dino"]
precondition(NativeGame.featured.map(\.shippingID) == ids)
precondition(NativeGame.sprint.rawValue == "sprint")
precondition(NativeGame.featured.filter(\.gentle) == [.dino])
var paid = FamilyEntitlementState()
paid.grants.insert(.apple)
let premium = FamilyLibraryAccess(link:nil, state:paid, canSellHere:true)
let locked = FamilyLibraryAccess(link:nil, canSellHere:true)
let noStore = FamilyLibraryAccess(link:nil, canSellHere:false)
precondition(premium.selectedGameCount == nil && premium.firstGame == .slice)
precondition(locked.offersLockedContent && locked.firstGame == nil)
precondition(noStore.firstGame == .slice && noStore.allows(.tiles))
for game in NativeGame.allCases {
    let visible = ids.contains(game.shippingID)
    precondition(premium.shows(game) == visible && premium.allows(game) == visible)
    precondition(locked.shows(game) == visible && !locked.allows(game))
    precondition(noStore.allows(game) == [.tiles,.slice].contains(game))
    precondition(noStore.shows(game) == noStore.allows(game), "A locked tile cannot open on a device without sales")
    precondition(game.guidedPracticeFile == (visible ? "arcade-\(game.shippingID).html" : nil))
    let single = FamilyLibraryAccess(link:nil, state:paid, games:["stack", game.shippingID, game.shippingID])
    precondition(single.selectedGameCount == (visible ? 1 : 0))
    precondition(single.firstGame == (visible ? game : nil))
    precondition(NativeGame.allCases.filter(single.allows) == (visible ? [game] : []))
}
for legacy in [[], ["stack","rocket"], ["removed","parked"]] {
    let limited = FamilyLibraryAccess(link:nil, state:paid, games:legacy)
    precondition(limited.selectedGameCount == 0 && limited.firstGame == nil)
    precondition(!NativeGame.allCases.contains(where: limited.shows))
    precondition(limited.allowsStory && limited.allowsPractice && limited.allowsBook(named:"Rory and the Rainbow"))
}
let mixed = FamilyLibraryAccess(link:nil, games:["rise","stack","tiles"])
precondition(mixed.selectedGameCount == 2 && mixed.firstGame == .tiles && !mixed.allows(.rise))
print("PASS six-game eligibility, all historical IDs, blocked/paid/free, mixed and empty assignments")
'''
with tempfile.TemporaryDirectory(prefix='sona-curation-') as tmp:
    folder = Path(tmp)
    check = folder / 'main.swift'
    check.write_text(source)
    copyfile(access / 'Resources/FamilyAccessCatalog.json', folder / 'FamilyAccessCatalog.json')
    for files in [[check], [src/'NativeSetupFlow.swift', root/'tests/SetupFlowChecks.swift']]:
        subprocess.run(['swiftc', '-module-cache-path', folder/'modules', *files, '-o', folder/'test'], check=True)
        subprocess.run([folder/'test'], check=True)
