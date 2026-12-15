#!/usr/bin/env python3
"""Render the native first playable boards at small and normal phone content sizes.

Run on macOS with Xcode and Pillow installed. This uses SwiftUI ImageRenderer on
macOS. It will catch layout and missing-art issues, but does not run iOS gestures,
audio, the speech overlays, navigation, timers, permissions or the save flow.
The harness never changes app files. It renders locally loaded artwork, mirrors
the first SpriteKit frame, supplies a sample Feed Echo turn, and prepares state
normally created on appearance. AppKit progress bars, sliders, pickers and
steppers are approximated with SwiftUI shapes. Scrollable pages also get
bottom-aligned images. System symbol coverage is specific to the host OS.
"""
import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageStat

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--project', type=Path, default=Path(__file__).resolve().parents[1])
parser.add_argument('--out', type=Path)
parser.add_argument('--powered', action='store_true', help='Show a speech-earned move and the active arcade effects')
parser.add_argument('--simple', action='store_true', help='Use the younger story paths and motor settings')
parser.add_argument('--only', nargs='+', help='Render only these board IDs, for example --only hoops soccer')
parser.add_argument('--stage', type=int, choices=(1,2,3), default=1, help='Stage number for Sprint, Tiles and Stack')
args = parser.parse_args()
out = (args.out or Path(tempfile.mkdtemp(prefix='sona-boards-'))).resolve()
out.mkdir(parents=True, exist_ok=True)
root = args.project.resolve()
app = root / 'SonaNativePreview'
rules = root / 'modules/SonaFamilyRules/Sources/SonaFamilyRules'
sizes = [(320, 540), (390, 755)]
print('Rendering to', out, flush=True)


def src(name):
    return (app / 'Sources' / (name + '.swift')).read_text()


def write(name, code):
    (out / (name + '.swift')).write_text(code)


def between(code, start, end, replacement):
    return code[:code.index(start)] + replacement + code[code.index(end, code.index(start)):]


