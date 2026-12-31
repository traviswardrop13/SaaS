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
assert [tab[0] for tab in tabs] == ["Home","Games","Books"]
tab_data = 'let homeTabs: [[String]] = ' + json.dumps(tabs) + '\n'
if creator:
    home = home.replace("#if DEBUG || SONA_STUDIO","#if CREATOR")
    home += r"""
struct StudioShelfItems {
    var create: (@MainActor (String) -> (@MainActor () -> Void)?)? = { _ in {} }
}
extension EnvironmentValues { var studioShelf: StudioShelfItems? { StudioShelfItems() } }
"""
# For the accessibility stress test, lay out the whole scrolling content.
# AppKit doesn't apply UIKit Dynamic Type. Approximate AX5 text sizes here.
home = home.replace('        GeometryReader { screen in', """
        if typeSize.isAccessibilitySize {
            contents(HomeLayout(height: 600, large: true, story: dailyStory != nil,
                     homework: hasHomework, streak: true, creation: create != nil), streak: 2)
                .foregroundStyle(SonaPalette.ink)
        } else {
        GeometryReader { screen in""", 1).replace(
            '    private func contents(', '    }\n    private func contents(', 1)
for style, size in [('title',58),('title2',55),('title3',53),('headline',53),('subheadline',49)]:
    home = home.replace('.system(.'+style+', design: .rounded)', '(typeSize.isAccessibilitySize ? Font.system(size: '+str(size)+',design: .rounded) : Font.system(.'+style+', design: .rounded))')
    home = home.replace('.font(.'+style+')', '.font(typeSize.isAccessibilitySize ? Font.system(size: '+str(size)+') : .'+style+')')
for image in ('buddy.asset', 'prize.cover','image).resizable()'):
    home = home.replace('Image('+image, 'assetImage('+image)
gallery = src('GamesView').split('struct GamesView:')[0]
daily = src('DailyArcadeView').split('private struct DailyBoardView:')[0]
swift = tab_data + (root/'modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront/EchoAction.swift').read_text() + home + gallery + src('DailyArcade') + daily + src('BookCatalog') + src('DailyStory') + src('DailyStoryProgress') + r"""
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
struct TabStrip: View {
    var body: some View {
        HStack(spacing: 3) {
            ForEach(homeTabs.indices, id: \.self) { i in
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

struct DailyBoardView: View { let daily:DailyArcadeContext; var body:some View { EmptyView() } }

@main struct Snap {
    @MainActor static func main() throws {
        let day = ArcadeCalendar.day()
        let catalog = try JSONDecoder().decode(NativeBookCatalog.self, from: Data(contentsOf: URL(fileURLWithPath: "SonaNativePreview/Content/Books.json")))
        let story = DailyStory(day: day, sound: "R", book: catalog.books.first { $0.id == "rosie-red-wagon" }!, game: .slice)
        let output = URL(fileURLWithPath:CommandLine.arguments[1])
        for (w,h) in [(320,474),(375,573),(390,730),(440,828),(768,900)] {
            for n in [0,8,12,-1,-2,-3,-4,-5] { // 8: read, the game is next. 12: done.
                let dates: Set<String> = n == -2 ? [] : [day,ArcadeCalendar.shift(day,days:-1)]
                let context = DailyArcadeContext(owner:UUID().uuidString,household:[],dates:dates,games:NativeGame.featured)
                let assigned = n == -1 || n == -3 || n == -4
                let large = n == -4
                var cursor = DailyStoryProgress()
                if n >= 8 { cursor.finishReading() }
                if n == 12 { cursor.finishGame() }
                let layout = HomeLayout(height:CGFloat(h),large:large,story:n != -3,homework:assigned,
                                        streak:!dates.isEmpty,creation: HAS_CREATOR)
                precondition(layout.scrolls == large)
                if !large && n != -3 {
                    precondition(layout.storyHeight > layout.pictureHeight + layout.labelHeight)
                }
                let home = HomeView(buddy:PreviewBuddy(asset:n == 12 ? "buddy-fox" : "echo-welcome"),
                                    hasGames:n != -3, dailyStory:n == -3 ? nil : story,
                                    dailyProgress:cursor,hasHomework:assigned,
                                    onHomework:{},storyAccess:n != -5,onStory:{},onOpen:{_ in},
                                    onGrownUps:{},onBuddy:{},onRewards:{})
                let content = VStack(spacing: 0) {
                    home.environment(\.dailyArcade, context).environment(\.colorScheme, .light)
                        .environment(\.dynamicTypeSize, large ? .accessibility5 : .large)
                        .frame(width:CGFloat(w),height:large ? nil : CGFloat(h))
                    TabStrip()
                }.frame(width: CGFloat(w)).background(SonaPalette.paper)
                let render = ImageRenderer(content:content)
                render.scale = 2
                guard let cg = render.cgImage else { fatalError() }
                precondition(cg.width == w * 2 && (large || cg.height == (h + 74) * 2))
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
    (path/'home.swift').write_text(swift.replace('HAS_CREATOR', 'true' if creator else 'false'))
    plugin = Path(subprocess.check_output(['xcrun','--sdk','macosx','--show-sdk-platform-path'], text=True).strip()) / 'Developer/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib'
    options = ['-load-plugin-library', str(plugin)] if plugin.exists() else []
    if creator: options += ["-DCREATOR"]
    subprocess.run(['swiftc',*options,'-parse-as-library','-module-cache-path',str(out/'cache'),str(path/'home.swift'),'-o',str(path/'sample')],check=True,cwd=root)
    subprocess.run([path/'sample',out.resolve()],check=True,cwd=root)
print('Rendered Home and preview tab strip at 320, 375, 390, 440 and 768 points in',out)
