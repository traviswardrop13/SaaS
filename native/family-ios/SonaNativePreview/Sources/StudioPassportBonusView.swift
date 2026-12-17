#if DEBUG || SONA_STUDIO
import SwiftUI

/// The challenge opens only from an earned island. A new round reuses that
/// island's illustrated cast, coloring and treasures. No activity is created.
@MainActor struct StudioPassportBonusView: View {
    static let names = ["Treasure trail","Sky lights","Make a nest"]
    let index: Int
    let activity: StudioActivity
    let paint: StudioPaints
    let simple: Bool
    let leave, win: () -> Void
    @State private var stage: Int
    @State private var finished = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(index: Int, activity: StudioActivity, paint: StudioPaints, simple: Bool,
         round: Int, leave: @escaping () -> Void, win: @escaping () -> Void) {
        self.index = index
        self.activity = activity
        self.paint = paint
        self.simple = simple
        self.leave = leave
        self.win = win
        _stage = State(initialValue:round)
    }

    private var seed: Int { activity.islandSeed &+ (stage &* 263) }
    private var picture: String {
        let options = activity.islandPictures
        return options[stage % options.count]
    }

    var body: some View {
        VStack(spacing:15) {
            HStack {
                Button(action:leave) {
                    Label("My world",systemImage:"chevron.left")
                        .font(.system(.headline,design:.rounded).weight(.heavy))
                        .foregroundStyle(SonaPalette.teal)
                        .frame(minHeight:44)
                }
                .buttonStyle(SonaPressStyle())
                .accessibilityIdentifier("studio-island-close-bonus")
                Spacer(minLength:6)
                StudioVehicle(picture:picture, paints:paint[picture] ?? [:], palette:activity.worldDesign.colors,
                              filled:true,decals:activity.decals)
                    .frame(width:78,height:52)
                    .accessibilityHidden(true)
            }
            Text(Self.names[index])
                .font(.system(.largeTitle,design:.rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal:false,vertical:true)
            Group {
                if finished { celebration }
                else if index == 0 {
                    PassportTrailBoard(activity:activity,seed:seed,simple:simple,win:complete)
                } else if index == 1 {
                    PassportLightsBoard(activity:activity,seed:seed,simple:simple,win:complete)
                } else {
                    PassportNestBoard(activity:activity,seed:seed,simple:simple,win:complete)
                }
            }.id(stage)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth:440)
        .accessibilityIdentifier("studio-island-puzzle-\(index)")
    }

    private var celebration: some View {
        VStack(spacing:16) {
            ZStack {
                GeometryReader { geo in
                    Image("customize-" + activity.world).resizable().scaledToFill()
                        .frame(width:geo.size.width,height:geo.size.height).clipped()
                }
                LinearGradient(colors:[.black.opacity(0.04),.black.opacity(0.29)],startPoint:.top,endPoint:.bottom)
                StudioPassportBuddy(activity:activity,pose:"cheer")
                    .frame(width:172,height:185)
                    .shadow(color:.black.opacity(0.20),radius:6,y:4)
                HStack {
                    ForEach(0..<2,id:\.self) { i in
                        StudioIslandToken(prize:StudioIslandPrize.order(for:activity)[i == 0 ? index*2 : index])
                            .frame(width:52,height:52)
                            .rotationEffect(.degrees(i == 0 ? -10 : 10))
                            .offset(y:i == 0 ? -54 : 54)
                            .shadow(color:.black.opacity(0.24),radius:4,y:3)
                        if i == 0 { Spacer() }
                    }
                }.padding(20)
            }
            .frame(maxWidth:.infinity,minHeight:236,maxHeight:236)
            .clipShape(RoundedRectangle(cornerRadius:26))
            .accessibilityHidden(true)
            Text(["You found the way home!","Every star is shining!","Your buddy has a nest!"][index])
                .font(.system(.title2,design:.rounded).weight(.heavy))
                .fixedSize(horizontal:false,vertical:true)
                .accessibilityAddTraits(.isHeader)
            Button {
                stage = (stage + 1) % 1_000_000
                finished = false
            } label: {
                Label("Play again",systemImage:"arrow.clockwise")
                    .font(.system(.headline,design:.rounded).weight(.heavy))
                    .frame(maxWidth:.infinity,minHeight:52)
                    #if os(iOS)
                    .modifier(EchoAction())
                    #else
                    .foregroundStyle(.white).background(SonaPalette.teal,in:RoundedRectangle(cornerRadius:17))
                    #endif
            }.buttonStyle(SonaPressStyle())
            Button("Back to my island",action:leave)
                .font(.headline).frame(minHeight:44)
                .foregroundStyle(SonaPalette.teal)
                .buttonStyle(SonaPressStyle())
        }
    }

    private func complete() {
        guard !finished else { return }
        withAnimation(reduced ? nil : .easeInOut(duration:0.26)) { finished = true }
        win()
    }
}

private struct PassportPuzzleCaption: View {
    let detail: String
    let message: String
    var body: some View {
        VStack(spacing:8) {
            Text(detail)
                .font(.system(.body,design:.rounded).weight(.semibold))
                .foregroundStyle(SonaPalette.muted)
                .fixedSize(horizontal:false,vertical:true)
            Text(message)
                .font(.system(.headline,design:.rounded).weight(.heavy))
                .foregroundStyle(SonaPalette.teal)
                .fixedSize(horizontal:false,vertical:true)
        }.accessibilityElement(children:.combine)
    }
}

private struct PassportPuzzleHelp: View {
    let canUndo: Bool
    let undo, hint: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Group {
            if typeSize.isAccessibilitySize { VStack(spacing:8) { controls } }
            else { HStack(spacing:12) { controls } }
        }
        .buttonStyle(SonaPressStyle())
        .font(.system(.headline,design:.rounded).weight(.heavy))
        .foregroundStyle(SonaPalette.teal)
    }

