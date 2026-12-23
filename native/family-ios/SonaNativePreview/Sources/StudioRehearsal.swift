#if DEBUG || SONA_STUDIO
import SwiftUI

/// Only opened from a grown-up's draft. This preview deliberately owns
/// transient paint and page positions. It has no access to the child's account.
@MainActor struct StudioRehearsal: View {
    let activity: StudioActivity
    let close: @MainActor () -> Void
    @State private var paints: StudioPaints = [:]
    @State private var page = ReviewStoryPage()
    @State private var stop = 0
    @State private var round = UUID()
    @State private var simple = false
    @State private var sound = false
    @StateObject private var voice = StudioPlayVoice()
    @Environment(\.scenePhase) private var phase

    private var book: Bool { activity.kind == "book" }
    private var index: Int { book ? page.index : stop }
    private var volume: Float { sound ? 0.65 : 0 }
    private var current: StudioActivity { book ? activity.reading(alternate:page.alternate) : activity }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing:8) {
                VStack(alignment:.leading,spacing:2) {
                    Text("Grown-up preview").font(.system(.headline,design:.rounded))
                    Text("No microphone or practice credit").font(.footnote).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                Button {
                    voice.stop()
                    sound.toggle()
                } label: {
                    Image(systemName:sound ? "speaker.wave.2.fill" : "speaker.slash.fill").frame(width:44,height:44)
                }.accessibilityLabel(sound ? "Mute preview" : "Turn on preview sound")
                Button("Done") { voice.stop(); close() }.font(.headline).frame(minHeight:44)
            }
            .padding(.horizontal,16).padding(.vertical,8)
            .background(StudioEditorInk.mint)
            if !book { selector }
            Divider()
            if book {
                pages.id(page)
            } else {
                game.id(round)
            }
        }
        .background(StudioEditorInk.paper.ignoresSafeArea()).foregroundStyle(StudioEditorInk.ink)
        .preferredColorScheme(.light)
        .tint(StudioEditorInk.teal)
        .nativeReminderAudioOwner(voice) { $0.stop() }
        .onChange(of:phase) { if $0 != .active { voice.stop() } }
        .onDisappear { voice.stop() }
    }

    private var selector: some View {
        HStack {
            Menu {
                ForEach(activity.steps.indices,id:\.self) { i in
                    Button { jump(i) } label: {
                        Label("\(i+1). \(activity.station(i).name)",systemImage:activity.station(i).icon)
                    }
                }
            } label: {
                Label("\(index+1). \(activity.station(index).name)",systemImage:"chevron.down.circle.fill")
                    .multilineTextAlignment(.leading).font(.headline).frame(minHeight:44)
            }
            Spacer()
            Menu {
                Button("Restart this stop") { jump(stop) }
                Button(simple ? "Use original controls" : "Try simpler controls") {
                    simple.toggle()
                    jump(stop)
                }
                Button("Clear preview colors") { paints = [:]; jump(stop) }
            } label: {
                Image(systemName:"ellipsis.circle").frame(width:44,height:44)
            }.accessibilityLabel("Preview options")
            Button { jump((stop+1)%activity.steps.count) } label: {
                Image(systemName:"arrow.right.circle.fill").font(.title2).frame(width:44,height:44)
            }.accessibilityLabel("Preview next game")
        }.padding(.horizontal,16)
    }

    @ViewBuilder private var game: some View {
        let easy = simple || activity.worldDesign.difficulty == "easy"
        if ["find","match","sequence"].contains(activity.route[stop]) {
            StudioTreasureTurn(activity:activity,index:stop,simple:easy,volume:volume,onExit:close,onAdvance:advance)
        } else {
            StudioWorldTurn(activity:activity,index:stop,simple:simple,volume:volume,fxVolume:volume,
                            paints:$paints,onExit:close,onAdvance:advance)
        }
    }

    private func advance() {
        guard stop+1 < activity.steps.count else { close(); return }
        jump(stop+1)
    }

    private func jump(_ i:Int) {
        guard activity.steps.indices.contains(i) else { return }
        stop=i
        round=UUID()
    }

    private var pages: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:15) {
                Text(activity.title).font(.system(.title2,design:.rounded).bold())
                Text("Page \(index+1) of \(activity.steps.count)").foregroundStyle(StudioEditorInk.teal)
                StudioPlayScene(activity:current,index:index).aspectRatio(current.isOriginal ? 1.34 : 5/3,contentMode:.fit)
                    .clipShape(RoundedRectangle(cornerRadius:22))
                Text(current.steps[index].text)
                    .font(.system(.title3,design:.rounded).weight(.semibold))
                    .fixedSize(horizontal:false,vertical:true)
                HStack {
                    StudioIllustrationWord(word:current.steps[index].word).frame(width:44,height:44)
                    Text(current.steps[index].word.capitalized).font(.headline)
                }
                if page.index==1, let fork=activity.fork {
                    Text("Which way next?").font(.headline)
                    move(fork.left,.choose(false))
                    move(fork.right,.choose(true))
                } else if index == activity.steps.count-1 {
                    if activity.fork != nil { move("Try the other ending",.otherEnding) }
                    move("Read again",.restart)
                } else {
                    move("Turn the page",.next)
                }
                if index>0 { move("Back",.back) }
            }.frame(maxWidth:540,alignment:.leading).padding(18).frame(maxWidth:.infinity)
        }
        .task(id:sound) {
            voice.stop()
            if sound, phase == .active { _ = await voice.read(current.steps[index].text,volume:volume) }
        }
    }

    private func move(_ title:String,_ turn:ReviewStoryPage.Turn) -> some View {
        Button {
            voice.stop()
            page=page.turning(turn,in:activity)
        } label: {
            Text(title).font(.headline).multilineTextAlignment(.center)
                .padding(12).frame(maxWidth:.infinity,minHeight:48)
                .background(.white,in:RoundedRectangle(cornerRadius:16))
        }
    }
}
#endif
