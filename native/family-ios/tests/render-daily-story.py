#!/usr/bin/env python3
"""Render real DailyStoryView pages and mission cards in macOS SwiftUI.

The speech controller is a fixture. This checks composition and bundled art,
not hardware permissions, narration, microphone input, persistence or timing.
"""
import argparse
from pathlib import Path
import subprocess
import tempfile


def declaration(source, name):
    start = source.index(name)
    return source[start:source.index('\n}', start) + 2]


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--project', type=Path, default=Path(__file__).resolve().parents[1])
parser.add_argument('--out', type=Path)
parser.add_argument('--day', default='2026-12-17')
parser.add_argument('--sound', default='R')
parser.add_argument('--all-games', action='store_true', help='Render all six mission stories')
args = parser.parse_args()
root = args.project.resolve()
src = root / 'SonaNativePreview/Sources'
out = (args.out or Path(tempfile.mkdtemp(prefix='sona-daily-story-'))).resolve()
out.mkdir(parents=True, exist_ok=True)


def source(name):
    return (src / (name + '.swift')).read_text()


# Mirror the Assets catalog and the authored /assets paths on macOS.
support = (root/'modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront/EchoAction.swift').read_text() + r'''
import AppKit
import SwiftUI

let project = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
func cover(_ name: String) -> NSImage {
    let location = project.appendingPathComponent("SonaNativePreview/Assets.xcassets/" + name + ".imageset")
    let files = try! FileManager.default.contentsOfDirectory(at: location, includingPropertiesForKeys: nil)
    guard let art = files.compactMap({ NSImage(contentsOf: $0) }).first else { fatalError(name) }
    return art
}
enum NativeSetupArtworkLoader {
    static func image(path: String) -> NSImage? {
        let relative = String(path.dropFirst("/assets/".count))
        guard let art = NSImage(contentsOf: project.appendingPathComponent("Artwork/" + relative))
        else { fatalError(path) }
        return art
    }
}
extension View {
    @MainActor func nativeReminderAudioOwner<Owner: AnyObject>(_ owner: Owner,
        close: @escaping @MainActor (Owner) async -> Void) -> some View { self }
}
struct NativeReadingAccess { func isCurrent() -> Bool { true } }
@MainActor final class DailyStoryVoice: ObservableObject {
    enum Phase: Equatable {
        case idle, narrating, asking, listening, checking, accepted, retry, denied, paused, unavailable, primer
    }
    @Published private(set) var phase: Phase
    var isRequestingPermission = false
    var needsToSave = false
    init(story: DailyStory, access: NativeReadingAccess) { phase = shownPhase }
    func start(page: Int) {}
    func pause() {}
    func resume() {}
    func retry() {}
    func allowMicrophone() {}
    func replay() {}
    func stop() {}
    func close() async {}
}
var shownPhase = DailyStoryVoice.Phase.listening
var showInterlude = false
'''
art = source('NativeSetupArtworkImage')
support += '\n'.join([
    declaration(source('GamesView'), 'enum NativeGame:'),
    declaration(source('NativeGuidedArcadeView'), 'struct DailyStoryMission {'),
    declaration(art, 'struct NativeSetupArtworkImage:').replace('Image(uiImage:', 'Image(nsImage:'),
    declaration(art, 'enum NativeSetupArtworkStyle {'),
])
view = source('DailyStoryView').replace('Image(story.game.cover)', 'Image(nsImage: cover(story.game.cover))')
view = view.replace('private var turningChapter = false', 'private var turningChapter = showInterlude')

runner = r'''
import AppKit
import SwiftUI

@main struct Render {
    @MainActor static func main() throws {
        let day = CommandLine.arguments[3], sound = CommandLine.arguments[4]
        let games = CommandLine.arguments[5] == "all" ? NativeGame.featured : [DailyStory(day: day, sound: sound).game]
        let samples: [(String, Int, DailyStoryVoice.Phase, Bool)] = [
            ("opening", 0, .listening, false), ("handoff", 7, .asking, false),
            ("mission", 7, .accepted, true), ("resolution", 8, .narrating, false),
            ("ending", 11, .accepted, true), ("permission", 0, .primer, false),
            ("denied", 4, .denied, false), ("retry", 2, .retry, false),
            ("paused", 1, .paused, false)
        ]
        for game in games {
            let story = DailyStory(day: day, sound: sound, game: game)
            for (name, page, phase, interlude) in samples {
                shownPhase = phase
                showInterlude = interlude
                for (w, h) in [(320,530), (390,760)] {
                    let content = DailyStoryView(story: story, startIndex: page, access: .init(),
                        onPageComplete: { _ in }, onGame: {}, onFinish: {}, onExit: {})
                        .frame(width: CGFloat(w), height: CGFloat(h)).environment(\.scenePhase, .active)
                        .environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .large)
                    let renderer = ImageRenderer(content: content)
                    renderer.scale = 1
                    let filename = "\(game.shippingID)-\(name)-\(w).png"
                    guard let image = renderer.cgImage, image.width == w, image.height == h,
                          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                        else { fatalError(filename) }
                    try data.write(to: output.appendingPathComponent(filename))
                }
            }
            print("\(story.title) — \(game.title), \(samples.count * 2) frames")
        }
    }
}
'''
with tempfile.TemporaryDirectory(prefix='sona-daily-render-') as scratch:
    build = Path(scratch)
    files = []
    for name, body in [('Support', support), ('DailyStory', source('DailyStory')),
                       ('DailyStoryView', view), ('Runner', runner)]:
        path = build / (name + '.swift')
        path.write_text(body)
        files.append(path)
    exe = build / 'render'
    subprocess.run(['xcrun', 'swiftc', '-parse-as-library', '-Xfrontend', '-disable-sandbox',
                    '-module-cache-path', str(build / 'cache'), *files, '-o', exe], check=True)
    subprocess.run([exe, root, out, args.day, args.sound, 'all' if args.all_games else 'today'], check=True)
print('Rendered to', out)