    @ViewBuilder private var controls: some View {
        Button(action:undo) {
            Label("Undo",systemImage:"arrow.uturn.backward")
                .frame(maxWidth:.infinity,minHeight:48)
                .background(.white,in:RoundedRectangle(cornerRadius:16))
        }
        .disabled(!canUndo)
        .opacity(canUndo ? 1 : 0.55)
        .accessibilityIdentifier("studio-island-undo")
        Button(action:hint) {
            Label("Hint",systemImage:"lightbulb.fill")
                .frame(maxWidth:.infinity,minHeight:48)
                .background(SonaPalette.mint,in:RoundedRectangle(cornerRadius:16))
        }
        .accessibilityHint("Show the next helpful move.")
        .accessibilityIdentifier("studio-island-hint")
    }
}

private struct PassportPuzzleScene<Content: View>: View {
    let activity: StudioActivity
    let ratio: CGFloat
    let night: Bool
    let content: (CGSize) -> Content

    init(_ activity: StudioActivity, ratio: CGFloat = 1, night: Bool = false,
         @ViewBuilder content: @escaping (CGSize) -> Content) {
        self.activity = activity
        self.ratio = ratio
        self.night = night
        self.content = content
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment:.topLeading) {
                Image("customize-" + activity.world).resizable().scaledToFill()
                    .frame(width:size.width,height:size.height).clipped().accessibilityHidden(true)
                if night {
                    LinearGradient(colors:[.indigo.opacity(0.85),Color(red:0.09,green:0.12,blue:0.34).opacity(0.92)],
                                   startPoint:.top,endPoint:.bottom)
                } else { Color.black.opacity(0.10) }
                content(size)
            }
            .frame(width:size.width,height:size.height)
            .clipShape(RoundedRectangle(cornerRadius:25))
            .overlay(RoundedRectangle(cornerRadius:25).strokeBorder(.white,lineWidth:3))
            .shadow(color:.black.opacity(0.10),radius:4,y:4)
        }.aspectRatio(ratio,contentMode:.fit)
    }
}

@MainActor private struct PassportTrailBoard: View {
    let activity: StudioActivity
    let win: () -> Void
    @State private var path: StudioPassportTrail
    @State private var highlighted: Int?
    @State private var feedback: String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var board

    init(activity: StudioActivity,seed: Int,simple: Bool,win: @escaping () -> Void) {
        self.activity = activity
        self.win = win
        _path = State(initialValue:StudioPassportTrail(seed:seed,simple:simple))
    }

