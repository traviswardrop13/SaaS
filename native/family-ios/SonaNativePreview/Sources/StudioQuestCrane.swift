#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct QuestConstruction: View {
    let theme: QuestTheme
    let onReady: (Bool) -> Void
    @State private var crane: QuestCrane
    @State private var missed = false
    @GestureState private var tilt: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(theme: QuestTheme, onReady: @escaping (Bool) -> Void) {
        self.theme = theme; self.onReady = onReady
        _crane = State(initialValue:QuestCrane(theme.rules))
    }

    private var title: String {
        switch theme.rules.variant {
        case 1: return crane.solved ? "All aboard!" : "Build a bridge"
        case 2: return crane.solved ? "Robot online!" : "Build a robot"
        default: return crane.solved ? "Welcome home!" : "Build a castle"
        }
    }

    private var direction: String {
        guard let piece = crane.held else { return "Every piece fits!" }
        if crane.aligned { return "Right over the spot! Lower the hook." }
        let side = piece.x > crane.hook ? "right" : "left"
        if missed { return "A little farther \(side). Follow the dotted line." }
        return "Slide \(side) to the outline, then lower the hook."
    }

    var body: some View {
        VStack(spacing:11) {
            QuestHeading(theme:theme,title:title,detail:direction,progress:crane.progress)
            QuestStage {
                landscape
                ForEach(Array(crane.pieces.enumerated()), id:\.element.id) { i, piece in
                    let carrying = i == crane.fixed + crane.progress
                    if i < crane.fixed + crane.progress || carrying {
                        cargo(piece,carrying:carrying)
                    }
                }
                if let piece = crane.held {
                    guides(piece)
                    gantry
                    trolley
                    QuestTouchSurface(input:steering)
                } else {
                    ribbon
                }
            }
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(crane.solved ? title : "Crane position")
            .accessibilityValue(direction)
            .accessibilityAdjustableAction { adjustment in
                move(adjustment == .increment ? 1 : -1)
            }
            .accessibilityAction(named:"Line up the hook") { centerHook() }
            if !crane.solved {
                HStack(spacing:9) {
                    QuestControl(title:"Move left",symbol:"arrow.left",compact:true) { move(-1) }
                    QuestControl(title:"Lower",symbol:"arrow.down.to.line",selected:crane.aligned) { lower() }
                        .accessibilityIdentifier("quest-crane-lower")
                    QuestControl(title:"Line up the hook",symbol:"scope",compact:true) { centerHook() }
                        .accessibilityHint("Move the piece above its outline")
                    QuestControl(title:"Move right",symbol:"arrow.right",compact:true) { move(1) }
                }
            }
        }
        .onChange(of:crane.solved,perform:onReady)
    }

    private var steering: some Gesture {
        DragGesture(minimumDistance:4)
            .updating($tilt) { value, swing, _ in
                if !reduced {
                    swing = min(9,max(-9,(value.predictedEndTranslation.width - value.translation.width)/12))
                }
            }
            .onChanged { value in
                guard abs(value.translation.width) >= abs(value.translation.height) else { return }
                crane.dragTrolley(value.location.x)
                missed = false
            }
    }

    private func move(_ delta: Int) {
        withAnimation(reduced ? nil : .easeOut(duration:0.13)) {
            missed = false
            crane.nudge(delta)
        }
    }

    private func centerHook() {
        guard let x = crane.held?.x else { return }
        withAnimation(reduced ? nil : .easeOut(duration:0.25)) {
            missed = false
            crane.aim(x)
        }
    }

    private func lower() {
        withAnimation(reduced ? nil : .spring(response:0.46,dampingFraction:0.79)) {
            missed = !crane.drop()
        }
    }

    private var landscape: some View {
        ZStack {
            Image(theme.backdrop).resizable().scaledToFill().frame(width:360,height:240)
            QuestWeather(scene:theme.scene)
            LinearGradient(colors:[.white.opacity(0.04),QuestInk.deep.opacity(0.40)],startPoint:.top,endPoint:.bottom)
            if theme.rules.variant == 1 {
                LinearGradient(colors:[QuestInk.aqua,QuestInk.sea],startPoint:.top,endPoint:.bottom)
                    .frame(height:55).position(x:180,y:220)
                ForEach(0..<15,id:\.self) { i in
                    Capsule().fill(.white.opacity(0.48))
                        .frame(width:CGFloat(9+i%4*6),height:2)
                        .position(x:CGFloat((i*187)%358),y:CGFloat(195+i*17%42))
                }
                QuestArt("bridge-ducks").frame(width:53,height:26).position(x:180,y:215)
            } else {
                QuestArt("lighthouse-ledge",fill:true).frame(width:360,height:36)
                    .clipped().position(x:180,y:235)
                QuestArt("bridge-moss").frame(width:81,height:39).position(x:28,y:230)
                QuestArt("bridge-blossom").frame(width:39,height:33).position(x:339,y:222)
            }
            if theme.rules.variant == 2 {
                theme.motif.frame(width:66,height:52).padding(4)
                    .background(.white.opacity(0.86),in:RoundedRectangle(cornerRadius:16))
                    .rotationEffect(.degrees(-7)).position(x:54,y:180)
            }
        }
        .frame(width:360,height:240)
        .clipped()
    }

    @ViewBuilder private func cargo(_ piece: QuestCrane.Piece, carrying: Bool) -> some View {
        let x = carrying ? crane.hook : piece.x
        let y = carrying ? 55 + piece.height/2 : piece.y
        Group {
            switch piece.id {
            case "pier-left","pier-right":
                ZStack {
                    RoundedRectangle(cornerRadius:8)
                        .fill(LinearGradient(colors:[.white,theme.color(4),theme.color(2)],startPoint:.leading,endPoint:.trailing))
                    VStack(spacing:7) {
                        ForEach(0..<4,id:\.self) { _ in
                            Capsule().fill(QuestInk.deep.opacity(0.26)).frame(height:4)
                        }
                    }
                }
            case "deck-left","deck-right":
                ZStack {
                    RoundedRectangle(cornerRadius:7).fill(theme.color(6))
                    HStack(spacing:2) {
                        ForEach(0..<5,id:\.self) { _ in
                            Image(systemName:"xmark").font(.system(size:21,weight:.heavy))
                        }
                    }.foregroundStyle(QuestInk.gold)
                    VStack { Capsule().fill(QuestInk.gold).frame(height:5); Spacer()
                             Capsule().fill(theme.color(0)).frame(height:6) }
                }
            case "train":
                QuestArt("train-engine-coach-v1")
            default:
                QuestArt(piece.id)
            }
        }
        .frame(width:piece.width,height:piece.height)
        .shadow(color:QuestInk.deep.opacity(0.35),radius:carrying ? 6 : 2,y:4)
        .rotationEffect(.degrees(carrying ? Double(tilt) : 0),anchor:.top)
        .animation(reduced ? nil : .spring(response:0.36,dampingFraction:0.56),value:tilt)
        .position(x:x,y:y)
        .transition(reduced ? .identity : .opacity.combined(with:.scale(scale:0.8)))
    }

    private func guides(_ piece: QuestCrane.Piece) -> some View {
        let ink = crane.aligned ? QuestInk.aqua : QuestInk.gold
        return ZStack {
            Path { line in
                line.move(to:CGPoint(x:crane.hook,y:56+piece.height))
                line.addLine(to:CGPoint(x:crane.hook,y:piece.y+piece.height/2))
            }
            .stroke(.white,style:StrokeStyle(lineWidth:3,lineCap:.round,dash:[3,6]))
            ZStack {
                RoundedRectangle(cornerRadius:10).fill(QuestInk.deep.opacity(0.54))
                RoundedRectangle(cornerRadius:10)
                    .strokeBorder(ink,style:StrokeStyle(lineWidth:3,lineCap:.round,dash:[5,5]))
                Image(systemName:crane.aligned ? "checkmark.circle.fill" : "arrow.down.circle.fill")
                    .font(.system(size:23,weight:.bold))
                    .foregroundStyle(ink)
            }
            .frame(width:piece.width+4,height:piece.height+4)
            .position(x:piece.x,y:piece.y)
        }
        .shadow(color:QuestInk.deep.opacity(0.55),radius:2,y:1)
    }

    private var gantry: some View {
        ZStack {
            Rectangle().fill(QuestInk.deep).frame(width:360,height:23)
            HStack(spacing:7) {
                ForEach(0..<22,id:\.self) { i in
                    Rectangle().fill(QuestInk.gold).frame(width:5,height:24)
                        .rotationEffect(.degrees(i%2 == 0 ? 34 : -34))
                }
            }
            VStack {
                Rectangle().fill(QuestInk.pearl).frame(height:3)
                Spacer()
                Rectangle().fill(QuestInk.gold).frame(height:5)
            }
            .frame(width:360,height:27)
        }
        .frame(width:360,height:27)
        .position(x:180,y:16)
    }

    private var trolley: some View {
        ZStack {
            Path { cable in
                cable.move(to:CGPoint(x:crane.trolley,y:24))
                cable.addLine(to:CGPoint(x:crane.hook,y:54))
            }
            .stroke(QuestInk.deep,lineWidth:5)
            Circle().fill(QuestInk.gold).overlay(Circle().strokeBorder(QuestInk.deep,lineWidth:3))
                .frame(width:14,height:14).position(x:crane.hook,y:54)
            HStack(spacing:3) {
                Image(systemName:"arrow.left.and.right").font(.system(size:13,weight:.black))
                Text(theme.step.item).font(.system(size:16))
            }.foregroundStyle(QuestInk.deep)
                .frame(width:48,height:27)
                .background(QuestInk.gold,in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(.white,lineWidth:2))
                .position(x:crane.trolley,y:23)
            if crane.wind != 0 {
                Image(systemName:"wind").font(.system(size:15,weight:.bold))
                    .scaleEffect(x:crane.wind < 0 ? -1 : 1,y:1)
                    .foregroundStyle(.white).padding(5)
                    .background(QuestInk.deep.opacity(0.78),in:Capsule())
                    .position(x:crane.hook < 180 ? 308 : 52,y:53)
            }
        }
    }

    private var ribbon: some View {
        ZStack {
            theme.buddy(true).frame(width:78,height:75).position(x:63,y:54)
            Text(theme.prize).font(.system(size:41))
                .padding(8).background(QuestInk.pearl,in:Circle()).position(x:294,y:53)
            if let top = crane.pieces.last {
                if theme.rules.variant == 0 {
                    QuestArt("castle-flags-v1").frame(width:66,height:47).position(x:top.x,y:105)
                } else if theme.rules.variant == 2 {
                    QuestArt("robot-antenna-v1").frame(width:21,height:26).position(x:top.x,y:72)
                }
            }
        }
        .shadow(color:QuestInk.deep.opacity(0.3),radius:3,y:2)
    }
}
#endif
