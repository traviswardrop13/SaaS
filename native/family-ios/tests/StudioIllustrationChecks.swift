import SwiftUI
import PDFKit

@main enum StudioIllustrationChecks {
    typealias Art = StudioIllustrationAssets
    typealias Frame = StudioIllustrationFrame
    typealias Doc = StudioIllustrationDocument
    static let catalog = StudioCatalog.shared

    static func main() {
        checkStoryDirection()
        checkResources()
        checkComposition()
        for length in [4, 6] {
            let book = sample(length)
            checkPageTurns(book)
            checkStory(book)
            checkWorksheets(book)
        }
        checkLegacyAndLimits()
        if CommandLine.arguments.contains("--all-books") { checkAllBooks() }
        print("Illustration checks passed. Both endings, tagged PDFs, coloring margins and all paper games verified.")
    }

    private static func checkStoryDirection() {
        let brief = StudioBrief(kind: "book", sound: "R", interests: ["trains", "dinosaurs", "ocean", "lightning"],
                                tone: "adventure", length: 6, play: "find", revision: 0)
        let story = StudioSamples.make(brief)
        let cloud = Frame(activity: story.reading(alternate: false), index: 2)!
        let rabbit = Frame(activity: story.reading(alternate: true), index: 2)!
        precondition(cloud.step.world == "sea" && cloud.step.text.contains("clouds"))
        precondition(!cloud.description.contains("underwater"), "A carrot flying to the clouds cannot be underwater")
        precondition(!rabbit.description.contains("underwater"), "Use the setting of the opening on a quiet page")
        precondition(cloud.direction.world == "sky" && cloud.direction.prop == "carrot")
        precondition(rabbit.direction.world == story.world && rabbit.direction.prop == "rocket")
        let left = story.reading(alternate: false)
        let right = story.reading(alternate: true)
        for index in 0..<2 {
            precondition(fingerprint(Frame(activity: left, index: index)!) == fingerprint(Frame(activity: right, index: index)!))
        }
        let seat = Frame(activity: left, index: 3)!.direction
        precondition(seat.world == "sky" && seat.arrangement == .seated && seat.pose == "sit")
        precondition(Frame(activity: right, index: 3)!.direction.arrangement == .separate)
        precondition(Frame(activity: left, index: 4)!.direction.arrangement == .shower)
        let moon = Frame(activity: left, index: 5)!.direction
        let music = Frame(activity: right, index: 5)!.direction
        precondition(moon.world == "space" && moon.arrangement == .moonInRing)
        precondition(music.world == "sky" && music.motion == .music && music.prop == "cloud")
        let game = StudioActivity(id: story.id, kind: "game", title: story.title, sound: story.sound,
                                  buddy: story.buddy, world: story.world, play: "find", interests: story.interests,
                                  steps: story.steps)
        let board = Frame(activity: game, index: 2)!
        precondition(board.direction.world == "sea" && board.direction.pose == board.scene.pose)
        precondition(board.direction.weather == board.scene.weather && board.direction.arrangement == .separate)
    }

    private static func sample(_ length: Int) -> StudioActivity {
        let settings = StudioBrief(kind: "book", sound: "R", interests: ["space", "dinosaurs", "trains", "unicorns"],
                                   tone: "adventure", length: length, play: "find", revision: 0)
        let activity = StudioSamples.make(settings)
        precondition(activity.isValid && activity.fork != nil)
        return activity
    }

