import SwiftUI

/// The game stays visible and retains its layout while Echo listens. The
/// host disables all play until its speech controller releases the move.
struct WordTurnPanel: View {
    let word: String
    let marked: AttributedString
    let emoji, echo, status: String
    let heard, required: Int
    let listening, canReplay, canPause: Bool
    let reward: String?
    let close, pause, replay: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let ink = NativeSetupArtworkStyle.color(0x492c15)
    private let teal = NativeSetupArtworkStyle.color(0x08767d)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: close) { icon("xmark") }
                    .accessibilityLabel("Leave game")
                    .accessibilityIdentifier("game-speech-close")
                Spacer(minLength: 0)
                if let reward {
                    Label(reward, systemImage: "bolt.fill")
                        .font(.system(.subheadline, design: .rounded).weight(.heavy))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(ink)
                        .padding(.horizontal, 14).frame(minHeight: 37)
                        .background(Color(red: 1, green: 0.89, blue: 0.54), in: Capsule())
                        .accessibilityIdentifier("voice-power-preview")
                }
                Spacer(minLength: 0)
                Button(action: pause) { icon("pause.fill") }
                    .disabled(!canPause)
                    .accessibilityLabel("Pause")
                    .accessibilityIdentifier("game-speech-pause")
            }
            .padding(.horizontal, 14)
            .frame(height: 64)
            .background(Color(red: 1, green: 0.976, blue: 0.917).ignoresSafeArea(edges: .top))
            .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
            Spacer(minLength: 4)
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    DiscoveryWordPicture(word: word, emoji: emoji, size: 64)
                        .background(Color(red: 1, green: 0.965, blue: 0.9), in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(marked)
                            .font(.system(size: 33, weight: .heavy, design: .rounded))
                            .foregroundStyle(ink)
                            .lineLimit(2).minimumScaleFactor(0.52)
                            .accessibilityIdentifier("game-speech-word")
                        if required > 1 {
                            Text("Say it \(required) times")
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .lineLimit(1).minimumScaleFactor(0.72)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: replay) {
                        Image(systemName: "speaker.wave.2.fill")
                            .foregroundStyle(teal).font(.system(size: 22, weight: .bold))
                            .frame(width: 48, height: 48)
                            .background(teal.opacity(0.12), in: Circle())
                    }
                    .disabled(!canReplay).opacity(canReplay ? 1 : 0.4)
                    .accessibilityLabel("Hear it")
                    .accessibilityIdentifier("game-speech-replay")
                }
                HStack(spacing: 8) {
                    Group {
                        if let image = NativeSetupArtworkLoader.image(path: "/assets/crafted/\(echo).webp") {
                            Image(uiImage: image).resizable().scaledToFit()
                        }
                    }.frame(width: 50, height: 50)
                        .background(teal.opacity(listening ? 0.16 : 0), in: Circle())
                        .accessibilityHidden(true)
                    Text(status)
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(listening ? teal : ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("game-speech-status")
                    HStack(spacing: 5) {
                        ForEach(0..<required, id: \.self) { index in
                            Image(systemName: index < heard ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(index < heard ? teal : ink.opacity(0.38))
                                .font(.system(size: 23, weight: .bold))
                                .scaleEffect(index == heard - 1 ? 1.12 : 1)
                                .animation(reduced ? nil : .spring(response: 0.3, dampingFraction: 0.5), value: heard)
                        }
                    }.accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(heard) of \(required) sayings heard")
                        .accessibilityIdentifier("game-speech-count")
                }
            }
            .padding(14).frame(maxWidth: 530)
            .background(.white, in: RoundedRectangle(cornerRadius: 25))
            .overlay(RoundedRectangle(cornerRadius: 25).strokeBorder(teal.opacity(listening ? 0.55 : 0), lineWidth: 3))
            .compositingGroup().shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .padding(.horizontal, 12).padding(.bottom, 12)
        }
        .background(LinearGradient(colors: [.clear, .black.opacity(0.06), .black.opacity(0.32)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .foregroundStyle(ink)
        .buttonStyle(SonaPressStyle())
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .heavy)).foregroundStyle(ink)
            .frame(width: 46, height: 46).background(.white, in: Circle())
    }
}
