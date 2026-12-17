#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI
import UniformTypeIdentifiers

struct JourneyStorage {
    let remembers:Bool
    let read:@MainActor () throws -> Data?
    let write:@MainActor (Data?) throws -> Void
    #if os(macOS)
    static var mac:Self {
        let dir=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("SonaWorldsReview",isDirectory:true)
        let file=dir.appendingPathComponent("Adventure.json")
        return Self(remembers:true,read:{
            guard FileManager.default.fileExists(atPath:file.path) else {return nil}
            let handle=try FileHandle(forReadingFrom:file)
            defer {try? handle.close()}
            guard let data=try handle.read(upToCount:1_000_000) else {throw JourneyLog.Problem.damaged}
            return data
        },write:{ data in
            if let data {
                try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:448])
                var local=dir, props=URLResourceValues()
                props.isExcludedFromBackup=true
                try local.setResourceValues(props)
                try data.write(to:file,options:.atomic)
                try FileManager.default.setAttributes([.posixPermissions:384],ofItemAtPath:file.path)
            } else if FileManager.default.fileExists(atPath:file.path) { try FileManager.default.removeItem(at:file) }
        })
    }
    #endif
}

enum JourneyInkPalette {
    static let night=Color(red:0.09,green:0.15,blue:0.3)
    static let ink=Color(red:0.12,green:0.18,blue:0.3)
    static let teal=Color(red:0.02,green:0.39,blue:0.38)
    static let mint=Color(red:0.84,green:0.95,blue:0.9)
    static let sun=Color(red:1,green:0.83,blue:0.39)
    static let paper=Color(red:1,green:0.98,blue:0.93)
}
private typealias J=JourneyInkPalette

struct JourneyAction:ButtonStyle {
    var primary=true
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {
        let label = configuration.label.font(.system(.body,design:.rounded).weight(.bold))
            .multilineTextAlignment(.center)
            .padding(.horizontal,14).frame(maxWidth:.infinity,minHeight:47)
        #if os(iOS)
        if primary {
            label.modifier(EchoAction()).opacity(configuration.isPressed ? 0.8 : 1)
        } else {
            label.foregroundColor(J.teal).background(J.mint, in: RoundedRectangle(cornerRadius: 16))
                .opacity(enabled ? (configuration.isPressed ? 0.73 : 1) : 0.47)
        }
        #else
        label.foregroundColor(primary ? .white : J.teal)
            .background(primary ? J.teal : J.mint,in:RoundedRectangle(cornerRadius:16))
            .opacity(enabled ? (configuration.isPressed ? 0.73 : 1):0.47)
        #endif
    }
}

/// Shared by iPhone and Mac. A chapter can only reach the real child shelf
/// through the existing adult editor's review of every round and both paths.
@MainActor struct StudioJourneyView:View {
    let storage:JourneyStorage
    let choices:[String]
    let initialSound:String
    let label:String
    let available:[StudioActivity]
    let edit:(StudioActivity)->Void
    let compose:(StudioOriginalBrief)->Void
    var canCompose=true
    var allowsBook=true
    var bookSounds:[String]?=nil
    @Environment(\.dismiss) private var dismiss
    @State private var world=JourneyLog()
    @State private var started=false
    @State private var failed=false
    @State private var idea=false
    @State private var drawing=false
    @State private var naming=false
    @State private var name=""
    @State private var place=""
    @State private var reset=false
    @State private var removeDrawing=false
    @State private var index:Int?
    @State private var round=0
    @State private var ready=false
    @State private var music=false
    @State private var celebrate:Int?
    @State private var error:String?
    @State private var showDetails=false
    @State private var askRemove:Int?
    @State private var characterTurn=UUID()
    private var active:JourneyLog.Episode? {
        guard let index,world.episodes.indices.contains(index) else {return nil}
        return world.episodes[index]
    }

