#if DEBUG || SONA_STUDIO
import SwiftUI
import AppKit

/// Substitute disk loading only. The game models, views and positioning are
/// the same ones used by the iOS target.
struct NativeSetupArtworkImage: View {
    let path: String
    var contentMode: ContentMode = .fit

    var body: some View {
        let root = FileManager.default.currentDirectoryPath + "/Artwork/"
        let file = URL(fileURLWithPath: root + String(path.dropFirst("/assets/".count)))
        Image(nsImage: NSImage(contentsOf: file)!).resizable().aspectRatio(contentMode: contentMode)
    }
}

@MainActor @main
enum StudioGardenGallery {
    static let destination = URL(fileURLWithPath: CommandLine.arguments[1])

    static func fixture(_ engine: String, variant: Int, simple: Bool, interests: [String]? = nil) -> GardenTheme {
        let scene = StudioScene(motif: ["butterfly", "rocket", "cat"][variant],
                                weather: ["clear", "stars", "snow"][variant],
                                pose: ["rest", "sit", "peek"][variant], layout: variant, key: 23)
        let level = StudioLevel(engine: engine, goal: 3 + variant, variant: variant, seed: 123451,
                                obstacle: engine == "farm" && variant == 1 ? "rocks" : "none",
                                reward: "gem", scene: scene)
        let step = StudioStep(text: "Your turn!", word: "rice", emoji: "🍚",
                              item: ["🚜", "🚀", "🎵"][variant], world: "forest", scene: scene)
        let design = StudioDesign(vehicle: "rocket", palette: ["mint", "lagoon", "berry"][variant])
        let activity = StudioActivity(id: "sample", kind: "game", title: "Adventure", sound: "R",
                                      buddy: ["fox", "bunny", "dino"][variant], world: "forest",
                                      play: "world", interests: interests ?? [["space"], ["princesses"], ["gardens"]][variant], steps: [step], design: design)
        return GardenTheme(activity: activity, level: level, index: 0, simple: simple, paints: [:])
    }

