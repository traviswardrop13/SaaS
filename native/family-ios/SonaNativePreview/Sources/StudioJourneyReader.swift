#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI

/// Screen and paper use the same validated pages. Physical page numbers
/// account for the length of the first ending, including six-page stories.
struct JourneyReaderBook {
    struct Leaf {
        let number: Int
        let step: StudioStep
        let source: String
        let frame: StudioOriginal.State

        var hasHero: Bool { frame.actors.contains { $0.id == "hero" && $0.visible } }

        // Animation only touches a drawing snapshot. No program action,
        // practice session or microphone is involved.
        func posed(_ t: TimeInterval) -> StudioOriginal.State {
            let cast = frame.actors.map { a -> StudioOriginal.Actor in
                let wave = sin(t*2.15 + a.x*0.06)
                let drift = a.fx=="drift" ? wave * min(1.6, a.size*0.05) : 0
                let lift = a.fx=="bob" ? wave * min(2.2, a.size*0.07) : 0
                let scale = a.fx=="pulse" ? 1 + 0.05*wave : 1
                return .init(id:a.id,icon:a.icon,x:a.x+drift,y:a.y+lift,size:a.size*scale,
                             visible:a.visible,fx:a.fx,art:a.art)
            }
            return .init(sky:frame.sky,ground:frame.ground,actors:cast,
                         score:frame.score,won:frame.won,message:frame.message,memory:frame.memory)
        }
    }

    let activity: StudioActivity
    let leaves: [Leaf]
    let fork: StudioFork
    var length: Int {activity.steps.count}

    init?(_ item: StudioActivity) {
        guard item.kind=="book", item.isOriginal, item.isValid, let fork=item.fork,
              [4,6].contains(item.steps.count),fork.alternate.count==item.steps.count-2 else {return nil}
        var pages: [Leaf] = []
        for step in item.steps + fork.alternate {
            guard let source=step.script,let frame=StudioOriginal.start(source,book:true) else {return nil}
            pages.append(.init(number:pages.count+1,step:step,source:source,frame:frame))
        }
        self.activity=item
        self.leaves=pages
        self.fork=fork
    }

    /// The host advances only after the write succeeds. Leaving this
    /// book visible means the same final page can safely be retried.
    func finish(_ page: ReviewStoryPage, onFinish:(Bool)->Void) {
        guard page.index == length-1 else {return}
        onFinish(page.alternate)
    }

    func leaf(_ page: ReviewStoryPage) -> Leaf {
        let i = page.index + (page.alternate && page.index>=2 ? length-2 : 0)
        return leaves.indices.contains(i) ? leaves[i] : leaves[0]
    }
}

enum JourneyReaderInk {
    static let navy = Color(red:0.12,green:0.16,blue:0.26)
    static let ocean = Color(red:0.025,green:0.38,blue:0.39)
    static let mint = Color(red:0.86,green:0.96,blue:0.93)
    static let gold = Color(red:1,green:0.85,blue:0.42)
    static let paper = Color(red:1,green:0.99,blue:0.955)
}

@MainActor struct StudioJourneyReader: View {
    let activity: StudioActivity
    let png: Data?
    let hero: String
    let onFinish: (Bool) -> Void

    var body: some View {
        Group {
            if let book=JourneyReaderBook(activity) {
                JourneyReaderBody(book:book,png:png,hero:hero,onFinish:onFinish)
                    .id(activity.id)
            } else {
                Label("This story needs another look in the editor.",systemImage:"book.closed")
                    .padding().accessibilityAddTraits(.isStaticText)
            }
        }.frame(maxWidth:620)
    }
}

@MainActor struct JourneyReaderPicture: View {
    let leaf: JourneyReaderBook.Leaf
    let png: Data?
    var frame: StudioOriginal.State? = nil

    var body: some View {
        let poster = StudioScriptPoster(source:leaf.source,book:true,finished:frame ?? leaf.frame)
        if leaf.hasHero, let png {
            poster.studioScriptDrawing(png:png,actorID:"hero")
        } else {poster}
    }
}

struct JourneyReaderCaption: View {
    let step: StudioStep
    let highlight: NSRange?
    @ScaledMetric(relativeTo:.body) private var size: CGFloat = 21

    var body: some View {
        Text(JourneyReaderCue(text:step.text,target:step.word).caption(highlight:highlight))
            .font(.system(size:size,weight:.medium,design:.serif))
            .lineSpacing(5)
            .fixedSize(horizontal:false,vertical:true)
            .frame(maxWidth:.infinity,alignment:.leading)
            .accessibilityLabel(Text(verbatim:step.text))
    }
}

@MainActor private struct JourneyReaderBody: View {
    private typealias Ink = JourneyReaderInk
    let book: JourneyReaderBook
    let png: Data?
    let hero: String
    let onFinish: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @StateObject private var voice = JourneyReaderVoice()
    @State private var page = ReviewStoryPage()
    @State private var advancing = true
    @State private var printPreview = false
    @State private var painting = false
    @State private var art: [Int:CGImage] = [:]

