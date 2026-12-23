#if DEBUG || SONA_STUDIO
import SwiftUI

/// Use the generated route's own treasures first. An older world or a book
/// gets a consistent order from its original cast and illustrated scenes.
enum StudioIslandPrize: String, CaseIterable {
    case gem, egg, seed, shell, star, badge
    static func order(for item: StudioActivity) -> [Self] {
        let awarded = item.levels?.compactMap { Self(rawValue:$0.reward) } ?? []
        let offset = item.islandSeed % allCases.count
        let rotated = Array(allCases.dropFirst(offset)) + Array(allCases.prefix(offset))
        var seen = Set<Self>()
        return (awarded + rotated).filter { seen.insert($0).inserted }
    }

    var name: String {
        switch self {
        case .gem: return "Rainbow gem"
        case .egg: return "Mystery egg"
        case .seed: return "Magic sprout"
        case .shell: return "Pearl shell"
        case .star: return "Wish star"
        case .badge: return "Explorer medal"
        }
    }
}

extension StudioActivity {
    var islandSeed: Int {
        if let seed = levels?.first?.seed ?? steps.first?.scene?.key { return seed }
        return (id + buddy + world).utf8.reduce(13) { ($0 * 31 + Int($1)) % 999_983 }
    }
}

struct StudioIslandToken: View {
    let prize: StudioIslandPrize
    var body: some View {
        Canvas { canvas, bounds in
            // One tiny illustrated charm on a 100 x 100 artboard.
            let scale = min(bounds.width,bounds.height) / 100
            canvas.translateBy(x:(bounds.width-100*scale)/2,y:(bounds.height-100*scale)/2)
            canvas.scaleBy(x:scale,y:scale)
            let dark = Color(red:0.16,green:0.20,blue:0.34)
            let gold = Color(red:1,green:0.73,blue:0.18)
            let coral = Color(red:1,green:0.43,blue:0.40)
            let aqua = Color(red:0.21,green:0.81,blue:0.84)
            let purple = Color(red:0.59,green:0.40,blue:0.95)
            func paint(_ p: Path, _ top: Color, _ bottom: Color, line: CGFloat = 4) {
                let r = p.boundingRect
                let gradient = Gradient(colors:[top,bottom])
                canvas.fill(p,with:.linearGradient(gradient,startPoint:CGPoint(x:r.minX,y:r.minY),
                                                   endPoint:CGPoint(x:r.maxX,y:r.maxY)))
                if line > 0 {
                    canvas.stroke(p,with:.color(dark),style:StrokeStyle(lineWidth:line,lineCap:.round,lineJoin:.round))
                }
            }
            func oval(_ x: CGFloat,_ y: CGFloat,_ width: CGFloat,_ height: CGFloat) -> Path {
                Path(ellipseIn:CGRect(x:x,y:y,width:width,height:height))
            }
            func shape(_ points: [(CGFloat, CGFloat)]) -> Path {
                var p = Path()
                p.addLines(points.map { CGPoint(x:$0.0,y:$0.1) })
                p.closeSubpath()
                return p
            }
            func shine(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
                canvas.fill(oval(x,y,r,r),with:.color(.white.opacity(0.93)))
            }
            switch prize {
            case .gem:
                paint(shape([(6,40),(26,13),(74,13),(94,40),(50,92)]),aqua,purple)
                paint(shape([(6,40),(94,40),(50,92)]),purple,coral,line:3)
                paint(shape([(29,40),(50,13),(71,40),(50,92)]),.white,aqua,line:2)
                shine(26,21,9)
            case .egg:
                var egg = Path()
                egg.move(to:CGPoint(x:50,y:7))
                egg.addCurve(to:CGPoint(x:50,y:94),control1:CGPoint(x:20,y:7),control2:CGPoint(x:-9,y:94))
                egg.addCurve(to:CGPoint(x:50,y:7),control1:CGPoint(x:109,y:94),control2:CGPoint(x:80,y:7))
                paint(egg,.white,aqua)
                paint(oval(47,30,17,21),.white,purple,line:2)
                paint(oval(27,52,20,20),.white,purple,line:2)
                paint(oval(57,64,13,13),.white,purple,line:2)
                shine(32,32,9)
            case .seed:
                var stem = Path()
                stem.move(to:CGPoint(x:50,y:65))
                stem.addQuadCurve(to:CGPoint(x:67,y:25),control:CGPoint(x:46,y:38))
                canvas.stroke(stem,with:.color(dark),lineWidth:6)
                for (x,y) in [(CGFloat(9),CGFloat(23)),(CGFloat(50),CGFloat(9))] {
                    var leaf = Path()
                    leaf.move(to:CGPoint(x:x,y:y))
                    leaf.addQuadCurve(to:CGPoint(x:x+40,y:y+30),control:CGPoint(x:x+39,y:y-8))
                    leaf.addQuadCurve(to:CGPoint(x:x,y:y),control:CGPoint(x:x+1,y:y+37))
                    let flip: CGAffineTransform = x > 20 ? .init(a:-1,b:0,c:0,d:1,tx:140,ty:0) : .identity
                    paint(leaf.applying(flip),SonaPalette.yellow,.green,line:3)
                }
                paint(shape([(20,60),(80,60),(71,91),(29,91)]),gold,coral)
                paint(Path(roundedRect:CGRect(x:15,y:54,width:70,height:14),cornerRadius:6),gold,coral,line:3)
                shine(31,57,7)
            case .star:
                let points: [(CGFloat,CGFloat)] = (0..<10).map { n in
                    let a = CGFloat(n) * .pi/5
                    let r: CGFloat = n.isMultiple(of:2) ? 46 : 25
                    return (50 + sin(a)*r,53 - cos(a)*r)
                }
                paint(shape(points),SonaPalette.yellow,gold)
                shine(44,28,9)
                shine(34,39,5)
            case .shell:
                for n in -2...2 {
                    let a = CGFloat(n) * 0.40
                    let t = CGAffineTransform(translationX:50,y:78).rotated(by:a).translatedBy(x:-15,y:-64)
                    paint(oval(0,0,30,70).applying(t),.white,coral,line:3)
                }
                paint(oval(34,59,32,32),.white,SonaPalette.lavender,line:3)
                shine(41,65,11)
            case .badge:
                paint(shape([(29,43),(68,43),(85,90),(51,79),(16,90)]),aqua,purple)
                paint(oval(12,6,76,71),SonaPalette.yellow,gold)
                paint(oval(25,17,50,49),.white,coral,line:3)
                paint(shape([(50,22),(55,35),(69,36),(58,46),(61,60),(50,52),(38,60),(41,46),(31,36),(44,35)]),
                      .white,gold,line:2)
            }
        }
        .aspectRatio(1,contentMode:.fit)
        .accessibilityLabel(Text(prize.name))
    }
}

