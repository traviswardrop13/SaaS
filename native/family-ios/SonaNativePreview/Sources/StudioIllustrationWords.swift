#if DEBUG || SONA_STUDIO
import SwiftUI
import ImageIO

/// The same Sona picture in the adult's preview, the book and the printed cards.
struct StudioIllustrationWord: View {
    let word: String

    var body: some View {
        Group {
            if let picture = StudioIllustrationAssets.word(word) {
                Image(decorative: picture, scale: 1).resizable().aspectRatio(contentMode: .fit)
            } else if let match = StudioCatalog.shared.words.values.lazy.flatMap({ $0 }).first(where: { $0.word == word }) {
                Text(verbatim: match.emoji)
            } else {
                Color.clear
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: word))
    }
}

enum StudioIllustrationAssets {
    // One memory budget for the held cutouts, landscapes and costumes. Never
    // retain a whole 1254 px sheet for each small word used in a scene.
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    private static func load(_ name: String, crop: CGRect? = nil) -> CGImage? {
        let key = (name + (crop.map { "#\($0)" } ?? "")) as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let url = Bundle.main.url(forResource: name, withExtension: "webp", subdirectory: "crafted"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let original = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let result: CGImage
        if let crop {
            guard let piece = original.cropping(to: crop),
                  let bitmap = CGContext(data: nil, width: piece.width, height: piece.height, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            bitmap.draw(piece, in: CGRect(x: 0, y: 0, width: piece.width, height: piece.height))
            guard let copy = bitmap.makeImage() else { return nil }
            // The authored sheets have generous square framing. Remove empty
            // vertical padding so feet and wheels meet their contact shadow.
            result = trimPadding(bitmap, copy)
        } else {
            result = original
        }
        cache.setObject(result, forKey: key, cost: result.bytesPerRow * result.height)
        return result
    }

    private static func trimPadding(_ bitmap: CGContext, _ image: CGImage) -> CGImage {
        guard let pixels = bitmap.data?.assumingMemoryBound(to: UInt8.self) else { return image }
        func hasInk(_ row: Int) -> Bool {
            let alpha = pixels.advanced(by: row * bitmap.bytesPerRow + 3)
            for x in 0..<image.width where alpha[4*x] > 48 { return true }
            return false
        }
        let rows = 0..<image.height
        guard let first = rows.first(where: hasInk), let last = rows.last(where: hasInk) else { return image }
        let top = max(0, first - 8), bottom = min(image.height, last + 9)
        return image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: bottom-top)) ?? image
    }

    // All dynamic lookups are exact matches against bundled data. No text in
    // an activity, including a scene returned by the creator, becomes a URL.
    static func landscape(_ world: String) -> CGImage? {
        guard StudioCatalog.shared.interests.contains(where: { $0.world == world }) else { return nil }
        return load("customize-\(world)-v2")
    }

    static func buddy(_ name: String, pose: String) -> CGImage? {
        guard StudioCatalog.shared.interests.contains(where: { $0.buddy == name }),
              ["sit", "peek", "rest", "run", "cheer"].contains(pose) else { return nil }
        let pose = name == "fox" && ["sit", "run"].contains(pose) ? "rest" : pose
        return load("buddy-\(name)-\(pose)") ?? load("buddy-\(name)-rest")
    }

    static func motif(_ id: String) -> CGImage? {
        switch id {
        case "rocket": return load("game/rocket-ship")
        case "rover": return load("game/racecar-car")
        case "train": return load("game/train-engine-coach-v1")
        case "boat": return load("game/treasure-boat")
        case "dino": return load("game/dino-steg")
        case "flower": return load("game/flower-bloom")
        case "fish": return load("game/fish-swimmer-v1")
        case "soccer": return load("game/soccer-ball")
        case "unicorn": return buddy("unicorn", pose: "sit")
        case "cat", "castle", "robot", "plane", "puppy", "pizza", "guitar": return word(id)
        default: return nil   // Draw the remaining motifs from the local vector album.
        }
    }

    enum Accent: String, CaseIterable {
        case bubble = "game/bubble"
        case chest = "game/treasure-chest"
        case cloud = "game/cloud"
        case star = "game/star"
        case hoop = "game/hoops-board"
        case sports = "game/ball"
        case piano = "game/windup-musicbox"
        case monster = "game/monster-base-v1"
        case strawberry = "fruit-strawberry"
        case tree = "run-pine-v2"
        case snowman = "game/snowman-done"
        case planet = "game/rocket-planet-mint-v1"
        case flower = "run-daisy-v2"
        case rock = "run-rock-v2"
        case moonRock = "game/space-rock-v1"
        case moss = "game/bridge-moss"
        case blossom = "game/bridge-blossom"
        case snowball = "game/snowman-ball-clean-v1"
    }

    static func accent(_ type: Accent) -> CGImage? {
        load(type.rawValue)
    }

