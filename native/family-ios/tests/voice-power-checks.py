"""Exercise production move snapshots, optional help, power expiry, and Feed Echo's match assist."""
from pathlib import Path
import subprocess, sys, tempfile
root = Path(sys.argv[1]).resolve() if len(sys.argv)>1 else Path(__file__).resolve().parents[1]
read=lambda n:(root/'SonaNativePreview/Sources'/(n+'.swift')).read_text()
progress = read('NativeSpeechGameProgress').split('private struct NativeSpeechGameKey')[0].replace('import SwiftUI','import Foundation')
arcade = read('NativeArcadePowerBoard').split('struct NativeArcadePowerEffect:')[1].split('private struct NativeArcadePowerEffectKey')[0]
game = read('NativeSayPlayRound')
part = game[game.index('    private struct Help'):game.index('    var body: some View')]
part += game[game.index('    private func requestHelp'):]
part = part.replace('@State ', '').replace('GameSpeechAcousticCarry()', '0').replace('GameSpeechNarration()', '0')
if 'var hasVoicePower:' not in progress:
    progress += '\nextension NativeSpeechGameProgress {var hasVoicePower:Bool{false}}\n'
if 'var earnedBoost:' not in arcade:
    arcade += '\nextension NativeArcadePowerEffect {var earnedBoost:Bool{false}}\n'
if 'voiceSuspended' not in part: part += '\n'
feed = read('NativeFeedRound')
feedpart = feed[feed.index('enum FeedMatchPower'):feed.index('private enum FeedPalette')] if 'enum FeedMatchPower' in feed else ''
swift = progress + 'struct NativeArcadePowerEffect:' + arcade + feedpart + '''
struct Plan { let targets = [1,2,3,4,5]; var isSimple: Bool? = false; var soundOn:Bool? = false; var volume:Float = 0 }
var failures = [String]()
func expect(_ value:Bool, _ desc:String) { if !value { failures.append(desc) } }
final class Round {
    let selection = Plan()
    let gameID = "castle"
    var live = true
    func isCurrent() -> Bool { live }
    func onFinish() {}
    func run() {
        let before = boardProgress
        expect(!before.hasVoicePower, "power before speech")
        moveEarned = true
        let played = boardProgress
        expect(played.hasVoicePower && !before.hasVoicePower, "earned move did not power up exclusively")
        voiceSuspended = true
        expect(!played.hasVoicePower && !boardProgress.hasVoicePower, "old snapshot active in background")
        voiceSuspended = false
        var replies = [Bool]()
        expect(played.requestHelp?({replies.append($0)}) == true, "help missing")
        expect(!played.hasVoicePower && !boardProgress.hasVoicePower, "powered during help")
        let id = help!.id
        finishHelp(id, earned:false); finishHelp(id,earned:true)
        expect(replies == [false] && boardProgress.hasVoicePower, "cancelled help duplicated or destroyed the move")
        played.advance()
        expect(!played.hasVoicePower && !boardProgress.hasVoicePower, "previous power survived the turn")
        moveEarned = true
        let next = boardProgress
        expect(!played.hasVoicePower && next.hasVoicePower, "stale power reclaimed on next word")
        live = false
        expect(!next.hasVoicePower, "power after owner switch")
        live = true
        while step < selection.targets.count { moveEarned = true; boardProgress.advance() }
        expect(!boardProgress.hasVoicePower, "power at finish")
        expect(!NativeSpeechGameProgress(count:5,advance:{}).hasVoicePower, "preview earned a power")
    }
''' + part + '''
Round().run()
for revision in [-1,0,1,2] {
 for speed in [-1,0,0.55,1,2,Double.nan] {
  for listening in [false,true] {
   let effect = NativeArcadePowerEffect(speed:speed,suppressesAudio:listening,revision:revision)
   expect(effect.earnedBoost == (revision > 0 && speed == 0.55 && !listening), "arcade revision, expiry or listening guard")
  }
 }
}
'''
if 'var voiceSuspended' not in part: swift = swift.replace('let selection = Plan()', 'var voiceSuspended = false; let selection = Plan()')
if feedpart:
    swift += '''
for count in 2...8 {
 for target in 0..<count {
  for turn in 0...4 {
   let inactive = FeedMatchPower.dimmedIndex(count:count, target:target, turn:turn, active:false)
   let powered = FeedMatchPower.dimmedIndex(count:count, target:target, turn:turn, active:true)
   expect(inactive == nil, "hint before acceptance")
   if count < 3 { expect(powered == nil,"gave away answer") }
   else { expect(powered != nil && powered != target && (0..<count).contains(powered!), "wrong picture removed") }
  }
 }
}
expect(FeedMatchPower.dimmedIndex(count:4,target:-1,turn:0,active:true) == nil,"invalid turn")
'''
else: swift += 'failures.append("Feed power missing")\n'
swift += '''
if !failures.isEmpty { print(Set(failures).sorted()); exit(1) }
print("Passed move ownership, help cancel, suspension, expiry, 48 arcade states and 175 Feed Echo layouts.")
'''
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/'main.swift'; f.write_text(swift)
    subprocess.run(['xcrun','swiftc','-module-cache-path',str(Path(tempfile.gettempdir())/'sona-fruit-cache'),str(f),'-o',tmp+'/checks'],check=True)
    sys.exit(subprocess.run([tmp+'/checks']).returncode)
