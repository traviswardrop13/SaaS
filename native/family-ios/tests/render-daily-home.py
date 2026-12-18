"""Static Home previews. Real Swift layouts, a local example player, synchronous artwork."""
from pathlib import Path
import json, re, tempfile, subprocess, sys
root = Path(__file__).resolve().parents[1]
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
out.mkdir(exist_ok=True, parents=True)
def src(name):
    return (root/'SonaNativePreview/Sources'/f'{name}.swift').read_text()
home = src('HomeView').split('private struct NativeHomeArtwork')[0].replace('import UIKit','import AppKit')
creator = "--creator" in sys.argv
# macOS ImageRenderer omits the host UITabBar. Use the actual app labels and
# symbols for a preview-only strip and leave iOS TabView untouched.
main = src('SonaNativePreviewApp').split('private var mainTabs:',1)[1].split('private func experienceContent',1)[0]
tabs = re.findall(r'\.tabItem \{ Label\("([^"]+)", systemImage:\s*"([^"]+)"\) \}', main)
assert [tab[0] for tab in tabs] == ["Home","Games","Books","My world"]
tab_data = 'let homeTabs: [[String]] = ' + json.dumps(tabs) + '\n'
home = home.replace('@State private var step = 0', '@State private var step = ExampleState.step')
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
swift = tab_data + (root/'modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront/EchoAction.swift').read_text() + home + gallery + src('DailyArcade') + daily + src('DailyStory') + src('DailyStoryProgress') + r"""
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
struct PreviewBuddy { var asset = "echo-welcome"; let title = "Echo" }
struct NativeHomePresentation { let booksTag: String }
enum ExampleState { static var step = 0 }
struct TabStrip: View {
    let saved: Bool
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<(saved ? 4 : 3), id: \.self) { i in
                VStack(spacing: 3) {
                    Image(systemName: homeTabs[i][1]).font(.system(size: 19, weight: .semibold))
                    Text(homeTabs[i][0]).font(.system(size: 11, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(i == 0 ? SonaPalette.teal : SonaPalette.ink)
                .frame(maxWidth: .infinity).frame(height: 50)
                .background(i == 0 ? SonaPalette.teal.opacity(0.09) : Color.clear, in: Capsule())
            }
        }
        .padding(5).background(.white.opacity(0.96), in: Capsule())
        .shadow(color: .black.opacity(0.09), radius: 8, y: 3)
        .padding(.horizontal, 16).padding(.bottom, 14)
        .frame(maxWidth: 540)
    }
}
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
            for n in [0,8,12,-1,101,102] {
                ExampleState.step = n > 100 ? n-100 : 0
                let pages = n > 100 ? 0 : max(0,n)
                let assigned = n == -1
                #if CREATOR
                StudioDictation.canDictate = !assigned
                #endif
                var cursor = DailyStoryProgress()
                for i in 0..<pages {
                    if i == 8 { cursor.win() }
                    cursor.accept(page:i)
                }
                let content = VStack(spacing: 0) {
                    HomeView(buddy:PreviewBuddy(asset:n == 12 ? "buddy-fox" : "echo-welcome"),targetSound:"R",hasGames:true,
                    goal:.init(n:pages,goal:20,done:false),dailyStory:assigned ? nil : story,
                    dailyProgress:cursor,hasHomework:assigned,
                    onReplay:{_ in}, onHomework:{}, home: .init(booksTag:"Included"), storyAccess:true, onAdventure:{},onOpen:{_ in},
                    onGrownUps:{}, onBuddy:{}, onCollection:{})
                    .environment(\.dailyArcade,context).environment(\.colorScheme,.light)
                    .frame(width:CGFloat(w),height:CGFloat(h))
                    TabStrip(saved: n == 12)
                }.frame(width: CGFloat(w)).background(SonaPalette.paper)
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
print('Rendered Home and preview tab strip at 320, 390 and 768 points in',out)
