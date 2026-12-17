"""Exercise simulator-only review fixtures with the real access policy and bundled stories."""
from pathlib import Path
import tempfile, sys, subprocess
project=Path(sys.argv[1]).resolve() if len(sys.argv)>1 else Path(__file__).resolve().parents[1]
app=project/'SonaNativePreview'
path=project/'modules/SonaFamilyAccess/Sources/SonaFamilyAccess'
# Keep the historical simulator harness testable outside the app target.
# The combined project must never substitute its all-access trial or catalog.
view=Path(__file__).resolve().parent/'Fixtures/VoiceArcadeReview.swift.fixture'
for file in (app/'Sources').rglob('*.swift'):
    if 'VoiceArcadeReview' in file.read_text():
        sys.exit(f"Review-only access fixture is present in {file.name}")
for name in ('Preview.xcconfig','Release.xcconfig'):
    if 'com.speaksona.family.voice-arcade' in (project/name).read_text():
        sys.exit("The combined target must not select the all-game review bundle.")
if not view.is_file(): sys.exit("No isolated simulator test fixture")
# Substitute only the platform conditional for host-side evaluation of its three configurations.
body=view.read_text().replace('targetEnvironment(simulator)','SIMULATOR_FIXTURE').replace('import SonaFamilyAccess','')
policy=(path/'FamilyAccessPolicy.swift').read_text().replace('import SonaFamilyMigration','')
policy=policy[:policy.index('    public static func legacy')]+'}\n'+policy[policy.index('public enum FamilyAccessReason'):]
product=(path/'FamilyStoreCompatibility.swift').read_text()
product=product[product.index("public enum FamilyProductKind"):].split("\n}",1)[0]+"\n}\n"
identifiers=(project/'modules/SonaFamilyMigration/Sources/SonaFamilyMigration/FamilyStoreProduct.swift').read_text().split('public enum FamilyBillingPeriod',1)[0]
policy=identifiers+product+policy
games=(app/'Sources/GamesView.swift').read_text().split('struct GamesView:')[0].replace('import SwiftUI','')
test='''
extension Bundle { static var module: Bundle { .main } }
struct NativeAdventure: Decodable { let game:String; let talk:Bool }
struct Catalog: Decodable {let stories:[NativeAdventure]}
let source=FamilyEntitlementState()
let id = "com.speaksona.family.voice-arcade"
let config = try JSONDecoder().decode(FamilyAccessConfiguration.self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
let policy=FamilyAccessPolicy(configuration:config)
let stories=try JSONDecoder().decode(Catalog.self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[2]))).stories
let shouldReview=CommandLine.arguments[3]=="yes"
for bundle in [id, "com.speaksona.app",id+"-other","com.speaksona.family.native-preview"] {
 let enabled=VoiceArcadeReview.enabled(bundle)
 precondition(enabled == (shouldReview && bundle == id))
 let test=VoiceArcadeReview.displayAccess(source, reviewing:enabled)
 precondition(test.grants==source.grants && source.localTrialEnd==nil)
 if enabled {
  for game in NativeGame.allCases { precondition(policy.game(game.shippingID,state:test,canSellHere:false,at:Date()).allowed,game.rawValue) }
  let list=VoiceArcadeReview.adventures(stories)
  precondition(policy.story(test,at:Date()) && list.count==14 && Set(list.map{$0.game}).count==14 && !list.contains{$0.talk})
 } else { precondition(test==source) }
}
'''
with tempfile.TemporaryDirectory() as temp:
 f=Path(temp)/'main.swift';f.write_text(policy+games+body+test)
 for flags in (['-DDEBUG','-DSIMULATOR_FIXTURE'],['-DDEBUG'],['-DSIMULATOR_FIXTURE'],[]):
  subprocess.run(['xcrun','swiftc','-module-cache-path',temp+'/cache',*flags,str(f),'-o',temp+'/check'],check=True)
  subprocess.run([temp+'/check',path/'Resources/FamilyAccessCatalog.json',app/'Content/Adventures.json','yes' if len(flags)==2 else 'no'],check=True)
print('Verified all 39 simulator activities, unchanged grants and isolation for four bundle IDs in four configurations.')