    var body:some View {
        VStack(spacing:0) {
            top
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        Color.clear.frame(height:1).id("top")
                        if failed {
                            Text("The saved adventure couldn’t be read. Close to keep the file, or start over to replace it.")
                            Button("Start over"){ reset=true }.buttonStyle(JourneyAction())
                        } else if let finished=celebrate { congratulations(finished) }
                        else if let item=active,let i=index {
                            if item.isBook {
                                StudioJourneyReader(activity:item.activity,png:world.png,hero:world.hero) { right in
                                    if change({try $0.finish(i,right:right)}) {celebrate=i}
                                }.id(item.id)
                            } else { game(item,i) }
                            exportToEditor(item)
                        } else if idea {
                            JourneyComposer(world:world,choices:choices,initialSound:initialSound,label:label,
                                available:available,allowsBook:allowsBook,canCompose:canCompose,bookSounds:bookSounds,
                                append:{ item in
                                    if change({try $0.add(item,playNext:true)}) {idea=false; go(world.next)}
                                },request:{ brief in compose(brief);dismiss() },open:{ item in edit(item);dismiss() })
                        } else if started { map }
                    }.padding(.horizontal,18).padding(.bottom,25).frame(maxWidth:620)
                        .frame(maxWidth:.infinity)
                }
                .onChange(of:index){_ in proxy.scrollTo("top")}
                .onChange(of:round){_ in proxy.scrollTo("top")}
                .onChange(of:celebrate){_ in proxy.scrollTo("top")}
                .onChange(of:idea){_ in proxy.scrollTo("top")}
            }
        }
        .foregroundColor(J.ink).background(J.paper.ignoresSafeArea())
        .tint(J.teal).preferredColorScheme(.light).privacySensitive()
        .onAppear{load()}
        .sheet(isPresented:$drawing) {
            StudioJourneyDrawing(initial:world.png) { png in
                var copy=world
                copy.png=png
                let data=try copy.encoded()
                if storage.remembers {try storage.write(data)}
                world=copy;characterTurn=UUID()
            }
        }
        .sheet(isPresented:$naming) { names }
        .confirmationDialog("Replace this adventure and drawing on this device?",isPresented:$reset,titleVisibility:.visible) {
            Button("Create a blank map",role:.destructive){startNew(demo:false)}
            Button("Restore Lantern Bay",role:.destructive){startNew(demo:true)}
            Button("Cancel",role:.cancel){}
        }
        .confirmationDialog("Remove this drawing?",isPresented:$removeDrawing,titleVisibility:.visible) {
            Button("Use the original cast",role:.destructive){if change({$0.png=nil}) {characterTurn=UUID()}}
            Button("Cancel",role:.cancel){}
        }
        .confirmationDialog("Remove this chapter and its progress?",isPresented:Binding(get:{askRemove != nil},set:{ if !$0 {askRemove=nil} }),
                            titleVisibility:.visible,presenting:askRemove) { i in
            Button("Remove chapter",role:.destructive){
                if world.episodes.indices.contains(i){_ = change { $0.episodes.remove(at:i) }}
                askRemove=nil
            }
            Button("Keep chapter",role:.cancel){askRemove=nil}
        }
        .alert("Adventure",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){
            Button("OK"){error=nil}
        } message:{Text(error ?? "")}
        #if os(macOS)
        .frame(minWidth:650,idealWidth:760,minHeight:610,idealHeight:760)
        #endif
    }
    private var top:some View {
        HStack(spacing:10) {
            if index != nil || idea {
                Button { home() } label:{ Label("Map",systemImage:"chevron.left").frame(minHeight:44) }
                    .buttonStyle(.plain).foregroundColor(J.teal)
            }else{ Image(systemName:"map.fill").foregroundColor(J.teal) }
            Text(idea ? "New chapter" : "My adventure").font(.system(.headline,design:.rounded).weight(.heavy))
            Spacer()
            Button("Done"){ dismiss() }.buttonStyle(.plain).frame(minHeight:44).foregroundColor(J.teal)
        }.font(.headline).padding(.horizontal,18).padding(.vertical,5)
        .background(.white).overlay(Divider(),alignment:.bottom)
    }

    @ViewBuilder private var map:some View {
        JourneyHeader(world:world).id(characterTurn)
        if !storage.remembers {
            Label("Memory is off. Your changes last until you close this adventure.",systemImage:"eye.slash").font(.callout)
        }
        HStack(spacing:10){
            Button{drawing=true} label:{Label(world.png==nil ? "Draw a hero" : "Edit hero",systemImage:"paintbrush.fill")}
                .buttonStyle(JourneyAction())
            Button{newChapter()} label:{Label("Create",systemImage:"plus")}
                .buttonStyle(JourneyAction(primary:false)).disabled(world.episodes.count>=12)
        }
        if let decision=world.episodes.last(where:{$0.choice != nil})?.choice {
            Label("Last choice · "+decision,systemImage:"arrow.triangle.branch").font(.subheadline.bold()).foregroundColor(J.teal)
        }
        if world.episodes.isEmpty {
            Text("Make your first chapter").font(.title2.bold())
            Text("Build a game from your own rules, write a story, or bring in a project from the editor.")
        } else {
            HStack {
                Text("Chapters").font(.system(.title2,design:.rounded).weight(.heavy))
                Spacer()
                Text("\(world.next) of \(world.episodes.count) complete").font(.subheadline.bold()).foregroundColor(J.teal)
            }
            ForEach(world.episodes.indices,id:\.self) { i in
                card(world.episodes[i],i)
            }
        }
        DisclosureGroup("Manage adventure",isExpanded:$showDetails) {
            VStack(alignment:.leading,spacing:12) {
                Button("Change the hero and place") {name=world.hero;place=world.place;naming=true}
                if world.png != nil {Button("Remove drawing"){removeDrawing=true}}
                Button("Replace adventure",role:.destructive){reset=true}
                Text("For adult preview. Completing a chapter gives a keepsake. Only spoken practice in the family app counts toward practice progress.")
                    .font(.footnote).foregroundColor(.secondary)
            }.frame(maxWidth:.infinity,alignment:.leading).buttonStyle(.bordered).padding(.top,9)
        }.font(.headline).padding(16).background(.white,in:RoundedRectangle(cornerRadius:18))
    }
    private func card(_ ep:JourneyLog.Episode,_ i:Int)->some View {
        let locked=i>world.next
        let stage=ep.activity.steps[ep.done ? 0 : ep.cleared]
        let status=locked ? "Locked" : ep.done ? "Replay" : ep.cleared>0 ? "Continue" : ep.isBook ? "Read" : "Play"
        return HStack(spacing:12) {
            Button {go(i)} label:{
                HStack(alignment:.center,spacing:12){
                    if let s=stage.script {
                        StudioScriptPoster(source:s,book:ep.isBook)
                            .studioScriptDrawing(png:ep.isBook && !s.contains("put hero ") ? nil:world.png,actorID:ep.casting[String(ep.done ? 0:ep.cleared)])
                            .aspectRatio(4/3,contentMode:.fit).frame(width:86)
                            .clipShape(RoundedRectangle(cornerRadius:14)).allowsHitTesting(false)
                    }
                    VStack(alignment:.leading,spacing:4) {
                        Text("\(i+1) · \(ep.isBook ? "Story" : "Game") · /\(ep.activity.sound.lowercased())/").font(.caption.bold()).foregroundColor(J.teal)
                        Text(verbatim:ep.activity.title).font(.system(.headline,design:.rounded).weight(.heavy)).fixedSize(horizontal:false,vertical:true)
                        Label(status,systemImage:locked ? "lock.fill":ep.done ? "arrow.counterclockwise":"play.fill")
                            .font(.subheadline.bold()).foregroundColor(locked ? .secondary:J.teal)
                        if ep.endings==3 {Text("Both endings found").font(.caption.bold())}
                    }
                    Spacer(minLength:0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(locked).multilineTextAlignment(.leading)
                .accessibilityIdentifier("journey-chapter-\(i)")
            Menu {
                Button("Edit a copy"){edit(ep.activity);dismiss()}
                Button("Remove chapter",role:.destructive){askRemove=i}
            }label:{ Image(systemName:"ellipsis").frame(width:44,height:44).contentShape(Rectangle()) }
                .fixedSize().accessibilityLabel("Chapter options for "+ep.activity.title)
        }.padding(13)
            .background(.white,in:RoundedRectangle(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).stroke(i==world.next ? J.teal.opacity(0.55):J.ink.opacity(0.09),lineWidth:1.5))
    }

    @ViewBuilder private func game(_ ep:JourneyLog.Episode,_ i:Int)->some View {
        if ep.activity.steps.indices.contains(round),let s=ep.activity.steps[round].script {
            Text(ep.activity.title).font(.system(.title2,design:.rounded).weight(.heavy))
            ProgressView(value:Double(round+(ready ? 1:0)),total:Double(ep.activity.steps.count))
            Text("Round \(round+1) of \(ep.activity.steps.count)").font(.subheadline.bold()).foregroundColor(J.teal)
            let stamp=ep.id+"-"+String(round)
            StudioScriptBoard(source:s,book:false,onReady:{ ok in
                guard index==i,celebrate==nil,active?.id==ep.id,stamp==ep.id+"-"+String(round) else{return}
                ready=ok
            }).studioScriptDrawing(png:world.png,actorID:ep.casting[String(round)])
              .studioScriptMusic($music).id(stamp).frame(maxWidth:.infinity)
            Text(ep.activity.steps[round].text).font(.system(.title3,design:.rounded).weight(.bold)).fixedSize(horizontal:false,vertical:true)
            if ready {
                Button {
                    guard ready,world.episodes[i].id==ep.id else {return}
                    if change({try $0.advance(i,round:round)}) {
                        ready=false
                        if round+1<ep.activity.steps.count {round+=1}else{celebrate=i}
                    }
                } label:{Label(round+1==ep.activity.steps.count ? "Finish chapter":"Next round",systemImage:"arrow.right")}
                .buttonStyle(JourneyAction())
            }
            if world.png != nil,let state=StudioOriginal.start(s,book:false) {
                let key=String(round)
                Menu {
                    ForEach(state.actors){ actor in
                        Button(actor.icon+"  "+actor.id) { _ = change{$0.episodes[i].casting[key]=actor.id} }
                    }
                }label:{Label("Drawing plays "+(ep.casting[key] ?? StudioScriptCasting.preferred(in:state,moves:StudioOriginal.events(s,state:state)) ?? "a character"),systemImage:"person.crop.circle")}
            } else if world.png==nil{
                Button("Put your drawing in this game"){drawing=true}.buttonStyle(.bordered)
            }
        }
    }
    private func exportToEditor(_ episode:JourneyLog.Episode)->some View {
        Button {edit(episode.activity);dismiss()} label:{Label("Edit a copy in Studio",systemImage:"square.and.pencil")}
            .buttonStyle(JourneyAction(primary:false))
    }
    private func congratulations(_ i:Int)->some View {
        VStack(spacing:17){
            StudioJourneyAvatar(png:world.png,pose:"cheer").frame(width:129,height:129)
            Image(systemName:JourneyLog.rewardSymbols[i]).font(.largeTitle).foregroundColor(J.teal)
            Text("Chapter complete!").font(.system(.title,design:.rounded).weight(.heavy))
            if let ending=world.episodes[i].choice {Text("You chose “"+ending+"”.").font(.headline)}
            Text("Your keepsake is on the map.").font(.subheadline)
            if i+1<world.episodes.count {
                Button("Continue to "+world.episodes[i+1].activity.title) {go(i+1)}.buttonStyle(JourneyAction())
            } else if world.episodes.count<12 {
                Button("Create the next chapter"){newChapter()}.buttonStyle(JourneyAction())
            }
            Button("Back to my map"){home()}.buttonStyle(JourneyAction(primary:false))
        }.multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(20)
            .background(.white,in:RoundedRectangle(cornerRadius:24))
    }

    private var names:some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Your world").font(.title.bold())
            Text("Use fictional names only. Existing stories keep their original text.")
            TextField("Hero",text:$name).textFieldStyle(.roundedBorder)
            TextField("Place",text:$place).textFieldStyle(.roundedBorder)
            HStack {
                Button("Cancel"){naming=false}.buttonStyle(JourneyAction(primary:false))
                Button("Save"){if change({$0.hero=name;$0.place=place}){naming=false}}
                    .disabled(!JourneyLog.fictional(name,label:label) || !JourneyLog.fictional(place,label:label))
                    .buttonStyle(JourneyAction())
            }
        }.padding(24).frame(maxWidth:450).foregroundColor(J.ink).preferredColorScheme(.light)
        #if os(macOS)
        .frame(width:420)
        #endif
    }
    private func load(){
        guard !started else{return}
        started=true
        do {
            if let data=try storage.read(){world=try JourneyLog.read(data)}
            else {world=try JourneyLog.lantern()}
        } catch {failed=true;self.error=error.localizedDescription}
    }
    private func startNew(demo:Bool) {
        do {
            let log=try demo ? JourneyLog.lantern():JourneyLog(place:"Star Valley",hero:"Pip")
            if change({$0=log}){failed=false;home();showDetails=false;if !demo {name=world.hero;place=world.place;naming=true}}
        }catch{ self.error=error.localizedDescription }
    }
    @discardableResult private func change(_ update:(inout JourneyLog)throws->Void)->Bool {
        do{
            var copy=world
            try update(&copy)
            let data=try copy.encoded()
            if storage.remembers {try storage.write(data)}
            world=copy
            return true
        } catch {self.error=error.localizedDescription;return false}
    }
    private func home(){index=nil;celebrate=nil;idea=false;ready=false;round=0}
    private func newChapter(){home();idea=true}
    private func go(_ i:Int){
        guard i<=world.next,world.episodes.indices.contains(i) else {home();return}
        celebrate=nil;idea=false;ready=false;index=i
        let ep=world.episodes[i]
        round=ep.done ? 0:ep.cleared
    }
}