    private var leaf: JourneyReaderBook.Leaf {book.leaf(page)}
    private var ending: Bool {page.index+1==book.length}
    private var label: String {page.alternate ? book.fork.right : book.fork.left}
    private var nickname: String {hero.isEmpty ? "Your companion" : hero}

    var body: some View {
        VStack(spacing:15) {
            header
            VStack(alignment:.leading,spacing:12) {
                scene
                if page.index>1 {
                    Label(label,systemImage:"arrow.triangle.branch")
                        .font(.footnote.bold()).foregroundColor(Ink.ocean)
                        .fixedSize(horizontal:false,vertical:true)
                }
                JourneyReaderCaption(step:leaf.step,highlight:voice.range)
                if ending {
                    Text("The end").font(.system(.title3,design:.serif).italic().weight(.bold))
                        .frame(maxWidth:.infinity)
                }
            }
            .id(leaf.number)
            .transition(transition)
            .clipped()
            voiceControls
            Divider()
            navigation
            Divider()
            tools
        }.padding(15)
        .background(RoundedRectangle(cornerRadius:24,style:.continuous).fill(Ink.paper))
        .overlay(RoundedRectangle(cornerRadius:24,style:.continuous)
            .strokeBorder(Ink.navy.opacity(0.09),lineWidth:1))
        .buttonStyle(.plain)
        .foregroundColor(Ink.navy).tint(Ink.ocean)
        .environment(\.colorScheme,.light)
        .onDisappear {voice.stop()}
        .onChange(of:phase) {if $0 != .active {voice.stop()}}
        .sheet(isPresented:$printPreview) {
            JourneyReaderPrintPreview(book:book,png:png,art:art)
        }
        .sheet(isPresented:$painting) {
            JourneyReaderArtPreview(leaf:leaf,previous:art[leaf.number]) { image in
                art[leaf.number] = image
            }
        }
    }

    private var transition: AnyTransition {
        if reduced {return .identity}
        return .asymmetric(insertion:.move(edge:advancing ? .trailing:.leading).combined(with:.opacity),
                           removal:.opacity)
    }