    static func save(_ view: some View, _ name: String, _ width: CGFloat) throws {
        let content = view.frame(width: width).buttonStyle(.plain).padding(16)
            .background(SonaPalette.paper).environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, width == 320 ? .accessibility2 : .large)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1.5
        let cg = renderer.cgImage!
        let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
        try data.write(to: destination.appendingPathComponent("\(name)-\(Int(width)).png"))
    }

    static func main() throws {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        for (variant, width) in [CGFloat(390), 500, 288, 320].enumerated() {
            let v = variant % 3
            let simple = width == 320
            let kitchen = fixture("cook", variant: v, simple: simple)
            var stew = GardenKitchen(kitchen.plan)
            try save(GardenKitchenBoard(theme: kitchen, game: stew, onReady: { _ in }), "cook", width)
            for food in stew.order { precondition(stew.add(food)) }
            precondition(stew.stirTap())
            try save(GardenKitchenBoard(theme: kitchen, game: stew, onReady: { _ in }), "stir", width)
            while stew.phase == .mix { precondition(stew.stirTap()) }
            try save(GardenKitchenBoard(theme: kitchen, game: stew, onReady: { _ in }), "serve", width)

            let farm = fixture("farm", variant: v, simple: simple)
            var patch = GardenOrchard(farm.plan)
            if !patch.rocks.isEmpty {
                try save(GardenOrchardBoard(theme: farm, game: patch, onReady: { _ in }), "clear", width)
                for i in patch.rocks { precondition(patch.touch(i, with: .clear)) }
            }
            try save(GardenOrchardBoard(theme: farm, game: patch, onReady: { _ in }), "plant", width)
            for i in patch.crops.indices { precondition(patch.touch(i, with: .sow)) }
            try save(GardenOrchardBoard(theme: farm, game: patch, onReady: { _ in }), "water", width)
            for i in patch.crops.indices { precondition(patch.touch(i, with: .water)) }
            try save(GardenOrchardBoard(theme: farm, game: patch, onReady: { _ in }), "pick", width)
            while let i = patch.request { precondition(patch.touch(i, with: .pick)) }
            try save(GardenOrchardBoard(theme: farm, game: patch, onReady: { _ in }), "farmdone", width)

            let pet = fixture("pet", variant: v, simple: simple)
            var spa = GardenSalon(pet.plan)
            for tool in spa.routine {
                try save(GardenSalonBoard(theme: pet, game: spa, onReady: { _ in }), "pet-\(tool)", width)
                for spot in spa.points.indices { precondition(spa.clean(spot, with: tool)) }
            }
            try save(GardenSalonBoard(theme: pet, game: spa, onReady: { _ in }), "feed", width)
            precondition(spa.feed(spa.snack))
            try save(GardenSalonBoard(theme: pet, game: spa, onReady: { _ in }), "dress", width)
            precondition(spa.dress(spa.hats[0]))
            try save(GardenSalonBoard(theme: pet, game: spa, onReady: { _ in }), "worn", width)

            let fish = fixture("fish", variant: v, simple: simple)
            var lake = GardenLagoon(fish.plan)
            try save(GardenLagoonBoard(theme: fish, game: lake, onReady: { _ in }), "aim", width)
            precondition(lake.cast(x: lake.position(of: lake.target!).x))
            for _ in 0..<10 { lake.tick(0.1) }
            try save(GardenLagoonBoard(theme: fish, game: lake, onReady: { _ in }), "net", width)

            let bake = fixture("bake", variant: v, simple: simple)
            var cake = GardenPastry(bake.plan)
            try save(GardenPastryBoard(theme: bake, game: cake, onReady: { _ in }), "cut", width)
            precondition(cake.cut(cake.mold))
            try save(GardenPastryBoard(theme: bake, game: cake, onReady: { _ in }), "pipe", width)
            for i in cake.pattern.indices {
                cake.choose(cake.pattern[i])
                precondition(cake.pipe(i))
            }
            for i in 0..<45 {
                let angle = Double(i) * 2.4 + .pi/8
                let radius = 33 + Double(i % 7) * 6
                _ = cake.sprinkle(at: CGPoint(x: 114 + cos(angle)*radius, y: 114 + sin(angle)*radius))
            }
            try save(GardenPastryBoard(theme: bake, game: cake, onReady: { _ in }), "stamp", width)
            precondition(cake.stamp(.buddy))
            try save(GardenPastryBoard(theme: bake, game: cake, onReady: { _ in }), "cookie", width)
        }
        for tags in [["pizza"], ["ice cream"]] {
            let kitchen = fixture("cook", variant: 2, simple: false, interests: tags)
            var recipe = GardenKitchen(kitchen.plan)
            if recipe.style == .pizza {
                precondition(recipe.stirTap())
                try save(GardenKitchenBoard(theme: kitchen, game: recipe, onReady: { _ in }), "pizza", 390)
                while recipe.phase == .mix { precondition(recipe.stirTap()) }
                precondition(recipe.add(.cheese))
                try save(GardenKitchenBoard(theme: kitchen, game: recipe, onReady: { _ in }), "top", 390)
            }
            while let item = recipe.next { precondition(recipe.add(item)) }
            if recipe.style == .pizza {
                try save(GardenKitchenBoard(theme: kitchen, game: recipe, onReady: { _ in }), "oven", 288)
                precondition(recipe.bake())
                try save(GardenKitchenBoard(theme: kitchen, game: recipe, onReady: { _ in }), "baked", 390)
            } else {
                while recipe.phase == .mix { precondition(recipe.stirTap()) }
                try save(GardenKitchenBoard(theme: kitchen, game: recipe, onReady: { _ in }), "sundae", 390)
            }
        }

        for pet in ["puppies", "bears", "monsters"] {
            let salon = fixture("pet", variant: 1, simple: false, interests: [pet])
            let game = GardenSalon(salon.plan)
            try save(GardenSalonBoard(theme: salon, game: game, onReady: { _ in }), pet, 390)
        }
        for group in [["whales", "sharks", "octopuses"], ["dolphins", "turtles", "fish"]] {
            let lagoon = fixture("fish", variant: 1, simple: false, interests: group)
            try save(GardenLagoonBoard(theme: lagoon, onReady: { _ in }), group[0], 390)
        }
        print("Garden gallery rendered at \(destination.path)")
    }
}
#endif
