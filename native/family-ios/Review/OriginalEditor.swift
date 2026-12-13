import SwiftUI

extension Color {
    static func studioHex(_ value:String)->Color {
        guard value.count==6,let hex=UInt32(value,radix:16) else { return DeskInk.blue }
        return Color(red:Double(hex>>16)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255)
    }
}

@MainActor struct OriginalLayout:View {
    @ObservedObject var desk:OriginalSession
    var body:some View {
        let stage=desk.scene
        return VStack(spacing:11) {
            ZStack {
                LinearGradient(colors:[.studioHex(stage.colors[0]),.studioHex(stage.colors[1])],
                               startPoint:.top,endPoint:.bottom)
                GeometryReader { area in
                    Canvas { context,size in
                        for n in 1...9 {
                            let x=size.width*CGFloat(n)/10,y=size.height*CGFloat(n)/10
                            var path=Path()
                            path.move(to:CGPoint(x:x,y:0));path.addLine(to:CGPoint(x:x,y:size.height))
                            path.move(to:CGPoint(x:0,y:y));path.addLine(to:CGPoint(x:size.width,y:y))
                            context.stroke(path,with:.color(.white.opacity(0.38)),lineWidth:n==5 ? 2:0.7)
                        }
                    }.accessibilityHidden(true)
                    ForEach(stage.actors) { actor in
                        StudioMoveObject(desk:desk,actor:actor,bounds:area.size)
                    }
                }
                if stage.actors.isEmpty {
                    VStack {
                        Image(systemName:"plus.circle.fill").font(.largeTitle)
                        Text("Place your first object").font(.title2.bold())
                        Text("Choose an icon in Design.")
                    }.padding(26).background(.white.opacity(0.93),in:RoundedRectangle(cornerRadius:20))
                }
            }.coordinateSpace(name:"SonaLayout").aspectRatio(1.34,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:23))
            Text("Drag to move objects. Faded objects start hidden.")
                .font(.callout).foregroundStyle(SonaPalette.muted)
            Button(desk.book ? "Preview illustration":"Play this turn") {desk.arranging=false}.controlSize(.large)
        }.onAppear { if desk.panel == .idea {desk.panel = .edit} }
    }
}

@MainActor private struct StudioMoveObject:View {
    @ObservedObject var desk:OriginalSession
    let actor:OriginalScene.Actor
    let bounds:CGSize
    @GestureState private var delta = CGSize.zero

    private var member:StudioOriginal.Actor {
        .init(id:actor.id,icon:actor.icon,x:Double(actor.x),y:Double(actor.y),size:Double(actor.size),
              visible:true,fx:actor.fx,art:desk.scene.shapes(for:actor.id))
    }
    private var layout:StudioScriptGeometry {StudioScriptGeometry(bounds:bounds)}
    private var active:Bool {desk.selected==actor.id}
    var body:some View {
        let diameter=layout.diameter(member)
        let point=layout.center(member)
        return StudioScriptBadge(actor:member).frame(width:diameter,height:diameter)
            .opacity(actor.hidden ? 0.48:1)
            .background(RoundedRectangle(cornerRadius:10).fill(.white.opacity(active ? 0.48:0.06)))
            .overlay(RoundedRectangle(cornerRadius:10).stroke(active ? .white:.clear,lineWidth:2))
            .overlay(alignment:.bottom) {
                if active {
                    Text(actor.id).font(.system(size:10,weight:.bold,design:.monospaced))
                        .padding(.horizontal,6).background(DeskInk.navy,in:Capsule()).foregroundStyle(.white).offset(y:5)
                }
            }
            .contentShape(Rectangle()).onTapGesture {desk.selected=actor.id;desk.panel = .edit}
            .gesture(DragGesture(minimumDistance:2,coordinateSpace:.named("SonaLayout"))
                .updating($delta) { value,state,_ in state=value.translation }
                .onEnded { value in
                    guard bounds.width>0,bounds.height>0 else {return}
                    var moved=actor
                    moved.x=Int(min(100,max(0,((point.x+value.translation.width)*100/bounds.width).rounded())))
                    moved.y=Int(min(100,max(0,((point.y+value.translation.height)*100/bounds.height).rounded())))
                    desk.selected=moved.id;desk.panel = .edit
                    desk.updateActor(moved)
                })
            .position(x:point.x+delta.width,y:point.y+delta.height).zIndex(active || delta != .zero ? 2:1)
            .accessibilityLabel("\(actor.icon), \(actor.id)")
            .accessibilityValue("Horizontal \(actor.x), vertical \(actor.y)")
            .accessibilityAction {desk.selected=actor.id;desk.panel = .edit}
    }
}

