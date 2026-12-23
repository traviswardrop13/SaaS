import SwiftUI

/// The playfield owns the whole available area. The sky extends behind
/// the safe areas, but hit targets keep their original phone coordinates.
struct ArcadeStage: View {
    let game: NativeGame
    private let color = NativeSetupArtworkStyle.color

    var body: some View {
        ZStack {
            switch game {
            case .tiles, .stack:
                color(game == .tiles ? 0x2e225c : 0x252963)
                if game == .tiles, let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/piano-stage-v2.webp") {
                    Image(uiImage: image).resizable()
                }
            case .soccer:
                sky(0xfbfff4, 0xe9f5dc, 0xd7eac3)
            case .hoops:
                sky(0xfffdf3, 0xf6ecd8, 0xeadbbf)
            default: SonaPalette.paper
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func sky(_ top: UInt32, _ mid: UInt32, _ bottom: UInt32) -> some View {
        LinearGradient(colors: [color(top), color(mid), color(bottom)], startPoint: .top, endPoint: .bottom)
    }
}

struct ArcadeStreakKey: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value = max(value, nextValue()) }
}

struct ArcadeHUD: View {
    let game: NativeGame
    let stage, level, moves, goal, streak: Int
    let hearts: Int?
    let finale: Bool
    let close: () -> Void
    private let color = NativeSetupArtworkStyle.color
    private var sport: Bool { game == .hoops || game == .soccer }

    var body: some View {
        HStack(spacing: 9) {
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 20, weight: .heavy))
                    .frame(width: 46, height: 46).background(.white, in: Circle())
                    .compositingGroup().shadow(color: .black.opacity(0.14), radius: 0, y: 3)
            }
            .accessibilityLabel("Back to games")
            .accessibilityIdentifier("arcade-close")
            if sport {
                Text(level > 1 ? "\(game.title) · \(level)" : game.title)
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    ForEach(0..<goal, id: \.self) { pos in
                        Circle().fill(pos < moves ? color(game == .soccer ? 0x208570 : 0xec912d) : color(0xe6dbc2))
                            .frame(width: 10, height: 10)
                    }
                }.padding(12).background(.white, in: Capsule())
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(moves) of \(goal) goals")
            } else {
                HStack(spacing: 5) {
                    Image(systemName: game == .tiles ? "flame.fill" : "square.stack.3d.up.fill")
                        .foregroundStyle(color(game == .tiles ? 0xed7c33 : 0x6954af))
                    Text("\(game == .tiles ? streak : moves)").monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(game == .tiles ? "\(streak) note streak" : "\(moves) blocks stacked")
                .padding(.horizontal, 12).frame(height: 44).background(.white, in: Capsule())
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    VStack(spacing: 4) {
                        Text(game == .tiles ? (finale ? "Finale" : "Song \(stage+1)") : "Floor \(stage+1)")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                        GeometryReader { g in
                            Capsule().fill(color(0xe9e1d4)).overlay(alignment: .leading) {
                                Capsule().fill(color(0x926adc))
                                    .frame(width: g.size.width * CGFloat(moves) / CGFloat(max(1, goal)))
                                    .animation(.easeOut(duration: 0.14), value: moves)
                            }
                        }.frame(width: 58, height: 7)
                        .accessibilityLabel("\(moves) of \(goal)")
                    }
                    if let hearts { NativeArcadeHearts(count: hearts) }
                }.padding(.horizontal, 12).frame(height: 46)
                    .background(color(0xfff9ea), in: Capsule())
            }
        }
        .lineLimit(1).minimumScaleFactor(0.65)
        .font(.system(size: 19, weight: .heavy, design: .rounded))
        .foregroundStyle(SonaPalette.ink)
        .buttonStyle(SonaPressStyle())
        .shadow(color: .black.opacity(0.12), radius: 4, y: 3)
        .padding(.horizontal, 14).frame(height: 60)
    }
}
