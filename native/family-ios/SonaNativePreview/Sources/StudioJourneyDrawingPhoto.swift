#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
import CoreTransferable

enum JourneyPaint {
    static let ink=Color(cgColor:JourneyInk.color(0x1E2C49))
    static let muted=Color(cgColor:JourneyInk.color(0x505F75))
    static let teal=Color(cgColor:JourneyInk.color(0x096B6B))
    static let pale=Color(cgColor:JourneyInk.color(0xD5F4EC))
    static let paper=Color(cgColor:JourneyInk.color(0xFFFAF0))
    static let sun=Color(cgColor:JourneyInk.color(0xFFD56A))
    static let line=Color(cgColor:JourneyInk.color(0xE6E3D8))
    static func buttonLabel(_ label:String,_ icon:String,filled:Bool=false) -> some View {
        Label(label,systemImage:icon).lineLimit(1).minimumScaleFactor(0.75)
            .font(.system(.subheadline,design:.rounded).weight(.bold))
            .frame(maxWidth:.infinity,minHeight:44)
            .foregroundColor(filled ? ink:teal)
            .background(filled ? sun:pale,in:RoundedRectangle(cornerRadius:14,style:.continuous))
    }
}

// Read the picker representation during its access window. Neither a
// PHAsset nor a photo-library permission is required to choose one drawing.
@available(iOS 16.0,macOS 13.0,*)
private struct JourneyPhotoInput: Transferable {
    let bytes:Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType:.image) { file in
            JourneyPhotoInput(bytes:try JourneyInk.bytes(at:file.file))
        }
    }
}

@available(iOS 16.0,macOS 13.0,*)
@MainActor private struct JourneyPhotoButton: View {
    let loaded:(CGImage?) -> Void
    @Binding var busy:Bool
    @State private var item:PhotosPickerItem?
    var body:some View {
        PhotosPicker(selection:$item,matching:.images,preferredItemEncoding:.compatible) {
            JourneyPaint.buttonLabel("Photos","photo")
        }
        .task(id:item) {
            guard let item else {return}
            busy=true
            let data=try? await item.loadTransferable(type:JourneyPhotoInput.self)
            if Task.isCancelled {return}
            let image=await Task.detached(priority:.userInitiated){ data.flatMap {JourneyInk.decode($0.bytes)} }.value
            guard !Task.isCancelled else {return}
            self.item=nil
            busy=false
            loaded(image)
        }
    }
}

#if os(iOS)
@MainActor private struct JourneyLegacyPhotos: UIViewControllerRepresentable {
    let picked:(NSItemProvider?) -> Void
    func makeCoordinator()->Coordinator {Coordinator(picked:picked)}
    func makeUIViewController(context:Context)->PHPickerViewController {
        var config=PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit=1
        config.preferredAssetRepresentationMode = .compatible
        let picker=PHPickerViewController(configuration:config)
        picker.delegate=context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController:PHPickerViewController,context:Context) {}
    final class Coordinator:NSObject,PHPickerViewControllerDelegate {
        let picked:(NSItemProvider?) -> Void
        init(picked:@escaping (NSItemProvider?) -> Void) {self.picked=picked}
        func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]) {
            picked(results.first?.itemProvider)
        }
    }
}
#endif

struct JourneyScan: Identifiable {
    let id=UUID()
    let image:CGImage
}

@MainActor struct JourneyPaperImport: View {
    let process:(CGImage?) -> Void
    @Binding var busy:Bool
    @State private var files=false
    @State private var legacyPicker=false
    @State private var fileTask:Task<Void,Never>?
    var body:some View {
        HStack(spacing:10) {
            if #available(iOS 16.0,macOS 13.0,*) {
                JourneyPhotoButton(loaded:process,busy:$busy)
            } else {
                #if os(iOS)
                Button {legacyPicker=true} label:{ JourneyPaint.buttonLabel("Photos","photo") }
                    .sheet(isPresented:$legacyPicker){
                        JourneyLegacyPhotos { provider in
                            legacyPicker=false
                            guard let provider else {return}
                            busy=true
                            provider.loadFileRepresentation(forTypeIdentifier:UTType.image.identifier) { url,_ in
                                let image=url.flatMap {try? JourneyInk.bytes(at:$0)}.flatMap(JourneyInk.decode)
                                DispatchQueue.main.async {busy=false;process(image)}
                            }
                        }.ignoresSafeArea()
                    }
                #endif
            }
            Button {files=true} label:{ JourneyPaint.buttonLabel("Files","folder") }
                .fileImporter(isPresented:$files,allowedContentTypes:[.png,.jpeg,.heic,.heif]) { choice in
                    guard case .success(let url)=choice else {return}
                    busy=true
                    fileTask=Task { @MainActor in
                        let result=await Task.detached(priority:.userInitiated) {
                            (try? JourneyInk.bytes(at:url)).flatMap(JourneyInk.decode)
                        }.value
                        guard !Task.isCancelled else {return}
                        busy=false
                        process(result)
                    }
                }
        }.buttonStyle(.plain)
        .onDisappear{fileTask?.cancel()}
    }
}

