import SwiftUI

/// A sandbox for playing individual boards. No authentication, account,
/// practice tracking or microphone. iOS presents these after its own gates.
struct ReviewBoards: View {
    let activity:StudioActivity
    let index:Int
    let volume:Float
    @Binding var paint: [String:Int]
    @Binding var ready: Bool
    @StateObject private var sound = StudioQuestSound()
    @Environment(\.scenePhase) private var phase
    private var easy:Bool { activity.design?.difficulty == "easy" }

    var body: some View {
        Group {
            let id = activity.route[index]
            if let source=activity.steps[index].script {
                StudioScriptBoard(source:source,book:activity.kind=="book",onReady:{ ready=$0 })
                    .environment(\.studioQuestSound,sound)
                    .environment(\.studioQuestVolume,volume)
                    .id(index)
            } else if id == "color" {
                StudioColorCanvas(picture:activity.picture(at:index),paints:$paint,palette:activity.worldDesign.colors,
                                  minimum:easy ? 1 : (activity.worldDesign.difficulty=="tricky" ? 5 : 3),onReady:{ready=$0},decals:activity.decals)
            } else if ["build","trail","race"].contains(id) {
                StudioRideBoard(activity:activity,index:index,simple:easy,paints:paint) { ready = $0 }
            } else if let level = activity.levels?[index], StudioEngine.garden.contains(id) {
                StudioGardenBoard(activity:activity,level:level,index:index,simple:easy,paints:paint) { ready = $0 }
            } else if let level = activity.levels?[index], StudioEngine.quest.contains(id) {
                StudioQuestBoard(activity:activity,level:level,index:index,simple:false,paints:paint) { ready = $0 }
                    .environment(\.studioQuestSound,sound)
                    .environment(\.studioQuestVolume,volume)
            } else if let level = activity.levels?[index], StudioEngine.sports.contains(id) {
                StudioSportsBoard(activity:activity,level:level,index:index,simple:easy,paints:paint) { ready = $0 }
            } else {
                TableGame(activity:activity,index:index,easy:easy,ready:$ready)
            }
        }
        .buttonStyle(SonaPressStyle())
        .onDisappear { sound.stop() }
        .onChange(of:volume) { if $0 == 0 { sound.stop() } }
        .onChange(of:phase) { if $0 != .active { sound.stop() } }
    }
}

private struct TableGame: View {
    let activity:StudioActivity
    let index:Int
    @Binding var ready:Bool
    @State private var puzzle:StudioPlayPuzzle
    init(activity:StudioActivity,index:Int,easy:Bool,ready:Binding<Bool>) {
        self.activity=activity
        self.index=index
        _ready=ready
        _puzzle=State(initialValue:StudioPlayPuzzle(play:activity.route[index],item:activity.steps[index].item,
                items:activity.steps.map(\.item),index:index,simple:easy))
    }
    var body: some View {
        VStack(spacing:15) {
            StudioIllustration(activity:activity,index:index,celebrating:ready).frame(height:210)
            if puzzle.play == "sequence" {
                Text("Repeat in order").font(.headline)
                HStack {
                    ForEach(puzzle.order.indices,id:\.self) { i in
                        Text(puzzle.cards[puzzle.order[i]]).font(.title)
                            .opacity(i < puzzle.cursor ? 0.35 : 1)
                    }
                }
            } else {
                Text(puzzle.play == "match" ? "Find all the pairs" : "Find \(puzzle.target)").font(.title2.bold())
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:puzzle.cards.count % 3 == 0 ? 3:2)) {
                ForEach(puzzle.cards.indices,id:\.self) { i in
                    Button { puzzle.tap(i); ready=puzzle.solved } label: {
                        let hidden = puzzle.play == "match" && !puzzle.matched.contains(i) && !puzzle.opened.contains(i)
                        Text(hidden ? "?" : puzzle.cards[i]).font(.system(size:34,weight:.bold,design:.rounded))
                            .frame(maxWidth:.infinity,minHeight:64)
                            .background(puzzle.matched.contains(i) ? SonaPalette.mint : Color.white,in:RoundedRectangle(cornerRadius:18))
                    }
                }
            }
        }.task(id:puzzle.mismatch) {
            if puzzle.mismatch {
                try? await Task.sleep(nanoseconds:900_000_000)
                if !Task.isCancelled { puzzle.clearMismatch() }
            }
        }
    }
}