@MainActor struct OriginalEditor: View {
    @ObservedObject var desk:OriginalSession
    @State private var ruleSheet=false
    @State private var iconTray=false
    @State private var replacing=false
    @State private var artist:OriginalScene.Actor?
    @State private var error:String?
    private var stage:OriginalScene {desk.scene}
    private let swatches=[["CCEBFF","7ECFB8"],["112343","674986"],["226C89","79D8DC"],["FFBC83","E97979"],
                          ["FFE8A3","F0AD7C"],["E8C7FF","9060CE"],["91C9FD","2760AD"]]
    private var active:OriginalScene.Actor? {stage.actors.first(where:{$0.id==desk.selected})}
    private var inherited:Bool {desk.page.script=="="}
    private func field(_ key:WritableKeyPath<StudioManuscript,String>,_ id:String,max:Int)->Binding<String> {
        Binding(get:{desk.project.manuscript[keyPath:key]},set:{value in
            desk.modify(key:id) { $0.manuscript[keyPath:key]=String(value.prefix(max)) }
        })
    }
    private var line:Binding<String> {
        let slot=desk.index
        return Binding(get:{desk.project.manuscript.pages.indices.contains(slot) ? desk.project.manuscript.pages[slot].text : ""},set:{ value in
            guard slot==desk.index else {return}
            desk.modify(key:"line") { $0.manuscript.pages[slot].text=String(value.prefix(150)) }
        })
    }
    private var raw:Binding<String> {
        let slot=desk.index
        return Binding(get:{desk.project.manuscript.pages.indices.contains(slot) ? desk.project.manuscript.pages[slot].script:""},set:{value in
            guard slot==desk.index else {return}
            desk.modify(key:"program") { $0.manuscript.pages[slot].script=String(value.prefix(3200)) }
        })
    }

    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            if desk.panel == .code { sourcePanel }
            else {
                textPanel
                if inherited { repeatNote }
                palette
                actorBar
                if let active { actorControls(active) }
                if !desk.book {rules}
                if !desk.book && desk.number>0 && !inherited {
                    DeskAction(title:"Use previous turn’s rules",icon:"link") {raw.wrappedValue="="}
                }
            }
            Divider().overlay(.white.opacity(0.25))
            DeskAction(title:"Revise with an AI request",icon:"sparkles") {desk.revision=true;desk.panel = .idea}
        }.padding(.horizontal,2).padding(.bottom,14).frame(maxWidth:.infinity,alignment:.leading)
        .sheet(isPresented:$iconTray) {
            OriginalIconTray { icon in
                if replacing, var actor=active {actor.icon=icon;desk.updateActor(actor)}
                else {
                    var fresh:String?
                    desk.updateScene {fresh=$0.add(icon:icon)}
                    if let fresh {desk.selected=fresh}
                }
                desk.arranging=true
            }
        }
        .sheet(isPresented:$ruleSheet) {OriginalRuleBuilder(desk:desk)}
        .sheet(item:$artist) { actor in
            OriginalDrawing(actor:actor,scene:desk.scene) { layers in
                desk.updateScene { $0.replaceArt(actor.id,with:layers) }
                desk.arranging=true
            }
        }
    }

    @ViewBuilder private var textPanel:some View {
        Text("Project title").font(.headline)
        DeskText(label:"Give it a title",value:field(\.title,"title",max:52))
        HStack {
            Text((desk.book ? "Page " : "Turn ")+String(desk.number+1)).font(.headline)
            if desk.book && desk.number>1 {Text(desk.alternate ? "Second path":"First path").font(.caption)}
            Spacer()
            Text("Use “\(desk.cue)”").font(.headline).foregroundStyle(SonaPalette.yellow)
        }
        DeskText(label:"Write the line for this scene",value:line)
        if desk.book && desk.number==1 {
            Text("What happens next?").font(.headline)
            DeskText(label:"First path",value:field(\.left,"left",max:36))
            DeskText(label:"Second path",value:field(\.right,"right",max:36))
        }
    }
    private var repeatNote:some View {
        Button {
            raw.wrappedValue=desk.project.resolved(desk.index)
        } label: {
            Label("Uses the previous board. Click to make an independent copy.",systemImage:"link")
                .font(.callout).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                .foregroundStyle(SonaPalette.yellow)
        }.buttonStyle(.plain)
    }
    private var palette:some View {
        VStack(alignment:.leading,spacing:8) {
            Text("Sky and ground").font(.headline)
            HStack(spacing:8) {
                ForEach(swatches.indices,id:\.self) { i in
                    let swatch=swatches[i]
                    Button {desk.updateScene { $0.palette(swatch[0],swatch[1]) }} label: {
                        Circle().fill(LinearGradient(colors:swatch.map(Color.studioHex),startPoint:.top,endPoint:.bottom))
                            .overlay(Circle().stroke(.white,lineWidth:stage.colors==swatch ? 3:0))
                            .frame(width:35,height:35)
                    }.buttonStyle(SonaPressStyle()).accessibilityLabel(["Meadow","Night","Lagoon","Sunset","Dunes","Lilac","Sea"][i])
                }
            }
        }
    }
    @ViewBuilder private var actorBar:some View {
        HStack {
            Text("Objects").font(.headline)
            Spacer()
            Button { replacing=false;iconTray=true } label:{ Label("Add",systemImage:"plus") }
                .disabled(stage.actors.count>=12).colorScheme(.dark)
        }
        if !stage.actors.isEmpty {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:6),spacing:6) {
                ForEach(stage.actors) { actor in
                    Button {
                        desk.selected=actor.id;desk.arranging=true
                    } label: {
                        Text(actor.icon).font(.system(size:25)).frame(maxWidth:.infinity,minHeight:39)
                            .background(desk.selected==actor.id ? SonaPalette.yellow:.white.opacity(0.15),in:RoundedRectangle(cornerRadius:11))
                    }.buttonStyle(SonaPressStyle()).help(actor.id).accessibilityLabel("Select \(actor.icon) \(actor.id)")
                }
            }
        } else { Text("Add objects, then drag them on the stage.").font(.callout) }
    }
    private func actorControls(_ actor:OriginalScene.Actor)->some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(actor.id).font(.system(.body,design:.monospaced).bold())
                Spacer()
                Button("Draw"){artist=actor}
                Button(stage.shapes(for:actor.id).isEmpty ? "Change icon":"Fallback icon"){replacing=true; iconTray=true}
                Button {desk.updateScene { $0.remove(actor) };desk.selected=""} label:{Image(systemName:"trash")}
                    .accessibilityLabel("Remove object")
            }
            HStack {
                axis(actor,"X",\.x);axis(actor,"Y",\.y);axis(actor,"Size",\.size)
            }
            Picker("Motion",selection:Binding(get:{actor.fx},set:{fx in
                var a=actor; a.fx=fx;desk.updateActor(a)
            })) {
                ForEach(["still","bob","pulse","drift","spin"],id:\.self) {Text($0.capitalized).tag($0)}
            }
            if !desk.book {
                Toggle("Start hidden",isOn:Binding(get:{actor.hidden},set:{v in
                    var a=actor;a.hidden=v;desk.updateActor(a)
                }))
            }
        }.padding(10).colorScheme(.dark).background(.white.opacity(0.08),in:RoundedRectangle(cornerRadius:13))
    }
    private func axis(_ actor:OriginalScene.Actor,_ name:String,_ key:WritableKeyPath<OriginalScene.Actor,Int>)->some View {
        let bound=Binding<Int>(get:{actor[keyPath:key]},set:{n in
            var a=actor;a[keyPath:key]=n;desk.updateActor(a,key:actor.id+name)
        })
        return Stepper("\(name) \(actor[keyPath:key])",value:bound,in:name=="Size" ? 6...40:0...100).controlSize(.small)
    }
    @ViewBuilder private var rules:some View {
        HStack {
            Text("Game rules").font(.headline)
            Spacer()
            Button {ruleSheet=true} label:{Label("Add rule",systemImage:"plus")}
                .colorScheme(.dark).disabled(stage.actors.count<2 || stage.rules.count>=32)
        }
        DeskText(label:"What should the player do?",value:Binding(get:{stage.hint},set:{s in
            desk.updateScene(key:"hint") {$0.setHint(String(s.prefix(90)))}
        }))
        if stage.rules.isEmpty {
            Text("Place two objects. Add a hint and a rule that can win.").font(.callout)
        }
        ForEach(stage.rules) { item in
            HStack(alignment:.top) {
                Button {desk.panel = .code} label: {
                    Text(verbatim:item.source).multilineTextAlignment(.leading)
                        .font(.system(size:12,design:.monospaced)).fixedSize(horizontal:false,vertical:true)
                        .frame(maxWidth:.infinity,alignment:.leading)
                }.buttonStyle(.plain).help("Edit this rule in Code")
                Button {desk.updateScene{$0.removeRule(at:item.id)}} label:{Image(systemName:"minus.circle")}
                    .buttonStyle(.plain).accessibilityLabel("Remove rule \(item.id)")
            }.padding(9).background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:10))
        }
    }
    @ViewBuilder private var sourcePanel:some View {
        HStack {
            Text(desk.book ? "Illustration source" : "Game source").font(.title3.bold())
            Spacer()
            Button("Reference"){desk.help=true}.colorScheme(.dark)
        }
        Text("Changing this scene immediately updates the preview. Save checks every turn and both book paths.")
            .font(.callout).fixedSize(horizontal:false,vertical:true)
        if inherited {repeatNote}
        TextEditor(text:raw)
            .font(.system(size:13,design:.monospaced)).foregroundStyle(DeskInk.navy)
            .scrollContentBackground(.hidden).padding(8).frame(minHeight:305)
            .background(.white,in:RoundedRectangle(cornerRadius:13))
            .accessibilityLabel("Edit scene source")
        Text(error ?? "Scene checks passed").font(.headline)
            .foregroundStyle(error == nil ? SonaPalette.mint:SonaPalette.yellow)
            .task(id:desk.previewID) {
                try? await Task.sleep(nanoseconds:190_000_000)
                guard !Task.isCancelled else {return}
                error=StudioOriginal.scriptError(desk.project.resolved(desk.index),book:desk.book)
            }
        Text("\(desk.page.script.utf16.count) of 3,200 characters").font(.caption)
        DeskAction(title:"Check whole project",icon:"checkmark.seal",warm:true) {
            if let issue=desk.report(){desk.note=issue}
            else {desk.arranging=false;desk.complete=true}
        }
        if desk.complete {Text("Project checks passed. Review the words and play each scene.").font(.callout)}
    }
}