struct JourneyChecker: View {
    var body:some View {
        Canvas { c,size in
            let side:CGFloat=13
            for y in 0...Int(size.height/side) {
                for x in 0...Int(size.width/side) where (x+y)%2==0 {
                    c.fill(Path(CGRect(x:CGFloat(x)*side,y:CGFloat(y)*side,width:side,height:side)),
                           with:.color(JourneyPaint.ink.opacity(0.075)))
                }
            }
        }.background(Color.white).clipped().accessibilityHidden(true)
    }
}

/// Serialize CPU-heavy flood fills. A fast slider cannot launch several
/// concurrent scans, and an obsolete crop exits as soon as it can.
private actor JourneyPaperProcessor {
    func prepare(_ image:CGImage,crop:CGRect,remove:Bool,strength:Double) -> CGImage? {
        guard !Task.isCancelled,let cropped=JourneyInk.crop(image,from:crop) else {return nil}
        let prepared = remove ? JourneyInk.cutout(cropped,strength:strength) : cropped
        guard !Task.isCancelled,let prepared else {return nil}
        return JourneyInk.fit(prepared)
    }
}

/// Non-destructive crop. The two corners are independent. Output is always
/// recomputed from the original scan so slider changes cannot lose detail.
@MainActor struct JourneyPaperCrop:View {
    let add:(CGImage)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var processor=JourneyPaperProcessor()
    @State private var source:CGImage
    @State private var upper=CGPoint.zero
    @State private var lower=CGPoint(x:1,y:1)
    @State private var turn=0
    @State private var strength=0.48
    @State private var remove=true
    @State private var preview:CGImage?
    @State private var working=true
    @State private var dragOrigin:CGPoint?
    init(_ source:CGImage,add:@escaping (CGImage)->Void) {
        _source=State(initialValue:source)
        self.add=add
    }
    private var crop:CGRect {
        CGRect(x:upper.x,y:upper.y,width:lower.x-upper.x,height:lower.y-upper.y)
    }
    private struct Settings:Equatable {
        let crop:CGRect
        let turn:Int
        let strength:Double
        let remove:Bool
    }
    private var settings:Settings {Settings(crop:crop,turn:turn,strength:strength,remove:remove)}
    @State private var rendered:Settings?
    var body:some View {
        VStack(spacing:12) {
            HStack {
                Button("Cancel"){dismiss()}.foregroundColor(JourneyPaint.teal).frame(minHeight:44)
                Spacer()
                Text("Lift off the paper").font(.system(.title3,design:.rounded).weight(.heavy))
                Spacer()
                Button {
                    source=JourneyInk.clockwise(source)
                    turn+=1;upper = .zero;lower=CGPoint(x:1,y:1)
                } label: { Image(systemName:"rotate.right").frame(width:44,height:44) }
                    .accessibilityLabel("Rotate clockwise")
            }
            ScrollView {
                VStack(alignment:.leading,spacing:13){
                    Text("Drag the two corners around the drawing. Crop out faces, names and anything private.")
                        .fixedSize(horizontal:false,vertical:true)
                    paper.frame(height:244).padding(16).background(Color.white,in:RoundedRectangle(cornerRadius:18))
                    HStack(spacing:16) {
                        ZStack {
                            JourneyChecker()
                            if let preview {Image(decorative:preview,scale:1).resizable().scaledToFit()}
                            if working {ProgressView().padding(8).background(Color.white,in:Circle())}
                        }.frame(width:104,height:104).clipShape(RoundedRectangle(cornerRadius:14))
                         .accessibilityLabel("Preview of the cutout")
                        VStack(alignment:.leading,spacing:6) {
                            Toggle("Remove paper",isOn:$remove).font(.headline)
                            Text("Paper removal").font(.caption.bold()).foregroundColor(JourneyPaint.muted)
                            Slider(value:$strength).disabled(!remove).accessibilityLabel("Paper removal strength")
                            HStack {Text("Less");Spacer();Text("More")}.font(.caption)
                        }
                    }
                    if !working && preview==nil {
                        Text("No drawing left. Try less paper removal or a wider crop.")
                            .foregroundColor(JourneyPaint.teal).accessibilityLabel("Empty cutout")
                    }
                    Text("This replaces the canvas. You can undo it. Only the finished character will be saved.")
                        .font(.footnote).foregroundColor(JourneyPaint.muted).fixedSize(horizontal:false,vertical:true)
                }.padding(.horizontal,2)
            }
            Button {
                guard !working,rendered==settings,let preview else {return}
                add(preview);dismiss()
            } label:{ JourneyPaint.buttonLabel("Add to canvas","plus.circle.fill",filled:true) }
                .disabled(working || rendered != settings || preview==nil)
                .opacity(working || rendered != settings || preview==nil ? 0.5:1)
        }.buttonStyle(.plain).padding(18).background(JourneyPaint.paper.ignoresSafeArea())
        .tint(JourneyPaint.teal).foregroundColor(JourneyPaint.ink).preferredColorScheme(.light)
        #if os(macOS)
        .frame(minWidth:480,idealWidth:550,minHeight:610,idealHeight:680)
        #endif
        .task(id:settings) {
            let key=settings,image=source
            working=true
            do {try await Task.sleep(nanoseconds:140_000_000)} catch {return}
            guard !Task.isCancelled else {return}
            let result=await processor.prepare(image,crop:key.crop,remove:key.remove,strength:key.strength)
            guard !Task.isCancelled && key==settings else {return}
            preview=result;rendered=key;working=false
        }
    }

