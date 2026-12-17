"""Render the Swift powers browser and active timer. macOS hosting supplies sample access and local images."""
import re, subprocess, sys, tempfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
out=Path(sys.argv[1]) if len(sys.argv)>1 else Path(tempfile.mkdtemp())
out.mkdir(exist_ok=True,parents=True)
def src(n): return (root/'SonaNativePreview/Sources'/(n+'.swift')).read_text()
host=src('HomeView').split('struct HomeView:')[0].replace('import UIKit','import AppKit')
views=src('GamesView').replace('@State private var showPowers = false','@State var showPowers = true')
views=views.replace('Image("daily-', 'sampleImage("daily-').replace('Image(game.cover)','sampleImage(game.cover)')
views=views.replace('ScrollView {','Group {').replace('ScrollView(.horizontal, showsIndicators: false) {','Group {')
daily=src('DailyArcade')+src('DailyArcadeView').split('private struct DailyBoardView:')[0]
swift=host+src('VoicePowers')+daily+r'''
private func sampleImage(_ name:String)->Image {
    let dir=URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(name+".imageset")
    let file=try! FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil).first{["png","jpg","jpeg"].contains($0.pathExtension)}!
    return Image(nsImage:NSImage(contentsOf:file)!)
}
struct DailyBoardView: View { let daily: DailyArcadeContext; var body: some View { EmptyView() } }
struct FamilyLibraryAccess {
    var allowsStory=true, offersLockedContent=false
    func shows(_ game: NativeGame) -> Bool { NativeGame.featured.contains(game) }
    func allows(_ game: NativeGame) -> Bool { true }
}
struct Card { let allowed=true, best=0;var info:Self{self};let pick=1 }
extension EnvironmentValues { var arcadeGameCards:[String:Card] { [:] } }
enum VoiceArcadeReview {static let active=true}
struct NativeAdventure:Identifiable { let game:String, gameName:String;var id:String {game} }
''' + views+r'''
@main struct Snap {
    @MainActor static func main() throws {
        let symbols=Set(VoicePower.guide.values.map{$0.symbol})
        for symbol in symbols { precondition(NSImage(systemSymbolName:symbol,accessibilityDescription:nil) != nil, symbol) }
        let key = UUID().uuidString
        let day = ArcadeCalendar.day()
        let context = DailyArcadeContext(owner: key, household:[key],
            dates:[day, ArcadeCalendar.shift(day, days:-1)], games:NativeGame.featured)
        defer { context.ledger.erase() }
        for game in ["run", "run", "tiles"] {
            _ = context.ledger.start(game:game, id:UUID(), day:day)
        }
        for width:CGFloat in [320,390,768] {
            let preview=GamesView(completed:[], access:FamilyLibraryAccess(),
                foundStories:[NativeAdventure(game:"lighthouse",gameName:"Light the Way"),NativeAdventure(game:"bridge",gameName:"Puzzle Bridge")], onPlay:{_ in})
            let sample=VStack(spacing:0) {
                preview.fixedSize(horizontal:false,vertical:true)
                HStack {
                    Text("Fruit Slice").font(.subheadline.bold())
                    Spacer()
                    VoicePowerMeter(power:VoicePower.guide["slice"]!,remaining:7150,duration:10000)
                }.padding(18).background(SonaPalette.paper)
            }.frame(width:width).environment(\.colorScheme,.light)
                .environment(\.horizontalSizeClass, width > 600 ? .regular : .compact)
                .environment(\.dailyArcade, context)
            let draw=ImageRenderer(content:sample)
            guard let cg=draw.cgImage else { fatalError() }
            let png=NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:])!
            let dest=URL(fileURLWithPath:CommandLine.arguments[2]).appendingPathComponent("guide-\(Int(width)).png")
            try png.write(to:dest)
            print(dest.path,cg.width,cg.height)
        }
    }
}
'''
with tempfile.TemporaryDirectory() as tmp:
    srcpath=Path(tmp)/'Guide.swift';srcpath.write_text(swift)
    subprocess.run(['xcrun','swiftc','-suppress-warnings','-parse-as-library','-Xfrontend','-disable-sandbox','-module-cache-path',str(out/'cache'),str(srcpath),'-o',tmp+'/guide'],check=True)
    subprocess.run([tmp+'/guide',root/'SonaNativePreview/Assets.xcassets',out],check=True)
# The two columns must keep a real gap. Bleeding through the middle also
# lets the adjacent game intercept the edge of a child's tap.
from PIL import Image
for width, cols in [(320, 2), (390, 2), (768, 3)]:
    trial = Image.open(out/f'guide-{width}.png').convert('RGB')
    paper = trial.getpixel((2,2))
    # The arcade is now above found adventures. Sample only the rows
    # containing the grid and every gap between its columns.
    for col in range(1, cols):
        middle = round(9 + (width - 18)*col/cols)
        start = int(trial.height * 0.25)
        end = int(trial.height * (0.70 if cols == 2 else 0.64))
        for y in range(start, end):
            for x in range(middle-2, middle+3):
                px = trial.getpixel((x,y))
                if max(abs(a-b) for a,b in zip(paper,px)) > 8:
                    raise AssertionError(f'Game art crossed the {width}-point grid spacing at {x},{y}')
print("No overlap between game columns at all three widths.")
