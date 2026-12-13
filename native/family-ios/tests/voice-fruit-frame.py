#!/usr/bin/env python3
"""Render the real Fruit Slice board immediately after a Super Slice award.

Supply the accepted power event and tick the production SpriteKit scene. This
macOS harness draws the resulting scene graph with CoreGraphics where a Metal
device is unavailable. Frame-based physics, cut paths, textures and the SwiftUI
overlay come from the game. GPU-only fade/particle actions remain at their
initial frame. This does not simulate the microphone or claim a device capture.
"""
import argparse
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--project', type=Path, default=Path(__file__).resolve().parents[1])
parser.add_argument('--out', type=Path, default=Path(tempfile.gettempdir()) / 'lightning.png')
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
           part(host, 'struct NativeArcadeRoundRecord {', 'struct SceneFrame:') +
           src('HomeView').split('struct HomeView:')[0].replace('import UIKit', '') +
           part(src('ArcadeRoundView'), 'private struct GuidedReplayKey:', 'struct RoundActionStyle:') +
           src('NativeArcadePowerBoard') + src('NativeArcadeDifficulty') + src('NativeArcadeMotionClock'))
scene = (src('FruitSliceView').replace('import UIKit', '')
         .replace('override func didMove(to view: SKView)', 'func prepareFrame()')
         .replace('override func touches', 'func touches')
         .replace('SKSpriteNode(imageNamed:', 'sprite(named:')
         .replace('let half = SKSpriteNode(texture: halfTexture)', 'let half = SKSpriteNode(texture: halfTexture); half.name = original.name')
         .replace('SpriteView(scene: game.scene)', 'Snapshot(scene: game.scene)')
         .replace('@StateObject private var game: FruitSliceGame', 'private let game: FruitSliceGame')
         .replace('_game = StateObject(wrappedValue: FruitSliceGame(stage: min(2, max(0, stage))))',
                  'game = FruitSliceGame(stage: min(2, max(0, stage)))'))
capture = r'''
private struct Snapshot: View {
    let scene: SKScene
    var body: some View {
        Image(decorative: image(), scale: 2)
    }

    func image() -> CGImage {
        let g = CGContext(data: nil, width: Int(scene.size.width*2), height: Int(scene.size.height*2),
                          bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.scaleBy(x: 2, y: 2)
        g.setFillColor(scene.backgroundColor.cgColor)
        g.fill(CGRect(origin: .zero, size: scene.size))
        func draw(_ node: SKNode) {
            guard !node.isHidden else { return }
            g.saveGState()
            g.translateBy(x: node.position.x, y: node.position.y)
            g.rotate(by: node.zRotation)
            g.scaleBy(x: node.xScale, y: node.yScale)
            g.setAlpha(node.alpha)
            if let shape = node as? SKShapeNode, let path = shape.path {
                g.setLineWidth(shape.lineWidth)
                g.setLineCap(shape.lineCap)
                g.setLineJoin(shape.lineJoin)
                g.setFillColor(shape.fillColor.cgColor)
                g.setStrokeColor(shape.strokeColor.cgColor)
                g.addPath(path)
                g.drawPath(using: .fillStroke)
            }
            if let sprite = node as? SKSpriteNode, let name = sprite.name, let tex = sprite.texture {
                let rect = tex.textureRect()
                let bitmap = loadArt(name)!.cgImage(forProposedRect:nil, context:nil, hints:nil)!
                let crop = rect.applying(CGAffineTransform(scaleX:CGFloat(bitmap.width), y:CGFloat(bitmap.height)))
                let bounds = CGRect(x: -sprite.size.width*sprite.anchorPoint.x,
                                    y: -sprite.size.height*sprite.anchorPoint.y,
                                    width:sprite.size.width, height:sprite.size.height)
                g.beginTransparencyLayer(auxiliaryInfo:nil)
                g.draw(bitmap.cropping(to:crop)!, in:bounds)
                if sprite.colorBlendFactor > 0 {
                    g.setBlendMode(.sourceAtop)
                    g.setAlpha(sprite.colorBlendFactor)
                    g.setFillColor(sprite.color.cgColor)
                    g.fill(bounds)
                }
                g.endTransparencyLayer()
            }
            for child in node.children.sorted(by: { $0.zPosition < $1.zPosition }) { draw(child) }
            g.restoreGState()
        }
        for child in scene.children.sorted(by: { $0.zPosition < $1.zPosition }) { draw(child) }
        return g.makeImage()!
    }
}

extension FruitSliceView {
    @MainActor func capture() async throws {
        let board = game.scene
        board.size = CGSize(width:390, height:755)
        board.prepareFrame()
        board.setPower(.init(speed:0.55, revision:1), allowBurst:true)
        for frame in 0...27 { board.update(Double(frame)/60) }
        await Task.yield()
        precondition(game.sliced == 3 && game.wavePoints == 0)
        precondition(board.children.filter { $0.name == "super-slice-bolt" }.count == 3)
        let view = self.frame(width:390, height:755)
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
    subprocess.run([str(executable), str(root), str(dest)], check=True)
print(dest)