write('Support', r'''
import AppKit
import SwiftUI
import SpriteKit

let project = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = URL(fileURLWithPath: CommandLine.arguments[2])
let assets = project.appendingPathComponent("SonaNativePreview/Assets.xcassets")
func loadArt(_ name: String) -> NSImage? {
    let folder = assets.appendingPathComponent(name + ".imageset")
    let files = try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
    let image = files?.first { ["png","jpg","jpeg","webp"].contains($0.pathExtension) }.flatMap { NSImage(contentsOf:$0) }
    if let image { return image }
    return NSImage(contentsOf:project.appendingPathComponent("SonaNativePreview/Resources/ArcadeDino/" + name + ".webp"))
        ?? NSImage(contentsOf:project.appendingPathComponent("Artwork/crafted/game/" + name + ".webp"))
        ?? NSImage(contentsOf:project.appendingPathComponent("Artwork/crafted/" + name + ".webp"))
}
func art(_ name: String) -> Image {
    guard let im = loadArt(name) else { fatalError("Missing artwork \(name)") }
    return Image(nsImage: im)
}
class NativeArtworkLoader {
    static let shared = NativeArtworkLoader()
    func image(path:String) async throws -> NSImage? {
        loadArt(URL(fileURLWithPath:path).deletingPathExtension().lastPathComponent)
    }
}
// A platform ScrollView snapshots blank in ImageRenderer. Measure its full
// vertical content, then reproduce the top viewport with an explicit clip.
private struct AtBottom: EnvironmentKey {
    static let defaultValue = false
}
extension EnvironmentValues {
    var atBottom: Bool {
        get { self[AtBottom.self] }
        set { self[AtBottom.self] = newValue }
    }
}
private enum MakerProbe: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var probeButton: Bool {
        get { self[MakerProbe.self] }
        set { self[MakerProbe.self] = newValue }
    }
}
struct VerticalViewport<Content: View>: View {
    @Environment(\.atBottom) private var atBottom
    @ViewBuilder let content: () -> Content
    var body: some View {
        GeometryReader { geo in
            content().frame(width:geo.size.width).fixedSize(horizontal:false,vertical:true)
                .frame(minHeight:geo.size.height,alignment:.top)
                .frame(width:geo.size.width,height:geo.size.height,alignment:atBottom ? .bottom : .top)
                .clipped()
        }
    }
}
// AppKit NSProgressIndicator draws a yellow placeholder in ImageRenderer.
// A SwiftUI-only style keeps progress in the layout at an equivalent size.
struct RenderedProgress: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { g in
            Capsule().fill(Color.secondary.opacity(0.22)).overlay(alignment:.leading) {
                Capsule().fill(.tint).frame(width:g.size.width * (configuration.fractionCompleted ?? 0))
            }
        }.frame(height:6)
    }
}
// NSView-backed controls cannot appear in an offscreen SwiftUI bitmap.
struct SliderFrame: View {
    @Environment(\.isEnabled) private var enabled
    let value: Binding<Double>
    let range: ClosedRange<Double>
    let title: Text?
    init(value:Binding<Double>, in range:ClosedRange<Double>, step:Double? = nil,
         onEditingChanged:((Bool)->Void)? = nil, label:(()->Text)? = nil) {
        self.value=value; self.range=range; title=label?()
    }
    var body: some View {
        HStack {
            if let title { title }
            GeometryReader { g in
                let fraction = (value.wrappedValue-range.lowerBound)/(range.upperBound-range.lowerBound)
                let x = 10 + fraction * (g.size.width - 20)
                Capsule().fill(.secondary.opacity(0.2)).frame(height:5)
                    .overlay(alignment:.leading) { Capsule().fill(.tint).frame(width:x) }
                    .overlay(alignment:.leading) { Circle().fill(.white).shadow(radius:2).frame(width:20,height:20).offset(x:x-10) }
                    .frame(height:30)
            }.frame(height:30)
        }.opacity(enabled ? 1 : 0.55)
    }
}
struct StepperFrame: View {
    let label: String
    init(_ label:String, value:Binding<Int>, in range:ClosedRange<Int>) { self.label=label }
    var body: some View {
        HStack { Text(label); Spacer(); Text(" −   |   + ").font(.headline).padding(7).background(.gray.opacity(0.14), in:Capsule()) }
    }
}
struct PickerFrame: View {
    let names:[String]
    let selected:Int
    var body: some View {
        HStack(spacing:3) {
            ForEach(names.indices,id:\.self) { i in
                Text(names[i]).frame(maxWidth:.infinity,minHeight:28)
                    .background(i == selected ? Color.white : .clear, in:RoundedRectangle(cornerRadius:6))
            }
        }.padding(3).background(.gray.opacity(0.14),in:RoundedRectangle(cornerRadius:8))
    }
}
struct UIImpactFeedbackGenerator {
    enum Style { case light }
    init(style: Style) {}
    func prepare() {}
    func impactOccurred(intensity: CGFloat) {}
}
struct UINotificationFeedbackGenerator {
    enum Style { case success }
    func prepare() {}
    func notificationOccurred(_ style: Style) {}
}
struct NativeMotorChime {
    func playCorrect(volume: Float?) {}
    func stop() {}
}
struct NativeDinoEffects {
    func play(_ key: String, volume: Float?) {}
    func stop() {}
}
struct NativeArcadeRoundRecord {
    let currentCount = 0
    func recordMove(qualifies: Bool) -> Bool { false }
    func recordPushedBlock() -> Bool { false }
    func recordStars() -> Bool { false }
}
struct NativeArcadeRoundContext {
    let level = 1, startingBest = 0
    let record: NativeArcadeRoundRecord? = nil
}
extension EnvironmentValues {
    var arcadeRoundContext: NativeArcadeRoundContext? { nil }
    var guidedArcadeRestoredLives: Int { 0 }
}
typealias UIEvent = NSEvent
class UITouch: NSObject { func location(in scene: SKScene) -> CGPoint { .zero } }
func sprite(named name: String) -> SKSpriteNode {
    let n = SKSpriteNode(texture:SKTexture(image:loadArt(name)!))
    n.name = name
    return n
}
// ImageRenderer cannot snapshot an SKView. Draw its initial, stationary sprite
// nodes using the actual scene's size, z-order, anchors, positions and artwork.
struct SceneFrame: View {
    let scene: SKScene
    let prepare: () -> Void
    var body: some View {
        Canvas { context, size in
            scene.size = size
            prepare()
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(nsColor:scene.backgroundColor)))
            for node in scene.children.sorted(by: { $0.zPosition < $1.zPosition }) {
                guard let sprite = node as? SKSpriteNode, let name = sprite.name else { continue }
                let r = sprite.frame
                context.draw(art(name), in:CGRect(x:r.minX, y:size.height-r.maxY, width:r.width, height:r.height))
            }
        }
    }
}
''' + src('HomeView').split('struct HomeView:')[0].replace('import UIKit', '') +
      src('GamesView').split('struct GamesView:')[0] +
      src('NativeDinoCollectionAccess').split('struct NativeDinoCollectionAccess')[1].split('@MainActor extension')[0].replace(' {', '\nstruct NativeDinoCollectionAccess {', 1))