private struct JourneyHeader:View {
    let world:JourneyLog
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            HStack {
                VStack(alignment:.leading,spacing:5) {
                    Text("THE ADVENTURES OF "+world.hero.uppercased()).font(.caption.bold()).foregroundColor(J.sun)
                    Text(world.place).font(.system(.largeTitle,design:.rounded).weight(.heavy)).fixedSize(horizontal:false,vertical:true)
                    Text(world.rewards.isEmpty ? "Find your first keepsake" : "\(world.rewards.count) keepsake"+(world.rewards.count==1 ? "":"s")+" collected")
                        .font(.subheadline.weight(.medium))
                }
                Spacer()
                StudioJourneyAvatar(png:world.png,pose:"fly").frame(width:92,height:112)
            }
            if !world.episodes.isEmpty {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:34,maximum:44))],alignment:.leading,spacing:8){
                    ForEach(world.episodes.indices,id:\.self) {i in
                        let done=world.episodes[i].done
                        Image(systemName:JourneyLog.rewardSymbols[i]).font(.body.bold())
                            .foregroundColor(done ? J.night : .white.opacity(0.63)).frame(width:34,height:34)
                            .background(done ? J.sun:Color.white.opacity(0.16),in:Circle())
                            .accessibilityLabel((done ? "Collected ":"Find in ")+world.episodes[i].activity.title)
                    }
                }
            }
        }.padding(19).foregroundColor(.white)
        .background {
            ZStack {
                LinearGradient(colors:[J.night,Color(red:0.15,green:0.31,blue:0.5)],startPoint:.topLeading,endPoint:.bottomTrailing)
                Canvas { ctx,size in
                    for i in 1...32 {
                        let px=CGFloat(i*77%101)/101,py=CGFloat(i*47%97)/97
                        ctx.fill(Path(ellipseIn:CGRect(x:size.width*px,y:size.height*py,width:2,height:2)),with:.color(.white.opacity(0.25)))
                    }
                    for i in 0...2 {
                        let d=CGFloat(i)*13
                        var wave=Path()
                        wave.move(to:CGPoint(x:0,y:size.height-24+d))
                        wave.addCurve(to:CGPoint(x:size.width,y:size.height-45+d),
                            control1:CGPoint(x:size.width*0.5,y:size.height-58+d),
                            control2:CGPoint(x:size.width*0.66,y:size.height+13+d))
                        wave.addLine(to:CGPoint(x:size.width,y:size.height));wave.addLine(to:CGPoint(x:0,y:size.height));wave.closeSubpath()
                        ctx.fill(wave,with:.color(.mint.opacity(0.22)))
                    }
                }.accessibilityHidden(true)
            }
        }.clipShape(RoundedRectangle(cornerRadius:26))
    }
}
#endif