    private var prizes: [StudioIslandPrize] { StudioIslandPrize.order(for:activity) }
    private var status: String {
        if let feedback { return feedback }
        let count = path.collected.count
        return count < path.gifts.count ? "\(count) of \(path.gifts.count) treasures" : "Find your way to the little house!"
    }

    var body: some View {
        VStack(spacing:16) {
            PassportPuzzleCaption(detail:"Tap a nearby stone or drag your buddy. Get every treasure, then go home.",message:status)
            PassportPuzzleScene(activity) { size in
                let step = (size.width - 20) / CGFloat(path.size)
                ZStack(alignment:.topLeading) {
                    stones(step)
                    StudioPassportBuddy(activity:activity,pose:"rest")
                        .frame(width:step*0.89,height:step*0.92)
                        .contentShape(Rectangle())
                        .shadow(color:.black.opacity(0.22),radius:2,y:2)
                        .gesture(DragGesture(minimumDistance:4,coordinateSpace:.named(board)).onChanged { drag in
                            let x = Int(floor((drag.location.x - 10) / step))
                            let y = Int(floor((drag.location.y - 10) / step))
                            if (0..<path.size).contains(x), (0..<path.size).contains(y) {
                                let destination = y*path.size+x
                                if path.choices.contains(destination) { move(destination) }
                            }
                        })
                        .position(center(path.current,step))
                        .accessibilityHidden(true)
                }
                .frame(width:size.width,height:size.height,alignment:.topLeading)
                .coordinateSpace(name:board)
            }
            PassportPuzzleHelp(canUndo:path.canUndo,undo:{
                path.undo(); feedback = nil; highlighted = nil
            },hint:{
                guard let next = path.hint else { return }
                highlighted = next
                let delta = next - path.current
                feedback = "Go " + (delta == 1 ? "right." : delta == -1 ? "left." : delta > 0 ? "down." : "up.")
            })
        }
    }

    private func center(_ cell: Int, _ width: CGFloat) -> CGPoint {
        CGPoint(x:10 + (CGFloat(cell%path.size)+0.5)*width,y:10 + (CGFloat(cell/path.size)+0.5)*width)
    }

    @ViewBuilder private func stones(_ width: CGFloat) -> some View {
        ForEach(0..<(path.size*path.size),id:\.self) { tile in
            let rock = path.rocks.contains(tile), active = path.choices.contains(tile)
            let focus = highlighted == tile
            Button { move(tile) } label: {
                ZStack {
                    RoundedRectangle(cornerRadius:width*0.24)
                        .fill(rock ? Color(red:0.31,green:0.35,blue:0.43) :
                            focus ? SonaPalette.yellow : active ? .white : SonaPalette.paper.opacity(0.72))
                        .overlay(RoundedRectangle(cornerRadius:width*0.24)
                            .strokeBorder(active ? SonaPalette.teal : .clear,lineWidth:2.7))
                        .padding(2.5)
                    if rock {
                        if #available(iOS 16.0, *) {
                            Image(systemName:"mountain.2.fill").font(.system(size:width*0.43)).foregroundStyle(.white)
                        } else {
                            Image(systemName:"triangle.fill").font(.system(size:width*0.43)).foregroundStyle(.white)
                        }
                    } else if tile == path.home {
                        Image(systemName:"house.fill").font(.system(size:width*0.46))
                            .foregroundStyle(SonaPalette.teal)
                    } else if let i = path.gifts.firstIndex(of:tile), !path.collected.contains(tile) {
                        StudioIslandToken(prize:prizes[i]).frame(width:width*0.70,height:width*0.70)
                    } else if path.trail.contains(tile) {
                        Circle().fill(SonaPalette.teal.opacity(0.55)).frame(width:width*0.21,height:width*0.21)
                    }
                    if focus {
                        Image(systemName:"arrow.down.circle.fill")
                            .foregroundStyle(SonaPalette.teal).font(.system(size:width*0.33))
                            .background(.white,in:Circle()).offset(y:-width*0.32)
                    }
                }
                .frame(width:width,height:width)
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
            .accessibilityLabel(Text(label(tile)))
            .accessibilityHint(active ? "Move here." : "Choose a neighboring stone.")
            .accessibilityIdentifier("studio-trail-\(tile)")
            .position(center(tile,width))
        }
    }

