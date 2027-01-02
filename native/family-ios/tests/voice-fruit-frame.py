#!/usr/bin/env python3
"""Render Fruit Slice during an earned slowdown with two or three fruit in flight.

Tick the production SpriteKit scene with supplied speed and gestures. Use the
same macOS render harness as render-games.py to show the airborne fruit and
SwiftUI orchard. This does not simulate a microphone or a device capture.
"""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--project', type=Path, default=Path(__file__).resolve().parents[1])
parser.add_argument('--out', type=Path, default=Path(tempfile.gettempdir()) / 'fruit-mid-run.png')
parser.add_argument('--trio', action='store_true', help="Capture the later purple, yellow and red cluster")
parser.add_argument('--width', type=int, choices=(320, 390, 430), default=390)
args = parser.parse_args()
root = args.project.resolve()
dest = args.out.resolve()
dest.parent.mkdir(exist_ok=True, parents=True)


def src(name):
    return (root / 'SonaNativePreview' / 'Sources' / (name + '.swift')).read_text()


def part(code, begin, end):
    first = code.index(begin)
    return code[first:code.index(end, first)]


host = (root / 'tests' / 'render-games.py').read_text()
support = ('import AppKit\nimport SpriteKit\nimport SwiftUI\n' +
           part(host, 'let project = URL', 'class NativeArtworkLoader') +
           part(host, 'struct RenderedProgress:', 'struct SliderFrame:') +
           part(host, 'struct UIImpactFeedbackGenerator {', 'struct NativeMotorChime {') +
           part(host, 'struct NativeArcadeRoundRecord {', "''' + src('HomeView')") +
           src('ArcadeChargeScene')[src('ArcadeChargeScene').index('struct FruitOrchardBackdrop:'):] +
           src('PianoSound') +
           (root / 'modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront/EchoAction.swift').read_text() +
           src('HomeView').split('struct HomeView:')[0].replace('import UIKit', '') +
           part(src('ArcadeRoundView'), 'private struct GuidedReplayKey:', 'private struct PianoBoard:') +
           src('NativeArcadeRun') +
           src('ArcadeBanner') + src('ArcadeCue') + src('ArcadeCuePlayer').replace('import UIKit', '') +
           src('NativeArcadePowerBoard') + src('NativeArcadeDifficulty') + src('NativeArcadeMotionClock'))
support = support.replace('Image(uiImage:', 'Image(nsImage:')
scene = (src('FruitSliceView').replace('import UIKit', '').replace('Image(uiImage:', 'Image(nsImage:')
         .replace('override func didMove(to view: SKView)', 'func prepareFrame()')
         .replace('override func touches', 'func touches')
         .replace('SKSpriteNode(imageNamed:', 'sprite(named:')
         .replace('SpriteView(scene: game.scene, options: [.allowsTransparency])', 'SceneFrame(scene: game.scene, prepare: {})')
         .replace('@StateObject private var game: FruitSliceGame', 'private let game: FruitSliceGame')
         .replace('_game = StateObject(wrappedValue: FruitSliceGame(stage: min(2, max(0, stage))))',
                  'game = FruitSliceGame(stage: min(2, max(0, stage)))'))
capture = r'''

@MainActor class PianoVoice: ObservableObject {
    func prepare() async {}
    func play(_ pitch: Int, volume: Float = 1) {}
    func stop() {}
}

extension FruitSliceScene {
    @MainActor func playSample(trio: Bool) -> ArcadePace {
        var pace = ArcadePace()
        let sample = trio ? 35 : 4
        accessibleSlice()
        for frame in 0...(sample * 120) {
            if tosses == sample {
                pace.advance(to: Double(frame) / 60, active: true)
                if !power.slowing { pace.boost() }
                setPower(.init(speed:pace.speed,revision:1,live:true,slowing:true))
            }
            update(Double(frame)/60)
            let age = fruit.first?.age ?? 0
            if tosses < sample && age > 0.75 { accessibleSlice() }
            if tosses == sample && age > 0.95 { break }
        }
        for node in children where node.hasActions() && !fruit.contains(where: { $0.node === node }) {
            node.removeFromParent()
        }
        precondition(fruit.count == (trio ? 3 : 2) && power.slowing && pace.help == 1)
        return pace
    }
}

extension FruitSliceView {
    @MainActor func capture() async throws {
        let board = game.scene
        let width = CGFloat(Int(CommandLine.arguments[3])!)
        let height: CGFloat = width == 320 ? 510 : (width == 390 ? 755 : 810)
        board.size = CGSize(width:width, height:height)
        board.prepareFrame()
        let pace = board.playSample(trio: CommandLine.arguments[4] == "3")
        await Task.yield()
        let view = VStack(spacing:0) {
            self.frame(width:width, height:height)
                .environment(\.arcadePause, {})
                .environment(\.arcadeBanner, AnyView(ArcadeBannerPill(text: "SLOW-MO!", symbol: "tortoise.fill", bright: true,
                                                                      remaining: pace.remaining)))
        }.frame(width:width)
            .environment(\.colorScheme,.light).environment(\.scenePhase,.active)
            .environment(\.dynamicTypeSize,.large).buttonStyle(.plain)
            .progressViewStyle(RenderedProgress())
        let renderer = ImageRenderer(content:view)
        renderer.scale = 2
        let png = NSBitmapImageRep(cgImage:renderer.cgImage!).representation(using:.png,properties:[:])!
        try png.write(to:dest)
    }
}

@main struct Runner {
    @MainActor static func main() async throws {
        try await FruitSliceView(onLifeLost:{}).capture()
    }
}
'''
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp)
    code = path / 'Frame.swift'
    code.write_text(support + '\n' + scene + '\n' + capture)
    executable = path / 'frame'
    subprocess.run(['xcrun', 'swiftc', '-parse-as-library', '-suppress-warnings',
                    '-module-cache-path', str(Path(tempfile.gettempdir()) / 'sona-fruit-cache'),
                    str(code), '-o', str(executable)], check=True)
    subprocess.run([str(executable), str(root), str(dest), str(args.width), "3" if args.trio else "2"], check=True)
print(dest)