boards = [
    'NativeSpeechGameProgress', 'NativeArcadePowerBoard', 'NativeArcadeDifficulty',
    'NativeArcadeMotionClock', 'StoryMovePower', 'NativeRobotCircuit', 'NativeChefPower',
    'NativeRaceCourse', 'NativeSpaceFlight', 'NativeDinoDig', 'NativeDinoBoard',
    'ArcadeRoundView', 'SprintView', 'JourneyGamesView', 'NativeTreasureBoard',
    'NativeRaceBoard', 'NativeSpaceFlightBoard', 'MakerGamesView', 'MeadowGamesView',
    'StoryGamesView', 'StoryVillageGamesView', 'StoryWorkshopGamesView',
    'DiscoveryGamesView', 'FlyingGamesView', 'FruitSliceView', 'NativeFeedRound',
]
treasure = (rules / 'NativeTreasureMotion.swift').read_text()
treasure = between(treasure, 'guard let url = Bundle.module.url', 'let text = try?', r'''
            let url = project.appendingPathComponent("modules/SonaFamilyRules/Sources/SonaFamilyRules/Rules/\(name).js")
            guard ''')
write('NativeTreasureMotion', treasure)

# ImageRenderer doesn't execute the views' artwork-loading tasks.
preload = {
    'ArcadeRoundView': {
        'sportArt': ['hoops-gym','hoops-floor','hoops-board','ball','soccer-stadium','soccer-ball','soccer-keeper'],
        'tileArt': ['tile-blue','tile-coral','tile-purple','tile-gold','tile-green'],
    },
    'SprintView': {
        'sprintArt': ['fox-runner','run-rock-v2','run-tree-v2','run-palm-v2','run-pine-v2','star','sprint-lane'],
    },
    'DiscoveryGamesView': {
        'discoveryArt': ['bubbles-sky','bubble','bubbles-wand','peekaboo-bg','peekaboo-door','peekaboo-door-open','dino-site'],
    },
    'MakerGamesView': {
        'makerArt': sorted(p.stem for p in (root / 'Artwork/crafted/game').glob('*-v1.webp')
                           if p.stem.split('-')[0] in ('pizza','castle','robot')),
    },
}

