#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct QuestExcavation: View {
    let theme: QuestTheme
    let onReady: (Bool) -> Void
    @State private var game: QuestDig
    @State private var hammer = false
    @State private var pointer: CGPoint?
    @GestureState private var brushing = false
    @State private var needHammer = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(theme: QuestTheme, onReady: @escaping (Bool) -> Void) {
        self.theme = theme; self.onReady = onReady
        _game = State(initialValue:QuestDig(theme.rules))
    }

    private var specimen: String { ["Long-neck dinosaur","Reef fish","Sea turtle"][theme.rules.variant] }
    private var instruction: String {
        if game.solved { return "You found every bone. Look who’s here!" }
        if hammer { return "Tap each blue rock to crack it." }
        if needHammer { return "Pick the hammer for the blue rocks." }
        return "Brush the sandy patches to uncover the bones."
    }

    var body: some View {
        VStack(spacing:11) {
            QuestHeading(theme:theme,title:game.solved ? specimen : "Dig up a fossil",
                         detail:instruction,progress:game.progress)
            QuestStage {
                QuestArt("dino-soil",fill:true).frame(width:360,height:240).clipped()
                Color.black.opacity(0.26)
                fossil
                if !game.solved {
                    sand
                    ForEach(game.spots.indices,id:\.self) { i in
                        let spot = game.spots[i]
                        if spot.stone {
                            mineral.position(spot.center)
                                .transition(reduced ? .identity : .scale(scale:0.28).combined(with:.opacity))
                        }
                    }
                    if let pointer, !reduced { tool(at:pointer) }
                    guide
                    QuestTouchSurface(input:sweep)
                } else {
                    discovery
                }
            }
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(game.solved ? specimen : "Fossil dig")
            .accessibilityValue(game.solved ? "Uncovered" : instruction)
            .accessibilityAction(named:"Clear one patch") { assist() }
            if !game.solved {
                HStack(spacing:9) {
                    QuestControl(title:"Brush",symbol:"paintbrush.fill",selected:!hammer) {
                        hammer = false; needHammer = false
                    }
                    .accessibilityAddTraits(!hammer ? .isSelected : [])
                    if game.hasStones {
                        QuestControl(title:"Hammer",symbol:"hammer.fill",selected:hammer) {
                            hammer = true; needHammer = false
                        }
                        .accessibilityAddTraits(hammer ? .isSelected : [])
                    }
                    QuestControl(title:"Clear one patch",symbol:"sparkles",compact:true) { assist() }
                        .accessibilityIdentifier("quest-dig-clear")
                }
            }
        }
        .onChange(of:game.solved,perform:onReady)
        .onChange(of:brushing) { if !$0 { pointer = nil } }
        .onChange(of:game.hasStones) { if !$0 { hammer = false; needHammer = false } }
    }

    private var sweep: some Gesture {
        DragGesture(minimumDistance:0)
            .updating($brushing) { _,active,_ in active = true }
            .onChanged { value in
                guard !game.solved else { return }
                let point = value.location
                let origin = pointer ?? value.startLocation
                if hammer {
                    if pointer == nil {
                        withAnimation(reduced ? nil : .easeOut(duration:0.16)) { game.crack(at:point) }
                    }
                } else {
                    game.brush(from:origin,to:point)
                    needHammer = game.spots.contains { $0.stone && QuestDig.distance($0.center,point) < 39 }
                }
                pointer = point
            }
            .onEnded { _ in pointer = nil }
    }

    private func assist() {
        guard let i = game.spots.firstIndex(where:{ !$0.dust.isEmpty }) else { return }
        withAnimation(reduced ? nil : .easeOut(duration:0.22)) {
            if game.spots[i].stone { game.crack(at:game.spots[i].center) }
            else { game.assist(i) }
        }
    }

    private var sand: some View {
        QuestArt("dino-sand",fill:true).frame(width:360,height:240).clipped()
            .mask(
                Canvas { context, _ in
                    var path = Path()
                    for spot in game.spots {
                        for grain in spot.dust {
                            let p = spot.grain(grain)
                            let radius = CGFloat(9+grain%4)
                            path.addEllipse(in:CGRect(x:p.x-radius,y:p.y-radius,width:2*radius,height:2*radius))
                        }
                    }
                    context.fill(path,with:.color(.white))
                }
            )
            .shadow(color:.black.opacity(0.34),radius:3,y:4)
    }

    private var mineral: some View {
        ZStack {
            Canvas { context, _ in
                let points = [CGPoint(x:4,y:36),CGPoint(x:19,y:9),CGPoint(x:48,y:3),CGPoint(x:73,y:22),
                              CGPoint(x:78,y:49),CGPoint(x:62,y:74),CGPoint(x:30,y:78),CGPoint(x:7,y:61)]
                let shades: [Color] = [QuestInk.sea,.cyan,QuestInk.aqua,.cyan,.blue,QuestInk.sea,QuestInk.deep,.blue]
                for i in points.indices {
                    var path = Path()
                    path.move(to:CGPoint(x:42,y:43))
                    path.addLine(to:points[i]); path.addLine(to:points[(i+1)%points.count]); path.closeSubpath()
                    context.fill(path,with:.color(shades[i]))
                }
            }
            .frame(width:82,height:82)
            Image(systemName:"hammer.fill")
                .font(.system(size:22,weight:.black))
                .foregroundStyle(.white).padding(8)
                .background(QuestInk.deep.opacity(0.76),in:Circle())
        }
        .shadow(color:QuestInk.deep.opacity(0.40),radius:3,y:4)
    }

    private func tool(at point: CGPoint) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.8),style:StrokeStyle(lineWidth:2,dash:[4,4]))
                .frame(width:game.radius*2,height:game.radius*2)
            Image(systemName:hammer ? "hammer.fill" : "paintbrush.fill")
                .font(.system(size:38,weight:.bold)).foregroundStyle(QuestInk.gold)
                .shadow(color:QuestInk.deep,radius:2,y:1)
                .offset(x:16,y:-22)
            ForEach(0..<5,id:\.self) { i in
                Circle().fill(QuestInk.pearl).frame(width:5,height:5)
                    .offset(x:cos(Double(i)*1.3)*game.radius,y:sin(Double(i)*1.3)*game.radius)
            }
        }
        .position(point)
        .allowsHitTesting(false)
    }

    private var guide: some View {
        HStack(spacing:1) {
            theme.buddy(false).frame(width:45,height:45)
            theme.motif.frame(width:37,height:31).rotationEffect(.degrees(8))
        }
        .padding(.horizontal,7).padding(.vertical,2)
        .background(QuestInk.pearl,in:Capsule())
        .shadow(color:.black.opacity(0.26),radius:3,y:3)
        .position(x:game.mirrored ? 60 : 300,y:33)
    }

    private var discovery: some View {
        HStack(spacing:6) {
            theme.buddy(true).frame(width:58,height:58)
            switch theme.rules.variant {
            case 1: QuestArt("fish-swimmer-v1").frame(width:72,height:61)
            case 2: QuestArt("bridge-grandma").frame(width:56,height:62)
            default: QuestArt("dino-bronto").frame(width:91,height:67)
            }
        }
        .padding(.horizontal,7)
        .background(QuestInk.pearl,in:Capsule())
        .shadow(color:.black.opacity(0.25),radius:4,y:3)
        .scaleEffect(theme.rules.variant == 0 ? 0.93 : 0.74)
        .position(x:game.mirrored ? 84 : 276,y:32)
        .transition(reduced ? .identity : .scale.combined(with:.opacity))
    }

    // The silhouettes are drawn bone by bone. The brush removes a separate
    // mask above this layer, so the exposed pieces remain where they were.
    private var fossil: some View {
        Canvas { context, _ in
            if game.mirrored {
                context.translateBy(x:360,y:0)
                context.scaleBy(x:-1,y:1)
            }
            let ivory = QuestInk.pearl
            let shade = Color(red:0.92,green:0.75,blue:0.54)
            func oval(_ x: Double,_ y: Double,_ w: Double,_ h: Double,_ color: Color) {
                let rect = CGRect(x:x-w/2,y:y-h/2,width:w,height:h)
                context.fill(Path(ellipseIn:rect),with:.color(color))
            }
            func bone(_ start: CGPoint,_ end: CGPoint,_ size: Double = 9) {
                var path = Path()
                path.move(to:start); path.addLine(to:end)
                context.stroke(path,with:.color(shade),style:StrokeStyle(lineWidth:size+3,lineCap:.round))
                context.stroke(path,with:.color(ivory),style:StrokeStyle(lineWidth:size,lineCap:.round))
                for p in [start,end] { oval(p.x,p.y,size+4,size+4,ivory) }
            }
            func rib(_ x: Double,_ y: Double,_ span: Double,_ bend: Double) {
                var path = Path()
                path.move(to:CGPoint(x:x,y:y))
                path.addQuadCurve(to:CGPoint(x:x+bend*0.36,y:y+span),
                                  control:CGPoint(x:x+bend,y:y+span/2))
                context.stroke(path,with:.color(ivory),style:StrokeStyle(lineWidth:9,lineCap:.round))
            }
            func skull(_ x: Double,_ y: Double) {
                oval(x,y+3,60,46,shade)
                oval(x,y,60,46,ivory)
                oval(x-22,y+6,35,22,ivory)
                oval(x-6,y-4,16,18,QuestInk.deep)
                oval(x-30,y+3,6,6,QuestInk.deep)
                oval(x+13,y+8,10,12,shade)
            }
            switch theme.rules.variant {
            case 1:
                bone(CGPoint(x:82,y:123),CGPoint(x:275,y:123),13)
                for i in 0..<8 {
                    let x = 108.0 + Double(i)*20
                    let height = 50.0-Double(abs(2-i))*6
                    rib(x,118,-height,24)
                    rib(x,128,height,24)
                }
                for d in [-1.0,1.0] {
                    bone(CGPoint(x:269,y:123),CGPoint(x:317,y:123+d*41),10)
                    bone(CGPoint(x:317,y:123+d*41),CGPoint(x:310,y:123+d*7),7)
                }
                skull(72,123)
            case 2:
                for d in [-1.0,1.0] {
                    bone(CGPoint(x:132,y:122+28*d),CGPoint(x:101,y:122+67*d),15)
                    bone(CGPoint(x:225,y:122+26*d),CGPoint(x:270,y:122+63*d),13)
                }
                bone(CGPoint(x:79,y:122),CGPoint(x:300,y:122),14)
                for i in 0..<7 {
                    let x = 116.0+Double(i)*22
                    let h = 58.0-Double(abs(i-3))*9
                    rib(x,117,-h,16)
                    rib(x,127,h,16)
                }
                context.stroke(Path(ellipseIn:CGRect(x:101,y:64,width:164,height:116)),
                               with:.color(ivory),lineWidth:9)
                skull(68,122)
            default:
                for i in 0..<4 {
                    let x = 80.0 + Double(i)*12, y = 75.0 + Double(i)*12
                    bone(CGPoint(x:x,y:y),CGPoint(x:x+8,y:y+9),12)
                }
                bone(CGPoint(x:124,y:115),CGPoint(x:218,y:115),15)
                for i in 0..<5 {
                    rib(128.0+Double(i)*18,118,39.0-Double(abs(i-2))*5,21)
                }
                for x in [115.0,213.0] {
                    bone(CGPoint(x:x,y:128),CGPoint(x:x+6,y:157),15)
                    bone(CGPoint(x:x+5,y:168),CGPoint(x:x,y:194),14)
                    bone(CGPoint(x:x,y:196),CGPoint(x:x-20,y:196),9)
                }
                for i in 0..<5 {
                    let x = 220.0+Double(i)*19, y = 116.0-Double(i*i)
                    bone(CGPoint(x:x,y:y),CGPoint(x:x+13,y:y-Double(i)*2),11-Double(i))
                }
                skull(65,73)
            }
        }
        .shadow(color:.black.opacity(0.44),radius:2,y:4)
    }
}
#endif
