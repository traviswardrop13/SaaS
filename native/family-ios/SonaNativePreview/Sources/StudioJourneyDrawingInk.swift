#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Image memory belongs to the current editing sheet. We work on normalized
/// RGBA pixels. A file URL, EXIF data and the original photo never enter a save.
enum JourneyInk {
    static let edge = 512
    static let inputLimit = 16 * 1024 * 1024
    static let outputLimit = 256 * 1024
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static let info = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
    static func color(_ rgb: UInt32) -> CGColor {
        CGColor(colorSpace:space,components:[CGFloat(rgb >> 16 & 255)/255,CGFloat(rgb >> 8 & 255)/255,
                                            CGFloat(rgb & 255)/255,1])!
    }

    // Drawing coordinates and sample buffers both start at the upper left.
    static func canvas(_ w:Int, _ h:Int, _ draw:(CGContext) -> Void) -> CGImage {
        precondition((1...1024).contains(w) && (1...1024).contains(h))
        let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:info)!
        c.translateBy(x:0,y:CGFloat(h))
        c.scaleBy(x:1,y:-1)
        c.interpolationQuality = .high
        draw(c)
        return c.makeImage()!
    }

    private static func draw(_ img: CGImage, in r: CGRect, on c: CGContext) {
        c.saveGState()
        c.translateBy(x:r.minX,y:r.maxY)
        c.scaleBy(x:1,y:-1)
        c.draw(img,in:CGRect(origin:.zero,size:r.size))
        c.restoreGState()
    }

    static func pixels(_ img:CGImage) -> [UInt8] {
        let w=img.width, h=img.height
        var bytes = [UInt8](repeating:0,count:w*h*4)
        bytes.withUnsafeMutableBytes { data in
            let c = CGContext(data:data.baseAddress,width:w,height:h,bitsPerComponent:8,
                              bytesPerRow:w*4,space:space,bitmapInfo:info)!
            c.setBlendMode(.copy)
            c.draw(img,in:CGRect(x:0,y:0,width:w,height:h))
        }
        return bytes
    }

    private static func bitmap(_ bytes:[UInt8], w:Int,h:Int) -> CGImage? {
        guard let data = CGDataProvider(data:Data(bytes) as CFData) else { return nil }
        return CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
                       space:space,bitmapInfo:CGBitmapInfo(rawValue:info),provider:data,
                       decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }

    static func bytes(at url:URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard url.isFileURL, try url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true
        else { throw CocoaError(.fileReadUnknown) }
        let handle = try FileHandle(forReadingFrom:url)
        defer { try? handle.close() }
        guard let data=try handle.read(upToCount:inputLimit+1), data.count<=inputLimit
        else { throw CocoaError(.fileReadTooLarge) }
        return data
    }

    private static func source(_ data:Data, privatePNG:Bool) -> CGImageSource? {
        guard data.count > 20, data.count <= (privatePNG ? outputLimit : inputLimit),
              let src=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let format=CGImageSourceGetType(src),CGImageSourceGetCount(src)==1,
              [UTType.png,UTType.jpeg,UTType.heic,UTType.heif].contains(where:{ $0.identifier == format as String }),
              let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int,
              (1...16384).contains(w),(1...16384).contains(h), w*h<=64_000_000 else {return nil}
        if privatePNG && (format as String != UTType.png.identifier || w != h || w>edge) {return nil}
        return src
    }

    static func decode(_ data:Data) -> CGImage? {
        guard let src=source(data,privatePNG:false) else {return nil}
        let options:[CFString:Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:1024,
            kCGImageSourceShouldCacheImmediately:true
        ]
        guard let image=CGImageSourceCreateThumbnailAtIndex(src,0,options as CFDictionary),
              image.width<=1024,image.height<=1024,min(image.width,image.height)>=8 else {return nil}
        return image
    }

    static func savedImage(_ data:Data?) -> CGImage? {
        guard let data, let src=source(data,privatePNG:true) else {return nil}
        return CGImageSourceCreateImageAtIndex(src,0,nil)
    }

    static func crop(_ input:CGImage,from rect:CGRect) -> CGImage? {
        guard [rect.minX,rect.minY,rect.width,rect.height].allSatisfy({$0.isFinite}) else {return nil}
        let unit=rect.intersection(CGRect(x:0,y:0,width:1,height:1))
        guard !unit.isNull,unit.width>0,unit.height>0 else {return nil}
        return input.cropping(to:unit.applying(CGAffineTransform(scaleX:CGFloat(input.width),y:CGFloat(input.height))).integral)
    }

    static func clockwise(_ image:CGImage)->CGImage {
        canvas(image.height,image.width) { c in
            c.translateBy(x:CGFloat(image.height),y:0)
            c.rotate(by:.pi/2)
            draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height),on:c)
        }
    }

    static func stroke(_ page:CGImage, points:[CGPoint],width:CGFloat,rgb:UInt32?,mirror:Bool) -> CGImage {
        guard let first=points.first, width.isFinite && width>0 else {return page}
        return canvas(page.width,page.height){ c in
            draw(page,in:CGRect(x:0,y:0,width:page.width,height:page.height),on:c)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setFillColor(color(rgb ?? 0))
            c.setStrokeColor(color(rgb ?? 0))
            if rgb == nil {c.setBlendMode(.clear)}
            c.setLineWidth(width)
            for pass in 0..<(mirror ? 2:1) {
                if pass==1 { c.translateBy(x:CGFloat(page.width),y:0);c.scaleBy(x:-1,y:1) }
                if points.count == 1 {
                    c.fillEllipse(in:CGRect(x:first.x-width/2,y:first.y-width/2,width:width,height:width))
                } else {
                    c.addLines(between:points)
                    c.strokePath()
                }
            }
        }
    }

    static func fill(_ page:CGImage, at point:CGPoint,rgb:UInt32) -> CGImage? {
        let w=page.width,h=page.height
        guard point.x>=0,point.x<CGFloat(w),point.y>=0,point.y<CGFloat(h) else {return nil}
        var b=pixels(page)
        let start=Int(point.y)*w+Int(point.x), offset=start*4
        let r=Int(b[offset]),g=Int(b[offset+1]),blue=Int(b[offset+2]),a=Int(b[offset+3])
        let cr=UInt8(rgb>>16 & 255),cg=UInt8(rgb>>8 & 255),cb=UInt8(rgb & 255)
        guard r != cr || g != cg || blue != cb || a != 255 else {return nil}
        var seen=[Bool](repeating:false,count:w*h),stack=[start]
        seen[start]=true
        func visit(_ i:Int){
            guard !seen[i] else {return}
            seen[i]=true
            let j=4*i
            if abs(Int(b[j+3])-a) < 40 && abs(Int(b[j])-r) < 32 &&
                abs(Int(b[j+1])-g) < 32 && abs(Int(b[j+2])-blue) < 32 {
                stack.append(i)
            } else if a==0 && b[j+3]<255 {
                // The brush boundary is premultiplied. Put color behind
                // partially covered edge pixels, without crossing the line.
                let room=255-Int(b[j+3])
                b[j]=UInt8(clamping:Int(b[j])+Int(cr)*room/255)
                b[j+1]=UInt8(clamping:Int(b[j+1])+Int(cg)*room/255)
                b[j+2]=UInt8(clamping:Int(b[j+2])+Int(cb)*room/255)
                b[j+3]=255
            }
        }
        while let i=stack.popLast(){
            let j=i*4
            b[j]=cr;b[j+1]=cg;b[j+2]=cb;b[j+3]=255
            if i>=w {visit(i-w)}
            if i<w*(h-1) {visit(i+w)}
            if i%w>0 {visit(i-1)}
            if i%w<w-1 {visit(i+1)}
        }
        return bitmap(b,w:w,h:h)
    }

    /// Remove only paper connected to the edge. An eye or other pale shape
    /// inside a dark contour stays intact. The user can change the threshold.
    static func cutout(_ image:CGImage,strength:Double) -> CGImage? {
        let w=image.width,h=image.height,n=w*h
        guard min(w,h)>1, max(w,h)<=1024, strength.isFinite else {return nil}
        var b=pixels(image)
        let threshold=Int(249 - min(1,max(0,strength))*119)
        var seen=[Bool](repeating:false,count:n)
        var queue=[Int]()
        func visit(_ i:Int){
            guard !seen[i] else {return}
            seen[i]=true
            let j=4*i
            let low=Int(min(b[j],b[j+1],b[j+2])),high=Int(max(b[j],b[j+1],b[j+2]))
            let light=(Int(b[j])*3 + Int(b[j+1])*6 + Int(b[j+2]))/10
            if b[j+3]<16 || light-(high-low)/2 >= threshold {
                queue.append(i)
                b[j]=0;b[j+1]=0;b[j+2]=0;b[j+3]=0
            }
        }
        for x in 0..<w {visit(x);visit((h-1)*w+x)}
        for y in 0..<h {visit(y*w);visit(y*w+w-1)}
        while let i = queue.popLast() {
            if i>=w {visit(i-w)}
            if i<w*(h-1) {visit(i+w)}
            if i%w>0 {visit(i-1)}
            if i%w<w-1 {visit(i+1)}
        }
        // Ignore isolated scan dust. Soften only pixels touching removed paper.
        let mask=b
        var kept=0
        for i in 0..<n where mask[4*i+3]>0 {
            let j=i*4
            var count=0
            if i>=w && mask[j-4*w+3]>0 {count+=1}
            if i<w*(h-1) && mask[j+4*w+3]>0 {count+=1}
            if i%w>0 && mask[j-4+3]>0 {count+=1}
            if i%w<w-1 && mask[j+4+3]>0 {count+=1}
            if count==0 {b[j]=0;b[j+1]=0;b[j+2]=0;b[j+3]=0;continue}
            if count<4 {
                let factor=min(255,125+42*count)
                for k in j..<j+4 {b[k]=UInt8(Int(b[k])*factor/255)}
            }
            kept+=1
        }
        return kept>3 ? bitmap(b,w:w,h:h):nil
    }

    static func fit(_ image:CGImage,edge:Int = edge,trim:Bool=true) -> CGImage? {
        let b=pixels(image),w=image.width,h=image.height
        var x0=w,y0=h,x1=0,y1=0
        for y in 0..<h {
            for x in 0..<w where b[4*(y*w+x)+3]>18 {
                x0=min(x,x0);y0=min(y,y0);x1=max(x,x1);y1=max(y,y1)
            }
        }
        guard x0<=x1,y0<=y1 else {return nil}
        let bounds=CGRect(x:x0,y:y0,width:x1-x0+1,height:y1-y0+1)
        guard let src = trim ? image.cropping(to:bounds) : image else {return nil}
        let space=CGFloat(edge)
        let scale=space*(trim ? 0.89:1)/CGFloat(max(src.width,src.height))
        let width=CGFloat(src.width)*scale,height=CGFloat(src.height)*scale
        return canvas(edge,edge) { c in
            draw(src,in:CGRect(x:(space-width)/2,y:(space-height)/2,width:width,height:height),on:c)
        }
    }

    static func export(_ image:CGImage) -> Data? {
        guard let square=fit(image) else {return nil}
        // A detailed photo may encode poorly. 240² RGBA always fits with
        // room left for filter bytes and PNG container overhead.
        for size in [512,384,300,240] {
            guard let resized = size==edge ? square : fit(square,edge:size,trim:false) else {return nil}
            let out=NSMutableData()
            guard let dst=CGImageDestinationCreateWithData(out,UTType.png.identifier as CFString,1,nil) else {return nil}
            CGImageDestinationAddImage(dst,resized,nil)
            if CGImageDestinationFinalize(dst) && out.length<=outputLimit {return out as Data}
        }
        return nil
    }
}

struct JourneyInkHistory {
    private(set) var page:CGImage
    private var past=[CGImage]()
    private var future=[CGImage]()
    var canUndo:Bool { !past.isEmpty }
    var canRedo:Bool { !future.isEmpty }
    static func clear() -> CGImage {JourneyInk.canvas(JourneyInk.edge,JourneyInk.edge){_ in}}
    init(initial:Data?) {
        page=JourneyInk.savedImage(initial).flatMap {JourneyInk.fit($0,trim:false)} ?? Self.clear()
    }
    mutating func push(_ image:CGImage){
        guard image.width==JourneyInk.edge && image.height==JourneyInk.edge else {return}
        if past.count>=16 {past.removeFirst()}
        past.append(page);future.removeAll();page=image
    }
    mutating func undo(){
        guard let old=past.popLast() else {return}
        future.append(page);page=old
    }
    mutating func redo(){
        guard let next=future.popLast() else {return}
        past.append(page);page=next
    }
}
#endif