    private func label(_ tile: Int) -> String {
        let location = "Row \(tile/path.size+1), column \(tile%path.size+1). "
        if tile == path.current { return location + "Your buddy." }
        if path.rocks.contains(tile) { return location + "Mountain." }
        if tile == path.home { return location + "Home." }
        if let i = path.gifts.firstIndex(of:tile), !path.collected.contains(tile) { return location + prizes[i].name }
        return location + "Stone."
    }

    private func move(_ tile: Int) {
        var won = false
        withAnimation(reduced ? nil : .easeInOut(duration:0.14)) {
            if path.step(tile) {
                feedback = tile == path.home && !path.solved ? "Find the other treasures first." : nil
                highlighted = nil
                won = path.solved
            } else {
                feedback = path.rocks.contains(tile) ? "Go around the mountain." : "Try a stone next to your buddy."
            }
        }
        if won { win() }
    }
}

@MainActor private struct PassportLightsBoard: View {
    let activity: StudioActivity
    let win: () -> Void
    @State private var lights: StudioPassportLights
    @State private var highlighted: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(activity: StudioActivity,seed: Int,simple: Bool,win: @escaping () -> Void) {
        self.activity = activity
        self.win = win
        _lights = State(initialValue:StudioPassportLights(seed:seed,simple:simple))
    }

    private var detail: String {
        lights.simple ? "Tap the sleeping stars to wake them up." :
            "Light all nine stars. Tapping one also flips its neighbors above, below and beside it."
    }
    private var status: String {
        if let i = highlighted { return "Try row \(i/3+1), column \(i%3+1)." }
        return "\(lights.lit.count) of 9 stars shining"
    }

    var body: some View {
        VStack(spacing:16) {
            PassportPuzzleCaption(detail:detail,message:status)
            PassportPuzzleScene(activity,night:true) { size in
                let length = (size.width-24)/3
                Canvas { canvas, box in
                    for i in 0..<70 {
                        let x = box.width * CGFloat((activity.islandSeed + i*43)%97)/97
                        let y = box.height * CGFloat((activity.islandSeed + i*59)%101)/101
                        let d: CGFloat = i.isMultiple(of:5) ? 4 : 2
                        canvas.fill(Path(ellipseIn:.init(x:x,y:y,width:d,height:d)),with:.color(.white.opacity(0.45)))
                    }
                    if !lights.simple {
                        for i in 0..<3 {
                            let d = 12 + (CGFloat(i)+0.5)*length
                            var wire = Path()
                            wire.move(to:.init(x:d,y:12+length/2))
                            wire.addLine(to:.init(x:d,y:box.height-12-length/2))
                            wire.move(to:.init(x:12+length/2,y:d))
                            wire.addLine(to:.init(x:box.width-12-length/2,y:d))
                            canvas.stroke(wire,with:.color(.white.opacity(0.6)),style:StrokeStyle(lineWidth:2,dash:[5,4]))
                        }
                    }
                }.accessibilityHidden(true)
                ForEach(0..<9,id:\.self) { i in
                    light(i,length:length)
                        .position(x:12 + (CGFloat(i%3)+0.5)*length,y:12 + (CGFloat(i/3)+0.5)*length)
                }
            }
            PassportPuzzleHelp(canUndo:lights.canUndo,undo:{
                lights.undo(); highlighted = nil
            },hint:{ highlighted = lights.hint })
        }
    }

