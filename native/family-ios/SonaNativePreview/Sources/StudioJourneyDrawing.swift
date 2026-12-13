#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI

/// Local adult workshop. Work is disposable until the finished cutout is
/// confirmed. The owner receives a single freshly rendered transparent PNG.
@MainActor struct StudioJourneyDrawing:View {
    private typealias Paint = JourneyPaint
    let onSave:(Data)throws->Void
    @Environment(\.dismiss) private var dismiss
    @State private var history:JourneyInkHistory
    @State private var tool=JourneyPaintTool.pen
    @State private var color:UInt32=0x1E2C49
    @State private var size:CGFloat=13
    @State private var mirror=false
    @State private var grid=false
    @State private var guide=JourneyArtGuide.none
    @State private var checkDiscard=false
    @State private var fileBusy=false
    @State private var scan:JourneyScan?
    @State private var png:Data?
    @State private var error:String?
    @State private var guideMenu=false

    init(initial:Data?,onSave:@escaping (Data)throws->Void) {
        _history=State(initialValue:JourneyInkHistory(initial:initial))
        self.onSave=onSave
    }

    private let swatches:[(String,UInt32)]=[
        ("Midnight",0x1E2C49),("Berry",0xE7436C),("Orange",0xF77C38),
        ("Honey",0xFFD04D),("Leaf",0x92CE49),("Mint",0x21BCAC),
        ("Sky",0x45BDF4),("Blue",0x4466E0),("Grape",0xA16DE5),
        ("Pink",0xFFA7C9),("Cocoa",0x98634C),("Snow",0xFFFFFF)
    ]
    var body:some View {
        VStack(spacing:0) {
            if let png {
                JourneyStickerRehearsal(png:png,back:{self.png=nil},use:{
                    do {try onSave(png);dismiss()}
                    catch {self.error="Sona couldn’t save this picture. Your work is still here. Check storage and try again."}
                })
            } else {
                header
                Divider()
                GeometryReader { proxy in
                    let wide=proxy.size.width>=680
                    ScrollView {
                        Group {
                            if wide {
                                HStack(alignment:.top,spacing:20) {
                                    pad
                                    tools.frame(width:294)
                                }
                            } else {
                                VStack(spacing:10) {
                                    pad
                                    tools
                                }.frame(maxWidth:470)
                            }
                        }.padding(.horizontal,16).padding(.vertical,12)
                        .frame(maxWidth:940).frame(maxWidth:.infinity)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .font(.system(.body,design:.rounded))
        .foregroundColor(Paint.ink)
        .tint(Paint.teal)
        .preferredColorScheme(.light)
        .background(Paint.paper.ignoresSafeArea())
        .interactiveDismissDisabled(history.canUndo || fileBusy)
        .confirmationDialog("Leave without saving?",isPresented:$checkDiscard,titleVisibility:.visible) {
            Button("Discard changes",role:.destructive){dismiss()}
            Button("Keep drawing",role:.cancel){}
        }
        .alert("Try again",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){
            Button("OK",role:.cancel){error=nil}
        } message:{Text(error ?? "")}
        .sheet(item:$scan){ entry in
            JourneyPaperCrop(entry.image) { drawing in
                history.push(drawing)
                guide = .none
                tool = .pen
                grid=true
            }
        }
        .sheet(isPresented:$guideMenu){
            JourneyShapeSelector(guide:$guide) { selected in
                history.push(selected.inked(history.page))
                guide = .none
                tool = .fill
                color=0x21BCAC
            }
        }
        #if os(macOS)
        .frame(minWidth:705,idealWidth:845,minHeight:580,idealHeight:665)
        #endif
    }

    private var header:some View {
        HStack(spacing:10) {
            Button {
                if history.canUndo { checkDiscard=true } else { dismiss() }
            } label: {
                Image(systemName:"xmark").font(.headline)
                    .frame(width:44,height:44).background(.white,in:Circle())
            }.accessibilityLabel("Cancel drawing")
            Text("Draw a buddy").lineLimit(1).minimumScaleFactor(0.72)
                .font(.system(.title2,design:.rounded).weight(.heavy))
            Spacer(minLength:0)
            if fileBusy {
                ProgressView().frame(width:82,height:44).accessibilityLabel("Opening drawing")
            }else{
                Button {
                    guard let result=JourneyInk.export(history.page) else {
                        error="Draw something first, choose a starter shape or import a drawing."
                        return
                    }
                    png=result
                } label:{
                    HStack(spacing:6) {
                        Text("Try it").font(.system(.headline,design:.rounded).bold())
                        Image(systemName:"arrow.right").font(.subheadline.bold())
                    }.padding(.horizontal,17).frame(minHeight:44)
                    .background(Paint.sun,in:Capsule())
                }.accessibilityIdentifier("journey-try-character")
            }
        }.padding(.horizontal,16).padding(.vertical,9)
    }

    private var pad:some View {
        VStack(spacing:9) {
            HStack(spacing:5){
                glyph("Undo","arrow.uturn.backward",allowed:history.canUndo) {history.undo()}
                glyph("Redo","arrow.uturn.forward",allowed:history.canRedo) {history.redo()}
                Spacer(minLength:2)
                glyph("Check transparency","square.grid.3x3.fill",active:grid){grid.toggle()}
                glyph("Guides and starters","square.on.circle",active:guide != .none){guideMenu=true}
                glyph("Clear drawing","trash") {history.push(JourneyInkHistory.clear())}
            }
            JourneySketchPad(history:$history,tool:tool,width:size,rgb:color,mirror:mirror,grid:grid,guide:guide)
                .shadow(color:Paint.ink.opacity(0.05),radius:6,y:4)
            if guide != .none {
                Button("Hide tracing guide"){guide = .none}.font(.subheadline.bold()).foregroundColor(Paint.teal)
                    .frame(minHeight:44)
            }
        }
    }

    private func glyph(_ label:String,_ symbol:String,active:Bool=false,allowed:Bool=true,
                       action:@escaping ()->Void) -> some View {
        Button(action:action){
            Image(systemName:symbol).font(.system(size:17,weight:.bold))
                .frame(width:44,height:44)
                .foregroundColor(active ? Color.white:Paint.ink)
                .background(active ? Paint.teal:Color.white,in:RoundedRectangle(cornerRadius:13))
        }
        .disabled(!allowed).opacity(allowed ? 1:0.36)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected:[])
    }

    private var tools:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:4) {
                ForEach(JourneyPaintTool.allCases,id:\.self) { mode in
                    let active=tool==mode
                    Button {tool=mode} label:{
                        HStack(spacing:6){
                            Image(systemName:mode.icon)
                            Text(mode.rawValue).lineLimit(1).minimumScaleFactor(0.75)
                        }.frame(maxWidth:.infinity,minHeight:44)
                        .foregroundColor(active ? .white:Paint.ink)
                        .background(active ? Paint.ink:Color.clear,in:RoundedRectangle(cornerRadius:12))
                    }.accessibilityAddTraits(active ? .isSelected:[])
                }
            }.font(.system(.subheadline,design:.rounded).bold())
            .padding(4).background(Color.white,in:RoundedRectangle(cornerRadius:16))
            HStack(spacing:12) {
                if tool == .fill {
                    Label("Tap inside a closed outline.",systemImage:"drop.fill")
                        .font(.subheadline).frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                }else{
                    Circle().fill(tool == .erase ? Color.white : Color(cgColor:JourneyInk.color(color)))
                        .frame(width:max(4,size*0.6),height:max(4,size*0.6))
                        .overlay(Circle().stroke(Paint.ink.opacity(0.18)))
                        .frame(width:32,height:44).accessibilityHidden(true)
                    Slider(value:$size,in:3...52,step:1).accessibilityLabel("Brush width")
                    glyph("Mirror strokes","arrow.left.and.right",active:mirror) {mirror.toggle()}
                }
            }
            VStack(spacing:2){
                swatchLine(0)
                swatchLine(6)
            }
            Button {guideMenu=true} label:{ Paint.buttonLabel("Guides and starters","square.on.circle") }
            Divider()
            Text("From a paper drawing").font(.system(.headline,design:.rounded).weight(.heavy))
            Text("Pick a picture of just the drawing. Crop it and remove the paper here.")
                .font(.subheadline).foregroundColor(Paint.muted).fixedSize(horizontal:false,vertical:true)
            JourneyPaperImport(process:{ image in
                guard let image else {
                    error="Choose one PNG, JPEG or HEIC picture under 16 MB."
                    return
                }
                scan=JourneyScan(image:image)
            },busy:$fileBusy).disabled(fileBusy)
            Label("The artwork stays on this device.",systemImage:"lock.fill")
                .font(.footnote).foregroundColor(Paint.teal)
                .fixedSize(horizontal:false,vertical:true)
        }.padding(.vertical,2)
    }

