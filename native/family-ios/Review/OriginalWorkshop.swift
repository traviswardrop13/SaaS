import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Editing stays local. Projects and unfinished drafts only leave memory
/// when explicitly saved. Neither format includes the adult’s prompt.
@MainActor final class OriginalSession: ObservableObject {
    enum Panel: String, CaseIterable { case idea = "Idea", edit = "Design", code = "Code" }
    struct Sample: Identifiable { let id: URL; let title, kind:String }
    struct Snapshot: Identifiable {
        let id=UUID()
        let project: OriginalDocument
        let number:Int, alternate:Bool
        let label:String
    }
    @Published private(set) var project=OriginalDocument.blank(kind:"game",sound:"R",length:4)
    @Published private(set) var samples:[Sample]=[]
    @Published private(set) var history:[Snapshot]=[]
    @Published private(set) var redo:[Snapshot]=[]
    @Published private(set) var number=0
    @Published private(set) var alternate=false
    @Published private(set) var cues:[String]=[]
    @Published private(set) var label="Blank project"
    @Published private(set) var generation=UUID()
    @Published var panel=Panel.idea
    @Published var arranging=false
    @Published var ready=false
    @Published var selected=""
    @Published var note:String?
    @Published var nextKind="game"
    @Published var nextSound="R"
    @Published var nextLength=4
    @Published var message=""
    @Published var revision=false
    @Published var complete=false
    @Published var prompt:OriginalPromptTicket?
    @Published var help=false
    private var editingKey=""
    private var discovered=false

    var index:Int { project.pathIndex(min(number,project.length-1),alternate:alternate) }
    var page:StudioManuscript.Page { project.manuscript.pages[index] }
    var cue:String { cues.indices.contains(index) ? cues[index] : "" }
    var title:String { project.manuscript.title.isEmpty ? "Untitled "+project.kind : project.manuscript.title }
    var scene:OriginalScene { OriginalScene(project.resolved(index)) }
    var book:Bool { project.book }
    var end:Bool { number+1 == project.length }
    var choices:Bool { book && number==1 }
    var previewID:String { generation.uuidString+"-"+String(index) }
    var authorBrief:StudioOriginalBrief {
        let prompt=message.trimmingCharacters(in:.whitespacesAndNewlines)
        return StudioOriginalBrief(kind:revision ? project.kind : nextKind,sound:revision ? project.sound : nextSound,
            length:revision ? project.length : nextLength,idea:prompt,previous:revision ? project.manuscript:nil)
    }

    func discover() {
        guard !discovered else { return }
        discovered=true
        cues=project.cues
        struct Summary: Decodable {
            struct Header: Decodable { let title:String }
            struct Form: Decodable { let kind:String }
            let brief:Form, manuscript:Header
        }
        let urls=Bundle.main.urls(forResourcesWithExtension:"json",subdirectory:"Originals") ?? []
        samples=urls.compactMap { url -> Sample? in
            guard let bytes=try? Data(contentsOf:url), bytes.count<=OriginalDocument.limit,
                  let f=try? JSONDecoder().decode(Summary.self,from:bytes) else {return nil}
            return Sample(id:url,title:f.manuscript.title,kind:f.brief.kind)
        }.sorted { a,b in a.kind != b.kind ? a.kind=="game" : a.title < b.title }
        if let sample=samples.first, let demo=try? OriginalDocument.open(sample.id) {
            load(demo,origin:"Example",edit:false)
            history=[]
        }
    }

    func load(_ document:OriginalDocument, origin:String, edit:Bool=true) {
        checkpoint()
        project=document; cues=document.cues
        nextKind=document.kind;nextLength=document.length;nextSound=document.sound
        label=origin; panel=edit ? .edit : .idea
        message=""; revision=false; complete=false; nextPage(0,other:false)
        arranging=origin=="Blank project" || origin=="Unfinished draft"
    }