for name in boards:
    code = src(name).replace('import UIKit', 'import AppKit').replace('import SonaFamilyRules', '')
    code = re.sub(r'\bImage\((?!systemName:|uiImage:)', 'art(', code)
    code = code.replace('Image(uiImage:', 'Image(nsImage:').replace('UIImage(named: ', 'loadArt(').replace('UIImage', 'NSImage')
    code = re.sub(r'(?m)^.*try AVAudioSession.*\n', '', code)
    code = code.replace('ScrollView {', 'VerticalViewport {')
    code = code.replace('Slider(value:', 'SliderFrame(value:').replace('Stepper("Counterweights:', 'StepperFrame("Counterweights:')
    code = re.sub(r'Picker\("[^"]+", selection: \$(\w+)\) \{\s+ForEach\(names\.indices[^\n]+\s+\}\s+\.pickerStyle\(\.segmented\)', r'PickerFrame(names:names, selected:\1)', code)
    if name == 'MakerGamesView':
        # A second render paints only the actual Test power frame so we
        # can verify it is visible without scrolling at normal text sizes.
        code = code.replace('struct RobotCircuitRound: View {', r'struct RobotCircuitRound: View { @Environment(\.probeButton) private var probeButton')
        marker = '.accessibilityIdentifier("robot-test")'
        code = code.replace(marker, marker + '.overlay { if probeButton { Color(red: 1, green: 0, blue: 1) } }')
    for prop, names in preload.get(name, {}).items():
        code = code.replace(prop + ': [String: NSImage] = [:]', prop + ' = Dictionary(uniqueKeysWithValues: ' + json.dumps(names) + '.map { ($0, loadArt($0)!) })')
    if name in ('FlyingGamesView', 'FruitSliceView'):
        scene = 'round.scene' if name == 'FlyingGamesView' else 'game.scene'
        code = code.replace('override func didMove(to view: SKView)', 'func prepareFrame()')
        code = code.replace('override func touches', 'func touches').replace('SKSpriteNode(imageNamed:', 'sprite(named:')
        code = code.replace(f'SpriteView(scene: {scene})', f'SceneFrame(scene: {scene}, prepare: {scene}.prepareFrame)')
        code = code.replace('var phase: FlyingPhase = .ready', 'var phase: FlyingPhase = .playing')
    if name == 'StoryWorkshopGamesView':
        code = between(code.replace('SonaNavigation {', 'Group {'), '.navigationTitle(game.title)', '    @ViewBuilder private var board', '\n        }\n    }\n')
    if name in ('NativeSpaceFlightBoard', 'NativeRaceBoard'):
        names = 'NativeSpaceFlightBoard.assetNames' if name == 'NativeSpaceFlightBoard' else '["racecar-bg", "racecar-car", "racecar-cone", "racecar-finish", "star"]'
        code = code.replace('pictures: [String: NSImage] = [:]', 'pictures = Dictionary(uniqueKeysWithValues: ' + names + '.map { ($0, loadArt($0)!) })')
        little = 'true' if args.simple else 'false'
        code = code.replace('private var course = NativeRaceCourse()', 'private var course: NativeRaceCourse = { var c=NativeRaceCourse(); c.startLeg(0, little:' + little + (', voicePower:true' if args.powered else '') + '); return c }()')
    if name == 'JourneyGamesView':
        code = code.replace('spaceTrip: NativeSpaceFlight.Trip?', 'spaceTrip: NativeSpaceFlight.Trip? = .random()')
    if name == 'NativeTreasureBoard':
        if args.powered: code = code.replace('private var visible = false', 'private var visible = true')
        code = code.replace('state: NativeTreasureMotion.Snapshot? = nil', 'state: NativeTreasureMotion.Snapshot? = try! NativeTreasureMotion(seed: 7).beginLeg(0)')
        code = between(code, 'private struct NativeTreasurePointerSurface', 'struct NativeTreasureAsset', '''
private struct NativeTreasurePointerSurface: View {
    let enabled: Bool
    let down, move, up: (CGPoint) -> Void
    let cancel: () -> Void
    var body: some View { Color.clear }
}
''').replace('if let image { Image(nsImage: image)', 'if let image = loadArt(URL(fileURLWithPath:path).deletingPathExtension().lastPathComponent) { Image(nsImage: image)')
    if name == 'NativeDinoBoard':
        code = code.split('private final class NativeDinoEffects')[0].replace('.task(id: roundID) { await load() }','')
        code = between(code, '        let file = name + ".webp"', '        images.setObject(image', '''
        guard let image = loadArt(name) else { return nil }
''')
        code = code.replace('var motor: NativeDinoDig?', '''var motor: NativeDinoDig? = {
            let url = project.appendingPathComponent("SonaNativePreview/Resources/ArcadeDino/dino-catalog.json")
            let catalog = try! JSONDecoder().decode(NativeDinoCatalog.self, from:Data(contentsOf:url))
            var dig = NativeDinoDig(catalog:catalog)
            _ = dig.earnBrush()
            return dig
        }()''')
        code = code.replace('NativeDinoDrawing.scene(motor,', 'var scaled = motor; scaled.resize(size); NativeDinoDrawing.scene(scaled,')
    if name == 'NativeFeedRound':
        code = between(code, '@StateObject private var model:', '    var body:', '''
    let model = SampleFeed()
    @State private var concertStrum = false
''')
        code = code.replace('.nativeReminderAudioOwner(model) { await $0.close() }', '')
        code += src('NativeFeedSelection').split('struct NativeFeedBurstDetector')[0].replace('import SonaSpeechCore', '')
        code += '''
enum NativeWordCheckHelp { static let grownUps = "" }
class SampleFeed {
    struct NativeGameAudioIssue { let help: String }
    let audioIssue: NativeGameAudioIssue? = nil
    typealias Word = NativeFeedSelection.Word
    typealias Turn = NativeFeedSelection.Turn
    struct SampleSelection {
        let isSupported = true, soundLabel = "R", microphonePromise = ""
        let turns: [Turn]
        init() {
            let words = [("rain","🌧️"),("cat","🐈"),("sun","☀️"),("book","📕")].map { Word(word:$0.0,emoji:$0.1,position:"i") }
            let first = Turn(target:words[0],choices:words,ask:"",repeatAsk:"",markedWord:words[0].word)
            turns = Array(repeating:first,count:5)
        }
    }
    let selection = SampleSelection()
    var turn: Turn? { selection.turns.first }
    ''' + re.search(r'enum Phase: Equatable .*', src('NativeFeedController')).group() + '''
    let phase = Phase.choosing, status = "Tap the glowing picture!"
    let fed = 0, heardCount = 1, lifetimeFed = 0, fedPictures:[Word] = []
    let heard = true, needsSaveRetry = false
    func setForeground(_ active:Bool) {}
    func pick(_ word:Word) {}
    func listenAgain() {}
    func start() {}
    func enableMicrophone() {}
    func notNow() {}
    func exit() async {}
    func close() async {}
    func replay() async {}
}
'''
    write(name, code)