    private func light(_ i: Int, length: CGFloat) -> some View {
        let on = lights.lit.contains(i)
        let nearby = highlighted.map { lights.affected($0).contains(i) } ?? false
        return Button {
            withAnimation(reduced ? nil : .spring(response:0.38,dampingFraction:0.66)) {
                highlighted = nil
                _ = lights.toggle(i)
            }
            if lights.solved { win() }
        } label: {
            ZStack {
                Circle().fill(on ? SonaPalette.yellow.opacity(0.22) : Color.black.opacity(0.32)).padding(6)
                if nearby {
                    Circle().strokeBorder(.white.opacity(highlighted == i ? 1 : 0.45),
                                          lineWidth:highlighted == i ? 4 : 1.5).padding(4)
                }
                StudioIslandToken(prize:.star)
                    .frame(width:length*0.73,height:length*0.73)
                    .saturation(on ? 1 : 0)
                    .brightness(on ? 0.06 : -0.40)
                    .scaleEffect(on ? 1 : 0.78)
                    .rotationEffect(.degrees(on || reduced ? 0 : -16))
                    .shadow(color:on ? .yellow.opacity(0.68) : .clear,radius:8)
                if !on {
                    Image(systemName:"moon.zzz.fill").foregroundStyle(.white)
                        .font(.system(size:length*0.18,weight:.bold))
                }
                if highlighted == i {
                    Image(systemName:"hand.point.up.left.fill").font(.title2)
                        .foregroundStyle(.white).offset(x:length*0.24,y:length*0.24)
                }
            }
            .frame(width:length,height:length).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityLabel(Text("Row \(i/3+1), column \(i%3+1)"))
        .accessibilityValue(Text(on ? "Shining" : "Sleeping"))
        .accessibilityHint(lights.simple ? "Flip this star." : "Flip this star and its neighbors.")
        .accessibilityIdentifier("studio-lights-\(i)")
    }
}

@MainActor private struct PassportNestBoard: View {
    let activity: StudioActivity
    let win: () -> Void
    @State private var nest: StudioPassportNest
    @State private var selected: Int?
    @State private var tip: StudioPassportNest.Hop?
    @State private var message: String?
    @GestureState private var lifting: Lift?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var board
    private struct Lift { let source: Int; let position: CGPoint }

    init(activity: StudioActivity,seed: Int,simple: Bool,win: @escaping () -> Void) {
        self.activity = activity
        self.win = win
        _nest = State(initialValue:StudioPassportNest(seed:seed,simple:simple))
    }

    private var status: String {
        if let message { return message }
        if let tip { return "Move from \(tip.from+1) to \(tip.to+1)." }
        if selected != nil { return "Where should this ring go?" }
        return "Move the rings to post \(nest.home+1)."
    }

