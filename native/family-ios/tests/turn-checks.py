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
board = read('ArcadeRoundView').split('private struct TargetBoard: View {')[1]
shots = board[board.index('    private func movingTarget'):]
shots = shots.replace('withAnimation(.easeOut(duration: flight)) {','do {').replace('try? await Task.sleep(nanoseconds: 430_000_000)','await Task.yield()')
if "private func aimX" in board:
    start = board.index("    private func aimX")
    aim = board[start:board.index("\n    }", start) + 6].replace("DragGesture.Value","Drag") + "\n"
else:
    # Check the inline swipe handler on the older build as well.
    aim = "private func aimX(_ value: Drag, width: CGFloat, height: CGFloat) -> CGFloat? {\n"
    aim += "let ballHome = CGPoint(x:width * 0.5,y:height * 0.82), targetY = height * 0.27\n"
    aim += board[board.index("guard value.startLocation"):board.index("fire(at: x / width")].replace("else { return }","else { return nil }")
    aim += "return x\n}\n"
swift = gate + games + '''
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
@MainActor final class Shots {
    enum Phase { case active, inactive }
    var launchTime: Date?, launchAim: CGFloat = 0.5
    var speechGameProgress: NativeSpeechGameProgress?, scenePhase = Phase.active
    private struct Drag { var startLocation: CGPoint, translation: CGSize }
    let isSoccer: Bool, level: Int
    var goals = 0, started = Date(), ballPosition: CGPoint?, feedback = ""
    var shotTask: Task<Void, Never>?, missedShots = 0, stoppedTarget: CGFloat?
    init(_ soccer: Bool, _ level: Int) { self.isSoccer = soccer; self.level = level }
    func advance() { goals += 1 }
    func run() async {
        let sizes: [(CGFloat, CGFloat)] = [(284, 336), (354, 551), (564, 925)]
        for (w, h) in sizes {
            let origin = CGPoint(x: w/2, y: h * 0.82)
            for sign: CGFloat in [-1, 0, 1] {
                let swipe = Drag(startLocation: origin, translation: CGSize(width: sign * 0.25 * w, height: -h * 0.55))
                let projected = aimX(swipe, width: w, height: h) ?? -1
                expect(abs(projected - (w/2 + sign * 0.25 * w)) < 0.001, "Swipes project to the wrong spot")
            }
            let tap = Drag(startLocation: origin, translation: CGSize(width: 0,height: 0))
            let wrong = Drag(startLocation: CGPoint(x: 0,y: 0), translation: CGSize(width: 0, height: -100))
            expect(aimX(tap, width: w, height: h) == nil && aimX(wrong, width: w, height: h) == nil, "Unexpected shot from a tap or swipe outside the launch zone")
        }
        for i in 0..<8 {
            let edge: CGFloat = i.isMultiple(of:2) ? 0.79 : 0.21
            stoppedTarget = 0.5
            let position: CGFloat = isSoccer ? edge : 0.5
            fire(at: position, width:300, height:400)
            fire(at: 0, width:300, height:400)
            expect(abs((ballPosition?.x ?? 0)-position*300)<0.01, "Soccer kick moved away from its aimed spot")
            await shotTask?.value
            expect(goals == i+1 && shotTask == nil && ballPosition == nil,"Double shot or missed goal")
        }
        goals = 0
        for i in 1...4 {
            fire(at:0,width:320,height:565)
            await shotTask?.value
            expect(goals == (i == 4 ? 1 : 0), "Repeated missed shots did not recover")
        }
        for n in 0..<120 {
            let x = movingTarget(at:started.addingTimeInterval(Double(n)/10))
            expect((0.2...0.8).contains(x), "Keeper/hoop moved beyond the board")
        }
        fire(at:0.5,width:0,height:0)
        expect(shotTask == nil, "Accepted a shot on an unmeasured board")
        shotTask?.cancel()
    }
''' + aim + shots + '''
@main struct Run {
    @MainActor static func main() async {
        expect(Home().stars == ["feed"], "One point shown as a completed game")
        expect(!NativeGame.tiles.gentle, "Timed game in No rush")
        Round().run()
        for level in 1...3 { for soccer in [false,true] { await Shots(soccer,level).run() } }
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
