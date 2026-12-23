import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct WorldsReview: App {
    @NSApplicationDelegateAdaptor(ReviewDelegate.self) var delegate
    var body: some Scene {
        WindowGroup("Sona Worlds") {
            CreationDesk().frame(minWidth:930,minHeight:680)
                .preferredColorScheme(.light)
        }.defaultSize(width:1110,height:810).windowStyle(.hiddenTitleBar)
    }
}
final class ReviewDelegate:NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}

@MainActor private struct CreationDesk:View {
    @StateObject private var desk=OriginalSession()
    @State private var guided=false
    @State private var visited=false
    var body:some View {
        ZStack {
            if visited {
                Workshop(back:{guided=false})
                    .opacity(guided ? 1 : 0).allowsHitTesting(guided)
                    .accessibilityHidden(!guided).disabled(!guided)
            }
            if !guided {
                OriginalWorkshop(desk:desk, guided:{visited=true;guided=true})
            }
        }
    }
}

@MainActor struct Workshop:View {
    var back:()->Void = {}
    @State private var message = ""
    @State private var train = Workshop.intro
    @State private var activity = StudioSamples.make(Workshop.intro)
    @State private var paints: [String:[String:Int]] = [:]
    @State private var playing = 0
    @State private var ready = false
    @State private var round = UUID()
    @State private var source = "Guided"
    @State private var completed = Set<Int>()
    @State private var history: [Saved] = []
    @State private var week: [ReviewWeek.Item] = []
    @State private var beforeWeek: Saved?
    @State private var earlierPaint: [String:[String:Int]] = [:]
    @State private var previewError: String?
    @State private var issue: String?
    @State private var sound = "R"
    @State private var mode = "auto"
    @State private var quiet = true
    @State private var island = false
    @State private var tuning = false
    @State private var roll = 0
    @State private var busy:Task<Void,Never>?
    @State private var direct = StudioDirector.available
    @State private var privateIdea:StudioPrivateIdea?
    @State private var matchingMessage = ""
    private var concept:StudioPrivateIdea? { direct && matchingMessage==message ? privateIdea : nil }
    @FocusState private var chat:Bool