    private func swatchLine(_ n:Int)->some View {
        HStack(spacing:0) {
            ForEach(n..<(n+6),id:\.self){i in
                let (label,shade)=swatches[i]
                let active=color==shade && tool != .erase
                Button {
                    color=shade
                    if tool == .erase {tool = .pen}
                } label:{
                    Circle().fill(Color(cgColor:JourneyInk.color(shade)))
                        .overlay(Circle().stroke(Paint.ink.opacity(0.12),lineWidth:1))
                        .frame(width:32,height:32)
                        .overlay(Circle().stroke(active ? Paint.ink:Color.clear,lineWidth:2.5).padding(-4))
                        .frame(maxWidth:.infinity,minHeight:45)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(label)
                .accessibilityAddTraits(active ? .isSelected:[])
            }
        }
    }
}

@MainActor private struct JourneyShapeSelector:View {
    @Binding var guide:JourneyArtGuide
    let add:(JourneyArtGuide)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected=JourneyArtGuide.cat
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack {
                Text("Choose a starter").font(.system(.title2,design:.rounded).weight(.heavy))
                Spacer()
                Button("Close"){dismiss()}.frame(minHeight:44)
            }
            Text("Trace a dotted guide or add an outline and paint it. Tracing guides stay off the finished drawing.")
                .fixedSize(horizontal:false,vertical:true)
            HStack(spacing:12) {
                ForEach(JourneyArtGuide.allCases.filter{$0 != .none},id:\.self){item in
                    Button { selected=item } label:{
                        VStack(spacing:6){
                            Canvas { c,size in
                                c.scaleBy(x:size.width/512,y:size.height/512)
                                c.stroke(Path(item.path),with:.color(JourneyPaint.ink),style:StrokeStyle(lineWidth:16,lineCap:.round,lineJoin:.round))
                            }.aspectRatio(1,contentMode:.fit)
                            Text(item.rawValue).font(.subheadline.bold()).lineLimit(1)
                        }.padding(8)
                        .background(selected==item ? JourneyPaint.pale:.white,in:RoundedRectangle(cornerRadius:18))
                        .overlay(RoundedRectangle(cornerRadius:18).stroke(selected==item ? JourneyPaint.teal:.clear,lineWidth:2))
                    }.accessibilityAddTraits(selected==item ? .isSelected:[])
                }
            }
            Button {guide=selected;dismiss()} label:{JourneyPaint.buttonLabel("Trace a guide","pencil")}
            Button {add(selected);dismiss()} label:{JourneyPaint.buttonLabel("Add outline to canvas","plus.circle.fill",filled:true)}
        }.padding(19).buttonStyle(.plain).foregroundColor(JourneyPaint.ink)
        .background(JourneyPaint.paper.ignoresSafeArea())
        #if os(macOS)
        .frame(width:470)
        #endif
    }
}

