#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct QuestHarbor: View {
    let theme: QuestTheme
    let onReady: (Bool) -> Void
    @State private var game: QuestSail
    @State private var sailing: QuestSail.Course?
    @State private var message: String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase

    init(theme: QuestTheme, onReady: @escaping (Bool) -> Void) {
        self.theme = theme; self.onReady = onReady
        _game = State(initialValue:QuestSail(theme.rules))
    }

    private var direction: String {
        if game.solved { return "You reached every buoy!" }
        if sailing != nil { return "Here we go!" }
        if let message { return message }
        if game.route.hitRock { return "Tap the curved arrow to sail around the rock." }
        if game.route.arrived { return "All lined up. Tap Sail!" }
        if game.leg.current != 0 {
            let push = theme.rules.obstacle == "wind" ? "The wind is blowing." : "The tide is pushing."
            return push + (game.route.drift > game.leg.end ? " Aim higher." : " Aim lower.")
        }
        return "Tap the water to aim for the red buoy."
    }

    private var trimHint: String {
        if game.trim == 0 { return "Bend the route up" }
        return game.trim < 0 ? "Bend the route down" : "Straighten the route"
    }

    var body: some View {
        VStack(spacing:11) {
            QuestHeading(theme:theme,title:game.solved ? "Land ho!" : "Sail the channel",
                         detail:direction,progress:game.progress)
            QuestStage {
                ocean
                if game.solved {
                    dock
                } else {
                    route
                    if let sailing {
                        QuestCrossing(course:sailing,variant:theme.rules.variant) { finish(sailing) }
                    } else {
                        QuestHull(variant:theme.rules.variant,angle:0)
                            .position(x:36,y:game.leg.start)
                        QuestTouchSurface(input:DragGesture(minimumDistance:0)
                            .onChanged { value in steer(value.location.y) })
                    }
                }
            }
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(game.solved ? "At the dock" : "Boat course")
            .accessibilityValue(direction)
            .accessibilityAdjustableAction { adjustment in
                steer(game.rudder + (adjustment == .increment ? -14 : 14))
            }
            if !game.solved {
                HStack(spacing:7) {
                    QuestControl(title:"Aim up",symbol:"arrow.up",compact:true) { steer(game.rudder-14) }
                    QuestControl(title:"Aim down",symbol:"arrow.down",compact:true) { steer(game.rudder+14) }
                    if game.leg.rock != nil {
                        QuestControl(title:trimHint,symbol:game.trim < 0 ? "arrow.turn.right.down" : "arrow.turn.right.up",
                                     selected:game.route.hitRock,compact:true) { trim() }
                            .accessibilityIdentifier("quest-sail-trim")
                    }
                    QuestControl(title:"Line up with the buoy",symbol:"scope",compact:true) { hint() }
                        .accessibilityIdentifier("quest-sail-aim")
                    QuestControl(title:"Sail",symbol:game.leg.rock == nil ? "wind" : "",selected:game.route.arrived) { launch() }
                        .accessibilityIdentifier("quest-sail-go")
                }
                .disabled(sailing != nil)
                .opacity(sailing == nil ? 1 : 0.65)
            }
        }
        .onChange(of:game.solved,perform:onReady)
    }

    private func steer(_ y: Double) {
        guard sailing == nil else { return }
        message = nil
        game.steer(y)
    }

    private func trim() {
        message = nil
        game.setTrim(game.trim == 0 ? -1 : game.trim < 0 ? 1 : 0)
    }

    private func hint() {
        message = nil
        game.hint()
    }

    private func launch() {
        guard phase == .active, sailing == nil else { return }
        let course = game.route
        if reduced { finish(course) }
        else { sailing = course }
    }

    private func finish(_ course: QuestSail.Course) {
        guard phase == .active else { return }
        sailing = nil
        message = nil
        if !game.land(course) {
            if course.hitRock { message = "A rock! Try the curved arrow." }
            else { message = course.drift > course.leg.end ? "Almost! Aim higher." : "Almost! Aim lower." }
        }
    }

    private var ocean: some View {
        ZStack {
            LinearGradient(colors:[theme.color(4),QuestInk.aqua,QuestInk.sea],
                           startPoint:.topLeading,endPoint:.bottomTrailing)
            Image(theme.backdrop).resizable().scaledToFill().frame(width:360,height:240).opacity(0.21)
            QuestWeather(scene:theme.scene)
            Canvas { context, _ in
                for i in 0..<32 {
                    let x = CGFloat((i*197 + theme.scene.key)%359)
                    let y = CGFloat((i*i*79 + theme.scene.key)%239)
                    var p = Path()
                    p.move(to:CGPoint(x:x,y:y))
                    p.addQuadCurve(to:CGPoint(x:x+9,y:y),control:CGPoint(x:x+4,y:y+5))
                    p.addQuadCurve(to:CGPoint(x:x+18,y:y),control:CGPoint(x:x+13,y:y+5))
                    context.stroke(p,with:.color(.white.opacity(0.32)),style:StrokeStyle(lineWidth:2,lineCap:.round))
                }
            }
            if !game.solved {
                let y = game.leg.end < 120 ? 197.0 : 43.0
                shore.position(x:305,y:y)
                let high = game.leg.start < 120
                QuestArt("lighthouse-whale").frame(width:66,height:47)
                    .position(x:53,y:high ? 201 : 40)
            }
        }
        .frame(width:360,height:240).clipped()
    }

    private var shore: some View {
        ZStack {
            Ellipse().fill(.white.opacity(0.7)).frame(width:94,height:31)
            Ellipse().fill(QuestInk.gold).frame(width:86,height:23)
            QuestArt("bridge-moss").frame(width:75,height:40).offset(y:-9)
            theme.buddy(false).frame(width:50,height:49).offset(x:7,y:-22)
            Text(theme.step.item).font(.system(size:19)).offset(x:-24,y:-10)
        }
        .offset(y:13)
        .shadow(color:QuestInk.deep.opacity(0.27),radius:3,y:3)
    }

    private var route: some View {
        let course = game.route
        let end = course.point(1)
        return ZStack {
            if course.leg.current != 0 {
                ForEach(0..<3,id:\.self) { i in
                    Image(systemName:course.leg.current > 0 ? "chevron.down" : "chevron.up")
                        .font(.system(size:18,weight:.heavy)).foregroundStyle(.white.opacity(0.82))
                        .position(x:242,y:106+CGFloat(i)*16)
                }
            }
            if let rock = course.leg.rock {
                ZStack {
                    Ellipse().fill(.white.opacity(0.7)).frame(width:74,height:29).offset(y:12)
                    QuestArt("space-rock-v1").frame(width:57,height:57)
                }
                .position(x:177,y:rock)
            }
            ZStack {
                Circle().strokeBorder(course.arrived ? QuestInk.gold : .white,lineWidth:4)
                QuestArt("lighthouse-buoy").frame(width:37,height:48)
            }.frame(width:56,height:56)
                .shadow(color:QuestInk.deep.opacity(0.45),radius:3,y:3)
                .position(x:318,y:course.leg.end)
            courseLine(course)
            if theme.rules.obstacle == "fog" {
                // The middle of the channel is hidden in mist. The steering
                // reticle and buoy remain visible for aiming and assistance.
                LinearGradient(colors:[.clear,.white.opacity(0.72),.white.opacity(0.72),.clear],
                               startPoint:.leading,endPoint:.trailing)
                    .frame(width:140,height:240).position(x:174,y:120)
                QuestArt("lighthouse-cloud").frame(width:126,height:56)
                    .opacity(0.62).position(x:164,y:course.point(0.45).y)
            }
            if let hit = course.collision {
                Image(systemName:"exclamationmark").font(.system(size:16,weight:.black))
                    .foregroundStyle(QuestInk.deep).frame(width:26,height:26)
                    .background(QuestInk.gold,in:Circle()).position(course.point(hit))
            } else if !course.arrived {
                Image(systemName:"scope").font(.system(size:22,weight:.black))
                    .foregroundStyle(QuestInk.deep).padding(3)
                    .background(.white.opacity(0.86),in:Circle()).position(end)
            }
        }
    }

    private func courseLine(_ course: QuestSail.Course) -> some View {
        let path = Path { line in
            line.move(to:course.point(0))
            let to = course.collision ?? (course.arrived ? 0.90 : 1)
            for i in 1...48 {
                line.addLine(to:course.point(Double(i)*to/48))
            }
        }
        return ZStack {
            path.stroke(QuestInk.deep.opacity(0.53),style:StrokeStyle(lineWidth:7,lineCap:.round,lineJoin:.round))
            path.stroke(course.arrived ? QuestInk.gold : .white,
                        style:StrokeStyle(lineWidth:4,lineCap:.round,lineJoin:.round,dash:[3,8]))
        }
    }

    private var dock: some View {
        ZStack {
            QuestArt("lighthouse-ledge",fill:true).frame(width:360,height:47).clipped().position(x:180,y:212)
            QuestHull(variant:theme.rules.variant,angle:0).scaleEffect(1.9).position(x:79,y:135)
            theme.buddy(true).frame(width:112,height:123).position(x:194,y:137)
            QuestArt("treasure-chest").frame(width:82,height:74).position(x:284,y:170)
            if theme.mission == "deliver" {
                theme.motif.frame(width:81,height:57).position(x:279,y:102)
            } else {
                Text(theme.prize).font(.system(size:43)).position(x:279,y:102)
            }
        }
    }
}