    private static func checkResources() {
        let words = Set(catalog.words.values.flatMap { $0.map(\.word) })
        precondition(!words.isEmpty)
        for word in words {
            guard let image = Art.word(word), image.width > 50, image.height > 50 else {
                preconditionFailure("Missing practice picture for \(word)")
            }
        }
        for world in Set(catalog.interests.map(\.world)) {
            precondition(Art.landscape(world) != nil, "Missing landscape \(world)")
        }
        for buddy in Set(catalog.interests.map(\.buddy)) {
            for pose in ["rest", "run", "peek", "cheer", "sit"] {
                precondition(Art.buddy(buddy, pose: pose) != nil, "Missing \(buddy) in \(pose)")
            }
        }
        for accent in Art.Accent.allCases { precondition(Art.accent(accent) != nil, accent.rawValue) }
        for motif in StudioScene.motifs {
            precondition(!StudioArt.regions(motif).isEmpty, "Missing coloring sheet \(motif)")
            precondition(Art.motif(motif) != nil || ["sub", "butterfly"].contains(motif))
        }
        precondition(Art.word("../game/rocket-ship") == nil)
        precondition(Art.buddy("../buddy-fox", pose: "sit") == nil && Art.buddy("fox", pose: "../sit") == nil)
        precondition(Art.landscape("../space") == nil)
        print("Checked \(words.count) practice pictures and all bundled poses, settings and coloring motifs.")
    }

    private static func replacing(_ book: StudioActivity, title: String? = nil, steps: [StudioStep]) -> StudioActivity {
        StudioActivity(id: book.id, kind: book.kind, title: title ?? book.title, sound: book.sound,
            buddy: book.buddy, world: book.world, play: book.play, interests: book.interests, steps: steps)
    }

    private static func fingerprint(_ frame: Frame) -> UInt64 {
        guard let image = frame.image(width: 320, height: 192),
              let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { preconditionFailure() }
        var hash = UInt64(0)
        for i in stride(from: 0, to: CFDataGetLength(data)-3, by: 68) {
            hash = (hash &* 16777619) ^ UInt64(bytes[i]) ^ (UInt64(bytes[i+1]) << 8) ^ (UInt64(bytes[i+2]) << 16)
        }
        return hash
    }

    private static func checkComposition() {
        let book = sample(4)
        precondition(Frame(activity: book, index: -1) == nil && Frame(activity: book, index: 4) == nil)
        var scenes = Set<UInt64>()
        for i in catalog.interests.indices {
            autoreleasepool {
                let interest = catalog.interests[i]
                let scene = StudioScene(motif: StudioScene.motifs[i % StudioScene.motifs.count],
                    weather: ["clear","rain","snow","stars","sunset","mist"][i%6],
                    pose: ["rest","run","peek","cheer","sit"][i%5], layout: i%4, key: i*123+1)
                var steps = book.steps
                let original = steps[0]
                steps[0] = StudioStep(text: original.text, word: original.word, emoji: original.emoji,
                                      item: interest.item, world: interest.world, scene: scene)
                let activity = replacing(book, steps: steps)
                let frame = Frame(activity: activity, index: 0)!
                precondition(frame.scene == scene && frame.direction.topic == interest.tag)
                precondition(frame.description.contains(original.word))
                if let detail = frame.direction.detail {
                    precondition(StudioIllustrationDirection.image(detail) != nil, "Missing prop \(detail)")
                }
                scenes.insert(fingerprint(frame))
            }
        }
        precondition(scenes.count == catalog.interests.count)
        let current = Frame(activity: book, index: 1)!
        precondition(fingerprint(current) == fingerprint(current))
        let choices = [false,true].map { Frame(activity: book.reading(alternate: $0), index: 2)! }
        precondition(fingerprint(choices[0]) != fingerprint(choices[1]))
        var steps = book.steps
        steps[0].scene?.key = 0
        let invalid = replacing(book, steps: steps)
        precondition(!invalid.isValid && Frame(activity: invalid, index: 0) == nil)
        precondition(Doc.make(invalid, format: .story) == nil)
        print("Rendered \(scenes.count) distinct compositions. Replaying the same page gives identical pixels.")
    }