private struct StudioIslandGround: View {
    let activity: StudioActivity
    let level: Int
    let sky: Int
    var body: some View {
        Canvas { ctx, size in
            // A floating little garden with layered turf, roots, wildflowers
            // and, as the island grows, a pair of hand-strung pennant lines.
            let w = size.width, h = size.height
            let top = Color(red:0.84,green:0.94,blue:0.51)
            let grass = Color(red:0.27,green:0.73,blue:0.45)
            let edge = Color(red:0.15,green:0.49,blue:0.35)
            func gradient(_ a: Color, _ b: Color, _ y: CGFloat, _ z: CGFloat) -> GraphicsContext.Shading {
                .linearGradient(Gradient(colors:[a,b]),startPoint:.init(x:0,y:y*h),endPoint:.init(x:0,y:z*h))
            }
            func oval(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
                Path(ellipseIn:CGRect(x:w*x,y:h*y,width:w*width,height:h*height))
            }
            if sky == 2 || level >= 4 {
                for i in 0..<17 {
                    let x = CGFloat((activity.islandSeed + 53*i) % 97) / 100
                    let y = CGFloat((activity.islandSeed + 29*i) % 45) / 100
                    let r = w * (i.isMultiple(of:4) ? 0.008 : 0.004)
                    var star = Path()
                    let pt = CGPoint(x:w*x,y:h*y)
                    star.move(to:pt)
                    for j in 0..<8 {
                        let a = CGFloat(j) * .pi / 4, b = j.isMultiple(of:2) ? 1.7*r : r*0.55
                        star.addLine(to:.init(x:pt.x+cos(a)*b,y:pt.y+sin(a)*b))
                    }
                    ctx.fill(star,with:.color(.white.opacity(0.82)))
                }
            }
            ctx.fill(oval(0.03,0.638,0.94,0.35),with:.color(.black.opacity(0.15)))
            ctx.fill(oval(0.055,0.56,0.89,0.405),with:gradient(Color(red:0.86,green:0.48,blue:0.27),
                                                              Color(red:0.58,green:0.24,blue:0.21),0.65,0.95))
            ctx.fill(oval(0.025,0.515,0.95,0.424),with:.color(edge))
            ctx.fill(oval(0.025,0.49,0.95,0.406),with:gradient(top,grass,0.55,0.9))
            ctx.stroke(oval(0.026,0.49,0.948,0.406),with:.color(.white.opacity(0.42)),lineWidth:1.5)
            for i in 0..<(5 + level*3) {
                let x = CGFloat(12 + (activity.islandSeed + i*31) % 76)/100
                let y = CGFloat(60 + (activity.islandSeed + i*11) % 15)/100
                let ink = i.isMultiple(of:3) && level > 1 ? Color.white : top
                ctx.fill(oval(x,y,0.012,0.012),with:.color(ink))
            }
            if level >= 3 {
                for i in 0..<(level-1) {
                    let x: CGFloat = i.isMultiple(of:2) ? 0.124 + CGFloat(i)*0.019 : 0.87 - CGFloat(i)*0.015
                    let y = 0.578 + CGFloat(i%3)*0.032
                    let palette = activity.worldDesign.colors
                    let color = StudioArt.color(palette,(activity.islandSeed + i)%5)
                    for petal in 0..<5 {
                        let angle = CGFloat(petal) * .pi * 0.4
                        ctx.fill(oval(x + cos(angle)*0.020 - 0.015, y + sin(angle)*0.028 - 0.020,0.03,0.04),
                                 with:.color(color))
                    }
                    ctx.fill(oval(x-0.012,y-0.016,0.024,0.032),with:.color(SonaPalette.yellow))
                }
            }
            if level >= 5 {
                var cord = Path()
                cord.move(to:.init(x:0,y:h*0.04))
                cord.addQuadCurve(to:.init(x:w,y:h*0.02),control:.init(x:w*0.5,y:h*0.175))
                ctx.stroke(cord,with:.color(.white),lineWidth:2)
                for i in 0..<10 {
                    let x = 0.05 + CGFloat(i)*0.10
                    let y = 0.04 + 0.27*x*(1-x) - 0.02*x*x
                    var pennant = Path()
                    pennant.addLines([.init(x:w*(x-0.036),y:h*y),.init(x:w*(x+0.036),y:h*y),
                                      .init(x:w*x,y:h*(y+0.067))])
                    ctx.fill(pennant,with:.color(StudioArt.color(activity.worldDesign.colors,i%6)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct StudioPassportBuddy: View {
    let activity: StudioActivity
    let pose: String
    var body: some View {
        NativeSetupArtworkImage(path:"/assets/crafted/buddy-" + activity.buddy + "-" + pose + ".webp")
            .accessibilityHidden(true)
    }
}

struct StudioPassportIsland: View {
    let activity: StudioActivity
    let page: StudioPassportPage
    let paints: StudioPaints
    let selected: Int?
    let editing: Bool
    let place: (Int) -> Void
    let feature: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var greeting = 0
    private var prizes: [StudioIslandPrize] { StudioIslandPrize.order(for:activity) }
    private var picture: String {
        let pictures = activity.islandPictures
        return pictures[pictures.indices.contains(page.featured) ? page.featured : 0]
    }

    var body: some View {
        GeometryReader { box in
            let w = box.size.width, h = box.size.height
            ZStack {
                Image("customize-" + activity.world)
                    .resizable().scaledToFill().frame(width:w,height:h).clipped().accessibilityHidden(true)
                if page.sky == 1 {
                    LinearGradient(colors:[.orange.opacity(0.35),.pink.opacity(0.22)],startPoint:.top,endPoint:.bottom)
                } else if page.sky == 2 {
                    LinearGradient(colors:[.indigo.opacity(0.78),.blue.opacity(0.35)],startPoint:.top,endPoint:.bottom)
                }
                StudioIslandGround(activity:activity,level:page.treasures,sky:page.sky)
                Button(action:feature) {
                    StudioVehicle(picture:picture,paints:paints[picture] ?? [:],palette:activity.worldDesign.colors,
                                  filled:true,decals:activity.decals)
                        .frame(width:w*0.36,height:h*0.42)
                        .rotationEffect(.degrees(6))
                        .shadow(color:.black.opacity(0.22),radius:5,y:4)
                        .contentShape(Rectangle())
                }
                .disabled(page.stars == 0 || activity.islandPictures.count == 1)
                .accessibilityLabel(Text("Display " + picture))
                .accessibilityHint("Tap to show the next picture.")
                .accessibilityIdentifier("studio-island-picture")
                .position(x:w*0.737,y:h*0.47)
                Button {
                    withAnimation(reduced ? nil : .spring(response:0.40,dampingFraction:0.65)) {
                        greeting = (greeting + 1) % 3
                    }
                } label: {
                    StudioPassportBuddy(activity:activity,pose:["rest","cheer","peek"][greeting])
                        .frame(width:w*(0.36 + CGFloat(page.treasures)*0.014),height:h*0.52)
                        .shadow(color:.black.opacity(0.18),radius:4,y:5)
                        .overlay(alignment:.top) {
                            if greeting == 1 {
                                Image(systemName:"heart.fill").foregroundStyle(.pink)
                                    .font(.title2).offset(x:-w*0.14,y:-5).accessibilityHidden(true)
                            }
                        }
                        .rotationEffect(.degrees(reduced || greeting == 0 ? 0 : greeting == 1 ? -6 : 5))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Say hello to your " + activity.buddy))
                .accessibilityValue(Text(["Resting","Cheering","Peeking"][greeting]))
                .accessibilityIdentifier("studio-island-buddy")
                .position(x:w*0.35,y:h*0.406)
                if page.stars > 0 {
                    ForEach(0..<3,id:\.self) { spot in
                        pedestal(spot,diameter:max(44,w*0.18))
                            .position(x:w*(0.225 + CGFloat(spot)*0.275),y:h*0.753)
                    }
                }
            }
            .frame(width:w,height:h)
            .buttonStyle(SonaPressStyle())
            .clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
        }
        .aspectRatio(1.46,contentMode:.fit)
    }

    private func pedestal(_ slot: Int, diameter: CGFloat) -> some View {
        let index = page.display[slot]
        let prize = prizes.indices.contains(index) ? prizes[index] : nil
        return Button { place(slot) } label: {
            ZStack {
                Ellipse().fill(.black.opacity(0.17)).frame(width:diameter,height:diameter*0.35)
                    .offset(y:diameter*0.39)
                Ellipse().fill(Color(red:0.90,green:0.67,blue:0.34))
                    .frame(width:diameter,height:diameter*0.46).offset(y:diameter*0.27)
                Ellipse().fill(SonaPalette.paper)
                    .frame(width:diameter,height:diameter*0.42).offset(y:diameter*0.2)
                if let prize {
                    StudioIslandToken(prize:prize).frame(width:diameter*0.78,height:diameter*0.78)
                        .offset(y:-diameter*0.10)
                } else if editing {
                    Image(systemName:"plus.circle.fill").font(.title).foregroundStyle(SonaPalette.teal)
                        .background(.white,in:Circle())
                }
            }
            .frame(width:diameter,height:diameter)
            .overlay(Circle().strokeBorder(selected == slot ? .white : Color.clear,lineWidth:3))
            .contentShape(Circle())
        }
        .accessibilityLabel(Text("Spot \(slot+1), " + (prize?.name ?? "empty")))
        .accessibilityHint("Choose a treasure for this spot.")
        .accessibilityAddTraits(selected == slot ? [.isSelected] : [])
        .accessibilityIdentifier("studio-island-spot-\(slot)")
    }
}
#endif