    private var paper:some View {
        GeometryReader { proxy in
            let ratio=CGFloat(source.width)/CGFloat(source.height)
            let w=min(proxy.size.width,proxy.size.height*ratio),h=w/ratio
            ZStack(alignment:.topLeading) {
                Image(decorative:source,scale:1).resizable().frame(width:w,height:h)
                Canvas { c,size in
                    let selected=crop.applying(CGAffineTransform(scaleX:w,y:h))
                    var mask=Path(CGRect(origin:.zero,size:size));mask.addRect(selected)
                    c.fill(mask,with:.color(JourneyPaint.ink.opacity(0.6)),style:FillStyle(eoFill:true))
                    c.stroke(Path(selected),with:.color(JourneyPaint.teal),lineWidth:2.5)
                }
                handle(true,w:w,h:h)
                handle(false,w:w,h:h)
            }.frame(width:w,height:h).position(x:proxy.size.width/2,y:proxy.size.height/2)
        }
    }

    private func handle(_ first:Bool,w:CGFloat,h:CGFloat)->some View {
        let point=first ? upper:lower
        return Circle().fill(JourneyPaint.teal).frame(width:26,height:26)
            .overlay(Image(systemName:"arrow.up.left.and.arrow.down.right").font(.caption.bold()).foregroundColor(.white))
            .overlay(Circle().stroke(Color.white,lineWidth:2))
            .frame(width:48,height:48).contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance:0).onChanged { drag in
                guard w>0,h>0 else {return}
                let from=dragOrigin ?? point
                dragOrigin=from
                let x=from.x+drag.translation.width/w, y=from.y+drag.translation.height/h
                adjust(first,x:x,y:y)
            }.onEnded{_ in dragOrigin=nil})
            .position(x:point.x*w,y:point.y*h)
            .accessibilityLabel(first ? "Top left crop corner" : "Bottom right crop corner")
            .accessibilityValue("Horizontal \(Int(point.x*100)) percent, vertical \(Int(point.y*100)) percent")
            .accessibilityAction(named:"Move up"){adjust(first,x:point.x,y:point.y-0.05)}
            .accessibilityAction(named:"Move down"){adjust(first,x:point.x,y:point.y+0.05)}
            .accessibilityAction(named:"Move left"){adjust(first,x:point.x-0.05,y:point.y)}
            .accessibilityAction(named:"Move right"){adjust(first,x:point.x+0.05,y:point.y)}
    }

    private func adjust(_ first:Bool,x:CGFloat,y:CGFloat) {
        if first {
            upper=CGPoint(x:max(0,min(lower.x-0.15,x)),y:max(0,min(lower.y-0.15,y)))
        }else{
            lower=CGPoint(x:min(1,max(upper.x+0.15,x)),y:min(1,max(upper.y+0.15,y)))
        }
    }
}
#endif
