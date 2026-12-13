import Foundation
import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers

@main enum StudioJourneyDrawingChecks {
    typealias Art = JourneyInk
    static func px(_ image: CGImage, _ x: Int, _ y: Int) -> [UInt8] {
        let i = (y * image.width + x) * 4
        return Array(Art.pixels(image)[i...i+3])
    }
    static func scan(_ c: CGContext) {
        c.setFillColor(CGColor(red: 0.96, green: 0.94, blue: 0.86, alpha: 1))
        c.fill(CGRect(x: 0,y: 0,width: 320,height: 360))
        c.setFillColor(CGColor(gray: 0.14, alpha: 1))
        c.fill(CGRect(x: 65,y: 90,width: 190,height: 180))
        c.fill(CGRect(x: 4,y: 4,width: 1,height: 1))
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.fillEllipse(in: CGRect(x: 110,y: 130,width: 100,height: 100))
        c.setFillColor(CGColor(red: 0.1, green: 0.66, blue: 0.89, alpha: 1))
        c.fillEllipse(in: CGRect(x: 120,y: 140,width: 80,height: 80))
    }
    @MainActor static func main() throws {
        _ = NSApplication.shared
        var history = JourneyInkHistory(initial: nil)
        let blank = history.page
        precondition(Art.export(blank) == nil && !history.canUndo && !history.canRedo)
        let dot = Art.stroke(blank, points: [CGPoint(x: 42,y: 105)], width: 9, rgb: 0xff401d, mirror: true)
        precondition(px(dot,42,105)==[255,64,29,255] && px(dot,469,105)==[255,64,29,255])
        history.push(dot)
        let erased = Art.stroke(dot, points:[CGPoint(x: 30,y: 105),CGPoint(x: 52,y: 105)],width:18,rgb:nil,mirror:true)
        history.push(erased)
        precondition(Art.export(history.page)==nil)
        history.undo()
        precondition(history.canRedo && px(history.page,42,105)[3]==255)
        history.redo()
        precondition(!history.canRedo && Art.export(history.page)==nil)
        history.undo()
        history.push(blank)
        precondition(!history.canRedo)
        for i in 0..<48 { history.push(i%2 == 1 ? dot:blank) }
        var rewinds=0
        while history.canUndo { history.undo(); rewinds += 1 }
        precondition((1...20).contains(rewinds))
        let scan = Art.canvas(320,360,scan)
        guard let cut = Art.cutout(scan, strength:0.5) else { fatalError("Empty cutout") }
        precondition(px(cut,0,0)[3]==0 && px(cut,4,4)[3]==0 && px(cut,111,180)[3]==255)
        precondition(px(cut,160,180)[2]>205)
        guard let filled=Art.fill(cut,at:CGPoint(x:160,y:180),rgb:0x00ff00) else { fatalError("Empty fill") }
        precondition(px(filled,160,180)==[0,255,0,255] && px(filled,111,180)[1]==255 && px(filled,0,0)[3]==0)
        precondition(Art.fill(cut,at:CGPoint(x:-4,y:20),rgb:0xff00ee)==nil)
        let white=Art.canvas(240,300){ c in c.setFillColor(CGColor(gray:1,alpha:1));c.fill(CGRect(x:0,y:0,width:240,height:300)) }
        precondition(Art.cutout(white,strength:0.6)==nil)
        let bytes=NSMutableData()
        let dest=CGImageDestinationCreateWithData(bytes,UTType.jpeg.identifier as CFString,1,nil)!
        CGImageDestinationAddImage(dest,scan,[kCGImagePropertyOrientation:6,kCGImagePropertyTIFFDictionary:[kCGImagePropertyTIFFArtist:"PRIVATE TEST ARTIST"]] as CFDictionary)
        precondition(CGImageDestinationFinalize(dest))
        guard let imported=Art.decode(bytes as Data) else {fatalError("Import")}
        precondition(imported.width>imported.height)
        precondition(Art.decode(Data("x".utf8))==nil && Art.savedImage(bytes as Data)==nil)
        precondition(Art.decode(Data(repeating:0,count:Art.inputLimit+1))==nil)
        let cropped = Art.crop(imported,from:CGRect(x:0.1,y:0.1,width:0.7,height:0.75))!
        precondition(cropped.width < imported.width && cropped.height < imported.height)
        precondition(Art.crop(imported,from:CGRect(x:2,y:2,width:1,height:1)) == nil)
        guard let png=Art.export(cut),let saved=Art.savedImage(png) else {fatalError("No output")}
        precondition(saved.width==saved.height && saved.width<=512 && png.count<=256*1024)
        precondition(px(saved,0,0)[3] == 0 && px(saved,saved.width/2,saved.width/2)[2]>205)
        precondition(png.range(of:Data("PRIVATE TEST ARTIST".utf8))==nil)
        precondition(Art.savedImage(Data(repeating:0,count:256*1024+1))==nil)
        let clean=Art.export(imported)!
        precondition(clean.range(of:Data("PRIVATE TEST ARTIST".utf8))==nil)
        let cleanSource=CGImageSourceCreateWithData(clean as CFData,nil)!
        let properties=CGImageSourceCopyPropertiesAtIndex(cleanSource,0,nil) as! [CFString:Any]
        precondition(properties[kCGImagePropertyTIFFDictionary]==nil && properties[kCGImagePropertyGPSDictionary]==nil)
        let rotated=Art.clockwise(imported)
        precondition(rotated.width==imported.height && rotated.height==imported.width)
        let random=Art.canvas(512,512){ context in
            var seed:UInt32=155_721
            let px=context.data!.bindMemory(to:UInt8.self,capacity:512*512*4)
            for i in 0..<(512*512) {
                seed ^= seed<<13
                seed ^= seed>>17
                seed ^= seed<<5
                for j in 0..<3 {px[4*i+j]=UInt8(truncatingIfNeeded:seed>>(j*8))}
                px[4*i+3]=255
            }
        }
        let packed=Art.export(random)!
        precondition(packed.count<=Art.outputLimit && Art.savedImage(packed)!.width<512)
        let kitten=JourneyArtGuide.cat.inked(blank)
        var colored=Art.fill(kitten,at:CGPoint(x:256,y:200),rgb:0xFFD04D)!
        precondition(px(colored,0,0)[3]==0 && px(colored,300,216)[3]==255)
        for (x,y,c) in [(175,242,0x1E2C49),(337,242,0x1E2C49),(256,287,0xE7436C)] {
            colored=Art.fill(colored,at:CGPoint(x:x,y:y),rgb:UInt32(c))!
        }
        for x in [172,334] {
            colored=Art.stroke(colored,points:[CGPoint(x:x-3,y:235)],width:12,rgb:0xFFFFFF,mirror:false)
        }
        colored=Art.stroke(colored,points:[CGPoint(x:164,y:282)],width:26,rgb:0xFFA7C9,mirror:true)
        // A bucket fill against an antialiased outline should leave no
        // pinholes between the dark iris and its matching outline.
        let rgba=Art.pixels(colored)
        for x in 175...199 {precondition(rgba[(242*512+x)*4+3]==255)}
        let cat=Art.export(colored)!
        let dir = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath:$0) }
        if let dir {try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)}
        for pose in ["idle","cheer","jump","fly","sleep"] {
            try render(StudioJourneyAvatar(png:nil,pose:pose),size:CGSize(width:220,height:220),dir:dir,name:"mint-"+pose)
        }
        try render(StudioJourneyAvatar(png:png,pose:"fly"),size:CGSize(width:220,height:220),dir:dir,name:"scan")
        try host(StudioJourneyDrawing(initial:cat,onSave:{ _ in }),size:CGSize(width:850,height:700),dir:dir,name:"workshop")
        try host(JourneyPaperCrop(scan,add:{_ in}),size:CGSize(width:520,height:680),dir:dir,name:"crop")
        try host(JourneyStickerRehearsal(png:cat,back:{},use:{}).foregroundColor(JourneyPaint.ink)
            .background(JourneyPaint.paper).buttonStyle(.plain),size:CGSize(width:390,height:720),dir:dir,name:"confirm")
        print("PASS character drawing, undo/redo, fill, paper removal, orientation, alpha, image limits, 6 sprites and 3 native windows")
    }
    @MainActor static func host<V:View>(_ body:V,size:CGSize,dir:URL?,name:String) throws {
        let host=NSHostingView(rootView:body.frame(width:size.width,height:size.height).environment(\.scenePhase,.inactive))
        let window=NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:.borderless,backing:.buffered,defer:false)
        window.contentView=host
        defer {window.contentView=nil}
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until:Date().addingTimeInterval(0.6))
        host.layoutSubtreeIfNeeded()
        guard let bitmap=host.bitmapImageRepForCachingDisplay(in:host.bounds) else {fatalError("Window capture")}
        host.cacheDisplay(in:host.bounds,to:bitmap)
        guard let image=bitmap.cgImage,let data=bitmap.representation(using:.png,properties:[:]) else {fatalError("No bitmap")}
        if let dir {try data.write(to:dir.appendingPathComponent(name+".png"))}
        let pixels=Art.pixels(image)
        var color=0
        for i in stride(from:0,to:pixels.count,by:4) {
            if max(pixels[i],pixels[i+1],pixels[i+2])-min(pixels[i],pixels[i+1],pixels[i+2])>75 {color+=1}
        }
        precondition(color>image.width*image.height/75,"Blank native content in "+name)
    }
    @MainActor static func render<V: View>(_ view: V,size:CGSize,dir:URL?,name:String) throws {
        let content=view.frame(width:size.width,height:size.height).environment(\.scenePhase,.inactive)
        let renderer=ImageRenderer(content:content)
        renderer.scale=1
        guard let image=renderer.cgImage,image.width==Int(size.width),image.height==Int(size.height),
              Art.pixels(image).max() ?? 0 > 20 else { fatalError("Render failed "+name) }
        if let dir {
            let dst=CGImageDestinationCreateWithURL(dir.appendingPathComponent(name+".png") as CFURL,UTType.png.identifier as CFString,1,nil)!
            CGImageDestinationAddImage(dst,image,nil)
            precondition(CGImageDestinationFinalize(dst))
        }
    }
}