    static func word(_ word: String) -> CGImage? {
        guard let tile = tiles[word] else { return nil }
        let sheet = String(format: "words/feed-words-%02d", tile.sheet)
        let crop = CGRect(x: tile.x, y: tile.y, width: tile.width, height: tile.height)
        return load(sheet, crop: crop)
    }

    // Sona's authored crop table from public/crafted-words.js. Same 1254 x 1254
    // sheets as Feed Echo, restricted to the Studio bank and scene props.
    private typealias Tile = (sheet: Int, x: Int, y: Int, width: Int, height: Int)
    private static let tiles: [String: Tile] = [
        "apple": (1, 450, 33, 364, 364),
        "ball": (1, 456, 846, 343, 343),
        "balloon": (1, 827, 813, 427, 427),
        "button": (5, 58, 71, 303, 303),
        "car": (5, 12, 819, 435, 435),
        "crab": (7, 855, 844, 377, 377),
        "cup": (8, 50, 57, 375, 375),
        "hat": (14, 418, 0, 414, 418),
        "house": (14, 0, 418, 418, 418),
        "owl": (20, 429, 418, 407, 416),
        "pillow": (22, 418, 0, 418, 418),
        "plate": (22, 836, 418, 418, 417),
        "snail": (26, 836, 418, 418, 418),
        "wagon": (31, 418, 836, 418, 418),
        "banana": (2, 36, 16, 365, 365),
        "bear": (2, 868, 419, 386, 386),
        "bed": (2, 26, 822, 388, 388),
        "bee": (2, 448, 855, 351, 351),
        "bicycle": (3, 396, 72, 480, 367),
        "bird": (3, 892, 93, 352, 352),
        "blocks": (3, 443, 481, 402, 402),
        "boat": (3, 826, 450, 428, 428),
        "book": (3, 416, 919, 443, 262),
        "bug": (4, 33, 866, 344, 344),
        "bulldozer": (4, 425, 842, 397, 397),
        "bus": (4, 847, 854, 377, 377),
        "cake": (5, 35, 436, 361, 361),
        "carrot": (5, 458, 826, 406, 406),
        "castle": (5, 861, 806, 373, 407),
        "cat": (6, 0, 4, 417, 417),
        "chair": (6, 851, 21, 397, 397),
        "cheese": (6, 49, 460, 346, 346),
        "cherry": (6, 463, 425, 376, 376),
        "chicken": (6, 845, 418, 409, 409),
        "chips": (6, 24, 818, 408, 408),
        "chocolate": (6, 426, 823, 401, 401),
        "clock": (6, 858, 836, 368, 368),
        "cloud": (7, 29, 24, 403, 403),
        "cookie": (7, 461, 454, 348, 348),
        "cow": (7, 436, 802, 402, 402),
        "dad": (8, 419, 7, 426, 426),
        "deer": (8, 893, 0, 320, 430),
        "desk": (8, 9, 441, 396, 396),
        "dinosaur": (8, 868, 422, 383, 390),
        "dog": (9, 19, 24, 391, 391),
        "doll": (9, 437, 34, 383, 383),
        "door": (9, 861, 27, 381, 381),
        "dragon": (9, 447, 417, 403, 403),
        "drum": (9, 469, 854, 340, 340),
        "duck": (10, 32, 20, 392, 392),
        "egg": (10, 882, 55, 332, 332),
        "elephant": (10, 29, 405, 424, 424),
        "fan": (10, 862, 426, 374, 374),
        "farm": (10, 17, 801, 440, 440),
        "feather": (10, 867, 831, 387, 387),
        "fire": (11, 430, 26, 382, 382),
        "fish": (11, 848, 38, 377, 377),
        "flag": (11, 458, 433, 364, 364),
        "foot": (11, 45, 818, 378, 378),
        "fork": (11, 439, 812, 382, 382),
        "fox": (12, 0, 0, 420, 418),
        "frog": (12, 420, 0, 416, 418),
        "game": (12, 836, 0, 418, 390),
        "gate": (12, 0, 418, 420, 377),
        "gift": (12, 420, 418, 416, 418),
        "giraffe": (12, 836, 390, 418, 446),
        "girl": (12, 0, 795, 420, 459),
        "goat": (13, 418, 0, 418, 418),
        "goose": (13, 836, 0, 418, 418),
        "guitar": (13, 418, 418, 418, 418),
        "jacket": (14, 832, 418, 422, 418),
        "jam": (14, 0, 836, 418, 418),
        "jar": (14, 418, 836, 414, 418),
        "jeep": (14, 832, 836, 422, 418),
        "jet": (15, 0, 0, 421, 417),
        "juice": (15, 421, 0, 415, 418),
        "key": (15, 421, 418, 415, 401),
        "king": (15, 836, 426, 418, 410),
        "kite": (15, 421, 819, 415, 435),
        "ladder": (16, 418, 0, 418, 418),
        "lamp": (16, 836, 0, 418, 418),
        "leaf": (16, 0, 418, 418, 413),
        "lemon": (16, 418, 836, 418, 418),
        "lion": (17, 0, 0, 418, 437),
        "lock": (17, 836, 0, 418, 418),
        "lollipop": (17, 0, 437, 418, 414),
        "map": (17, 418, 845, 418, 409),
        "medal": (18, 0, 0, 418, 418),
        "milk": (18, 418, 0, 418, 418),
        "mom": (18, 836, 0, 418, 421),
        "monkey": (18, 0, 418, 418, 415),
        "moon": (18, 418, 418, 418, 418),
        "moth": (18, 836, 421, 418, 415),
        "mountain": (18, 418, 836, 418, 418),
        "mouse": (18, 836, 836, 418, 418),
        "muffin": (19, 418, 0, 418, 418),
        "mug": (19, 836, 0, 418, 418),
        "nail": (19, 0, 418, 418, 418),
        "nest": (19, 418, 418, 418, 418),
        "net": (19, 836, 418, 418, 418),
        "nine": (19, 0, 836, 418, 418),
        "noodle": (19, 418, 836, 418, 418),
        "nose": (19, 836, 836, 418, 418),
        "nut": (20, 0, 0, 429, 418),
        "paint": (20, 0, 836, 429, 418),
        "pan": (20, 836, 836, 418, 418),
        "panda": (21, 0, 0, 418, 435),
        "parrot": (21, 836, 0, 418, 418),
        "pen": (21, 836, 418, 418, 417),
        "pie": (21, 418, 836, 418, 418),
        "pig": (21, 836, 835, 418, 419),
        "pizza": (22, 0, 418, 418, 418),
        "plane": (22, 418, 418, 418, 410),
        "pumpkin": (22, 418, 828, 418, 426),
        "puppy": (22, 836, 835, 418, 419),
        "puzzle": (23, 0, 0, 418, 418),
        "rabbit": (23, 418, 0, 418, 418),
        "rain": (23, 0, 418, 418, 418),
        "ribbon": (23, 418, 418, 418, 418),
        "ring": (23, 836, 418, 418, 384), // Keep the next row's robot antenna out.
        "robot": (23, 836, 836, 418, 418),
        "rock": (24, 0, 0, 418, 418),
        "rocket": (24, 418, 0, 418, 418),
        "rose": (24, 418, 418, 418, 418),
        "sand": (24, 0, 836, 418, 418),
        "sandwich": (24, 418, 836, 418, 418),
        "seal": (25, 836, 0, 418, 418),
        "shark": (25, 418, 418, 418, 418),
        "sheep": (25, 836, 418, 418, 418),
        "shell": (25, 0, 836, 418, 418),
        "ship": (25, 418, 836, 418, 418),
        "shirt": (25, 836, 836, 418, 418),
        "shoe": (26, 0, 0, 418, 418),
        "shower": (26, 418, 0, 418, 418),
        "soap": (26, 418, 836, 418, 418),
        "sock": (26, 836, 836, 418, 418),
        "soup": (27, 836, 0, 418, 418),
        "spoon": (27, 418, 418, 418, 418),
        "star": (27, 836, 418, 418, 418),
        "sun": (27, 836, 836, 418, 418),
        "table": (28, 0, 0, 418, 418),
        "ten": (28, 836, 418, 418, 418),
        "tennis": (28, 0, 836, 418, 418),
        "think": (28, 418, 836, 418, 418),
        "thirty": (28, 836, 836, 418, 418),
        "thorn": (29, 0, 0, 418, 418),
        "thread": (29, 418, 0, 418, 418),
        "three": (29, 836, 0, 418, 418),
        "thumb": (29, 0, 418, 418, 418),
        "tiger": (29, 418, 418, 418, 418),
        "toe": (29, 0, 836, 418, 418),
        "tooth": (29, 836, 836, 418, 418),
        "top": (30, 418, 0, 418, 418),
        "toy": (30, 836, 0, 418, 418),
        "train": (30, 0, 418, 418, 418),
        "tree": (30, 836, 418, 418, 418),
        "truck": (30, 0, 836, 418, 418),
        "turtle": (30, 836, 836, 418, 418),
        "van": (31, 0, 0, 418, 418),
        "vase": (31, 418, 0, 418, 418),
        "vegetable": (31, 836, 0, 418, 418),
        "vest": (31, 0, 418, 418, 418),
        "video": (31, 418, 418, 418, 418),
        "violin": (31, 836, 418, 418, 418),
        "volcano": (31, 0, 836, 418, 418),
        "whale": (32, 22, 836, 418, 418),
        "zebra": (33, 16, 30, 412, 412),
        "zero": (33, 438, 40, 400, 400),
        "zigzag": (33, 841, 40, 406, 406),
        "zip": (33, 20, 460, 416, 416),
        "zipper": (33, 437, 470, 380, 380),
        "zoo": (33, 820, 458, 430, 430),
    ]
}
#endif