    static let intro = StudioBrief(kind:"game",sound:"R",interests:["dinosaurs","trucks","space"],tone:"adventure",length:6,play:"world",revision:0,
        design:StudioDesign(vehicle:"rover",palette:"lagoon",difficulty:"regular",mission:"explore",hero:"dino"),
        engines:["dig","cook","putt","band","crane","sail"])
    private struct Saved: Identifiable {
        let brief:StudioBrief, activity:StudioActivity, source:String
        var id:String { activity.id }
    }
    private var key:String { activity.id + activity.picture(at:playing) }
    private var ink:Binding<[String:Int]> {
        let k=key
        return Binding(get:{paints[k] ?? [:]},set:{paints[k]=$0})
    }
    private var album:StudioPaints {
        var list:StudioPaints=[:]
        for (name,ink) in paints where name.hasPrefix(activity.id) { list[String(name.dropFirst(activity.id.count))]=ink }
        return list
    }
    private var isBook: Bool { activity.kind == "book" }
    private let navy = Color(red:0.10,green:0.17,blue:0.30)
    var body:some View {
        HStack(spacing:0) {
            sidebar.frame(width:314)
            VStack(spacing:0) {
                header
                Divider()
                if isBook {
                    StoryPreview(activity:activity).id(activity.id).padding(18)
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                } else { game }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.background(SonaPalette.paper).tint(SonaPalette.teal)
            .foregroundStyle(navy).font(.system(.body,design:.rounded))
            .sheet(isPresented:$tuning) {
                StudioTuner(activity:activity,index:isBook ? 0 : playing,accept:{ copy in
                    var b=train
                    b.engines=copy.levels?.map(\.engine)
                    if activity.levels != copy.levels { b.rules=nil }
                    let start=playing
                    load(b,copy,"Edited")
                    jump(start)
                    tuning=false
                },cancel:{tuning=false}).frame(width:500,height:650)
            }
            .sheet(isPresented:$island) {
                IslandPreview(activity:activity,paints:album).frame(width:640,height:680).preferredColorScheme(.light)
            }
            .alert("Couldn’t open this week",isPresented:Binding(get:{previewError != nil},set:{if !$0 { previewError=nil }})) {
                Button("OK",role:.cancel) { previewError=nil }
            } message: { Text(previewError ?? "") }
            .onChange(of:message) { text in
                if text != matchingMessage { privateIdea=nil; matchingMessage="" }
            }
            .onDisappear { busy?.cancel() }
    }

    private var sidebar: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:12) {
                art("Worlds.icns").resizable().frame(width:52,height:52)
                VStack(alignment:.leading,spacing:1) {
                    Text("Sona Worlds").font(.system(size:23,weight:.black,design:.rounded))
                    Text("CREATOR PREVIEW").font(.system(size:10,weight:.bold,design:.rounded)).tracking(1.5)
                        .foregroundStyle(SonaPalette.yellow)
                }
            }.padding(.top,38).padding(.horizontal,16).padding(.bottom,15)
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    action("Create from scratch",symbol:"sparkles",warm:true) { back() }
                        .disabled(busy != nil)
                    weekList
                    Text("Guided activities").font(.system(size:16,weight:.bold,design:.rounded))
                    TextField("Try a fossil dig, then play mini golf on the moon…",text:$message,axis:.vertical)
                        .lineLimit(3...6).textFieldStyle(.plain)
                        .font(.system(size:15,weight:.semibold,design:.rounded))
                        .padding(13).foregroundStyle(navy).background(.white,in:RoundedRectangle(cornerRadius:16))
                        .focused($chat).disabled(busy != nil).onSubmit { compose(fresh:false) }
                    HStack {
                        Picker("Sound",selection:$sound) {
                            ForEach(StudioCatalog.shared.words.keys.sorted(),id:\.self) { Text($0).tag($0) }
                        }.frame(width:110)
                        Picker("Format",selection:$mode) {
                            Text("From idea").tag("auto")
                            Text("World").tag("world")
                            Text("Storybook").tag("book")
                            Text("Coloring").tag("color")
                        }.labelsHidden()
                    }.colorScheme(.dark)
                    if StudioDirector.available {
                        Toggle("Write with on-device AI",isOn:$direct).toggleStyle(.switch).controlSize(.small).disabled(busy != nil)
                        if direct && !message.isEmpty {
                            if let note=concept {
                                Text(note.premise).font(.headline)
                                Button("Remove idea") { matchingMessage=""; privateIdea=nil }.buttonStyle(.plain).disabled(busy != nil)
                            } else {
                                Button("Find a theme for my idea",action:matchIdea).buttonStyle(.plain).disabled(busy != nil)
                                Text("On this Mac only. Leave out names and personal information.").font(.caption)
                            }
                        }
                    }
                    HStack {
                        if busy == nil {
                            action("Assemble",symbol:"square.grid.2x2.fill") { compose(fresh:true) }
                            action("Revise",symbol:"arrow.triangle.2.circlepath") { compose(fresh:false) }
                        } else {
                            ProgressView().controlSize(.small).colorScheme(.dark)
                            action("Cancel",symbol:"xmark") { busy?.cancel(); busy=nil }
                        }
                    }
                    if train.play == "world" && busy == nil {
                        Button { variation() } label: {
                            Label("Suggest a new route",systemImage:"map.fill").font(.headline)
                        }.buttonStyle(.plain)
                    }
                    if let issue { Text(issue).font(.callout).foregroundStyle(SonaPalette.yellow) }
                    Divider().overlay(.white.opacity(0.25))
                    Text("Try a world").font(.headline)
                    examples.disabled(busy != nil)
                    Menu {
                        ForEach(StudioEngine.all,id:\.self) { id in
                            Button(StudioEngine.names[id] ?? id) { solo(id) }
                        }
                    } label: { Label("Play any of the 22 games",systemImage:"gamecontroller.fill") }
                        .menuStyle(.borderedButton).controlSize(.large).colorScheme(.dark).disabled(busy != nil)
                    if week.isEmpty && !history.isEmpty {
                        Text("Recent creations").font(.headline)
                        ForEach(history.suffix(8).reversed()) { item in
                            Button {
                                load(item.brief,item.activity,item.source)
                            } label: {
                                HStack(alignment:.center,spacing:10) {
                                    StudioIllustration(activity:item.activity,index:0).frame(width:52,height:42)
                                    Text(item.activity.title).font(.headline).multilineTextAlignment(.leading)
                                    Spacer()
                                }
                            }.buttonStyle(.plain).disabled(busy != nil)
                        }
                    }
                }.padding(.horizontal,18).padding(.bottom,20)
            }
            Text("Local preview • No microphone or practice credit\nCreations last until you close this window.")
                .font(.system(size:11,weight:.medium,design:.rounded)).foregroundStyle(.white.opacity(0.79))
                .padding(16)
        }.foregroundStyle(.white).background(navy)
    }

    private var weekList: some View {
        VStack(alignment:.leading,spacing:10) {
            Button(action:openWeek) {
                HStack {
                    Image(systemName:"calendar")
                    Text("Open sample week").font(.headline)
                    Spacer()
                    Image(systemName:"folder")
                }.padding(.horizontal,12).frame(minHeight:39)
                    .background(.white.opacity(0.12),in:RoundedRectangle(cornerRadius:13))
            }.buttonStyle(SonaPressStyle()).help("Open a JSON file saved by the offline Weekly Copilot")
            if !week.isEmpty {
                HStack {
                    Text("FROM COPILOT").font(.caption.bold()).tracking(1)
                    Spacer()
                    Button("Close week",action:closeWeek).buttonStyle(.plain)
                }
                ForEach(week) { item in
                    let current=activity.id==item.id
                    Button { load(item.brief,item.activity,"Sample week") } label: {
                        HStack(spacing:9) {
                            StudioIllustration(activity:item.activity,index:0)
                                .frame(width:56,height:40).clipShape(RoundedRectangle(cornerRadius:8))
                            VStack(alignment:.leading,spacing:2) {
                                Text(item.activity.title).font(.headline).multilineTextAlignment(.leading)
                                Text("\(item.brief.sound) sound · \(StudioMaker.name(item.brief.kind=="book" ? "book" : item.brief.play))")
                                    .font(.caption).opacity(0.85)
                            }
                            Spacer(minLength:0)
                            if current { Image(systemName:"checkmark.circle.fill").foregroundStyle(SonaPalette.yellow) }
                        }.padding(6).background(.white.opacity(current ? 0.15 : 0.03),in:RoundedRectangle(cornerRadius:12))
                    }.buttonStyle(.plain)
                }
                Text("These are sample activities. Edits and colors stay here until you close this week.")
                    .font(.caption).foregroundStyle(.white.opacity(0.85))
                Divider().overlay(.white.opacity(0.2))
            }
        }.disabled(busy != nil)
    }

    private func openWeek() {
        guard busy == nil else {return}
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.json]
        panel.allowsMultipleSelection=false
        panel.canChooseDirectories=false
        panel.message="Choose an exported sample shelf from Weekly Copilot."
        guard panel.runModal() == .OK, let url=panel.url else {return}
        do {
            let next=try ReviewWeek.open(url)
            guard let first=next.first else {return}
            if week.isEmpty {
                beforeWeek=Saved(brief:train,activity:activity,source:source)
                earlierPaint=paints
            }
            paints=[:]
            week=next
            mode="auto"
            load(first.brief,first.activity,"Sample week")
        } catch {
            previewError="Choose a sample week JSON file from this version of the offline clinician preview. Your current work hasn’t changed."
        }
    }

    private func closeWeek() {
        guard busy == nil, let previous=beforeWeek else {return}
        paints=earlierPaint
        earlierPaint=[:]
        load(previous.brief,previous.activity,previous.source)
        beforeWeek=nil
        week=[]
    }

    @ViewBuilder private var examples:some View {
        example("Dino expedition","dino","Dig for fossils, then cook, play mini golf and lead a band with dinosaurs and trucks in space.")
        example("The hiccup rocket","fox","A silly short story about robots and space for the R sound")
        example("Tide pool studio","octopus","A coloring book about fish, butterflies, pirates and cats.")
        example("Stadium day","lion","A six stop world with volleyball, bowling, golf, skating, basketball and racing.")
        example("Little bakery","bunny","Gardening, pet care, fishing, baking and cooking with bunnies on the farm.")
        example("The inventor’s club","panda","A world with circuits, cranes, a fossil dig, a band and sailing. A panda captain and robots.")
    }

    private func example(_ label:String,_ hero:String,_ prompt:String) -> some View {
        Button {
            message=prompt; mode="auto"; compose(fresh:true)
        } label: {
            HStack(spacing:12) {
                NativeSetupArtworkImage(path:"/assets/crafted/buddy-"+hero+"-rest.webp").frame(width:38,height:38)
                Text(label).font(.system(size:15,weight:.bold,design:.rounded))
                Spacer()
                Image(systemName:"chevron.right").foregroundStyle(.white.opacity(0.65))
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func action(_ title:String,symbol:String,warm:Bool=false,perform:@escaping ()->Void) -> some View {
        Button(action:perform) {
            Label(title,systemImage:symbol).font(.system(size:14,weight:.bold,design:.rounded))
                .frame(maxWidth:.infinity,minHeight:39)
                .foregroundStyle(warm ? navy : .white)
                .background(warm ? SonaPalette.yellow : Color.white.opacity(0.16),in:RoundedRectangle(cornerRadius:13))
        }.buttonStyle(SonaPressStyle())
    }

    private var header:some View {
        HStack(spacing:14) {
            VStack(alignment:.leading,spacing:5) {
                Text("\(source.uppercased())  •  \(activity.sound) SOUND  •  \(isBook ? "STORYBOOK" : "\(activity.steps.count) STOPS")")
                    .font(.system(size:11,weight:.bold,design:.rounded)).tracking(1.2).foregroundStyle(SonaPalette.teal)
                Text(activity.title).font(.system(size:27,weight:.black,design:.rounded)).lineLimit(2)
                Text(activity.interests.map(\.capitalized).joined(separator:"  ·  ")).font(.headline).foregroundStyle(SonaPalette.muted)
            }
            Spacer()
            Button { tuning=true } label: {
                Image(systemName:"slider.horizontal.3").frame(width:30,height:32)
            }.disabled(busy != nil).help(isBook ? "Edit individual pages" : "Edit individual stops")
                .accessibilityLabel(isBook ? "Edit individual pages" : "Edit individual stops")
            Button { island=true } label: {
                Label("My island",systemImage:"sun.max.fill")
            }.controlSize(.large).help("Explore the island and bonus games")
            Button { quiet.toggle() } label: {
                Image(systemName:quiet ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width:30,height:32)
            }.help(quiet ? "Enable instrument sounds" : "Mute instruments")
            Menu {
                Button("Coloring pages") { export(.coloring) }
                Button("Paper games") { export(.games) }
                if isBook { Button("Book with both endings") { export(.story) } }
            } label: { Label("Save PDF",systemImage:"arrow.down.doc") }
                .fixedSize().controlSize(.large)
        }.padding(.horizontal,25).padding(.top,32).padding(.bottom,16)
    }

    private var game:some View {
        VStack(spacing:12) {
            HStack(spacing:7) {
                ForEach(activity.steps.indices,id:\.self) { i in
                    let id = activity.route[i]
                    Button { jump(i) } label: {
                        VStack(spacing:5) {
                            Image(systemName:completed.contains(i) ? "checkmark.circle.fill" : StudioEngine.icons[id] ?? "star")
                                .font(.title3.bold())
                            Text(StudioEngine.names[id] ?? id).font(.system(size:12,weight:.bold,design:.rounded))
                                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                        }.frame(maxWidth:.infinity,minHeight:62)
                            .foregroundStyle(i==playing ? .white : navy)
                            .background(i==playing ? SonaPalette.teal : completed.contains(i) ? SonaPalette.mint : .white,
                                        in:RoundedRectangle(cornerRadius:15))
                    }.buttonStyle(SonaPressStyle())
                }
            }.padding(.horizontal,18).padding(.top,12)
            ScrollView {
                VStack(spacing:14) {
                    HStack(spacing:14) {
                        StudioIllustrationWord(word:activity.steps[playing].word).frame(width:56,height:56)
                        VStack(alignment:.leading,spacing:4) {
                            Text(activity.steps[playing].word.capitalized).font(.headline).foregroundStyle(SonaPalette.teal)
                            Text(activity.steps[playing].text).font(.system(size:15,weight:.semibold,design:.rounded))
                                .fixedSize(horizontal:false,vertical:true)
                        }
                        Spacer()
                    }.padding(12).background(.white,in:RoundedRectangle(cornerRadius:18))
                    ReviewBoards(activity:activity,index:playing,volume:quiet ? 0:0.6,paint:ink,ready:$ready)
                }.frame(maxWidth:455).padding(.vertical,8).frame(maxWidth:.infinity)
            }.id(round)
            HStack {
                Button { jump(playing) } label: { Label("Restart",systemImage:"arrow.clockwise") }
                Spacer()
                Text(ready ? "You did it!" : "Play or pick another stop").font(.headline).foregroundStyle(SonaPalette.teal)
                Spacer()
                Button {
                    if playing+1 == activity.steps.count { completed=[] }
                    jump((playing+1)%activity.steps.count)
                } label: {
                    Label(playing+1 == activity.steps.count ? "Start over" : "Next stop",systemImage:"arrow.right")
                }.buttonStyle(.borderedProminent).keyboardShortcut(.rightArrow,modifiers:.command)
            }.padding(.horizontal,22).padding(.bottom,16).controlSize(.large)
        }.onChange(of:ready) { if $0 { completed.insert(playing) } }
    }

    private func jump(_ index:Int) {
        ready=false; playing=index; round=UUID()
    }

    private func load(_ b:StudioBrief,_ result:StudioActivity,_ origin:String) {
        guard result.isValid else { issue="This activity couldn’t be opened.";return }
        if week.isEmpty && !history.contains(where:{$0.id==activity.id}) {
            history=Array(history.suffix(7))+[Saved(brief:train,activity:activity,source:source)]
        }
        sound=b.sound; train=b; activity=result; source=origin
        completed=[]; jump(0); issue=nil; message=""; chat=false
    }

    private func variation() {
        guard busy == nil, train.play == "world" else { return }
        var b=train
        b.engines=nil; b.sound=sound; b.revision=(b.revision+1)%100
        let recipe=b
        roll=(roll+1)%100
        busy=Task { @MainActor in
            defer { if !Task.isCancelled { busy=nil } }
            guard let (plan,usedAI)=await StudioPlanSuggestion.suggest(recipe,round:roll,useAI:direct), !Task.isCancelled else {return}
            load(plan,StudioSamples.make(plan),usedAI ? "AI route" : "Guided")
        }
    }

    private func solo(_ id:String) {
        var b=train
        b.kind="game";b.play="world";b.design=b.design ?? StudioDesign()
        b.sound=sound;b.engines=Array(repeating:id,count:b.length);b.revision=(b.revision+1)%100
        load(b,StudioSamples.make(b),"Single game")
    }

    private func matchIdea() {
        guard busy == nil else {return}
        let original=message
        issue=nil
        busy=Task { @MainActor in
            defer { if !Task.isCancelled { busy=nil } }
            let note=await StudioPrivateIdea.match(original)
            guard !Task.isCancelled, message==original else { return }
            guard let note else {
                issue="Try a shorter idea without names or numbers, or choose a sample world."
                return
            }
            matchingMessage=original
            privateIdea=note
        }
    }

    private func compose(fresh:Bool) {
        guard busy == nil else { return }
        var defaults=Self.intro
        defaults.interests=[];defaults.sound=sound;defaults.engines=nil;defaults.design=nil
        var prior=train;prior.sound=sound
        let idea=message.trimmingCharacters(in:.whitespacesAndNewlines)
        var b=StudioParser.parse(idea,previous:fresh ? nil : prior,catalog:.shared,defaults:defaults)
        let note=concept
        if let note { b=note.merging(into:b) }
        if mode != "auto" { var maker=StudioMaker();maker.mode=mode;b=maker.applying(to:b) }
        guard !b.interests.isEmpty else { issue="Add something your child loves, like sharks or music.";return }
        guard b.hasValidDesign else { issue="Try a different game order.";return }
        if direct && StudioDirector.available {
            let recipe=b
            busy=Task { @MainActor in
                let result=await StudioDirector.direct(recipe,idea:note)
                if !Task.isCancelled {
                    busy=nil
                    load(recipe,result ?? StudioSamples.make(recipe),result == nil ? "Guided" : "On-device AI")
                    if result==nil && note != nil { issue="The guided version used your themes without the extra story details." }
                }
            }
        } else { load(b,StudioSamples.make(b),"Guided") }
    }

    private func export(_ format:StudioIllustrationDocument.Format) {
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.pdf]
        panel.nameFieldStringValue=activity.title+" - "+format.rawValue+".pdf"
        guard panel.runModal() == .OK, let url=panel.url else { return }
        do {
            guard let bytes=StudioIllustrationDocument.make(activity,format:format) else { throw CocoaError(.fileWriteUnknown) }
            try bytes.write(to:url,options:.atomic)
        } catch { issue="Couldn’t export this PDF. Try another folder." }
    }
}
