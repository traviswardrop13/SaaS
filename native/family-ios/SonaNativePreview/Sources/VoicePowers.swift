import SwiftUI

/// Game feedback only. This catalog does not supply speech targets, timing,
/// recognition, prompts, credits or eligibility.
struct VoicePower {
    let name: String
    let effect: String
    let symbol: String

    private init(_ name: String, _ effect: String, _ symbol: String) {
        self.name = name
        self.effect = effect
        self.symbol = symbol
    }

    static let guide: [String: Self] = [
        "slice": .init("Slow motion", "Say your sound to keep fruit in the air longer.", "bolt.fill"),
        "tiles": .init("Easy beat", "Say your sound to slow the falling notes.", "music.note"),
        "stack": .init("Magnet blocks", "Say your sound to slow the block and help it snap into place.", "square.stack.3d.up.fill"),
        "run": .init("Cruise control", "Say your sound to slow the track and dodge obstacles.", "star.fill"),
        "glide": .init("Gentle glide", "Say your sound to slow the gates.", "paperplane.fill"),
        "rise": .init("Soft landing", "Say your sound to slow the falling blocks.", "shield.fill"),
        "bubbles": .init("Bubble drift", "Say your sound to slow the rising bubbles.", "circle.grid.2x2.fill"),
        "peekaboo": .init("Fox tracks", "Follow the tracks to narrow the search to two doors.", "pawprint.fill"),
        "hoops": .init("Magnet rim", "Say your sound to slow the hoop and pull in close shots.", "scope"),
        "soccer": .init("Curve kick", "Say your sound to slow the keeper and bend close kicks past him.", "arrow.turn.up.right"),
        "dino": .init("Super brush", "Say your sound for a wider brush.", "paintbrush.fill"),
        "feed": .init("Picnic pause", "Say your sound to slow the spinning plates.", "fork.knife"),
        "racecar": .init("Turbo trail", "Zoom off the line and catch stars from farther away.", "speedometer"),
        "treasure": .init("Harbor magnet", "Draw close to the ring to snap into port.", "location.fill"),
        "space": .init("Star cushion", "A glowing field softens your landing.", "sparkles"),
        "balloon": .init("Ring magnet", "Get close and the ring pulls your balloon in.", "circle.circle.fill"),
        "flower": .init("Sun shower", "Your water helps flowers bloom faster.", "sun.max.fill"),
        "rocket": .init("Gravity lock", "Fly close and the planet pulls you in.", "globe"),
        "snowman": .init("Frost trail", "Follow the icy trail to stack each piece.", "snowflake"),
        "train": .init("Smart brakes", "Say your sound to slow the train and widen the stop zone.", "flag.fill"),
        "stars": .init("Comet tail", "A comet points to your next star.", "sparkles"),
        "cake": .init("Magic mixer", "Mix and pour faster. Follow the sparks to decorate.", "wand.and.stars"),
        "robot": .init("Wire spark", "A spark shows which wire to turn next.", "bolt.fill"),
        "castle": .init("Landing beam", "A beam lights up when your block is on target.", "arrow.down.to.line"),
        "pizza": .init("Super tools", "Power up your rolling pin and pizza tools.", "circle.grid.cross.fill"),
        "lighthouse": .init("Golden beam", "Your lighthouse shines a wider beam.", "sun.max.fill"),
        "windup": .init("Super spring", "Each turn winds your toy faster.", "arrow.clockwise"),
        "bridge": .init("Magnet stones", "Nearby stones snap into place.", "square.grid.2x2.fill"),
        "waterwheel": .init("Water trail", "Follow the water to an empty spot.", "drop.fill"),
        "postboat": .init("Safe passage", "Spot a clear path around the reeds.", "location.fill"),
        "bakery": .init("Golden recipe", "Golden clues help you bake.", "sparkles"),
        "frontdoor": .init("Crane guide", "Line up your crane over the supports.", "arrow.down.to.line"),
        "lantern": .init("Glow wires", "Follow the glowing wires to light the way.", "lightbulb.fill"),
        "trainline": .init("Station lights", "Lights and brakes help you stop at each station.", "tram.fill"),
        "kite": .init("Rainbow thread", "Follow the colors to stitch your kite.", "wind"),
        "nestlift": .init("Nest magnet", "Get close and the nest settles into place.", "leaf.fill"),
        "concert": .init("Note lights", "Your next instrument lights up.", "music.note.list"),
        "rooftops": .init("Seed magnet", "Seeds that land close find their planter.", "leaf.fill"),
        "observatory": .init("Star guide", "Starlight helps you line up gears and orbits.", "moon.stars.fill")
    ]
}

struct VoicePowerSeal: View {
    let symbol: String
    var size: CGFloat = 29
    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.91, green: 0.58, blue: 0.13)).offset(y: size * 0.065)
            Circle().fill(LinearGradient(colors: [Color(red: 1, green: 0.95, blue: 0.66), SonaPalette.yellow],
                                         startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: max(1, size * 0.055))
            Image(systemName: symbol)
                .font(.system(size: size * 0.48, weight: .heavy))
                .foregroundStyle(Color(red: 0.41, green: 0.23, blue: 0.03))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct VoicePowerToggle: View {
    @Binding var showing: Bool
    var body: some View {
        Button { showing.toggle() } label: {
            HStack(spacing: 7) {
                VoicePowerSeal(symbol: "bolt.fill", size: 25)
                Text("Voice powers")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 9).padding(.trailing, 13).frame(minHeight: 44)
            .foregroundStyle(showing ? Color.white : SonaPalette.ink)
            .background(showing ? SonaPalette.teal : Color.white, in: Capsule())
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityAddTraits(showing ? .isSelected : [])
        .accessibilityHint(showing ? "Show game directions." : "Show what your voice can do in each game.")
        .accessibilityIdentifier("games-voice-powers")
    }
}

struct VoicePowerDetails: View {
    let power: VoicePower
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(power.name, systemImage: "bolt.fill")
                .font(.system(.subheadline, design: .rounded).weight(.heavy))
                .foregroundStyle(SonaPalette.teal)
            Text(power.effect).font(.system(.footnote, design: .rounded)).foregroundStyle(SonaPalette.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// A quiet countdown. No announcements on each tick or gameplay audio.
struct VoicePowerMeter: View {
    let power: VoicePower
    let remaining: Double
    let duration: Double
    var body: some View {
        HStack(spacing: 8) {
            VoicePowerSeal(symbol: power.symbol, size: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(power.name)
                    .font(.system(.subheadline, design: .rounded).weight(.heavy))
                GeometryReader { size in
                    Capsule().fill(SonaPalette.mint)
                        .overlay(alignment: .leading) {
                            Capsule().fill(SonaPalette.teal)
                                .frame(width: size.size.width * min(1, max(0, remaining / max(1, duration))))
                        }
                }
                .frame(height: 5)
            }
            Text("\(Int(ceil(remaining / 1000)))s")
                .font(.system(.caption, design: .rounded).weight(.heavy)).monospacedDigit()
        }
        .frame(maxWidth: 250, minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(power.name + ". " + power.effect)
        .accessibilityValue("\(Int(ceil(remaining / 1000))) seconds left")
        .accessibilityIdentifier("guided-arcade-active-power")
    }
}