    var body: some View {
        VStack(spacing:16) {
            PassportPuzzleCaption(
                detail:"Build a nest for your " + activity.buddy + ". Drag a top ring or tap two posts. Small rings go on top.",
                message:status)
            PassportPuzzleScene(activity,ratio:1.05) { size in
                let width = (size.width - 20)/3
                ZStack(alignment:.topLeading) {
                    RoundedRectangle(cornerRadius:22)
                        .fill(Color(red:0.83,green:0.48,blue:0.25)).frame(width:size.width,height:size.height*0.24)
                        .offset(y:size.height*0.78)
                        .accessibilityHidden(true)
                    StudioPassportBuddy(activity:activity,pose:"peek")
                        .frame(width:width,height:size.height*0.32)
                        .position(x:center(nest.home,width),y:size.height*0.20)
                        .shadow(color:.black.opacity(0.18),radius:4,y:3)
                    ForEach(0..<3,id:\.self) { post in
                        tower(post,width:width,size:size)
                            .position(x:center(post,width),y:size.height*0.63)
                    }
                    if let lifting, let disk = nest.towers[lifting.source].last {
                        ring(disk,width:width).position(lifting.position)
                            .shadow(color:.black.opacity(0.28),radius:5,y:3)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .frame(width:size.width,height:size.height,alignment:.topLeading)
                .coordinateSpace(name:board)
            }
            PassportPuzzleHelp(canUndo:nest.canUndo,undo:{
                nest.undo(); clear()
            },hint:{
                clear()
                tip = nest.hint
                selected = tip?.from
            })
        }
    }

    private func center(_ post: Int, _ width: CGFloat) -> CGFloat { 10 + (CGFloat(post)+0.5)*width }

    private func tower(_ post: Int,width: CGFloat,size: CGSize) -> some View {
        let top = nest.towers[post].last
        let active = (lifting?.source ?? selected) == post
        let goal = tip?.to == post
        return Button {
            if let selected { move(selected,post) }
            else if top != nil { selected = post; message = nil }
            else { message = "Pick a ring first." }
        } label: {
            VStack(spacing:6) {
                ZStack(alignment:.bottom) {
                    RoundedRectangle(cornerRadius:13)
                        .fill(goal ? SonaPalette.yellow.opacity(0.72) : active ? .white.opacity(0.60) : .clear)
                        .overlay(RoundedRectangle(cornerRadius:13)
                            .strokeBorder(active || goal ? Color.white : .clear,lineWidth:3))
                        .padding(2)
                    Capsule().fill(Color(red:0.62,green:0.37,blue:0.22))
                        .overlay(Capsule().strokeBorder(Color(red:0.38,green:0.23,blue:0.16),lineWidth:2))
                        .frame(width:width*0.18,height:size.height*0.37)
                    Capsule().fill(nest.home == post ? SonaPalette.yellow : SonaPalette.paper)
                        .overlay(Capsule().strokeBorder(SonaPalette.ink.opacity(0.55),lineWidth:2))
                        .frame(width:width*0.97,height:width*0.17)
                    VStack(spacing:1) {
                        ForEach(nest.towers[post].reversed(),id:\.self) { disk in
                            ring(disk,width:width)
                                .opacity(lifting?.source == post && disk == top ? 0.22 : 1)
                                .offset(y:active && top == disk && !reduced ? -7 : 0)
                        }
                    }.padding(.bottom,width*0.15)
                }
                .frame(width:width,height:size.height*0.43)
                HStack(spacing:3) {
                    if post == nest.home { Image(systemName:"house.fill") }
                    Text(String(post+1))
                }
                .font(.system(size:18,weight:.heavy,design:.rounded))
                .foregroundStyle(SonaPalette.ink)
                .padding(.horizontal,9).frame(minHeight:34)
                .background(nest.home == post ? SonaPalette.yellow : SonaPalette.paper,in:Capsule())
            }
            .frame(width:width)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(DragGesture(minimumDistance:8,coordinateSpace:.named(board))
            .updating($lifting) { drag, value, _ in
                if top != nil { value = Lift(source:post,position:drag.location) }
            }
            .onEnded { drag in
                let destination = Int(floor((drag.location.x - 10) / width))
                guard top != nil, (0..<3).contains(destination), drag.location.y > 0, drag.location.y < size.height else { return }
                move(post,destination)
            })
        .accessibilityLabel(Text(post == nest.home ? "Home post \(post+1)" : "Post \(post+1)"))
        .accessibilityValue(Text(nest.towers[post].isEmpty ? "Empty" :
            nest.towers[post].map { ["","Small","Medium","Large"][$0] }.joined(separator:", ")))
        .accessibilityHint(selected == nil ? "Pick up the top ring." : "Put the selected ring on this post.")
        .accessibilityAddTraits(active ? [.isSelected] : [])
        .accessibilityIdentifier("studio-nest-\(post)")
    }

    private func ring(_ number: Int,width: CGFloat) -> some View {
        let color = StudioArt.color(activity.worldDesign.colors,[0,2,1,3][number])
        return Capsule()
            .fill(LinearGradient(colors:[.white.opacity(0.84),color,color],startPoint:.top,endPoint:.bottom))
            .background(color,in:Capsule())
            .overlay(Capsule().strokeBorder(SonaPalette.ink.opacity(0.74),lineWidth:2))
            .overlay(HStack(spacing:3) {
                ForEach(0..<number,id:\.self) { _ in
                    Circle().fill(.white.opacity(0.9)).frame(width:width*0.058,height:width*0.058)
                }
            })
            .frame(width:width*(0.31 + CGFloat(number)*0.20),height:width*0.25)
    }

    private func clear() {
        selected = nil; message = nil; tip = nil
    }

    private func move(_ from: Int,_ to: Int) {
        clear()
        guard from != to else { return }
        withAnimation(reduced ? nil : .spring(response:0.35,dampingFraction:0.7)) {
            if !nest.move(from:from,to:to) { message = "That ring is too large. Try another post." }
        }
        if nest.solved { win() }
    }
}
#endif