    private var snapshot:Snapshot {
        Snapshot(project:project,number:number,alternate:alternate,label:label)
    }
    private func checkpoint(_ key:String="") {
        if key.isEmpty || editingKey != key {
            history=Array(history.suffix(29))+[snapshot]
        }
        editingKey=key
        redo=[]
    }
    private func restore(_ entry:Snapshot) {
        project=entry.project;label=entry.label;cues=project.cues
        nextPage(entry.number,other:entry.alternate)
        revision=false;message="";complete=false
        if panel == .idea {panel = .edit}
    }
    func undo() {
        guard let last=history.popLast() else {return}
        redo.append(snapshot)
        restore(last)
    }
    func forward() {
        guard let next=redo.popLast() else {return}
        history.append(snapshot)
        restore(next)
    }
    func nextPage(_ n:Int,other:Bool?=nil) {
        guard n>=0,n<project.length else {return}
        number=n
        if let other {alternate=other}
        selected="";editingKey="";restart()
    }
    func restart(){ ready=false; generation=UUID() }
    func modify(key:String="", _ change:(inout OriginalDocument)->Void) {
        var updated=project
        change(&updated)
        guard updated != project else {return}
        checkpoint(key)
        let changed=updated.resolved(index) != project.resolved(index)
        project=updated;label="Local edit";complete=false
        if changed {restart()}
    }
    func updateScene(key:String="",_ edit:(inout OriginalScene)->Void) {
        var stage=scene
        edit(&stage)
        guard stage.source.utf16.count<=3200 else {note="That change would exceed the scene limit of 3,200 characters.";return}
        let i=index
        modify(key:key) { $0.manuscript.pages[i].script=stage.source }
    }
    func updateActor(_ actor:OriginalScene.Actor,key:String="") {
        updateScene(key:key) { $0.update(actor) }
    }

    func report() -> String? {
        project.compile()?.isValid == true ? nil : project.issue()
    }
    func beginPrompt() {
        if revision, let issue=report() {note=issue;return}
        let b=authorBrief
        guard let request=StudioOriginal.request(b) else {
            note="Use a short English idea with no names, contact details, private information or links. Leave out numbers, slashes and colons."
            return
        }
        prompt=OriginalPromptTicket(brief:b,text:request.system+"\n\n"+request.prompt)
    }
    func sample(_ url:URL) {
        do {load(try OriginalDocument.open(url),origin:"Example")} catch {note="Couldn’t open this example. Your project hasn’t changed."}
    }
    func open() {
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.json];panel.canChooseDirectories=false;panel.allowsMultipleSelection=false
        panel.message="Choose a project or unfinished draft saved in Create from scratch."
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {
            let file=try OriginalDocument.read(url,allowDraft:true)
            load(file.document,origin:file.draft ? "Unfinished draft":"Imported")
        }
        catch {note=(error as? OriginalDocument.Failure)?.errorDescription ?? "This project couldn’t be opened."}
    }
    func save(draft:Bool=false) {
        let issue=draft ? nil:report()
        let unfinished=draft || issue != nil
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.json]
        panel.nameFieldStringValue=unfinished ? "Sona \(project.kind) draft.json":title+".json"
        panel.prompt=unfinished ? "Save draft":"Save project"
        panel.message=unfinished ?
            [issue,"Save your work for later editing. Unchecked drafts include your text and code. Keep personal details out."].compactMap{$0}.joined(separator:"\n") :
            "Saves your game or book. The request and edit history stay out of this file."
        guard panel.runModal() == .OK, let url=panel.url else {return}
        do {
            let data=try unfinished ? project.draftData():project.export()
            try data.write(to:url,options:.atomic)
            label=unfinished ? "Draft saved":"Saved"
        } catch {
            note=(error as? OriginalDocument.Failure)?.errorDescription ?? "Couldn’t save this project. Choose a writable folder."
        }
    }
}

enum DeskInk {
    static let navy=Color(red:0.091,green:0.15,blue:0.271)
    static let sea=Color(red:0.0,green:0.35,blue:0.345)
    static let blue=Color(red:0.2,green:0.3,blue:0.5)
    static let mist=Color(red:0.86,green:0.943,blue:0.925)
    static let ivory=Color(red:1,green:0.985,blue:0.95)
}
struct DeskAction:View {
    let title:String, icon:String
    var warm=false
    var action:()->Void
    @Environment(\.isEnabled) private var enabled
    var body:some View {
        Button(action:action) {
            Label(title,systemImage:icon).font(.system(size:14,weight:.bold,design:.rounded))
                .frame(maxWidth:.infinity,minHeight:40).padding(.horizontal,6)
                .background(warm ? SonaPalette.yellow : Color.white.opacity(0.13),in:RoundedRectangle(cornerRadius:13))
                .foregroundStyle(warm ? DeskInk.navy : .white)
        }.buttonStyle(SonaPressStyle()).opacity(enabled ? 1:0.55)
    }
}

@MainActor struct OriginalWorkshop: View {
    @ObservedObject var desk:OriginalSession
    let guided:()->Void
    @State private var muted=true
    @StateObject private var sound=StudioQuestSound()
    @Environment(\.scenePhase) private var phase
    @State private var validSource:String?
    @State private var checking=false

