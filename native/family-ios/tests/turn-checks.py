"""Exercise the production turn boundary, score projection and ball shots without an iPhone."""
from pathlib import Path
import subprocess, tempfile, sys
root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
d = root/'SonaNativePreview/Sources'
read = lambda name:(d/(name+'.swift')).read_text()
game = read('NativeSayPlayRound')
gate = read('NativeSpeechGameProgress').split('private struct NativeSpeechGameKey')[0].replace('import SwiftUI','import Foundation')
part = game[game.index('    private struct Help'):game.index('    var body: some View')]
part += game[game.index('    private func requestHelp'):]
part = part.replace('callback in requestHelp(', 'callback in self.requestHelp(').replace('@State ', '').replace('GameSpeechAcousticCarry()', '0').replace('GameSpeechNarration()', '0')
app = read('SonaNativePreviewApp')
player = app[app.index('    private var player:'):app.index('    private var assignedHomework:')]
games = read('GamesView').split('struct GamesView:')[0].replace('import SwiftUI','')
if 'SportMatch(' not in read('ArcadeRoundView'):
    sys.exit('FAIL Hoops and Soccer still resolve shots without simulating the ball')
swift = gate + games + read("SportMatch") + '''
@MainActor var failures = Set<String>()
@MainActor func expect(_ ok: Bool, _ message: String) { if !ok { failures.insert(message) } }
struct PreviewPlayer { var id = 1; var completedGames = Set<String>() }
struct Roster { let activeID = 1; subscript(_ i: Int) -> PreviewPlayer? { nil } }
struct Summary { var bestGameIDs = ["run","tiles","slice","glide","rise","stack"] }
struct Records {
    var isPreview = false, scope: Int? = 1, playerViews = [PreviewPlayer(completedGames: ["feed"])]
    var summary: Summary? = Summary()
}
struct Home {
    var records = Records(), roster = Roster(), legacyPreviewPlayer = PreviewPlayer()
    var stars: Set<String> { player.completedGames }
''' + player + '''
}
struct Plan { var isSimple: Bool? = false; var soundOn: Bool? = true; var volume: Float = 0.8; var targets = [1,2,3,4,5] }
@MainActor final class Round {
    var selection = Plan()
    let gameID = "castle"
    var isLive = true
    var done = 0
    func isCurrent() -> Bool { isLive }
    func onFinish() { done += 1 }
    func run() {
        let locked = boardProgress
        locked.advance()
        expect(step == 0 && !locked.isMoveActive, "Tap while waiting for speech")
        moveEarned = true
        let first = boardProgress
        var replies = 0
        expect(first.requestHelp?({ _ in replies += 1 }) == true,"Help on an earned move")
        expect(!first.isMoveActive, "Stale move remained active under Help")
        first.advance()
        expect(step == 0, "Consumed the original move while asking for help")
        let helpID = help!.id
        finishHelp(helpID, earned:false)
        finishHelp(helpID, earned:true)
        expect(replies == 1 && boardProgress.isMoveActive,"Returning from help lost the original move")
        let resumed = boardProgress
        resumed.advance()
        expect(!resumed.isMoveActive, "A second simultaneous gesture could move a locked board")
        moveEarned = true
        resumed.advance()
        expect(step == 1, "An old callback spent the next earned move")
        isLive = false
        expect(!boardProgress.isMoveActive, "A dismissed game still accepts gestures")
        isLive = true
        while step < selection.targets.count {
            moveEarned = true
            let turn = boardProgress
            turn.advance()
            turn.advance()
        }
        expect(done == 1 && !boardProgress.isMoveActive, "Round did not finish exactly once")
    }
''' + part + '''
@MainActor func exerciseShots(_ soccer: Bool, _ level: Int) {
    let sizes: [CGSize] = [.init(width:284, height:336), .init(width:354, height:551), .init(width:564, height:925)]
    let empty = SportCamera(size:.zero, soccer:soccer)
    expect(empty.aim(from:.zero, delta:.init(width:0,height:-100)) == nil, "Shot on unmeasured board")
    for size in sizes {
        let camera = SportCamera(size:size, soccer:soccer)
        let spot = camera.project(0,camera.home.y,camera.home.z).point
        let center = soccer ? camera.project(0,0.5,6.3).point : camera.project(0,3.05,2.7).point
        expect(CGRect(origin:.zero,size:size).contains(spot) && center.y < spot.y, "Camera clips a resting ball")
        expect(camera.aim(from:spot,delta:.zero) == nil, "Tap accepted")
        expect(camera.aim(from:.zero,delta:.init(width:0,height:-180)) == nil, "Swipe starting above the ball accepted")
        for side: Double in [-1,0,1] {
            let dx = side * size.width * 0.25
            let aimed = camera.aim(from:spot,delta:.init(width:dx,height:center.y - spot.y))!
            let expected = soccer ? dx / camera.project(0,0.5,6.3).scale : 2.4 * dx / (spot.y - center.y)
            expect(abs(aimed - expected) < 0.001, "Wrong swipe projection")
        }
        expect(camera.power(up:240,speed:0,screenHeight:800) == 1, "Long gentle swipe")
        expect(camera.power(up:45,speed:1.4,screenHeight:800) == 1, "Short flick")
        for goals in 0..<8 {
            var match = SportMatch(soccer:soccer, level:level, goals:goals)
            let step = [1.0/30,1.0/60,1.0/45][goals % 3]
            for _ in 0..<(60 + goals * 7) {
                expect(!match.tick(step,active:true), "Waiting scored a point")
                let target = soccer ? camera.project(match.target,1,5.85) : camera.project(match.target,3.05,2.7)
                expect((0...size.width).contains(target.point.x), "Target escaped scene")
            }
            let x = soccer ? match.openSide : match.target
            let from = camera.held(CGSize(width:x*22,height:-110))
            expect(match.fire(aim:x,power:1,from:from,powered:false,active:true), "Clean shot rejected")
            expect(!match.fire(aim:7,power:1,from:from,powered:false,active:true), "Second simultaneous shot")
            if soccer { expect(abs(match.destination.x-x)<0.001, "Kick moved away from aim") }
            var awards = 0, celebration = 0.0, duration = 0.0, top = match.ball.y
            for _ in 0..<320 {
                let before = match.phase
                if match.tick(step,active:true) { awards += 1 }
                if before == .celebrating { celebration += step }
                if before == .flying { duration += step }
                top = max(top, match.ball.y)
            }
            expect(awards == 1 && match.phase == .done, "Clean shot failed or scored twice")
            expect(celebration >= (soccer ? 1.29 : 1.14) && duration > (soccer ? 0.83 : 1), "Speech interrupted flight or celebration")
            expect(top > (soccer ? 0.65 : 3.1), "Missing loft")
        }
    }
    var match = SportMatch(soccer:soccer, level:level, goals:3)
    for _ in 0..<60 { _ = match.tick(1.0/60,active:true) }
    for attempt in 1...4 {
        expect(match.fire(aim:5,power:1,from:empty.home,powered:false,active:true), "Lost a retry")
        var awards = 0
        for _ in 0..<300 { if match.tick(1.0/60,active:true) { awards += 1 } }
        expect(awards == (attempt == 4 ? 1 : 0), "Repeated misses did not recover")
        if attempt == 2 {
            let held = match.target
            for _ in 0..<90 { _ = match.tick(1.0/60,active:true) }
            expect(abs(held-match.target) < 0.01, "Target did not stop after two misses")
        }
    }
}
@main struct Run {
    @MainActor static func main() async {
        expect(Home().stars == ["feed"], "One point shown as a completed game")
        expect(!NativeGame.tiles.gentle, "Timed game in No rush")
        Round().run()
        for level in 1...3 { for soccer in [false,true] { exerciseShots(soccer,level) } }
        print("Checked turn ownership, help, replay boundaries, stars, and all three levels of Hoops and Soccer.")
        for error in failures.sorted() { print("FAIL",error) }
        if !failures.isEmpty { exit(1) }
    }
}
'''
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp)/'Check.swift'
    path.write_text(swift)
    subprocess.run(['xcrun','swiftc','-parse-as-library','-module-cache-path',str(Path(tempfile.gettempdir())/'sona-fruit-cache'),str(path),'-o',tmp+'/check'],check=True)
    sys.exit(subprocess.run([tmp+'/check']).returncode)
