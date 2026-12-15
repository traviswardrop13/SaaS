import SwiftUI
import AppKit

/// AppKit loader for the original artwork used by NativeSetupArtworkImage on iOS.
struct NativeSetupArtworkImage: View {
    let path: String
    var contentMode: ContentMode = .fit
    var body: some View {
        let file = String(path.dropFirst("/assets/".count))
        let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Artwork").appendingPathComponent(file)
        Image(nsImage: NSImage(contentsOf: url)!).resizable().aspectRatio(contentMode: contentMode)
    }
}

@main struct StudioSportsGallery {
    @MainActor static func save(_ board: some View, to url: URL, width: CGFloat, large: Bool) throws {
        let view = board.environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, large ? .accessibility5 : .large)
            .buttonStyle(SonaPressStyle())
            .padding(16).frame(width: width).fixedSize(horizontal: false, vertical: true)
            .background(SonaPalette.paper)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = NSBitmapImageRep(cgImage: renderer.cgImage!)
        try image.representation(using: .png, properties: [:])!.write(to: url)
        print(url.lastPathComponent, image.pixelsWide, image.pixelsHigh)
    }

    @MainActor static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let scenes = [
            ("putt", "sky", "fox", "rocket", "rocks", "gem", "clear", "mint", "🚀"),
            ("bowling", "space", "dino", "dino", "wind", "egg", "stars", "berry", "🦕"),
            ("volley", "beach", "lion", "boat", "current", "shell", "clear", "sunset", "⛵️"),
            ("skate", "mountain", "bee", "flower", "none", "star", "sunset", "lagoon", "🌻"),
            ("hoops", "snow", "unicorn", "unicorn", "wind", "badge", "snow", "berry", "🦄")
        ]
        for (i, scene) in scenes.enumerated() {
            let (kind, world, buddy, motif, obstacle, reward, weather, palette, item) = scene
            for width in [390.0, 292.0, 480.0, 320.0] {
                let large = width == 320
                let tricky = width == 292
                let design = StudioDesign(palette: palette, difficulty: tricky ? "tricky" : "regular", hero: buddy)
                let step = StudioStep(text: "Ready to play?", word: "ready", emoji: "⭐️", item: item, world: world)
                let art = StudioScene(motif: motif, weather: weather, pose: "rest", layout: i % 4, key: 271)
                let level = StudioLevel(engine: kind, goal: 5, variant: tricky ? 2 : i % 3, seed: Int(width) * 18 + i,
                                        obstacle: obstacle, reward: reward, scene: art)
                let activity = StudioActivity(id: "sample", kind: "game", title: "Play", sound: "R", buddy: buddy,
                    world: world, play: "world", interests: ["sports"], steps: [step], design: design, levels: [level])
                let board = StudioSportsBoard(activity: activity, level: level, index: 0,
                    simple: width == 480, paints: [:], onReady: { _ in })
                let file = output.appendingPathComponent("\(kind)-\(Int(width)).png")
                try save(board, to: file, width: width, large: large)
                if CommandLine.arguments.contains("--play") && width == 390 {
                    var short = level
                    short.goal = 2
                    try StudioSportsInteraction().exercise(activity, short, folder: output)
                }
            }
        }
    }
}
