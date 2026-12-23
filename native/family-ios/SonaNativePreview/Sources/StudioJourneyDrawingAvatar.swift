#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI

/// Memoized only for this view's life. Never put a family drawing into a
/// global thumbnail cache. A scene may show a different hero at any time.
@MainActor private final class JourneyInkPreview: ObservableObject {
    private var last:Data?
    private var decoded:CGImage?
    func read(_ data:Data?) -> CGImage? {
        if data != last { last=data; decoded=JourneyInk.savedImage(data) }
        return decoded
    }
}

/// A transparent character sprite. Position, z-order and hit testing belong to
/// the host scene. Animation changes the pose, never the underlying play state.
@MainActor struct StudioJourneyAvatar: View {
    let png:Data?
    let pose:String
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @StateObject private var cache=JourneyInkPreview()
    var body: some View {
        let image=cache.read(png)
        Group {
            if reduce || phase != .active {
                frame(image,0)
            } else {
                TimelineView(.animation(minimumInterval:1/24)) { timeline in
                    frame(image,timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:240))
                }
            }
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(png == nil ? "Leaf buddy" : "Your drawing")
    }

    private func frame(_ image:CGImage?,_ t:Double) -> some View {
        Canvas { c, size in
            let edge=min(size.width,size.height)
            guard edge>0 else {return}
            let offset=Self.pose(pose,t)
            let scale=edge/128
            c.translateBy(x:size.width/2,y:size.height/2)
            c.scaleBy(x:scale,y:scale)
            if pose=="cheer" || pose=="fly" {
                for i in 0..<4 {
                    let x:CGFloat=i%2 == 0 ? -50:50
                    let y:CGFloat=CGFloat(i)*23-46
                    let pulse=4.5+1.8*sin(t*5+Double(i)*1.9)
                    Self.spark(&c,x:x,y:y,r:pulse)
                }
            }
            c.translateBy(x:offset.x,y:offset.y)
            c.rotate(by:.radians(offset.turn))
            c.scaleBy(x:offset.scale,y:offset.scale)
            if let image {
                c.draw(Image(decorative:image,scale:1),in:CGRect(x:-61,y:-61,width:122,height:122))
            } else {
                c.translateBy(x:-64,y:-64)
                Self.mint(&c,pose:pose,time:t)
            }
        }
    }

    private static func pose(_ pose:String,_ t:Double) -> (x:CGFloat,y:CGFloat,turn:Double,scale:CGFloat) {
        let sway=sin(t*2.8)
        switch pose {
        case "jump":
            let u=min(1,t.truncatingRemainder(dividingBy:1.2)/0.88)
            let height=4*u*(1-u)
            return (0,12-height*29,height*(u-0.5)*0.9,0.82)
        case "fly": return (5*sin(t*1.6),6*sin(t*3),0.15+0.09*sin(t*3+0.5),0.85)
        case "cheer": return (0,4-12*abs(sin(t*4)),0.14*sin(t*4),0.88)
        case "sleep":return (0,5+1.5*sin(t*1.65),-0.15,0.87)
        default: return (0,2.5*sway,0.038*sin(t*2),0.94)
        }
    }

    private static func spark(_ c:inout GraphicsContext,x:CGFloat,y:CGFloat,r:CGFloat) {
        let p=Path { path in
            path.move(to:CGPoint(x:x-r,y:y))
            for i in 1..<8 {
                let a=Double(i)*Double.pi/4, d=i%2==0 ? r:r*0.36
                path.addLine(to:CGPoint(x:x-cos(a)*d,y:y-sin(a)*d*1.25))
            }
            path.closeSubpath()
        }
        c.fill(p,with:.color(Color(cgColor:JourneyInk.color(0xFFBF46))))
    }