    private static func checkPageTurns(_ book: StudioActivity) {
        let start = ReviewStoryPage()
        let fork = start.turning(.next, in: book)
        precondition(start.turning(.back, in: book) == start)
        precondition(start.turning(.choose(true), in: book) == start)
        precondition(fork.index == 1 && fork.turning(.next, in: book) == fork)
        for right in [false,true] {
            var page = fork.turning(.choose(right), in: book)
            precondition(page.index == 2 && page.alternate == right)
            precondition(page.turning(.back, in: book) == fork)
            for _ in 0..<book.steps.count { page = page.turning(.next, in: book) }
            precondition(page.index == book.steps.count-1 && page.alternate == right)
            let other = page.turning(.otherEnding, in: book)
            precondition(other.alternate != right && other.index == 2)
            precondition(other.turning(.restart, in: book) == start)
        }
    }

    private static func document(_ activity: StudioActivity, _ format: Doc.Format, count: Int) -> PDFDocument {
        guard let bytes = Doc.make(activity, format: format), let pdf = PDFDocument(data: bytes) else {
            preconditionFailure("No readable PDF for \(format)")
        }
        precondition(bytes.range(of: Data(activity.id.utf8)) == nil)
        precondition(pdf.pageCount == count)
        for tag in ["/StructTreeRoot", "/Alt ", "/ActualText ", "/S /H1"] {
            precondition(bytes.range(of: Data(tag.utf8)) != nil, "Missing accessibility tag \(tag)")
        }
        for i in 0..<pdf.pageCount {
            precondition(pdf.page(at: i)?.bounds(for: .mediaBox) == Doc.paper)
        }
        return pdf
    }