private struct QuestHull: View {
    let variant: Int
    let angle: Double
    var body: some View {
        ZStack {
            Ellipse().fill(.white.opacity(0.82)).frame(width:63,height:16).offset(y:20)
            QuestArt(["treasure-boat","lighthouse-boat-sail","lighthouse-boat-banana"][variant])
                .frame(width:58,height:57)
        }
        .rotationEffect(.degrees(angle))
        .shadow(color:QuestInk.deep.opacity(0.24),radius:3,y:3)
    }
}

/// Animation is a child of a specific user-launched course. Only the boat
/// redraws every frame. Pausing keeps its place and drops elapsed wall time.
@MainActor private struct QuestCrossing: View {
    let course: QuestSail.Course
    let variant: Int
    let finish: () -> Void
    @State private var elapsed = 0.0
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var end: Double { course.collision ?? 1 }
    private var position: Double { min(end,elapsed/1.14) }
    private var angle: Double {
        let a = course.point(position-0.02), b = course.point(position+0.02)
        return 17*atan2(b.y-a.y,b.x-a.x)
    }

    var body: some View {
        ZStack {
            ForEach(0..<6,id:\.self) { index in
                let t = position - Double(index+1)*0.034
                if t > 0 {
                    Circle().fill(.white.opacity(0.74-Double(index)*0.1))
                        .frame(width:CGFloat(10-index),height:CGFloat(10-index))
                        .position(course.point(t))
                }
            }
            QuestHull(variant:variant,angle:angle).position(course.point(position))
        }
        .task(id:phase) {
            guard phase == .active else { return }
            var last = ProcessInfo.processInfo.systemUptime
            while elapsed < end*1.14+0.18 && !reduced {
                do { try await Task.sleep(nanoseconds:22_000_000) } catch { return }
                guard !Task.isCancelled else { return }
                let now = ProcessInfo.processInfo.systemUptime
                elapsed += min(0.07,max(0,now-last))
                last = now
            }
            if !Task.isCancelled { finish() }
        }
    }
}
#endif