    // A little traveling seed with a swaying sprout, moving wings and scarf.
    private static func mint(_ c:inout GraphicsContext,pose:String,time t:Double) {
        let navy:UInt32=0x192C4A, sea:UInt32=0x117B86, cream:UInt32=0xFFFAE7
        let wing=pose=="fly" ? 13*sin(t*10):pose=="cheer" ? 8*sin(t*6)-18:2*sin(t*2.8)
        func shade(_ v:UInt32) -> GraphicsContext.Shading {.color(Color(cgColor:JourneyInk.color(v)))}
        func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:UInt32) {
            c.fill(Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h)),with:shade(color))
        }
        func line(_ a:CGPoint,_ mid:CGPoint,_ end:CGPoint,_ color:UInt32,_ width:CGFloat) {
            let p=Path { p in p.move(to:a);p.addQuadCurve(to:end,control:mid) }
            c.stroke(p,with:shade(color),style:StrokeStyle(lineWidth:width,lineCap:.round))
        }
        for sign in [-1.0,1.0] {
            let foot=pose=="jump" ? 5*sin(t*5)*sign:0
            oval(64+sign*19-13,102+foot,26,15,sea)
            oval(64+sign*19-12,102+foot,24,11,0x3FC6C6)
            let start=CGPoint(x:64+sign*31,y:78),mid=CGPoint(x:64+sign*46,y:91+wing),end=CGPoint(x:64+sign*52,y:75+wing)
            line(start,mid,end,sea,17)
            line(start,mid,CGPoint(x:end.x,y:end.y-3),0x3FD5CC,13)
        }
        oval(26,54,76,58,sea)
        oval(30,50,68,59,0x32C8C1)
        oval(41,73,46,33,cream)
        let tip=sin(t*3.1)*3
        line(CGPoint(x:51,y:84),CGPoint(x:37,y:84),CGPoint(x:23,y:94+tip),0xC84354,11)
        line(CGPoint(x:51,y:82),CGPoint(x:37,y:82),CGPoint(x:23,y:92+tip),0xFF7862,10)
        line(CGPoint(x:36,y:77),CGPoint(x:64,y:96),CGPoint(x:92,y:77),0xC84354,11)
        line(CGPoint(x:36,y:74),CGPoint(x:64,y:93),CGPoint(x:92,y:74),0xFF7862,10)
        oval(46,78,11,11,0xFFCC4D)
        let lean=sin(t*2.8+0.5)*3
        line(CGPoint(x:63,y:36),CGPoint(x:64+lean,y:17),CGPoint(x:79+lean,y:11),0x428C50,5)
        let leaf=Path { p in
            p.move(to:CGPoint(x:66,y:23))
            p.addQuadCurve(to:CGPoint(x:90+lean,y:7),control:CGPoint(x:70+lean,y:2))
            p.addQuadCurve(to:CGPoint(x:66,y:23),control:CGPoint(x:88+lean,y:26))
        }
        c.fill(leaf,with:shade(0x8AD75A))
        line(CGPoint(x:61,y:24),CGPoint(x:57,y:16),CGPoint(x:48+lean,y:17),0x5CC070,9)
        oval(18,22,92,59,sea)
        let head=Path(ellipseIn:CGRect(x:19,y:20,width:90,height:58))
        c.fill(head,with:.linearGradient(Gradient(colors:[Color(cgColor:JourneyInk.color(0x61E3CD)),Color(cgColor:JourneyInk.color(0x21B7BD))]),startPoint:CGPoint(x:62,y:20),endPoint:CGPoint(x:62,y:78)))
        oval(26,33,76,43,cream)
        oval(43,25,13,5,0xB5F5DE)
        for x in [47.0,81.0] {
            if pose=="sleep" || (t+0.26).truncatingRemainder(dividingBy:3.6)<0.16 {
                line(CGPoint(x:x-5,y:51),CGPoint(x:x,y:56),CGPoint(x:x+5,y:51),navy,3)
            } else {
                oval(x-6,41,12,16,navy)
                oval(x-4,43,5,6,0xFFFFFF)
            }
        }
        oval(31,55,12,7,0xFFAB95)
        oval(85,55,12,7,0xFFAB95)
        if pose=="cheer" {
            oval(57,55,14,13,navy)
            oval(60,62,8,5,0xFF8672)
        } else {
            line(CGPoint(x:59,y:57),CGPoint(x:64,y:pose=="sleep" ? 60:65),CGPoint(x:69,y:57),navy,3)
        }
    }
}
#endif