    private static func text(_ pdf: PDFDocument, _ index: Int) -> String {
        let raw = pdf.page(at: index)?.string ?? ""
        return raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func destinations(_ pdf: PDFDocument, _ index: Int) -> [Int] {
        let links = pdf.page(at: index)!.annotations
        return links.map { annotation in
            precondition(annotation.url == nil, "Unexpected external link")
            precondition(annotation.bounds.maxY < 190 && annotation.bounds.minY > 34)
            return pdf.index(for: annotation.destination!.page!) + 1
        }.sorted()
    }

    private static func checkStory(_ book: StudioActivity) {
        let n = book.steps.count
        let fork = book.fork!
        let all = book.steps + fork.alternate
        let pdf = document(book, .story, count: all.count)
        for (i, step) in all.enumerated() {
            let printed = text(pdf, i)
            precondition(printed.contains(book.title), "Missing title on \(i+1)")
            precondition(printed.contains(step.text), "Clipped story copy on \(i+1) \(printed)")
            precondition(printed.contains("Story word \(step.word)"))
            if i == 1 {
                precondition(printed.contains(fork.left) && printed.contains(fork.right))
                precondition(destinations(pdf, i) == [3, n+1])
            } else if i == n-1 || i == all.count-1 {
                precondition(printed.contains("The end") && destinations(pdf, i) == [2])
            } else {
                precondition(destinations(pdf, i) == [i+2])
            }
        }
    }

    private static func checkAllBooks() {
        var titles = Set<String>(), pages = 0
        for (i, sound) in catalog.words.keys.sorted().enumerated() {
            for revision in [0, 2] {
                autoreleasepool {
                    let themes = (0..<4).map { catalog.interests[(i*7+revision*3+$0)%catalog.interests.count].tag }
                    let brief = StudioBrief(kind: "book", sound: sound, interests: themes,
                                            tone: revision == 0 ? "adventure" : "silly",
                                            length: 6, play: "find", revision: revision)
                    let book = StudioSamples.make(brief)
                    precondition(book.isValid && book.fork != nil, "Missing sample for \(sound)")
                    for right in [false, true] {
                        let reading = book.reading(alternate: right)
                        for i in reading.steps.indices {
                            let direction = Frame(activity: reading, index: i)!.direction
                            precondition(Art.landscape(direction.world) != nil)
                            for key in [direction.prop, direction.detail].compactMap({ $0 }) {
                                precondition(StudioIllustrationDirection.image(key) != nil || !StudioArt.regions(key).isEmpty,
                                             "Missing a trusted picture for \(key)")
                            }
                        }
                    }
                    checkStory(book)
                    titles.insert(book.title)
                    pages += book.steps.count + (book.fork?.alternate.count ?? 0)
                }
            }
        }
        print("Checked \(titles.count) titles and \(pages) printable story pages across \(catalog.words.count) sounds.")
    }

    private static func checkWorksheets(_ book: StudioActivity) {
        let pdf = document(book, .games, count: 3)
        let cards = pdf.page(at: 2)!.selection(for: CGRect(x: 40, y: 82, width: 532, height: 523))!.string!
        for step in book.steps {
            precondition(text(pdf, 0).contains(step.word))
            precondition(cards.split(whereSeparator: \.isWhitespace).filter { $0 == step.word }.count == 2)
        }
        precondition(Set(Doc.album(book)).count == book.steps.count)
        let sheets = document(book, .coloring, count: book.steps.count)
        for i in book.steps.indices {
            precondition(text(sheets, i).contains(book.steps[i].word))
            assertColoringSheet(sheets.page(at: i)!)
        }
        let brief = StudioBrief(kind: "game", sound: "SH", interests: ["ocean", "trains"], tone: "calm",
                                length: book.steps.count, play: "color", revision: 0,
                                design: StudioDesign(vehicle: "boat", palette: "mint"))
        let album = StudioSamples.make(brief)
        precondition(album.isValid && Doc.album(album) == album.steps.indices.map(album.picture(at:)))
    }

    private static func assertColoringSheet(_ page: PDFPage) {
        let width = Int(Doc.paper.width), height = Int(Doc.paper.height)
        let image = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width*4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        image.setFillColor(CGColor(gray: 1, alpha: 1))
        image.fill(Doc.paper)
        image.drawPDFPage(page.pageRef!)
        let bytes = image.data!.assumingMemoryBound(to: UInt8.self)
        var ink = 0
        for y in 0..<height {
            for x in 0..<width {
                let p = 4*(y*width+x)
                if bytes[p] > 250 && bytes[p+1] > 250 && bytes[p+2] > 250 { continue }
                precondition(abs(Int(bytes[p])-Int(bytes[p+1])) < 3 && abs(Int(bytes[p])-Int(bytes[p+2])) < 3)
                precondition(x > 26 && x < width-26 && y > 26 && y < height-26, "Outside printer margins")
                if y > 132 && y < 534 { ink += 1 }
            }
        }
        precondition(ink > 1200 && ink < width*height/6, "Expected outlined art with open coloring regions")
    }

    private static func checkLegacyAndLimits() {
        let a = sample(4)
        let legacy = replacing(a, steps: a.steps.map { step in
            StudioStep(text: step.text, word: step.word, emoji: step.emoji, item: step.item, world: step.world)
        })
        precondition(legacy.isValid && legacy.fork == nil)
        let first = Frame(activity: legacy, index: 0)!
        precondition(first.scene.isValid && first.image(width: 1, height: 0) == nil)
        precondition(ReviewStoryPage().turning(.next, in: legacy).turning(.next, in: legacy).index == 2)
        let longTitle = String(repeating: "Wide willow ", count: 4) + "tree"
        let lines = legacy.steps.map { s in
            let sentence = String(repeating: "Wide willow trees wave. ", count: 6) + s.word + "."
            return StudioStep(text: String(sentence.prefix(142)) + " " + s.word + ".", word: s.word,
                              emoji: s.emoji, item: s.item, world: s.world)
        }
        let long = replacing(legacy, title: longTitle, steps: lines)
        precondition(long.isValid)
        let pdf = document(long, .story, count: 4)
        for (i, step) in lines.enumerated() {
            precondition(text(pdf, i).contains(longTitle))
            precondition(text(pdf, i).contains(step.text), "Expected the complete sentence on one page")
        }
        precondition(destinations(pdf, 3).isEmpty)
    }
}