struct DeskText:View {
    let label:String
    @Binding var value:String
    var body:some View {
        TextField(label,text:$value,axis:.vertical).lineLimit(1...5).textFieldStyle(.plain)
            .font(.system(size:15,weight:.medium,design:.rounded))
            .foregroundStyle(DeskInk.navy).padding(10).background(.white,in:RoundedRectangle(cornerRadius:11))
            .accessibilityLabel(label)
    }
}

private struct OriginalIconTray:View {
    let choose:(String)->Void
    @Environment(\.dismiss) private var dismiss
    let icons = "🐝 🦊 🐸 🐇 🐳 🦋 🐞 🐢 🐱 🦄 🐬 🦕 🐙 🐼 🐧 🐥 🐿️ 🐲 🐶 🐟 🐚 🦉 🦁 🐯 🐴 🐠 🐘 🐾 🦀 🐦 🌻 🌱 🌳 🌸 🍄 🍂 🍎 🍓 🥕 🍐 🥚 🍯 🥣 🧁 🍰 🥛 🧊 🍕 🍉 🍦 🌈 🌧️ ☁️ 💧 🌞 ☀️ 🌙 ⭐ 🌟 ✨ ⚡ ❄️ 🔥 🌍 🌊 🌋 🫧 🌵 🪐 🏝️ 💎 🔑 🧩 🎈 🎁 🧸 🎨 🥁 🎵 ⚽ 🏆 🔔 🔋 💡 ⚙️ 🧲 🔍 🧭 🎸 🎹 🚀 🛸 🚂 🚗 🚜 ⛵ 🏰 🏠 ✈️ 🏁 🛹 🎯 🧺 🚲 🤖 🔴 🔵 🟠 🟢 🟡 🟣".split(separator:" ").map(String.init)
    var body:some View {
        VStack {
            HStack {
                Text("Choose an object").font(.title.bold())
                Spacer()
                Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
            }.padding(.bottom,8)
            ScrollView {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:8),spacing:8) {
                    ForEach(icons,id:\.self) { icon in
                        Button {choose(icon);dismiss()} label: {
                            Text(icon).font(.system(size:31)).frame(width:52,height:52)
                                .background(.white,in:RoundedRectangle(cornerRadius:12))
                        }.buttonStyle(SonaPressStyle())
                    }
                }
            }
        }.padding(22).frame(width:552,height:478).background(SonaPalette.paper).foregroundStyle(DeskInk.navy)
    }
}

