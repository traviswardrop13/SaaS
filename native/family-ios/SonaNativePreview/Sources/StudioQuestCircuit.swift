#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct QuestSwitchboard: View {
    let theme: QuestTheme
    let onReady: (Bool) -> Void
    @State private var game: QuestCircuit
    @State private var guided = false
    @State private var history: [QuestCircuit] = []
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(theme: QuestTheme, onReady: @escaping (Bool) -> Void) {
        self.theme = theme; self.onReady = onReady
        _game = State(initialValue:QuestCircuit(theme.rules))
    }

    private var hint: Int? { (guided || theme.rules.easy) ? game.hint : nil }
    private var size: CGFloat { min(68,286/CGFloat(game.columns)) }
    private var left: CGFloat { 180 - size * CGFloat(game.columns)/2 }
    private func center(_ id: Int) -> CGPoint {
        CGPoint(x:left + (CGFloat(id % game.columns)+0.5)*size,
                y:128 + CGFloat(id / game.columns - 1)*size)
    }

    private var direction: String {
        if game.solved { return "You lit up every wire!" }
        if hint != nil { return "Turn the gold ring to join the glowing path." }
        return "Tap the rings to connect the bolt to the bulb."
    }

    var body: some View {
        VStack(spacing:11) {
            QuestHeading(theme:theme,title:game.solved ? "Power’s on!" : "Light the lamp",
                         detail:direction,progress:game.progress)
            QuestStage(248) {
                Image(theme.backdrop).resizable().scaledToFill().frame(width:360,height:248)
                QuestWeather(scene:theme.scene)
                QuestInk.deep.opacity(0.65)
                board
                port(input:true)
                port(input:false)
                ForEach(game.tiles.indices,id:\.self) { i in
                    socket(i).position(center(i))
                }
                if game.solved {
                    HStack(spacing:1) {
                        theme.buddy(true).frame(width:40,height:35)
                        Text(theme.prize).font(.system(size:24))
                    }.padding(.horizontal,6)
                        .background(QuestInk.pearl,in:Capsule()).position(x:180,y:22)
                }
            }
            if !game.solved {
                HStack(spacing:9) {
                    QuestControl(title:"Undo",symbol:"arrow.uturn.backward",compact:true) { undo() }
                        .disabled(history.isEmpty).opacity(history.isEmpty ? 0.54 : 1)
                    if !theme.rules.easy {
                        QuestControl(title:guided ? "Hide" : "Hint",symbol:"lightbulb.fill",selected:guided) {
                            guided.toggle()
                        }
                    }
                    QuestControl(title:"Turn one",symbol:"rotate.right") {
                        if let i = game.hint { turn(i) }
                    }
                    .accessibilityHint("Rotate the next loose wire a quarter turn")
                    .accessibilityIdentifier("quest-circuit-turn")
                }
            }
        }
        .onChange(of:game.solved,perform:onReady)
    }

    private func turn(_ i: Int) {
        if history.count == 48 { history.removeFirst() }
        history.append(game)
        withAnimation(reduced ? nil : .easeOut(duration:0.21)) { game.turn(i) }
    }

    private func undo() {
        guard let previous = history.popLast() else { return }
        withAnimation(reduced ? nil : .easeOut(duration:0.19)) { game = previous }
    }

    private var board: some View {
        let width = CGFloat(game.columns)*size
        return ZStack {
            RoundedRectangle(cornerRadius:22).fill(QuestInk.deep.opacity(0.94))
            RoundedRectangle(cornerRadius:22)
                .strokeBorder(LinearGradient(colors:[theme.color(4),QuestInk.sea],startPoint:.top,endPoint:.bottom),lineWidth:3)
            ForEach(0..<4,id:\.self) { i in
                Circle().fill(QuestInk.aqua.opacity(0.88)).frame(width:6,height:6)
                    .offset(x:(width/2-5)*(i%2 == 0 ? -1 : 1),
                            y:(size*1.5-5)*(i<2 ? -1 : 1))
            }
        }
        .frame(width:width+18,height:3*size+18)
        .position(x:180,y:128)
    }

    private func port(input: Bool) -> some View {
        let lit = input || game.solved
        let y = center(input ? game.inlet : game.outlet).y
        let x = input ? left/2 : 360-left/2
        return ZStack {
            Capsule().fill(lit ? QuestInk.gold : QuestInk.sea)
                .frame(width:left*0.55,height:9)
                .position(x:input ? left*0.75 : 360-left*0.75,y:y)
            Image(systemName:input ? "bolt.fill" : "lightbulb.fill")
                .font(.system(size:21,weight:.heavy))
                .foregroundStyle(lit ? QuestInk.deep : .white)
                .frame(width:32,height:35)
                .background(lit ? QuestInk.gold : QuestInk.sea,in:Capsule())
                .overlay(Capsule().strokeBorder(.white,lineWidth:2))
                .shadow(color:lit ? QuestInk.gold.opacity(0.9) : .clear,radius:6)
                .position(x:x,y:y)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func socket(_ id: Int) -> some View {
        let tile = game.tiles[id]
        if tile.turnable {
            Button { turn(id) } label: {
                wire(id,tile:tile)
                    .frame(width:size,height:size)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Wire at row \(id/game.columns+1), column \(id%game.columns+1)")
            .accessibilityValue(description(id))
            .accessibilityHint("Turn clockwise")
            .accessibilityIdentifier("quest-wire-\(id)")
            .allowsHitTesting(!game.solved)
            .accessibilityHidden(game.solved)
        } else if tile.answer == 0 {
            if id == game.tiles.firstIndex(where:{ $0.answer == 0 }) {
                theme.motif.frame(width:size*0.85,height:size*0.67)
            } else {
                ForEach(0..<3,id:\.self) { i in
                    Circle().fill(QuestInk.sea).frame(width:6,height:6)
                        .offset(x:CGFloat(i-1)*10)
                }
            }
        } else {
            wire(id,tile:tile).frame(width:size,height:size)
                .accessibilityHidden(true)
        }
    }

    private func description(_ id: Int) -> String {
        let tile = game.tiles[id]
        let words = ["up","right","down","left"]
        let ports = words.indices.filter { tile.ports & (1 << $0) != 0 }.map { words[$0] }.joined(separator:" and ")
        let status = tile.correct ? "Fits" : "Turn this wire"
        return "\(ports). \(status). " + (game.lit.contains(id) ? "Glowing." : "")
    }

    private func wire(_ id: Int, tile: QuestCircuit.Tile) -> some View {
        let lit = game.lit.contains(id)
        let ring: Color = hint == id ? QuestInk.gold : .white
        let track = lit ? QuestInk.gold : QuestInk.aqua
        let wire = trackPath(tile.answer)
        return ZStack {
            if tile.turnable {
                Circle().fill(QuestInk.sea)
                    .overlay(Circle().strokeBorder(ring,lineWidth:hint == id ? 4 : 2))
                    .shadow(color:hint == id ? QuestInk.gold : .clear,radius:5)
                    .padding(3)
            }
            ZStack {
                wire.stroke(QuestInk.deep,style:StrokeStyle(lineWidth:17,lineCap:.butt,lineJoin:.round))
                wire.stroke(track,style:StrokeStyle(lineWidth:11,lineCap:.butt,lineJoin:.round))
                wire.stroke(.white.opacity(lit ? 0.95 : 0.34),style:StrokeStyle(lineWidth:3,lineCap:.butt,lineJoin:.round))
            }
            .rotationEffect(.degrees(90*Double(tile.turns)))
            .shadow(color:lit ? QuestInk.gold.opacity(0.76) : .clear,radius:3)
            if tile.turnable {
                Image(systemName:tile.correct ? "checkmark" : "arrow.clockwise")
                    .font(.system(size:13,weight:.black))
                    .foregroundStyle(QuestInk.deep)
                    .frame(width:22,height:22)
                    .background(tile.correct ? QuestInk.gold : ring,in:Circle())
                    .overlay(Circle().strokeBorder(QuestInk.deep,lineWidth:1.5))
            }
        }
    }

    private func trackPath(_ ports: Int) -> Path {
        let h = size/2
        let ends = [CGPoint(x:h,y:0),CGPoint(x:size,y:h),CGPoint(x:h,y:size),CGPoint(x:0,y:h)]
        var path = Path()
        let links = ends.indices.filter { (ports & (1 << $0)) != 0 }
        if let a = links.first, let b = links.last {
            path.move(to:ends[a])
            path.addLine(to:CGPoint(x:h,y:h))
            path.addLine(to:ends[b])
        }
        return path
    }
}
#endif