@MainActor struct JourneyStickerRehearsal:View {
    let png:Data
    let back:()->Void
    let use:()->Void
    @State private var pose="idle"
    private let motions=["idle","jump","cheer","fly","sleep"]
    var body:some View {
        ScrollView {
            VStack(spacing:18){
                Text("Meet your buddy").font(.system(.largeTitle,design:.rounded).weight(.heavy))
                ZStack {
                    hills
                    StudioJourneyAvatar(png:png,pose:pose)
                        .padding(24).accessibilityIdentifier("journey-preview-character")
                }.aspectRatio(1.13,contentMode:.fit)
                .clipShape(RoundedRectangle(cornerRadius:28,style:.continuous))
                HStack(spacing:4){
                    ForEach(motions,id:\.self){ value in
                        Button {pose=value} label:{
                            Text(value.capitalized).font(.system(.subheadline,design:.rounded).bold())
                                .lineLimit(1).minimumScaleFactor(0.75)
                                .frame(maxWidth:.infinity,minHeight:44)
                                .foregroundColor(pose==value ? Color.white:JourneyPaint.ink)
                                .background(pose==value ? JourneyPaint.teal:Color.white,in:RoundedRectangle(cornerRadius:13))
                        }.accessibilityAddTraits(pose==value ? .isSelected:[])
                    }
                }
                Text("Check the edges and remove any private details before saving. Only this cutout will join the adventure.")
                    .font(.subheadline).multilineTextAlignment(.center).foregroundColor(JourneyPaint.muted)
                Button(action:use){JourneyPaint.buttonLabel("Use my character","checkmark.circle.fill",filled:true)}
                    .accessibilityIdentifier("journey-use-character")
                Button("Keep drawing",action:back).font(.headline).foregroundColor(JourneyPaint.teal).frame(minHeight:44)
            }.frame(maxWidth:420).padding(18).frame(maxWidth:.infinity)
        }
    }
    private var hills:some View {
        Canvas { c,size in
            let w=size.width,h=size.height
            let rect=CGRect(origin:.zero,size:size)
            c.fill(Path(rect),with:.linearGradient(Gradient(colors:[Color(cgColor:JourneyInk.color(0x9EDDFB)),Color(cgColor:JourneyInk.color(0xFFF1B5))]),startPoint:.zero,endPoint:CGPoint(x:0,y:h)))
            func oval(_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat,_ color:UInt32) {
                let shape=Path(ellipseIn:CGRect(x:x*w,y:y*h,width:w*width,height:h*height))
                c.fill(shape,with:.color(Color(cgColor:JourneyInk.color(color))))
            }
            oval(0.72,0.07,0.19,0.21,0xFFE483)
            for (x,y) in [(0.03,0.21),(0.68,0.33)] {
                oval(x,y,0.17,0.064,0xFFFFFF)
                oval(x+0.04,y-0.05,0.12,0.11,0xFFFFFF)
                oval(x+0.1,y-0.024,0.15,0.086,0xFFFFFF)
            }
            oval(-0.27,0.62,1.04,0.82,0x85D9B9)
            oval(0.22,0.69,1.44,0.85,0x58C7AD)
            oval(-0.18,0.79,1.42,0.7,0x339C8B)
            oval(0.27,0.84,0.46,0.055,0x208073)
        }
    }
}
#endif
