import SwiftUI

/// Local layer editor. The displayed badge is the same primitive used by
/// the player. Only coordinates and colors are stored in the manuscript.
@MainActor struct OriginalDrawing:View {
    typealias Layer=StudioOriginal.Shape
    let actor:OriginalScene.Actor
    let scene:OriginalScene
    let save:([Layer])->Void
    @Environment(\.dismiss) private var dismiss
    @State private var shapes:[Layer]
    @State private var tool="oval"
    @State private var tint="FFBC3C"
    @State private var selected:Int?
    @State private var vertices:[Double]=[]
    @GestureState private var drag:DragGesture.Value?
    @State private var earlier=[[Layer]]()
    @State private var fault=""
    private let side:CGFloat=330
    private let swatches=["1B2845","FFFFFF","FFBC3C","FF853D","FF546C","B83F6B","DA75D1","754AC7","5345A1",
                          "076B85","28AECB","7FECEF","337A55","5BCE86","B0E879","774727","B9794F","FFDAA4"]

    init(actor:OriginalScene.Actor,scene:OriginalScene,save:@escaping([Layer])->Void) {
        self.actor=actor;self.scene=scene;self.save=save
        _shapes=State(initialValue:scene.shapes(for:actor.id))
    }
    private var drawn:[Layer] {
        guard let drag,let candidate=draggedShape(drag),shapes.count<24 else {return shapes}
        return shapes+[candidate]
    }
    private var preview:StudioOriginal.Actor {
        StudioOriginal.Actor(id:actor.id,icon:actor.icon,x:50,y:50,size:18,visible:true,fx:"still",art:drawn)
    }
    private func coordinate(_ value:CGFloat)->Double {min(100,max(0,Double(value*100/side).rounded()))}
    private func draggedShape(_ input:DragGesture.Value)->Layer? {
        guard tool != "poly" else {return nil}
        let x=coordinate(input.startLocation.x),y=coordinate(input.startLocation.y)
        let w=coordinate(input.location.x),h=coordinate(input.location.y)
        let dx=abs(x-w),dy=abs(y-h)
        guard dx>=2,dy>=2 else {return nil}
        let rect=[min(x,w),min(y,h),dx,dy]
        let oval=[floor((x+w)/2),floor((y+h)/2),floor(dx/2),floor(dy/2)]
        return Layer(kind:tool,color:tint,points:tool=="rect" ? rect:oval)
    }
    private func edit(_ layers:[Layer],selected index:Int?) {
        guard layers.count<=24 else {fault="Use up to 24 layers per object.";return}
        earlier=Array(earlier.suffix(39))+[shapes]
        shapes=layers;selected=index;fault=""
    }
    private func append(_ layer:Layer) {
        edit(shapes+[layer],selected:shapes.count)
    }
    private func done() {
        var candidate=scene
        candidate.replaceArt(actor.id,with:shapes)
        guard candidate.source.utf16.count<=3200 else {fault="This scene is too large. Remove a few layers.";return}
        let lines=candidate.source.components(separatedBy:"\n")
        guard lines.count<=80,lines.filter({$0.trimmingCharacters(in:.whitespaces).hasPrefix("draw ")}).count<=48 else {
            fault="A scene allows 48 drawing layers and 80 lines.";return
        }
        let artwork=lines.filter {$0.hasPrefix("draw "+actor.id+" ")}.joined(separator:"\n")
        let example="scene 444444 FFFFFF\nput \(actor.id) \(actor.icon) 50 50 20\n"+artwork
        if let problem=StudioOriginal.scriptError(example,book:true) {fault=problem;return}
        save(shapes);dismiss()
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:13) {
                Text("Draw an object").font(.system(size:24,weight:.heavy,design:.rounded))
                Text(actor.id).font(.system(size:13,design:.monospaced)).foregroundStyle(DeskInk.sea)
                Spacer()
                Button("Undo") {
                    if let prior=earlier.popLast(){shapes=prior;selected=nil;fault="";vertices=[]}
                }.disabled(earlier.isEmpty)
                Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("Use drawing",action:done).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(!vertices.isEmpty)
            }
            HStack(alignment:.top,spacing:20) {
                VStack(alignment:.leading,spacing:10) {
                    Picker("Shape",selection:$tool) {
                        Text("Oval").tag("oval");Text("Rectangle").tag("rect");Text("Polygon").tag("poly")
                    }.pickerStyle(.segmented).labelsHidden()
                    canvas
                    if tool=="poly" {
                        HStack {
                            Text("\(vertices.count/2) points")
                            Spacer()
                            Button("Back"){vertices.removeLast(2)}.disabled(vertices.isEmpty)
                            Button("Close shape") {
                                append(Layer(kind:"poly",color:tint,points:vertices));vertices=[]
                            }.disabled(vertices.count<6 || shapes.count==24)
                        }
                    } else {
                        Text("Drag to draw. Each new shape sits on top.")
                    }
                }.frame(width:side)
                VStack(alignment:.leading,spacing:10) {
                    HStack {
                        Text("Ink").font(.headline)
                        Circle().fill(Color.studioHex(tint)).frame(width:20,height:20)
                        Spacer()
                        Button("Recolor") {
                            guard let i=selected,shapes.indices.contains(i) else {return}
                            var next=shapes
                            next[i]=Layer(kind:shapes[i].kind,color:tint,points:shapes[i].points)
                            edit(next,selected:i)
                        }.disabled(selected==nil)
                    }
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:6),spacing:7) {
                        ForEach(swatches,id:\.self) { hex in
                            Button {tint=hex} label:{
                                Circle().fill(Color.studioHex(hex)).frame(width:25,height:25)
                                    .overlay(Circle().strokeBorder(DeskInk.navy.opacity(tint==hex ? 0.9:0.12),lineWidth:tint==hex ? 3:1))
                            }.buttonStyle(.plain).accessibilityLabel("Ink color "+hex)
                        }
                    }
                    HStack {
                        Text("Layers").font(.headline)
                        Spacer()
                        Text("\(shapes.count) / 24").font(.caption.monospacedDigit())
                    }
                    layers
                    layerTools
                }.frame(width:232)
            }
            Text(fault.isEmpty ? (tool=="poly" ? "Click three to eight points, then close the shape." : "The drawing replaces the emoji. Remove all layers to restore the icon.") : fault)
                .font(.callout).foregroundStyle(fault.isEmpty ? DeskInk.blue:.red)
        }.padding(22).frame(width:632,height:562).background(SonaPalette.paper)
        .foregroundStyle(DeskInk.navy).tint(DeskInk.sea)
        .onChange(of:tool) {vertices=[];fault=""}
    }
    private var canvas:some View {
        ZStack {
            Canvas { context,size in
                for x in 0..<10 {
                    for y in 0..<10 where (x+y)%2==0 {
                        let r=CGRect(x:CGFloat(x)*size.width/10,y:CGFloat(y)*size.height/10,width:size.width/10,height:size.height/10)
                        context.fill(Path(r),with:.color(DeskInk.mist.opacity(0.5)))
                    }
                }
            }.background(.white)
            if !drawn.isEmpty {StudioScriptBadge(actor:preview)}
            if !vertices.isEmpty {
                Canvas { context,size in
                    var path=Path()
                    for i in stride(from:0,to:vertices.count,by:2) {
                        let p=CGPoint(x:CGFloat(vertices[i])*size.width/100,y:CGFloat(vertices[i+1])*size.height/100)
                        if i==0 {path.move(to:p)} else {path.addLine(to:p)}
                        context.fill(Path(ellipseIn:CGRect(x:p.x-4,y:p.y-4,width:8,height:8)),with:.color(DeskInk.navy))
                    }
                    context.stroke(path,with:.color(.studioHex(tint)),lineWidth:3)
                }
            }
        }.frame(width:side,height:side).clipShape(RoundedRectangle(cornerRadius:12))
        .contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0)
            .updating($drag) {value,point,_ in point=value}
            .onEnded { value in
                if tool=="poly" {
                    if vertices.count<16 {vertices += [coordinate(value.location.x),coordinate(value.location.y)]}
                } else if let shape=draggedShape(value) {append(shape)}
            })
        .accessibilityLabel("Shape canvas. You can also edit every point in Code.")
    }
    private var layers:some View {
        ScrollView {
            VStack(spacing:4) {
                if shapes.isEmpty {Text("Start with a shape.").foregroundStyle(DeskInk.sea).padding(12)}
                ForEach(shapes.indices.reversed(),id:\.self) { i in
                    Button {selected=i} label: {
                        HStack {
                            Circle().fill(Color.studioHex(shapes[i].color)).frame(width:17,height:17)
                            Text("\(i+1) • "+shapes[i].kind.capitalized).font(.callout.bold())
                            Spacer()
                            if selected==i {Image(systemName:"checkmark")}
                        }.padding(8).background(selected==i ? DeskInk.mist:.white,in:RoundedRectangle(cornerRadius:8))
                    }.buttonStyle(.plain)
                }
            }
        }.frame(height:173)
    }
    private var layerTools:some View {
        HStack {
            Button { move(1) } label: {Image(systemName:"chevron.up")}
                .disabled(selected==nil || selected==shapes.count-1).accessibilityLabel("Bring layer forward")
            Button { move(-1) } label: {Image(systemName:"chevron.down")}
                .disabled(selected==nil || selected==0).accessibilityLabel("Send layer back")
            Spacer()
            Button("Delete layer") {
                guard let i=selected,shapes.indices.contains(i) else {return}
                var next=shapes;next.remove(at:i);edit(next,selected:nil)
            }.disabled(selected==nil)
        }
    }
    private func move(_ by:Int) {
        guard let i=selected,shapes.indices.contains(i),shapes.indices.contains(i+by) else {return}
        var next=shapes;next.swapAt(i,i+by);edit(next,selected:i+by)
    }
}