@MainActor private struct OriginalRuleBuilder:View {
    @ObservedObject var desk:OriginalSession
    @Environment(\.dismiss) private var dismiss
    @State private var event="tap"
    @State private var selected=""
    @State private var target=""
    @State private var direction="up"
    @State private var effect="pulse"
    @State private var gate=false
    @State private var amount=1
    @State private var outcome=""
    @State private var win=true
    @State private var point=false
    private var actors:[OriginalScene.Actor] {desk.scene.actors}
    private var who:String {actors.contains(where:{$0.id==selected}) ? selected:actors.first?.id ?? ""}
    private var others:[OriginalScene.Actor]{actors.filter{$0.id != who}}
    private var onto:String {others.contains(where:{$0.id==target}) ? target:others.first?.id ?? ""}
    private var source:String {
        var trigger="on "+event+" "+who
        if event=="drop" {trigger+=" "+onto}
        if event=="swipe" {trigger+=" "+direction}
        if gate {trigger+=" if score >= "+String(amount)}
        var actions=[String]()
        if effect=="hide" {actions.append("hide "+who)}
        if effect=="pulse" {actions.append("fx "+who+" pulse")}
        if effect=="spin" {actions.append("fx "+who+" spin")}
        if effect=="swap" {actions.append("swap "+who+" "+onto)}
        if point {actions.append("score 1")}
        let reply=outcome.trimmingCharacters(in:.whitespacesAndNewlines)
        if !reply.isEmpty {actions.append("say "+reply)}
        if win {actions.append("win")}
        return trigger+" -> "+actions.joined(separator:"; ")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            Text("What happens when…").font(.title.bold())
            Picker("Gesture",selection:$event) {
                Text("Tap").tag("tap"); Text("Drag onto").tag("drop"); Text("Swipe").tag("swipe")
            }.pickerStyle(.segmented)
            HStack {
                Picker("Object",selection:Binding(get:{who},set:{selected=$0})) {
                    ForEach(actors) {actor in Text(actor.icon+"  "+actor.id).tag(actor.id)}
                }
                if event=="swipe" {
                    Picker("Direction",selection:$direction) {
                        ForEach(["up","down","left","right"],id:\.self) {Text($0.capitalized).tag($0)}
                    }
                }
            }
            if event=="drop" || effect=="swap" {
                Picker("Target",selection:Binding(get:{onto},set:{target=$0})) {
                    ForEach(others) {actor in Text(actor.icon+"  "+actor.id).tag(actor.id)}
                }
            }
            HStack {
                Toggle("Require points",isOn:$gate)
                if gate {Stepper("At least \(amount)",value:$amount,in:1...12)}
            }
            Divider()
            Picker("Reaction",selection:$effect) {
                Text("Pulse").tag("pulse");Text("Spin").tag("spin");Text("Hide").tag("hide")
                Text("Swap places").tag("swap");Text("No motion").tag("none")
            }
            HStack {Toggle("Add a point",isOn:$point);Toggle("Win the turn",isOn:$win)}
            TextField("Optional message",text:$outcome)
            Text(verbatim:source).font(.system(size:13,design:.monospaced))
                .frame(maxWidth:.infinity,alignment:.leading).padding(13).background(.white,in:RoundedRectangle(cornerRadius:10))
            Text("Rules run from the top. Put a more specific rule first in Code when two use the same gesture.")
                .font(.callout).foregroundStyle(SonaPalette.muted)
            HStack {
                Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add rule") {
                    let command=source
                    desk.updateScene {$0.addRule(command)}
                    dismiss()
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(source.hasSuffix("-> ") || who.isEmpty || ((event=="drop" || effect=="swap") && onto.isEmpty) ||
                              outcome.utf16.count>90 || outcome.contains(";") || outcome.contains("->"))
            }
        }.controlSize(.large).padding(24).frame(width:475).background(SonaPalette.paper).foregroundStyle(DeskInk.navy)
        .onAppear {selected=desk.selected}
    }
}