    var body:some View {
        HStack(spacing:0) {
            inspector.frame(width:360)
            VStack(spacing:0) {
                header
                Divider()
                ScrollView {
                    VStack(spacing:13) {
                        turnBar
                        if desk.arranging { OriginalLayout(desk:desk) }
                        else { playView }
                        cueCard
                        if desk.choices { choiceBar }
                    }.frame(maxWidth:510).padding(.horizontal,18).padding(.vertical,14).frame(maxWidth:.infinity)
                }.id(desk.index)
                controls
            }.background(SonaPalette.paper).foregroundStyle(DeskInk.navy)
        }
        .font(.system(.body,design:.rounded)).tint(DeskInk.sea)
        .onAppear { desk.discover() }
        .onChange(of:phase) { if phase != .active { sound.stop() } }
        .onChange(of:muted) { if muted { sound.stop() } }
        .onChange(of:desk.previewID) { sound.stop() }
        .onDisappear { sound.stop() }
        .sheet(item:$desk.prompt) { OriginalPromptSheet(desk:desk,ticket:$0) }
        .sheet(isPresented:$desk.help) { OriginalReference() }
        .alert("Check your project",isPresented:Binding(get:{desk.note != nil},set:{if !$0 {desk.note=nil}})) {
            Button("OK",role:.cancel) {desk.note=nil}
        } message: { Text(desk.note ?? "") }
    }

