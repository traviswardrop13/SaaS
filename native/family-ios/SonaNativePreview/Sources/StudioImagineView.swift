#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI

private typealias Paint=JourneyInkPalette

/// Adult-only editor. Passing a draft to Studio keeps the regular full review
/// and save requirements. Tested previews cannot award a practice turn.
@MainActor struct StudioImagineView: View {
    let access:StudioImagineAccess
    let initialSound:String
    private let accept:(StudioImagineDraft)->Bool

    init(access: StudioImagineAccess, initialSound: String, accept: @escaping (StudioActivity) -> Bool) {
        self.init(acceptDraft: { accept($0.item) }, access: access, initialSound: initialSound)
    }

    init(acceptDraft: @escaping (StudioImagineDraft) -> Bool, access: StudioImagineAccess, initialSound: String) {
        self.access = access
        self.initialSound = initialSound
        self.accept = acceptDraft
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var history=StudioImagineHistory()
    @State private var direction=""
    @State private var problem:String?
    @State private var pending:Task<Void,Never>?
    @State private var requestID=UUID()
    @State private var sound=""
    @State private var useModel=false
    @State private var round=0
    @State private var ready=false
    @State private var music=false
    @State private var expanded=false
    @State private var confirm=false
    @State private var restartBook=UUID()
    @FocusState private var focused:Bool
    #if os(iOS)
    @StateObject private var mic=StudioDictation()
    #endif
    private var listening:Bool {
        #if os(iOS)
        return mic.busy
        #else
        return false
        #endif
    }
    private var working:Bool {pending != nil}
    private var selected:String { access.sounds.contains(sound) ? sound : access.sounds.first ?? "" }
    private var current:StudioImagineDraft? {history.current}
    private var examples:[String] {
        if let item=current?.item {
            if item.kind=="book" {return ["Make it a rescue story","Take them underwater","Add a robot","Turn it into a game","Make the hero a dragon"]}
            return ["Make the hero purple","Make round two a swipe","Make it easier","Turn it into a mystery book","Make a coloring game","Set it on a snowy mountain"]
        }
        return ["My kid loves dinosaurs and race cars. Make a game in space.",
                "A mystery book about a whale, a turtle and a rainbow.",
                "A coloring game with a unicorn and a dragon in a castle."]
    }
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"sparkles").foregroundColor(Paint.sun).font(.title2)
                Text("Imagine").font(.system(.title2,design:.rounded).weight(.heavy))
                Spacer()
                if current != nil {
                    Button("New"){confirm=true}.disabled(working || listening)
                }
                Button("Close"){close()}.frame(minHeight:44)
            }.font(.headline).buttonStyle(.plain).padding(.horizontal,18).padding(.vertical,6)
                .foregroundColor(.white).background(Paint.night)
            ScrollViewReader {proxy in
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        if let item=current {
                            currentResult(item).id("result")
                        } else { welcome }
                        prompt.id("prompt")
                        if let issue=problem {
                            Label(issue,systemImage:"exclamationmark.circle.fill")
                                .font(.callout).foregroundColor(Color(red:0.55,green:0.18,blue:0.1))
                                .fixedSize(horizontal:false,vertical:true).id("notice")
                        }
                        if current==nil { startingIdeas }
                    }.frame(maxWidth:594,alignment:.leading)
                        .padding(.horizontal,18).padding(.vertical,20)
                        .frame(maxWidth:.infinity)
                }
                .onChange(of:current?.id) { _ in
                    if current != nil {proxy.scrollTo("result",anchor:.top)}
                }
                .onChange(of:problem) { msg in if msg != nil {proxy.scrollTo("notice",anchor:.bottom)} }
                .onChange(of:focused) { show in if show {proxy.scrollTo("prompt",anchor:.top)} }
            }
            if let draft=current { controls(draft) }
        }.background(Paint.paper).foregroundColor(Paint.ink).preferredColorScheme(.light)
        .onAppear { sound=access.sounds.contains(initialSound) ? initialSound : access.sounds.first ?? "" }
        .onDisappear {stop()}
        .onChange(of:phase){ value in
            if value != .active { stop() }
            if value == .background { reset() }
        }
        .confirmationDialog("Clear this conversation and its drafts?",isPresented:$confirm,titleVisibility:.visible){
            Button("Start over",role:.destructive){reset()}
            Button("Cancel",role:.cancel){}
        }
        #if os(macOS)
        .frame(minWidth:370,idealWidth:620,minHeight:560,idealHeight:785)
        #else
        .nativeReminderAudioOwner(mic) { await $0.close() }
        #endif
    }

    private static let banner: Image? = {
        guard let file=Bundle.main.url(forResource:"StudioImagineHeader",withExtension:"png",subdirectory:"Content")
            ?? Bundle.main.url(forResource:"StudioImagineHeader",withExtension:"png") else { return nil }
        #if os(macOS)
        guard let image=NSImage(contentsOf:file) else {return nil}
        return Image(nsImage:image)
        #else
        guard let image=UIImage(contentsOfFile:file.path) else {return nil}
        return Image(uiImage:image)
        #endif
    }()

    private var welcome:some View {
        VStack(alignment:.leading,spacing:10){
            if let art=Self.banner {
                art.resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:25)).accessibilityHidden(true)
            }
            Text("What do they love?").font(.system(.largeTitle,design:.rounded).weight(.heavy))
            Text("Describe a few favorites. Play the result, then tell Sona what to change.")
                .font(.body).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:6){
                ForEach(["Game","Storybook","Coloring"],id:\.self){ type in
                    Button {
                        direction=type=="Storybook" ? "Make a storybook about " : type=="Coloring" ? "Make a coloring game with " : "Make a game with "
                        focused=true
                    }label:{
                        Text(type).font(.subheadline.bold()).frame(maxWidth:.infinity,minHeight:44)
                            .background(Paint.mint,in:RoundedRectangle(cornerRadius:16))
                    }.buttonStyle(.plain).foregroundColor(Paint.teal)
                }
            }
        }
    }

    private var startingIdeas:some View {
        VStack(alignment:.leading,spacing:9) {
            Text("Try an idea").font(.system(.headline,design:.rounded))
            ForEach(examples.indices,id:\.self){ i in
                Button {direction=examples[i]} label:{
                    HStack(spacing:12) {
                        Image(systemName:["sparkles","book.fill","paintbrush.fill"][i])
                            .foregroundColor(i==1 ? .white : Paint.night)
                            .frame(width:44,height:44).background([Paint.sun,Paint.teal,Paint.mint][i],in:Circle())
                        Text(examples[i]).font(.callout.weight(.medium)).multilineTextAlignment(.leading)
                            .fixedSize(horizontal:false,vertical:true)
                        Spacer(minLength:0)
                        Image(systemName:"arrow.up.left").foregroundColor(Paint.teal)
                    }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                        .background(Color.white,in:RoundedRectangle(cornerRadius:19))
                }.buttonStyle(.plain).disabled(working || listening)
            }
        }
    }

    private var prompt:some View {
        VStack(alignment:.leading,spacing:11){
            if current != nil {
                Text("What should change?").font(.system(.title3,design:.rounded).weight(.bold))
                ScrollView(.horizontal,showsIndicators:false){
                    HStack {
                        ForEach(examples,id:\.self){ s in
                            Button(s){direction=s}.buttonStyle(.plain).font(.callout.bold()).foregroundColor(Paint.teal)
                                .padding(.horizontal,14).frame(minHeight:43).background(Paint.mint,in:Capsule())
                        }
                    }
                }.disabled(working || listening)
            }
            HStack {
                Text("Practice sound").font(.subheadline.bold())
                Spacer()
                Picker("Practice sound",selection:$sound) {
                    ForEach(access.sounds,id:\.self){Text("/"+$0.lowercased()+"/").tag($0)}
                }.labelsHidden().pickerStyle(.menu).disabled(working || listening)
            }
            VStack(alignment:.leading,spacing:6) {
                ZStack(alignment:.topLeading){
                    TextEditor(text:$direction).frame(height:current==nil ? 92:78)
                        .font(.body).focused($focused).disabled(working || listening)
                        .accessibilityLabel(current==nil ? "Your idea":"Your next change")
                        .onChange(of:direction){value in
                            if value.count>600 {direction=String(value.prefix(600))}
                            if problem != nil {problem=nil}
                        }
                    if direction.isEmpty {
                        Text(listening ? "Listening…" : examples[0]).foregroundColor(.secondary)
                            .font(.body).padding(.horizontal,6).padding(.vertical,8).allowsHitTesting(false)
                    }
                }
                HStack(spacing:10) {
                    #if os(iOS)
                    if mic.available || mic.busy {
                        Button {
                            focused=false
                            if mic.busy {mic.finish()}
                            else {music=false;mic.start {text in
                                if text.isEmpty {problem="I missed that. Try again or type your idea."}
                                else {direction=String(text.prefix(600))}
                            }}
                        } label:{
                            Image(systemName:mic.busy ? "stop.fill":"mic.fill").frame(width:44,height:44)
                                .background(Paint.mint,in:Circle())
                        }.buttonStyle(.plain).disabled(working).accessibilityLabel(mic.busy ? "Finish dictating":"Dictate on this device")
                    }
                    #endif
                    if working {
                        ProgressView().padding(.horizontal)
                        Button("Stop"){stop()}.buttonStyle(JourneyAction(primary:false))
                    } else {
                        Button {submit()} label:{
                            Label(current==nil ? "Build my idea":"Apply change",systemImage:"sparkles")
                        }.buttonStyle(JourneyAction())
                            .disabled(direction.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || listening || selected.isEmpty)
                            .accessibilityIdentifier("imagine-build")
                    }
                }
            }.padding(12).background(.white,in:RoundedRectangle(cornerRadius:22))
                .overlay(RoundedRectangle(cornerRadius:22).stroke(Paint.teal.opacity(0.4),lineWidth:1.3))
            if StudioImagineModel.available {
                Toggle("Use Apple Intelligence on this device",isOn:$useModel)
                    .font(.callout.bold()).tint(Paint.teal).disabled(working || listening)
            }
            Text(useModel ? "Only your latest request and design go to the on-device model. Use fictional details." :
                 "Offline builder · 32 subjects and 10 settings. Leave out names and private details.")
                .font(.footnote).fixedSize(horizontal:false,vertical:true)
            DisclosureGroup("What can I ask for?") {
                Text("Try animals, dinosaurs, vehicles, a robot, a fairy or a favorite sport. Pick space, ocean, forest, city, sunset, snow, castle, farm, volcano or sky. Change a round to tap, drag, swipe or paint. For books, try a rescue, mystery, race or party.").font(.callout).fixedSize(horizontal:false,vertical:true)
            }.tint(Paint.teal)
        }
    }

    @ViewBuilder private func currentResult(_ draft:StudioImagineDraft)->some View {
        let item=draft.item
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("VERSION "+String(history.versions.count)).font(.caption.bold()).foregroundColor(Paint.teal)
                Spacer()
                Button {history.undo();refresh()} label:{ Image(systemName:"arrow.uturn.backward").frame(width:44,height:44) }
                    .disabled(history.versions.count<2 || working || listening).accessibilityLabel("Undo change")
                Button {history.redo();refresh()} label:{ Image(systemName:"arrow.uturn.forward").frame(width:44,height:44) }
                    .disabled(!history.canRedo || working || listening).accessibilityLabel("Redo change")
            }.buttonStyle(.plain)
            Text(item.title).font(.system(.title,design:.rounded).weight(.heavy)).fixedSize(horizontal:false,vertical:true)
            Text(draft.summary).font(.subheadline.bold()).foregroundColor(Paint.teal)
            Text(draft.note).font(.callout).fixedSize(horizontal:false,vertical:true)
            if item.kind=="book" {
                StudioJourneyReader(activity:item,png:nil,hero:"",onFinish:{_ in ready=true}).id(restartBook)
                if ready {Button("Read again"){ready=false;restartBook=UUID()}.buttonStyle(JourneyAction(primary:false))}
            } else if item.steps.indices.contains(round),let source=item.steps[round].script {
                Picker("Round",selection:$round) {
                    ForEach(item.steps.indices,id:\.self){ i in Text("R"+String(i+1)).tag(i).accessibilityLabel("Round "+String(i+1)) }
                }.pickerStyle(.segmented).onChange(of:round){_ in ready=false}
                StudioScriptBoard(source:source,book:false,onReady:{ready=$0})
                    .studioScriptMusic($music).id(item.id+"-"+String(round))
                Text(item.steps[round].text).font(.headline).fixedSize(horizontal:false,vertical:true)
                if ready {
                    Button(round==3 ? "Play again":"Next round") {round=(round+1)%4;ready=false}
                        .buttonStyle(JourneyAction())
                }
                DisclosureGroup("See this round’s code",isExpanded:$expanded) {
                    Text(verbatim:source).font(.system(.caption,design:.monospaced))
                        .textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                }.tint(Paint.teal)
            }
            if history.versions.count>1 {
                DisclosureGroup("Earlier versions") {
                    ForEach(history.versions.dropLast().reversed()){ version in
                        Button {
                            while history.current?.id != version.id && history.versions.count>1 {history.undo()}
                            refresh()
                        } label:{
                            VStack(alignment:.leading,spacing:4) {
                                Text(version.item.title).font(.subheadline.bold())
                                Text(version.note).font(.footnote).fixedSize(horizontal:false,vertical:true)
                            }.frame(maxWidth:.infinity,alignment:.leading).padding(10)
                        }.buttonStyle(.plain).disabled(working || listening)
                    }
                }.tint(Paint.teal)
            }
        }
    }
    private func controls(_ draft:StudioImagineDraft)->some View {
        HStack(spacing:12) {
            Button {focused=true} label:{Label("Change",systemImage:"pencil")}.buttonStyle(JourneyAction(primary:false))
            Button {
                if accept(draft) {close()} else {problem="Reopen Studio for the active profile."}
            } label:{Text("Review in Studio")}.buttonStyle(JourneyAction())
                .accessibilityIdentifier("imagine-review")
        }.padding(12).background(.white).disabled(working || listening)
    }
    private func submit(){
        guard !working,!listening else {return}
        focused=false;problem=nil;music=false
        let id=UUID(),previous=current, target=selected, prompt=direction, model=useModel
        requestID=id
        pending=Task { @MainActor in
            do {
                let draft=try await access.create(prompt,prior:previous?.plan,sound:target,useModel:model)
                guard !Task.isCancelled,id==requestID else{return}
                if let previous,previous.item.steps==draft.item.steps,previous.item.fork==draft.item.fork,
                   previous.item.title==draft.item.title,previous.item.sound==draft.item.sound {
                    problem="That didn’t change the activity. Try a different character, place or action."
                } else {
                    history.commit(draft)
                    refresh()
                    if let before=previous?.item,before.kind=="game",draft.item.kind=="game" {
                        let changes=draft.item.steps.indices.filter{before.steps[$0] != draft.item.steps[$0]}
                        if changes.count==1,let changed=changes.first {round=changed}
                    }
                }
            } catch {
                guard !Task.isCancelled,id==requestID else{return}
                problem=(error as? LocalizedError)?.errorDescription ?? "Try another idea."
            }
            pending=nil
        }
    }
    private func refresh(){
        direction="";sound=current?.item.sound ?? initialSound;focused=false
        ready=false;round=0;expanded=false;problem=nil;restartBook=UUID()
    }
    private func stop(){
        requestID=UUID();pending?.cancel();pending=nil;music=false
        #if os(iOS)
        mic.cancel()
        #endif
    }
    private func reset(){stop();history.reset();refresh()}
    private func close(){reset();dismiss()}
}
#endif
