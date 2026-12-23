#if DEBUG || SONA_STUDIO
import SwiftUI

/// In practice this only appears after a speech gate. The adult tryout
/// supplies isolated, in-memory callbacks with no access to practice state.
/// Completing a picture, navigating a trail or winning a race never records speech.
@MainActor struct StudioWorldTurn: View {
    let activity: StudioActivity
    let index: Int
    let simple: Bool
    let volume: Float
    let fxVolume: Float
    @Binding var paints: StudioPaints
    let onExit: @MainActor () -> Void
    let onAdvance: @MainActor () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var voice = StudioPlayVoice()
    @StateObject private var band = StudioQuestSound()
    @State private var narration = 0
    @State private var ready = false
    @State private var leaving = false
    private var coloring: Bool { activity.route[index] == "color" }
    private var picture: String { activity.picture(at:index) }
    private var easy: Bool { simple || activity.worldDesign.difficulty == "easy" }
    private var last: Bool { index + 1 == activity.steps.count }

    private var canvas: Binding<[String:Int]> {
        let key = picture
        return Binding(get:{ paints[key] ?? [:] }, set:{ paints[key] = $0 })
    }

    private var next: String {
        if last { return activity.play == "color" ? "My gallery" : "Finish" }
        return activity.play == "world" ? "Next stop" : "Next"
    }

    var body: some View {
        VStack(spacing:0) {
            ScrollView {
                VStack(spacing:13) {
                    StudioPlayHeader(activity: activity, index: index + (ready ? 1 : 0)) {
                        band.stop()
                        voice.stop()
                        onExit()
                    }
                    sceneLine
                    if let code = activity.steps[index].script {
                        StudioScriptBoard(source:code,book:false) { ready = $0 }
                            .studioPlayCasting(activity, at: index)
                            .id(index)
                            .environment(\.studioQuestSound,band)
                            .environment(\.studioQuestVolume,voice.speaking ? 0 : fxVolume)
                    } else if coloring {
                        StudioColorCanvas(picture:picture, paints:canvas, palette:activity.worldDesign.colors,
                            minimum:easy ? 1 : (activity.worldDesign.difficulty == "tricky" ? 5 : 3),
                            onReady:{ ready = $0 }, decals:activity.decals)
                    } else if let level = activity.levels?[index], !StudioEngine.classic.contains(level.engine) {
                        game(level)
                    } else {
                        StudioRideBoard(activity:activity,index:index,simple:easy,
                            paints:paints[picture] ?? [:], onReady:{ ready = $0 })
                    }
                }
                .padding(.horizontal,16).padding(.vertical,10)
                .frame(maxWidth:532).frame(maxWidth:.infinity)
            }
            if ready {
                Button {
                    guard scenePhase == .active, !leaving, ready else { return }
                    leaving = true
                    band.stop()
                    voice.stop()
                    onAdvance()
                } label: {
                    Label(next,systemImage:last ? "star.fill" : "arrow.right").studioPrimary()
                }
                .padding(.horizontal,16).padding(.vertical,9).frame(maxWidth:532)
                .accessibilityIdentifier("studio-world-next")
            }
        }
        .buttonStyle(SonaPressStyle())
        .task(id:narration) { band.stop(); await voice.read(activity.steps[index].text, volume:volume) }
        .nativeReminderAudioOwner(band) { $0.stop() }
        .nativeReminderAudioOwner(voice) { $0.stop() }
        .onDisappear { band.stop(); voice.stop() }
        .onChange(of:scenePhase) { if $0 != .active { band.stop(); voice.stop() } }
    }

    @ViewBuilder private func game(_ level: StudioLevel) -> some View {
        let colors = paints[picture] ?? [:]
        if StudioEngine.garden.contains(level.engine) {
            StudioGardenBoard(activity:activity, level:level, index:index, simple:simple, paints:colors) { ready = $0 }
        } else if StudioEngine.sports.contains(level.engine) {
            StudioSportsBoard(activity:activity, level:level, index:index, simple:simple, paints:colors) { ready = $0 }
        } else if StudioEngine.quest.contains(level.engine) {
            StudioQuestBoard(activity:activity, level:level, index:index, simple:simple, paints:colors) { ready = $0 }
                .environment(\.studioQuestSound, band)
                .environment(\.studioQuestVolume, voice.speaking ? 0 : fxVolume)
        }
    }

    private var sceneLine: some View {
        HStack(alignment:.center,spacing:10) {
            if !activity.isOriginal {
                NativeSetupArtworkImage(path:"/assets/crafted/buddy-" + activity.buddy +
                    (ready ? "-cheer.webp" : "-rest.webp"))
                    .frame(width:47,height:52).accessibilityHidden(true)
            }
            Text(activity.steps[index].text)
                .font(.system(.body,design:.rounded).weight(.semibold))
                .fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading)
            if volume > 0 {
                Button {
                    band.stop()
                    if voice.speaking { voice.stop() } else { narration += 1 }
                } label: {
                    Image(systemName:voice.speaking ? "stop.fill" : "speaker.wave.2.fill")
                        .frame(width:44,height:44).foregroundStyle(SonaPalette.teal)
                        .background(SonaPalette.mint,in:Circle())
                }.accessibilityLabel(voice.speaking ? "Stop narration" : "Read aloud")
            }
        }
        .padding(10).background(.white,in:RoundedRectangle(cornerRadius:22))
    }
}
#endif