    private var inspector:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:12) {
                art("Worlds.icns").resizable().frame(width:43,height:43)
                VStack(alignment:.leading,spacing:1) {
                    Text("Sona Worlds").font(.system(size:22,weight:.black,design:.rounded))
                    Text("CREATE FROM SCRATCH").font(.system(size:10,weight:.heavy,design:.rounded))
                        .tracking(1.4).foregroundStyle(SonaPalette.yellow)
                }
                Spacer()
                Button {desk.help=true} label: {Image(systemName:"questionmark.circle").font(.title2)}
                    .buttonStyle(.plain).accessibilityLabel("How to create a game or book")
            }.padding(.top,39)
            Picker("Workspace",selection:$desk.panel) {
                ForEach(OriginalSession.Panel.allCases,id:\.self) { t in Text(t.rawValue).tag(t) }
            }.pickerStyle(.segmented).labelsHidden().controlSize(.large).colorScheme(.dark)
            ScrollView {
                if desk.panel == .idea { OriginalIdeaPanel(desk:desk) }
                else { OriginalEditor(desk:desk).id(desk.index) }
            }.id(desk.panel)
            Divider().overlay(.white.opacity(0.18))
            HStack {
                Button(action:guided) {Label("Guided activities",systemImage:"square.grid.2x2.fill")}
                    .buttonStyle(.plain).font(.headline)
                Spacer()
                Text("Mac preview").font(.caption.bold()).foregroundStyle(.white.opacity(0.75))
            }.padding(.bottom,17)
        }.padding(.horizontal,17).foregroundStyle(.white).background(DeskInk.navy)
    }
    private var header:some View {
        HStack(spacing:8) {
            VStack(alignment:.leading,spacing:4) {
                Text("\(desk.label.uppercased())   ·   \(desk.project.sound) SOUND")
                    .font(.system(size:11,weight:.bold,design:.rounded)).tracking(1.1).foregroundStyle(DeskInk.sea)
                Text(desk.title).font(.system(size:24,weight:.black,design:.rounded)).lineLimit(2).minimumScaleFactor(0.74)
            }
            Spacer()
            HStack(spacing:5) {
                Button {desk.undo()} label:{Image(systemName:"arrow.uturn.backward")}
                    .disabled(desk.history.isEmpty).help("Undo an edit or revisit the last project").accessibilityLabel("Undo")
                Button {desk.forward()} label:{Image(systemName:"arrow.uturn.forward")}
                    .disabled(desk.redo.isEmpty).help("Redo an edit").accessibilityLabel("Redo")
                Menu {
                    Button("Open project…",action:desk.open).keyboardShortcut("o")
                    Divider()
                    ForEach(desk.samples) { sample in
                        Button { desk.sample(sample.id) } label: {
                            Label(sample.title,systemImage:sample.kind=="game" ? "gamecontroller" : "book")
                        }
                    }
                } label: {Text("Open")}.fixedSize()
                Menu {
                    Button("Save project…"){desk.save()}.keyboardShortcut("s")
                    Button("Save unfinished draft…"){desk.save(draft:true)}.keyboardShortcut("s",modifiers:[.command,.shift])
                } label:{ Label("Save",systemImage:"square.and.arrow.down") }
                    primaryAction:{desk.save()}
                    .fixedSize().buttonStyle(.borderedProminent)
            }.controlSize(.large)
        }.padding(.horizontal,18).padding(.top,34).padding(.bottom,14)
    }
    private var turnBar:some View {
        HStack(spacing:10) {
            Text(desk.book ? "Page" : "Turn").font(.headline)
            ForEach(0..<desk.project.length,id:\.self) { i in
                Button { desk.nextPage(i) } label: {
                    Text("\(i+1)").frame(width:30,height:30).font(.headline)
                        .background(i==desk.number ? DeskInk.sea : .white,in:Circle())
                        .foregroundStyle(i==desk.number ? .white : DeskInk.navy)
                }.buttonStyle(SonaPressStyle()).accessibilityLabel((desk.book ? "Page " : "Turn ")+String(i+1))
            }
            Spacer()
            Picker("View",selection:$desk.arranging) {
                Text(desk.book ? "Read":"Play").tag(false)
                Text("Arrange").tag(true)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.large).frame(width:160)
        }
    }

    @ViewBuilder private var playView: some View {
        let source=desk.project.resolved(desk.index)
        let book=desk.book
        Group {
            if validSource==source && !checking {
                StudioScriptBoard(source:source,book:book,onReady:{desk.ready=$0})
                    .environment(\.studioQuestSound,sound).environment(\.studioQuestVolume,muted ? 0:0.6)
                    .id(desk.previewID)
            } else if checking {
                ProgressView().frame(minHeight:280)
            } else {
                VStack(spacing:12) {
                    Image(systemName:"pencil.and.scribble").font(.system(size:38)).foregroundStyle(DeskInk.sea)
                    Text(book ? "Design this illustration" : "Make this scene playable").font(.title2.bold())
                    Text(book ? "Place an object on the stage and check your scene in Code." :
                        "Place two objects, write a hint and add a rule that can win. Check that every object in a rule is on the stage.")
                        .multilineTextAlignment(.center).frame(maxWidth:315)
                    Button("Arrange the scene") { desk.panel = .edit;desk.arranging=true }.controlSize(.large)
                }.frame(maxWidth:.infinity,minHeight:295).background(DeskInk.mist,in:RoundedRectangle(cornerRadius:24))
            }
        }.task(id:desk.previewID) {
            validSource=nil; checking=true
            try? await Task.sleep(nanoseconds:120_000_000)
            guard !Task.isCancelled else {return}
            let okay=StudioOriginal.start(source,book:book) != nil
            guard !Task.isCancelled else {return}
            validSource=okay ? source:nil; checking=false
        }
    }

    private var cueCard:some View {
        HStack(spacing:12) {
            Text(desk.cue.capitalized).font(.system(size:17,weight:.bold,design:.rounded))
                .foregroundStyle(DeskInk.sea).padding(10).background(DeskInk.mist,in:RoundedRectangle(cornerRadius:13))
            let written=desk.page.text
            Text(verbatim:written.isEmpty ? "Write a line with “\(desk.cue)” in Design." : written)
                .font(.system(size:desk.book ? 20:16,weight:.semibold,design:.rounded))
                .lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:0)
        }.padding(13).background(.white,in:RoundedRectangle(cornerRadius:17))
    }

    @ViewBuilder private var choiceBar:some View {
        HStack {
            Button(desk.project.manuscript.left.isEmpty ? "First path":desk.project.manuscript.left) {desk.nextPage(2,other:false)}
            Button(desk.project.manuscript.right.isEmpty ? "Second path":desk.project.manuscript.right) {desk.nextPage(2,other:true)}
        }.buttonStyle(.borderedProminent).controlSize(.large)
    }

    private var controls:some View {
        VStack(spacing:10) {
            Divider()
            HStack(spacing:10) {
                Button {desk.nextPage(desk.number-1)} label:{Image(systemName:"chevron.left")}
                    .disabled(desk.number==0).accessibilityLabel("Previous")
                if desk.book && desk.number>1 {
                    Button(desk.alternate ? "Read first path" : "Read second path") {desk.nextPage(2,other:!desk.alternate)}
                } else if !desk.book {
                    Button {desk.restart()} label:{Label("Restart",systemImage:"arrow.clockwise")}
                    Button {muted.toggle()} label:{Image(systemName:muted ? "speaker.slash.fill":"speaker.wave.2.fill")}
                        .accessibilityLabel(muted ? "Enable sounds":"Mute sounds")
                }
                Spacer()
                if desk.choices { Text("Choose a path above").font(.headline) }
                else {
                    if desk.ready && !desk.book {Text("Solved!").foregroundStyle(DeskInk.sea).font(.headline)}
                    Button(desk.end ? "Start over":desk.book ? "Next page":"Next turn") {
                        if desk.end {desk.nextPage(0,other:false)} else {desk.nextPage(desk.number+1)}
                    }.keyboardShortcut(.rightArrow,modifiers:.command).buttonStyle(.borderedProminent)
                }
            }.controlSize(.large).padding(.horizontal,18)
            Text("Adult preview  ·  No microphone or practice credit  ·  Save before you close the window")
                .font(.caption).foregroundStyle(SonaPalette.muted)
        }.padding(.bottom,10)
    }
}