entries = {
    'slice': 'FruitSliceView(onLifeLost:{})',
    'sprint': 'SprintView(onRoundFinished:{}, stage:' + str(args.stage-1) + ', onLifeLost:{})',
    'feed': 'NativeFeedRound()',
}
for view, keys in [
    ('ArcadeRoundView', 'tiles stack hoops soccer'),
    ('DiscoveryGamesView', 'bubbles peekaboo dino'),
    ('FlyingGamesView', 'glide rise'),
    ('JourneyGamesView', 'racecar treasure space'),
    ('MakerGamesView', 'robot castle pizza'),
    ('MeadowGamesView', 'balloon flower rocket snowman train stars cake'),
    ('StoryGamesView', 'lighthouse windup bridge'),
    ('StoryVillageGamesView', 'waterwheel postboat bakery frontdoor lantern'),
    ('StoryWorkshopGamesView', 'trainline kite nestlift concert rooftops observatory'),
]:
    for key in keys.split():
        if view == 'FlyingGamesView':
            params = 'onLifeLost:{}'
        elif view == 'StoryGamesView':
            params = 'onComplete:{}'
        elif key in ('tiles','stack'):
            params = 'onRoundFinished:{}, stage:' + str(args.stage-1) + ', onLifeLost:{}'
        else:
            params = 'onRoundFinished:{}'
        entries[key] = f'{view}(game:.{key}, {params})'
catalog = (rules / 'Rules/say-game-selection.js').read_text()
spec = json.loads(catalog.split('const nativeSayGameConfig = ')[1].split(';')[0])
speech_host = src('NativeSayPlayRound').split('switch gameID {')[1].split('default:')[0]
supports_help = set(re.findall(r'"(\w+)"', speech_host))
if args.only:
    entries = {key:entries[key] for key in args.only}
    keep = {'NativeSpeechGameProgress','NativeArcadePowerBoard','NativeArcadeDifficulty',
            'NativeArcadeMotionClock','StoryMovePower','NativeDinoDig','ArcadeRoundView'}
    keep.update(board.split('(')[0] for board in entries.values())
    if 'JourneyGamesView' in keep:
        keep.update(['NativeTreasureBoard','NativeRaceBoard','NativeRaceCourse','NativeSpaceFlight','NativeSpaceFlightBoard'])
    if 'DiscoveryGamesView' in keep:
        keep.add('NativeDinoBoard')
    if 'MakerGamesView' in keep:
        keep.update(['NativeRobotCircuit','NativeChefPower'])
    boards = [b for b in boards if b in keep]
calls = []
for key, view in entries.items():
    if key not in ('slice','tiles','stack','sprint','rise','glide','feed'):
        story_steps = 6 if key in ('lighthouse','windup','bridge') else 5
        count = spec.get(key, {}).get('steps', story_steps if args.simple else 8)
        simple = 'true' if args.simple else 'false'
        help_request = '{ _ in false }' if key in supports_help else 'nil'
        view += rf'.environment(\.speechGameProgress, NativeSpeechGameProgress(count:{count},advance:{{}},wordIndex:0,isSimple:{simple},requestHelp:{help_request}))'
    if args.powered:
        view = view.replace('requestHelp:', 'voicePower:{true},requestHelp:')
        if key in ('slice','tiles','stack','sprint','rise','glide'):
            view += r'.environment(\.arcadePowerEffect, NativeArcadePowerEffect(speed:0.55,revision:1))'
    calls.append(f'try capture("{key}", {view})')
    if key == 'robot':
        calls.append(rf'try capture("robot-probe", {view}.environment(\.probeButton, true))')
    if key in ('feed','pizza','castle','robot','trainline','kite','nestlift','concert','rooftops','observatory'):
        calls.append(rf'try capture("{key}-end", {view}.environment(\.atBottom, true))')