    private var header: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack(spacing:10) {
                StudioJourneyAvatar(png:png,pose:ending ? "cheer":page.index==1 ? "jump":"idle")
                    .frame(width:44,height:44).padding(5)
                    .background(Circle().fill(Ink.mint))
                    .accessibilityHidden(true)
                VStack(alignment:.leading,spacing:3) {
                    Text(verbatim:nickname+"’s story").font(.caption.bold()).foregroundColor(Ink.ocean)
                        .lineLimit(2).truncationMode(.tail)
                    Text(verbatim:book.activity.title)
                        .font(.system(.title3,design:.rounded).weight(.heavy))
                        .fixedSize(horizontal:false,vertical:true)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength:0)
            }
            HStack(spacing:10) {
                Text("Page \(page.index+1) of \(book.length)").font(.caption.bold().monospacedDigit())
                    .fixedSize(horizontal:false,vertical:true)
                HStack(spacing:4) {
                    ForEach(0..<book.length,id:\.self) { n in
                        Capsule().fill(n<=page.index ? Ink.ocean:Ink.ocean.opacity(0.16))
                            .frame(height:n==page.index ? 7:4)
                    }
                }.frame(minWidth:52).accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private var scene: some View {
        if let custom = art[leaf.number] {
            Image(decorative:custom,scale:1)
                .resizable().scaledToFit()
                .frame(maxWidth:.infinity)
                .clipShape(RoundedRectangle(cornerRadius:15))
        } else if reduced || phase != .active || printPreview || painting {
            JourneyReaderPicture(leaf:leaf,png:png)
        } else {
            let page = leaf
            // Decode the drawing once outside the animation clock.
            let live = TimelineView(.animation(minimumInterval:1.0/20.0)) { clock in
                JourneyReaderPicture(leaf:page,png:nil,frame:page.posed(clock.date.timeIntervalSinceReferenceDate))
            }
            if page.hasHero, let png {
                live.studioScriptDrawing(png:png,actorID:"hero")
            } else {live}
        }
    }

    @ViewBuilder private var voiceControls: some View {
        let stack = HStack(spacing:8) {
            Button {
                guard phase == .active else {return}
                voice.toggle(leaf.step.text)
            } label: {
                Label(voice.label,systemImage:voice.phase == .speaking ? "pause.fill":"speaker.wave.2.fill")
                    .frame(maxWidth:.infinity,minHeight:44)
                    .background(Ink.mint,in:RoundedRectangle(cornerRadius:14))
            }.accessibilityIdentifier("journey-read")
            if voice.phase == .quiet {
                Menu {
                    if voice.voices.count > 1 {
                        Picker("Voice",selection:$voice.speakerID) {
                            Text("Automatic").tag("")
                            ForEach(voice.voices,id:\.identifier) { speaker in
                                Text(verbatim:speaker.name + " · " + speaker.language).tag(speaker.identifier)
                            }
                        }
                        Divider()
                    }
                    Picker("Reading speed",selection:$voice.pace) {
                        ForEach(JourneyReaderVoice.Pace.allCases,id:\.self) { pace in
                            Text(pace.rawValue).tag(pace)
                        }
                    }
                } label: {
                    if type.isAccessibilitySize {
                        Image(systemName:"slider.horizontal.3").frame(minWidth:44,minHeight:44)
                    } else {
                        Label(voice.pace.rawValue,systemImage:"slider.horizontal.3").frame(minHeight:44)
                    }
                }.accessibilityLabel("Voice and speed").accessibilityValue((voice.selected?.name ?? "")+" "+voice.pace.rawValue)
            } else {
                Button {voice.stop()} label: {
                    Image(systemName:"stop.fill").frame(minWidth:44,minHeight:44)
                }.accessibilityLabel("Stop reading")
            }
        }
        stack.font(.system(.subheadline,design:.rounded).bold()).foregroundColor(Ink.ocean)
            .fixedSize(horizontal:false,vertical:true)
        if let message=voice.issue {
            Text(message).font(.footnote).fixedSize(horizontal:false,vertical:true)
        }
    }

    private var navigation: some View {
        VStack(spacing:8) {
            if page.index==1 {
                Text("Which way?").font(.headline)
                choice(book.fork.left,right:false)
                choice(book.fork.right,right:true)
                back
            } else if ending {
                Button {
                    voice.stop()
                    book.finish(page,onFinish:onFinish)
                } label: {
                    prominent("Finish story",symbol:"checkmark.circle.fill")
                }
                Button { turn(.otherEnding) } label: {
                    Label("Try the other ending",systemImage:"arrow.triangle.branch")
                        .frame(minHeight:44).fixedSize(horizontal:false,vertical:true)
                }
                HStack {back; Spacer(); Button("Start over") {turn(.restart)}.frame(minHeight:44)}
            } else {
                HStack(spacing:8) {
                    if page.index>0 { back }
                    Button { turn(.next) } label: { prominent("Turn page",symbol:"arrow.right") }
                        .accessibilityIdentifier("journey-next")
                }
            }
        }.font(.system(.headline,design:.rounded))
    }

    private func prominent(_ text:String,symbol:String) -> some View {
        Label(text,systemImage:symbol).multilineTextAlignment(.center)
            .fixedSize(horizontal:false,vertical:true)
            .padding(6).frame(maxWidth:.infinity,minHeight:48)
            .background(Ink.gold,in:RoundedRectangle(cornerRadius:14))
    }

    private func choice(_ text:String,right:Bool) -> some View {
        Button {turn(.choose(right))} label: {
            HStack {
                Text(verbatim:text).fixedSize(horizontal:false,vertical:true)
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName:"chevron.right")
            }.padding(12).frame(minHeight:48)
            .background(right ? Ink.mint:Ink.gold,in:RoundedRectangle(cornerRadius:14))
        }.accessibilityIdentifier(right ? "journey-branch-b":"journey-branch-a")
    }

    private var back: some View {
        Button {turn(.back)} label: {
            Image(systemName:"arrow.left").frame(width:44,height:44)
        }.accessibilityLabel("Previous page")
    }

    private var tools: some View {
        VStack(spacing:4) {
            Button {voice.stop(); printPreview=true} label: {
                Label("Print or save story",systemImage:"printer").frame(minHeight:44)
            }
            #if canImport(ImagePlayground)
            if #available(iOS 18.4,macOS 15.4,*) {
                Button {voice.stop(); painting=true} label: {
                    Label(art[leaf.number]==nil ? "Illustrate this page":"Review page art",systemImage:"sparkles")
                        .frame(minHeight:44)
                }
            }
            #endif
        }.font(.subheadline.bold()).fixedSize(horizontal:false,vertical:true).foregroundColor(Ink.ocean)
    }

    private func turn(_ next: ReviewStoryPage.Turn) {
        voice.stop()
        let target = page.turning(next,in:book.activity)
        advancing = target.index>page.index
        withAnimation(reduced ? nil:.easeOut(duration:0.26)) {page=target}
        // Avoid wrapping the caption in an accessibility focus proxy. That
        // proxy collapses to an empty ten-point box on offscreen hosts.
        #if os(iOS)
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification:.announcement,argument:book.leaf(target).step.text)
        }
        #elseif os(macOS)
        if NSWorkspace.shared.isVoiceOverEnabled {
            NSAccessibility.post(element:NSApp as Any,notification:.announcementRequested,
                                 userInfo:[.announcement:book.leaf(target).step.text,
                                           .priority:NSAccessibilityPriorityLevel.medium.rawValue])
        }
        #endif
    }
}
#endif
