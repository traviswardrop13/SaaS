#if DEBUG || SONA_STUDIO
import SwiftUI
import AVFoundation

/// The enclosing turn owns the sound so it can stop every tone synchronously
/// before the narrator or the next practice turn starts. No session mutation.
@MainActor final class StudioQuestSound: ObservableObject {
    private var active: [AVAudioPlayer] = []
    private var cache: [Int:Data] = [:]
    private(set) var generation = 0

    func play(_ note: QuestBand.Note, volume: Float?, generation expected: Int) {
        guard generation == expected, let volume, volume.isFinite, volume > 0 else { return }
        active.removeAll { !$0.isPlaying }
        if active.count >= 4 { active.removeFirst().stop() }
        let id = note.instrument * 5 + note.key
        let bytes = cache[id] ?? StudioQuestSynth.wave(voice:note.instrument,key:note.key)
        cache[id] = bytes
        guard let tone = try? AVAudioPlayer(data:bytes) else { return }
        tone.volume = min(volume,1) * 0.72
        if tone.play() { active.append(tone) }
    }

    func stop() {
        generation &+= 1
        active.forEach { $0.stop() }
        active.removeAll()
    }
}

private struct QuestSoundKey: EnvironmentKey { static let defaultValue: StudioQuestSound? = nil }
private struct QuestVolumeKey: EnvironmentKey { static let defaultValue: Float? = nil }
extension EnvironmentValues {
    var studioQuestSound: StudioQuestSound? {
        get { self[QuestSoundKey.self] }
        set { self[QuestSoundKey.self] = newValue }
    }
    var studioQuestVolume: Float? {
        get { self[QuestVolumeKey.self] }
        set { self[QuestVolumeKey.self] = newValue }
    }
}

@MainActor struct StudioQuestBoard: View {
    let activity: StudioActivity
    let level: StudioLevel
    let index: Int
    let simple: Bool
    let paints: [String:Int]
    let onReady: (Bool) -> Void

    @Environment(\.scenePhase) private var phase

    var body: some View {
        let rules = QuestRules(level,simple:simple,difficulty:activity.worldDesign.difficulty)
        let theme = QuestTheme(activity:activity, index:index, level:level, rules:rules, paints:paints)
        Group {
            switch level.engine {
            case "crane": QuestConstruction(theme:theme,onReady:onReady)
            case "dig": QuestExcavation(theme:theme,onReady:onReady)
            case "circuits": QuestSwitchboard(theme:theme,onReady:onReady)
            case "band": QuestConcert(theme:theme,onReady:onReady)
            case "sail": QuestHarbor(theme:theme,onReady:onReady)
            default: EmptyView()
            }
        }
        .id("\(activity.id)-\(index)-\(level.seed)")
        .frame(maxWidth:448)
        .buttonStyle(.plain)
        .disabled(phase != .active)
        .accessibilityIdentifier("studio-quest-\(level.engine)")
    }
}

struct QuestTheme {
    let activity: StudioActivity
    let index: Int
    let level: StudioLevel
    let rules: QuestRules
    let paints: [String:Int]
    var scene: StudioScene { level.scene }
    var step: StudioStep { activity.steps[index] }
    var backdrop: String { "customize-" + step.world }
    var mission: String { activity.worldDesign.mission }

    var prize: String {
        switch level.reward {
        case "gem": return "💎"
        case "shell": return "🐚"
        case "badge": return "🏅"
        case "seed": return "🌱"
        case "egg": return "🥚"
        default: return "⭐"
        }
    }

    func color(_ i: Int) -> Color { StudioArt.color(activity.worldDesign.colors,i) }

    @MainActor func buddy(_ happy: Bool) -> some View {
        let pose = activity.buddy == "fox" && ["sit","run"].contains(scene.pose) ? "rest" : scene.pose
        return NativeSetupArtworkImage(path:"/assets/crafted/buddy-" + activity.buddy + "-" + (happy ? "cheer" : pose) + ".webp")
            .accessibilityHidden(true)
    }

    @MainActor var motif: some View {
        StudioVehicle(picture:scene.motif, paints:paints, palette:activity.worldDesign.colors,
                      filled:true, decals:activity.decals).accessibilityHidden(true)
    }
}

struct QuestArt: View {
    let name: String
    var fill = false
    init(_ name: String, fill: Bool = false) { self.name = name; self.fill = fill }
    var body: some View {
        NativeSetupArtworkImage(path:"/assets/crafted/game/" + name + ".webp",contentMode:fill ? .fill : .fit)
            .accessibilityHidden(true)
    }
}

/// Coordinate space for the custom artwork and its hit areas. Controls and
/// reading text remain outside the scaling transform for Dynamic Type.
struct QuestStage<Content: View>: View {
    let height: CGFloat
    @ViewBuilder let content: () -> Content
    init(_ height: CGFloat = 240, @ViewBuilder content: @escaping () -> Content) {
        self.height = height; self.content = content
    }
    var body: some View {
        GeometryReader { box in
            ZStack { content() }
                .frame(width:360,height:height)
                .scaleEffect(box.size.width/360)
                .position(x:box.size.width/2,y:box.size.height/2)
        }
        .aspectRatio(360/height,contentMode:.fit)
        .clipShape(RoundedRectangle(cornerRadius:24,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:24,style:.continuous).strokeBorder(.white,lineWidth:3))
        .shadow(color:QuestInk.deep.opacity(0.15),radius:4,y:3)
    }
}