# Verify that the symbol-only music keys and the balance hints actually draw.
# Apple silently returns an empty icon for an unknown system symbol.
symbols = set()
if 'StoryWorkshopGamesView' in boards:
    workshop = src('StoryWorkshopGamesView')
    for names in re.findall(r'let icons = (\[.*?\])', workshop):
        symbols.update(json.loads(names))
    symbols.update(re.findall(r'systemImage: "([^"]+)"', workshop))

write('Runner', r'''
import SwiftUI
import AppKit

@main struct Render {
    @MainActor static func main() throws {
        func capture<V:View>(_ key: String, _ board:V) throws {
            for (width,height) in ''' + str(sizes) + r''' {
                let content = board
                    .frame(width:CGFloat(width), height:CGFloat(height))
                    .environment(\.colorScheme,.light)
                    .environment(\.scenePhase,.active)
                    .environment(\.dynamicTypeSize,.large)
                    .buttonStyle(.plain)
                    .progressViewStyle(RenderedProgress())
                let renderer = ImageRenderer(content: content)
                renderer.scale = 2
                guard let image = renderer.cgImage else { fatalError("Image unavailable: \(key)") }
                let png = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!
                try png.write(to:dest.appendingPathComponent("\(key)-\(width).png"))
            }
            print(key); fflush(stdout)
        }
        ''' + '\n        '.join(calls) + r'''
        let symbols: [String] = ''' + json.dumps(sorted(symbols)) + r'''
        let missing = symbols.filter { NSImage(systemSymbolName:$0,accessibilityDescription:nil) == nil }
        if !missing.isEmpty {
            print("Unavailable symbols in the workshop games:",missing)
            exit(1)
        }
    }
}
''')
exe = out / 'render'
files = [out / (f + '.swift') for f in boards + ['Runner','Support','NativeTreasureMotion']]
cmd = ['xcrun','swiftc','-parse-as-library','-suppress-warnings','-Xfrontend','-disable-sandbox','-j','4','-module-cache-path',str(out/'cache'),*map(str,files),'-o',str(exe)]
subprocess.run(cmd, check=True)
subprocess.run([str(exe), str(root), str(out)], check=True)

for w, h in sizes:
    if 'robot' in entries:
        probe = Image.open(out / f'robot-probe-{w}.png').convert('RGB')
        hits = [j for j in range(probe.height) if sum(1 for i in range(0, probe.width, 4)
                if probe.getpixel((i,j)) == (255, 0, 255)) > 10]
        if len(hits) < 86 or hits[-1] >= probe.height - 2:
            raise RuntimeError(f'Test power is clipped at {w}×{h}, visible rows = {len(hits)}')
    for group in range(0, len(entries), 12):
        keys = list(entries)[group:group+12]
        thumb = 234
        row = int(thumb * h / w) + 44
        canvas = Image.new('RGB', (4 * (thumb+14) + 14, ((len(keys)+3)//4) * row + 14), '#eceef1')
        draw = ImageDraw.Draw(canvas)
        font = ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc', 17)
        for i, key in enumerate(keys):
            file = out / f'{key}-{w}.png'
            image = Image.open(file).convert('RGB')
            if image.size != (w*2,h*2) or max(ImageStat.Stat(image).stddev) < 3:
                raise RuntimeError(f'Check {file} for unexpected frame or empty board')
            image.thumbnail((thumb,row-36), Image.Resampling.LANCZOS)
            left, top = 14 + (i%4)*(thumb+14), 14 + (i//4)*row
            draw.text((left, top), key, font=font, fill='#172531')
            canvas.paste(image,(left,top+25))
        canvas.save(out / f'sheet-{w}-{1+group//12}.jpg', quality=92)
print(f'Rendered {len(entries)} game boards at {len(sizes)} content sizes.')
