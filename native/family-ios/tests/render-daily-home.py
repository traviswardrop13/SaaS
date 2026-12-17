"""Static Home previews. Real Swift layouts, a local example player, synchronous artwork."""
from pathlib import Path
import tempfile, subprocess, sys
root = Path(__file__).resolve().parents[1]
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
out.mkdir(exist_ok=True, parents=True)
def src(name):
    return (root/'SonaNativePreview/Sources'/f'{name}.swift').read_text()
home = src('HomeView').split('private struct NativeHomeArtwork')[0].replace('import UIKit','import AppKit')
creator = "--creator" in sys.argv
if creator:
    home = home.replace("#if DEBUG || SONA_STUDIO","#if CREATOR")
    home += src("StudioCatalogIdeas").split("    static let themes:")[0].replace("#if DEBUG || SONA_STUDIO","") + "}\n"
    home += r"""
struct StudioCatalog { static let shared = StudioCatalog(); let words = ["R":["rocket"]] }
struct StudioDictation { static var canDictate = true }
struct StudioShelfItems {
    var create: (@MainActor (String) -> (@MainActor () -> Void)?)? = { _ in {} }
    var starter: (@MainActor (String, Int) -> (@MainActor () -> Void)?)? = { _,_ in {} }
}
extension EnvironmentValues { var studioShelf: StudioShelfItems? { StudioShelfItems() } }
"""
for image in ('buddy.asset', 'story.game.cover','recentGame?.cover','image).resizable()'):
    home = home.replace('Image('+image, 'assetImage('+image)
gallery = src('GamesView').split('struct GamesView:')[0]
daily = src('DailyArcadeView').split('private struct DailyBoardView:')[0]
swift = (root/'modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront/EchoAction.swift').read_text() + home + gallery + src('DailyArcade') + daily + src('DailyStory') + src('DailyStoryProgress') + r"""
struct NativeHomeArtwork: View {
    let paths: [String]
    var body: some View {
        let path = paths[0].replacingOccurrences(of:"/assets/",with:"Artwork/")
        Image(nsImage: NSImage(contentsOfFile: path)!).resizable().scaledToFill()
    }
}
private func assetImage(_ name:String) -> Image {
    let dir = URL(fileURLWithPath:"SonaNativePreview/Assets.xcassets").appendingPathComponent(name + ".imageset")
    let files = try! FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil)
    let file = files.first{["png","jpg","jpeg"].contains($0.pathExtension)}!
    return Image(nsImage: NSImage(contentsOf:file)!)
}
struct PreviewBuddy { let asset = "echo-welcome", title = "Echo" }
enum Destination { case games, books }
struct NativePracticeSummary { struct Goal { let n,goal:Int; let done:Bool } }
struct DailyBoardView: View { let daily:DailyArcadeContext; var body:some View { EmptyView() } }

@main struct Snap {
    @MainActor static func main() throws {
        let day = ArcadeCalendar.day()
        let context = DailyArcadeContext(owner:UUID().uuidString, household:[], dates:[day,ArcadeCalendar.shift(day,days:-1)], games:NativeGame.featured)
        let story = DailyStory(day:"2026-12-17",sound:"R")
        let output = URL(fileURLWithPath:CommandLine.arguments[1])
        for (w,h) in [(320,534),(390,730),(768,900)] {
            for n in [0,8,12,-1] {
                let assigned = n == -1
                #if CREATOR
                StudioDictation.canDictate = !assigned
                #endif
                var cursor = DailyStoryProgress()
                for i in 0..<max(0,n) {
                    if i == 8 { cursor.win() }
                    cursor.accept(page:i)
                }
                let content = HomeView(buddy:PreviewBuddy(),targetSound:"R",hasGames:true,
                    goal:.init(n:max(0,n),goal:20,done:false),dailyStory:assigned ? nil : story,
                    dailyProgress:cursor,hasHomework:assigned,
                    onReplay:{_ in}, onHomework:{}, storyAccess:true, onAdventure:{},onOpen:{_ in},
                    onGrownUps:{}, onBuddy:{}, onCollection:{})
                    .environment(\.dailyArcade,context).environment(\.colorScheme,.light)
                    .frame(width:CGFloat(w),height:CGFloat(h))
                let render = ImageRenderer(content:content)
                render.scale = 2
                guard let cg = render.cgImage else { fatalError() }
                let check = NSBitmapImageRep(cgImage: cg)
                let colors = Set((0..<cg.height).map { y in check.colorAt(x:cg.width / 2, y:y)?.description ?? "" })
                precondition(colors.count > 6, "Blank render at width " + String(w))
                let png = NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:])!
                try png.write(to:output.appendingPathComponent("home-\(w)-\(n).png"))
            }
        }
    }
}
"""
with tempfile.TemporaryDirectory() as folder:
    path = Path(folder)
    (path/'home.swift').write_text(swift)
    plugin = Path(subprocess.check_output(['xcrun','--sdk','macosx','--show-sdk-platform-path'], text=True).strip()) / 'Developer/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib'
    options = ['-load-plugin-library', str(plugin)] if plugin.exists() else []
    if creator: options += ["-DCREATOR"]
    subprocess.run(['swiftc',*options,'-parse-as-library','-module-cache-path',str(out/'cache'),str(path/'home.swift'),'-o',str(path/'sample')],check=True,cwd=root)
    subprocess.run([path/'sample',out.resolve()],check=True,cwd=root)
print('Rendered four Home states at 320, 390 and 768 points in',out)