/// Keep gestures inside the artboard transform. The coordinates supplied
/// by SwiftUI then match the model on both narrow phones and wide tablets.
struct QuestTouchSurface<Input: Gesture>: View {
    let input: Input
    var body: some View {
        Color.clear.contentShape(Rectangle()).gesture(input).accessibilityHidden(true)
    }
}

enum QuestInk {
    static let deep = Color(red:0.10,green:0.19,blue:0.33)
    static let sea = Color(red:0.05,green:0.33,blue:0.46)
    static let gold = Color(red:1,green:0.80,blue:0.25)
    static let aqua = Color(red:0.52,green:0.94,blue:0.94)
    static let pearl = Color(red:1,green:0.98,blue:0.89)
}

struct QuestHeading: View {
    let theme: QuestTheme
    let title, detail: String
    let progress: Int
    @ScaledMetric(relativeTo:.subheadline) private var captionHeight: CGFloat = 37

    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:8) {
                Text(title)
                    .font(.system(.title3,design:.rounded).weight(.heavy))
                    .foregroundStyle(QuestInk.deep)
                    .frame(maxWidth:.infinity,alignment:.leading)
                HStack(spacing:5) {
                    Text(progress == theme.rules.count ? theme.prize : theme.step.item)
                    Text("\(progress)/\(theme.rules.count)").monospacedDigit()
                }
                .font(.system(.subheadline,design:.rounded).weight(.bold))
                .foregroundStyle(QuestInk.deep)
                .padding(.horizontal,10).padding(.vertical,6)
                .background(progress == theme.rules.count ? SonaPalette.yellow : .white,in:Capsule())
                .accessibilityLabel("\(progress) of \(theme.rules.count)")
            }
            Text(detail)
                .font(.system(.subheadline,design:.rounded).weight(.semibold))
                .foregroundStyle(SonaPalette.muted)
                .frame(minHeight:captionHeight,alignment:.topLeading)
        }
        .fixedSize(horizontal:false,vertical:true)
        .accessibilityElement(children:.combine)
        .padding(.horizontal,4)
    }
}

struct QuestControl: View {
    let title: String
    let symbol: String
    var selected = false
    var compact = false
    let action: () -> Void
    @Environment(\.sizeCategory) private var sizeCategory
    var body: some View {
        Button(action:action) {
            HStack(spacing:6) {
                if compact || (!symbol.isEmpty && sizeCategory < .extraExtraLarge) {
                    Image(systemName:symbol).imageScale(.large)
                }
                if !compact {
                    Text(title).lineLimit(1).minimumScaleFactor(0.78)
                }
            }
            .font(.system(.subheadline,design:.rounded).weight(.heavy))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(selected ? QuestInk.deep : SonaPalette.teal)
            .padding(.horizontal,compact ? 0 : 8)
            .frame(minWidth:44,maxWidth:compact ? 46 : .infinity,minHeight:46)
            .background(
                RoundedRectangle(cornerRadius:16).fill(selected ? SonaPalette.yellow : .white)
                    .shadow(color:QuestInk.deep.opacity(0.12),radius:0,y:3)
            )
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(QuestInk.deep.opacity(0.08),lineWidth:1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(QuestPress())
        .accessibilityLabel(title)
    }
}

struct QuestPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.77 : 1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.94 : 1)
            .animation(reduced ? nil : .easeOut(duration:0.1),value:configuration.isPressed)
    }
}

struct QuestWeather: View {
    let scene: StudioScene
    var body: some View {
        Canvas { context, size in
            let snow = scene.weather == "snow"
            let rain = scene.weather == "rain"
            let stars = scene.weather == "stars"
            let haze = scene.weather == "mist"
            let shade = stars ? QuestInk.deep : haze || snow ? .white : scene.weather == "sunset" ? QuestInk.gold : QuestInk.sea
            let opacity = stars ? 0.53 : rain || haze ? 0.30 : scene.weather == "clear" ? 0.03 : 0.17
            context.fill(Path(CGRect(origin:.zero,size:size)),with:.color(shade.opacity(opacity)))
            if rain || stars || snow {
                for i in 0..<39 {
                    let x = CGFloat((i*701 + scene.key) % 359) / 360 * size.width
                    let y = CGFloat((i*i*71 + scene.key) % 241) / 242 * size.height
                    let d: CGFloat = i%3 == 0 ? 4 : 2
                    if rain {
                        var streak = Path()
                        streak.move(to:CGPoint(x:x,y:y)); streak.addLine(to:CGPoint(x:x-4,y:y+11))
                        context.stroke(streak,with:.color(.white.opacity(0.48)),lineWidth:1.6)
                    } else {
                        context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:d,height:d)),with:.color(.white.opacity(0.88)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
