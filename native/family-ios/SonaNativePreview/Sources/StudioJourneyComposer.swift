#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI
import UniformTypeIdentifiers
private typealias J=JourneyInkPalette

/// Two explicit creation paths. A written rule always runs locally and a
/// sequel brief always goes through a visible preview. No surprise retries.
@MainActor struct JourneyComposer:View {
    let world:JourneyLog
    let choices:[String]
    let initialSound:String
    let label:String
    let available:[StudioActivity]
    let allowsBook:Bool
    let canCompose:Bool
    var bookSounds:[String]?=nil
    let append:(StudioActivity)->Void
    let request:(StudioOriginalBrief)->Void
    let open:(StudioActivity)->Void
    @State private var mode=0
    @State private var idea=""
    @State private var rules=""
    @State private var sound=""
    @State private var kind="book"
    @State private var note:String?
    @State private var draft:StudioActivity?
    @State private var proposal:StudioOriginalBrief?
    @State private var selected=0
    @State private var past=[String]()
    @State private var importFile=false
    @State private var working=false
    @State private var ticket=UUID()
    @State private var task:Task<Void,Never>?
    @State private var showRules=false
    @State private var change=""
    @State private var previewMusic=false
    @State private var ready=false
    @FocusState private var typing:Bool
    @Environment(\.scenePhase) private var phase
    #if os(iOS)
    @StateObject private var mic=StudioDictation()
    #endif
    private var dictating:Bool {
        #if os(iOS)
        return mic.busy
        #else
        return false
        #endif
    }
    private func bookAllowed(_ sound:String)->Bool {allowsBook && (bookSounds?.contains(sound) ?? true)}
    private var target:String {choices.contains(sound) ? sound:choices.first ?? "R"}
    private var candidates:[StudioActivity] {
        var ids=Set<String>()
        return available.filter{ $0.isOriginal && ids.insert($0.id).inserted && allowed($0) && !world.episodes.contains(where:{[id=$0.id] e in e.id==id}) }
    }
    private func allowed(_ item:StudioActivity)->Bool {
        choices.contains(item.sound) && (bookAllowed(item.sound) || item.kind=="game")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Text("What happens next?").font(.system(.title,design:.rounded).weight(.heavy))
            Picker("Create a chapter",selection:$mode){
                Text("Write rules").tag(0)
                Text("New idea").tag(1)
                Text("Import").tag(2)
            }.pickerStyle(.segmented).disabled(working || dictating)
            if mode != 2 {
                HStack {
                    Text("Practice sound").font(.headline)
                    Spacer()
                    Picker("Sound",selection:$sound){ForEach(choices,id:\.self){ Text($0).tag($0) }}
                        .pickerStyle(.menu).labelsHidden()
                }.disabled(working || dictating)
            }
            if mode != 2 { voice }
            Group {
            if mode==0 { rulesEditor }
            if mode==1 { followUp }
            if mode==2 { imports }
            if let note {Text(note).font(.callout.weight(.medium)).foregroundColor(Color(red:0.59,green:0.16,blue:0.22)).fixedSize(horizontal:false,vertical:true)}
            if let item=draft {preview(item)}
            }.disabled(dictating)
        }
        .onAppear{
            if sound.isEmpty {sound=choices.contains(initialSound) ? initialSound:choices.first ?? "R"}
            if !bookAllowed(target) {kind="game"}
        }
        .onChange(of:mode){_ in invalidate();typing=false}
        .onChange(of:sound){_ in if !bookAllowed(target){kind="game"};invalidate()}
        .onChange(of:kind){_ in invalidate()}
        .onChange(of:idea){_ in if proposal != nil || draft != nil{invalidate()}}
        .onChange(of:rules){_ in if draft != nil && past.last != rules{invalidate()}}
                #if os(iOS)
        .nativeReminderAudioOwner(mic) { await $0.close() }
        #endif
        .onChange(of:phase){ phase in
            #if os(iOS)
            if phase != .active {mic.cancel()}
            #endif
            if phase == .background {cancel()}
        }
        .onDisappear{cancel()}
        .fileImporter(isPresented:$importFile,allowedContentTypes:[.json],allowsMultipleSelection:false){ result in
            guard case .success(let list)=result,let file=list.first,mode==2 else {return}
            do {
                let scoped=file.startAccessingSecurityScopedResource()
                defer{if scoped{file.stopAccessingSecurityScopedResource()}}
                let handle=try FileHandle(forReadingFrom:file)
                defer{try? handle.close()}
                guard let bytes=try handle.read(upToCount:StudioPortable.limit),bytes.count<StudioPortable.limit else {throw StudioPortable.Failure.size}
                let item=try StudioPortable.check(bytes,replyTo:nil,privateLabel:label)
                guard allowed(item) else {note="Choose a project that fits this profile’s active sounds and word list.";return}
                show(item)
            }catch{note=error.localizedDescription}
        }
    }

    private var rulesEditor:some View {
        VStack(alignment:.leading,spacing:12){
            Text("Describe the moves. Your device writes four playable rounds from these directions.").font(.callout)
            entry($rules,hint:StudioJourneyRules.examples[0])
            HStack {
                Menu {
                    ForEach(StudioJourneyRules.examples,id:\.self){ example in
                        Button(example){rules=example;note=nil}
                    }
                }label:{Label("Try an example",systemImage:"sparkles")}
                Spacer()
            }
            DisclosureGroup("What can I write?",isExpanded:$showRules){
                Text(StudioJourneyRules.help).font(.callout).fixedSize(horizontal:false,vertical:true).padding(.top,8)
            }
            Button{build(rules)}label:{Label("Build my game",systemImage:"wand.and.stars")}
                .buttonStyle(JourneyAction()).disabled(rules.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            if !past.isEmpty {
                TextField("Add another move, like tap the star",text:$change).textFieldStyle(.roundedBorder)
                HStack {
                    Button("Add move"){
                        let text=rules.trimmingCharacters(in:CharacterSet(charactersIn:" .,!\n"))+", then "+change
                        build(text)
                    }.disabled(change.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || rules.contains("|"))
                    if past.count>1 {
                        Button("Undo change"){past.removeLast();if let prior=past.last {build(prior)}}
                    }
                }.buttonStyle(.bordered)
            }
        }
    }
    private func entry(_ value:Binding<String>,hint:String)->some View {
        ZStack(alignment:.topLeading){
            TextEditor(text:value).focused($typing).frame(minHeight:110,maxHeight:150).padding(6).background(.white)
            if value.wrappedValue.isEmpty {
                Text(hint).fixedSize(horizontal:false,vertical:true).foregroundColor(.secondary)
                    .padding(12).allowsHitTesting(false)
            }
        }.clipShape(RoundedRectangle(cornerRadius:14))
        .overlay(RoundedRectangle(cornerRadius:14).stroke(J.ink.opacity(0.15)))
    }
    @ViewBuilder private var voice:some View {
        #if os(iOS)
        if mic.available || mic.busy {
            Button {
                if mic.busy {mic.finish();return}
                let targetMode=mode
                typing=false
                mic.start { words in
                    guard mode==targetMode,!words.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
                    if mode==0 {rules=words} else if mode==1 {idea=words}
                }
            } label:{Label(mic.busy ? "Finish":"Dictate",systemImage:mic.busy ? "stop.fill":"mic.fill")}
                .disabled(working)
        }
        #endif
    }
    private var followUp:some View {
        VStack(alignment:.leading,spacing:12) {
            if let ending=world.episodes.last(where:{$0.done})?.ending{
                Text("Previously in "+world.place).font(.headline)
                Text(ending).font(.callout)
            }
            if bookAllowed(target) {
                Picker("New chapter",selection:$kind){ Text("Storybook").tag("book");Text("Game").tag("game") }.pickerStyle(.segmented).disabled(working || dictating)
            }
            entry($idea,hint:"What would you like "+world.hero+" to do next?").disabled(working)
            Text("Use fictional details. Only the text you review will be in the request. Your drawing stays here.").font(.footnote)
            if proposal==nil {
                Button("Preview request") {
                    typing=false;note=nil
                    do {proposal=try world.sequel(idea:idea,kind:kind,sound:target,label:label)}
                    catch{note=error.localizedDescription}
                }.buttonStyle(JourneyAction()).disabled(idea.isEmpty)
            }
            if let brief=proposal {
                VStack(alignment:.leading,spacing:8) {
                    Label("Your next chapter",systemImage:"text.bubble").font(.headline)
                    Text(verbatim:brief.idea).fixedSize(horizontal:false,vertical:true)
                    Text(StudioOriginal.words(brief).prefix(4).joined(separator:"   ·   ")).font(.footnote.bold()).foregroundColor(J.teal)
                }.padding(15).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:17))
                if working { ProgressView(brief.kind=="book" ? "Writing and checking the story…":"Designing and checking the game…");Button("Stop"){cancel()} }
                else {
                    if StudioJourneyAuthor.available {
                        Button(brief.kind=="book" ? "Write on this device" : "Design on this device"){localCreation(brief)}.buttonStyle(JourneyAction())
                    }else{
                        Text("On-device AI needs Apple Intelligence on a supported device. Write rules works offline without it.").font(.footnote)
                    }
                    if canCompose {
                        Button("Continue in Studio"){request(brief)}.buttonStyle(JourneyAction(primary:false))
                        #if DEBUG && !SONA_STUDIO_SALES
                        Text("The review editor prepares a request for an external writing tool. Bring the reply back to Studio to check it.").font(.footnote)
                        #else
                        Text("Review the request in Studio before sending it to the writing service.").font(.footnote)
                        #endif
                    }else{Text("Save or close the open Studio draft before preparing another request.").font(.footnote)}
                }
            }
        }
    }

    private var imports:some View {
        VStack(alignment:.leading,spacing:12){
            Text("Choose a Sona project file or a project from this editor.").font(.callout)
            Button {importFile=true} label:{Label("Open project file",systemImage:"folder.fill")}
                .buttonStyle(JourneyAction())
            ForEach(candidates){ item in
                Button {show(item)} label:{Label(item.title,systemImage:item.kind=="book" ? "book.fill":"gamecontroller.fill")}
                    .buttonStyle(JourneyAction(primary:false))
            }
        }
    }
    @ViewBuilder private func preview(_ item:StudioActivity)->some View {
        let steps=item.steps+(item.fork?.alternate ?? [])
        if steps.indices.contains(selected),let s=steps[selected].script {
            Divider()
            Text(item.title).font(.system(.title2,design:.rounded).weight(.heavy))
            Picker("Preview scene",selection:$selected){
                ForEach(steps.indices,id:\.self){i in Text(sceneName(item,i)).tag(i)}
            }.pickerStyle(.menu).frame(minHeight:44)
            if item.kind=="game" {
                StudioScriptBoard(source:s,book:false,onReady:{ready=$0})
                    .studioScriptDrawing(png:world.png).studioScriptMusic($previewMusic)
                    .id(item.id+"-"+String(selected)).frame(maxWidth:.infinity)
            }else{
                StudioScriptPoster(source:s,book:true).studioScriptDrawing(png:s.contains("put hero ") ? world.png:nil,actorID:"hero")
                    .aspectRatio(4/3,contentMode:.fit)
            }
            Text(steps[selected].text).font(.headline)
            DisclosureGroup("See the code for this scene"){
                Text(verbatim:s).font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
            }
            Button {append(item)}label:{Label("Add to my adventure",systemImage:"map.fill")}.buttonStyle(JourneyAction())
            Button("Edit a copy in Studio"){open(item)}.buttonStyle(JourneyAction(primary:false))
        }
    }

    private func sceneName(_ item:StudioActivity,_ index:Int)->String {
        guard let fork=item.fork else {return "Round \(index+1)"}
        if index<2 {return "Page \(index+1)"}
        if index<item.steps.count {return fork.left+" · Page \(index+1)"}
        return fork.right+" · Page \(index-item.steps.count+3)"
    }
    private func show(_ activity:StudioActivity){selected=0;draft=activity;note=nil;typing=false}
    private func build(_ text:String) {
        do {
            guard !StudioManuscript.mentions(label,in:text) else {throw JourneyLog.Problem.privacy}
            let game=try StudioJourneyRules.build(text,sound:target)
            if past.last != text {past=Array(past.suffix(7))+[text]}
            rules=text;change="";show(game)
        }catch{note=error.localizedDescription}
    }
    private func localCreation(_ brief:StudioOriginalBrief){
        guard !dictating,(brief.kind=="game" || bookAllowed(brief.sound)) else{return}
        cancel();working=true;note=nil
        let key=ticket
        task=Task { @MainActor in
            defer {if ticket==key {working=false;task=nil}}
            do {
                let result:StudioActivity
                if brief.kind=="game" {result=try await StudioJourneyGameWriter.make(brief)}
                else {result=try await StudioJourneyAuthor.makeBook(brief)}
                try Task.checkCancellation()
                guard ticket==key,let text=StudioOriginal.manuscript(result),!text.containsProfile(label),allowed(result) else {throw JourneyLog.Problem.privacy}
                show(result)
            }catch{if ticket==key && !Task.isCancelled {note=error.localizedDescription}}
        }
    }
    private func cancel(){
        #if os(iOS)
        mic.cancel()
        #endif
        task?.cancel();task=nil;ticket=UUID();working=false
    }
    private func invalidate(){cancel();draft=nil;proposal=nil;note=nil;change=""}
}
#endif
