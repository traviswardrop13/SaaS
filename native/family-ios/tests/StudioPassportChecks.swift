import Foundation
import ImageIO
import CoreGraphics

private final class PassportFixtures: StudioRemote {
    var materials: [StudioActivity] = []
    var denied = false
    func fetch(_ connection: StudioConnection) async throws -> [StudioActivity] {
        if denied { throw StudioFailure.login }
        return materials
    }
    func create(_ brief: StudioBrief, transaction: String) async throws -> StudioCreation { fatalError() }
}

@main enum StudioPassportChecks {
    private static func sampleJPEG() -> Data {
        let context = CGContext(data:nil,width:12,height:12,bitsPerComponent:8,bytesPerRow:0,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(red:0.3,green:0.2,blue:0.1,alpha:1)
        context.fill(CGRect(x:0,y:0,width:12,height:12))
        let bytes = NSMutableData()
        let writer = CGImageDestinationCreateWithData(bytes,"public.jpeg" as CFString,1,nil)!
        CGImageDestinationAddImage(writer,context.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(writer))
        return bytes as Data
    }

    private static func checkPuzzles() {
        var designs = Set<[Int]>()
        for seed in 1...360 {
            let simple = seed % 2 == 0
            var trail = StudioPassportTrail(seed:seed, simple:simple)
            let original = trail
            precondition(!trail.solved && !trail.step(-1) && !trail.step(Int.max))
            precondition(trail == original && trail == StudioPassportTrail(seed:seed,simple:simple))
            let cells = trail.size * trail.size
            precondition(trail.gifts.count == (simple ? 2 : 3))
            precondition(trail.gifts.allSatisfy { !trail.rocks.contains($0) })
            precondition(!trail.rocks.contains(trail.home))
            designs.insert(trail.gifts + [trail.home])
            var lit = StudioPassportLights(seed:seed,simple:simple)
            let dark = lit
            precondition(!lit.solved && !lit.toggle(-1) && !lit.toggle(9) && lit == dark)
            var nest = StudioPassportNest(seed:seed,simple:simple)
            let first = nest
            precondition(!nest.solved && !nest.move(from:0,to:0) && !nest.move(from:1,to:0))
            precondition(nest == first && !nest.move(from:0,to:Int.max))
            // Wander off the intended path. Every state must still have a
            // legal sequence of hints to a solution, including after undo.
            for i in 0..<8 {
                let t = trail
                if trail.step((i*seed+1)%cells), i.isMultiple(of:2) { trail.undo(); precondition(t == trail) }
                let l = lit
                if lit.toggle((seed+i)%9), i.isMultiple(of:2) { lit.undo(); precondition(lit == l) }
                let n = nest
                if nest.move(from:(seed+i)%3,to:(seed+i+1)%3), i.isMultiple(of:2) {
                    nest.undo(); precondition(nest == n)
                }
            }
            for _ in 0..<50 where !trail.solved { precondition(trail.step(trail.hint!)) }
            precondition(trail.solved && trail.hint == nil && trail.current == trail.home)
            precondition(trail.collected.count == trail.gifts.count && !trail.step(trail.start))
            for _ in 0..<9 where !lit.solved { precondition(lit.toggle(lit.hint!)) }
            precondition(lit.solved && lit.hint == nil && !lit.toggle(3))
            for _ in 0..<10 where !nest.solved {
                let hint = nest.hint!
                precondition(nest.move(from:hint.from,to:hint.to))
                precondition(nest.towers.allSatisfy { $0.sorted(by:>) == $0 })
            }
            precondition(nest.solved && nest.hint == nil && !nest.move(from:nest.home,to:0))
            precondition(nest.towers[nest.home].count == (simple ? 2 : 3))
        }
        precondition(designs.count > 100)
        print("PASS 1,080 seeded bonus puzzles, bad inputs, recovery, bounded hints, earned endings")
    }

    @MainActor static func main() async throws {
        checkPuzzles()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let alpha = StudioOwner(origin:"app",slot:"1",fingerprint:"home",preview:false)
        let other = StudioOwner(origin:"app",slot:"2",fingerprint:"home",preview:false)
        let family = StudioContext(owner: alpha, connection: .init(ticket:"device-only-test-ticket",code:"one"))
        let sibling = StudioContext(owner: other, connection: nil)
        let disk = folder.appendingPathComponent(alpha.file)
        let api = PassportFixtures()
        let local = StudioLibrary(root: folder, api: api)
        func make(_ interests:[String]) -> StudioActivity {
            let brief = StudioBrief(kind:"game",sound:"R",interests:interests,tone:"calm",length:4,
                                    play:"world",revision:0,design:StudioDesign())
            let result = StudioSamples.make(brief)
            precondition(result.isValid)
            return result
        }
        let sea = make(["ocean", "dragons"]), snow = make(["snow"]), familyBook = make(["puppies"])
        local.bind(family)
        try local.save(sea, owner: alpha)
        try local.save(snow, owner: alpha)
        let seaPage = local.seat(for:sea,owner:alpha)!
        let snowPage = local.seat(for:snow,owner:alpha)!
        precondition(local.passport.suggestion(in:local.parent) == nil)
        precondition(local.seat(for:sea,owner:other) == nil)
        precondition(local.page(for:seaPage) == StudioPassportPage())
        precondition(!local.chooseIsland(seaPage,earnedOnly:true) && local.latestIsland == nil)
        precondition(local.chooseIsland(seaPage) && local.latestIsland == seaPage.id)
        precondition(!local.decorate(.sky(2), for:seaPage))
        precondition(!local.decorate(.place(0,at:0), for:seaPage))
        precondition(!local.finishBonus(0, for:seaPage))
        let gate = UUID()
        precondition(!local.earned(gate:gate,sequence:2,for:seaPage))
        precondition(local.earned(gate:gate,sequence:1,for:seaPage))
        precondition(!local.earned(gate:gate,sequence:1,for:seaPage))
        precondition(!local.earned(gate:gate,sequence:1,for:snowPage))
        precondition(local.page(for:seaPage)?.stars == 1)
        precondition(local.chooseIsland(seaPage,earnedOnly:true))
        precondition(local.page(for:seaPage)?.display == [0,-1,-1])
        precondition(local.decorate(.place(0,at:1), for:seaPage))
        precondition(local.page(for:seaPage)?.display == [-1,0,-1])
        precondition(!local.decorate(.place(1,at:2), for:seaPage))
        precondition(local.finishBonus(0, for:seaPage))
        precondition(!local.finishBonus(1, for:seaPage))
        precondition(local.page(for:seaPage)?.stars == 1)
        for _ in 2...12 { precondition(local.earned(gate:UUID(),sequence:1,for:seaPage)) }
        precondition(local.decorate(.place(5,at:2), for:seaPage))
        precondition(local.decorate(.sky(2), for:seaPage))
        precondition(local.earned(gate:UUID(),sequence:1,for:snowPage))
        precondition(local.passport.recent == [snow.id,sea.id])
        precondition(local.passport.favorites(in:local.parent).first == "ocean")
        precondition(local.passport.suggestion(in:local.parent)!.contains("ocean"))
        try local.setPreferences(.pin(["unicorns","cats"]), owner:alpha)
        precondition(local.passport.favorites(in:local.parent) == ["unicorns","cats"])
        for bad in [["unicorns","unicorns"], ["private family note"], ["cats","trains","robots","whales","frogs","camping"]] {
            do { try local.setPreferences(.pin(bad),owner:alpha); fatalError("accepted invalid tags") }
            catch StudioFailure.invalid {}
        }
        let jpeg = sampleJPEG()
        for bad in [Data(),Data("wrong file".utf8),Data(repeating:1,count:256*1024+1)] {
            do { try local.savePrivateArt(bad,for:sea,owner:alpha,page:0); fatalError() }
            catch StudioFailure.invalid {}
        }
        for i in [-1,4,5,6,7,8,9,10,Int.min,Int.max] {
            do { try local.savePrivateArt(jpeg,for:sea,owner:alpha,page:i); fatalError() }
            catch StudioFailure.changed {}
        }
        try local.savePrivateArt(jpeg,for:sea,owner:alpha,page:0)
        try local.savePrivateArt(jpeg,for:snow,owner:alpha,page:2)
        precondition(local.privateArt(for:sea,owner:alpha,page:0) == jpeg)
        precondition(local.privateArt(for:sea,owner:alpha,page:1) == nil)
        precondition(local.privateArt(for:sea,owner:other,page:0) == nil)
        let localCopy = local.passport
        let beforeBorrow = try Data(contentsOf:disk)
        let savedText = String(decoding:beforeBorrow,as:UTF8.self)
        precondition(!savedText.contains(gate.uuidString) && !savedText.contains("device-only-test-ticket"))
        // Shared games are playable for free, even if a locally saved game happens
        // to be identical. Never carry colors, decor or achievements between editions.
        api.materials = [familyBook,sea]
        await local.refresh(family)
        let shared = local.seat(for:familyBook,owner:alpha)!
        let borrowedTwin = local.seat(for:sea,owner:alpha)!
        precondition(shared.borrowed && borrowedTwin.borrowed)
        precondition(local.privateArt(for:sea,owner:alpha,page:0) == nil)
        do { try local.savePrivateArt(jpeg,for:familyBook,owner:alpha,page:0); fatalError() }
        catch StudioFailure.changed {}
        do { try local.savePrivateArt(jpeg,for:sea,owner:alpha,page:0); fatalError() }
        catch StudioFailure.changed {}
        precondition(local.page(for:seaPage) == nil)
        precondition(local.page(for:borrowedTwin)?.stars == 0)
        precondition(local.earned(gate:UUID(),sequence:1,for:shared))
        precondition(local.finishBonus(0,for:shared))
        precondition(local.passport == localCopy)
        let afterBorrow = try Data(contentsOf:disk)
        precondition(afterBorrow == beforeBorrow)
        api.materials = [familyBook]
        await local.refresh(family)
        precondition(local.page(for:shared)?.stars == 1)
        precondition(local.page(for:borrowedTwin) == nil)
        precondition(local.page(for:seaPage)?.stars == 12)
        api.denied = true
        await local.refresh(family)
        precondition(local.page(for:shared) == nil && !local.finishBonus(0,for:shared))
        precondition(!local.chooseIsland(shared,earnedOnly:true))
        api.denied = false
        await local.refresh(family)
        precondition(local.seat(for:familyBook,owner:alpha)! != shared)
        precondition(!local.earned(gate:UUID(),sequence:1,for:shared))
        local.bind(sibling)
        precondition(local.passport == StudioPassport())
        precondition(local.page(for:seaPage) == nil && !local.decorate(.sky(0), for:seaPage))
        precondition(!local.chooseIsland(seaPage,earnedOnly:true) && local.latestIsland == nil)
        do { try local.setPreferences(.forget,owner:alpha); fatalError("stale adult action") }
        catch StudioFailure.changed {}
        local.bind(family)
        precondition(local.passport == localCopy)
        precondition(!local.earned(gate:UUID(),sequence:1,for:seaPage))
        let reloaded = local.seat(for:sea,owner:alpha)!
        precondition(local.page(for:reloaded)?.wins == [1,0,0])
        precondition(local.page(for:reloaded)?.sky == 2)
        precondition(local.page(for:reloaded)?.display[2] == 5)
        precondition(local.privateArt(for:sea,owner:alpha,page:0) == jpeg)
        try local.remove(snow.id,owner:alpha)
        precondition(local.privateArt(for:snow,owner:alpha,page:2) == nil)
        precondition(local.passport.recent == [sea.id])
        precondition(local.passport.pages[snow.id] == nil)
        try local.setPreferences(.forget,owner:alpha)
        precondition(local.passport == StudioPassport())
        precondition(local.parent == [sea])
        try local.setPreferences(.remember(false),owner:alpha)
        let visit = local.seat(for:sea,owner:alpha)!
        precondition(local.earned(gate:UUID(),sequence:1,for:visit))
        precondition(local.page(for:visit)?.stars == 1)
        precondition(local.passport.suggestion(in:local.parent) == nil)
        try local.save(snow,owner:alpha)
        let next = StudioLibrary(root:folder,api:api)
        next.bind(family)
        precondition(!next.passport.remembers && next.passport.pages.isEmpty)
        precondition(next.parent == [snow,sea])
        precondition(next.privateArt(for:snow,owner:alpha,page:2) == nil)
        precondition(next.privateArt(for:sea,owner:alpha,page:0) == jpeg)
        try next.savePrivateArt(nil,for:sea,owner:alpha,page:0)
        precondition(next.privateArt(for:sea,owner:alpha,page:0) == nil)
        try next.savePrivateArt(jpeg,for:sea,owner:alpha,page:1)
        try next.setPreferences(.remember(true),owner:alpha)
        precondition(next.passport == StudioPassport())
        try next.erase(alpha)
        precondition(!FileManager.default.fileExists(atPath:disk.path))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath:folder.path)
        precondition(leftovers.isEmpty,"deleted child left files behind")
        print("PASS world passport growth, reward bounds, free family access, revocation, memory controls, identity changes and erasure")
    }
}
