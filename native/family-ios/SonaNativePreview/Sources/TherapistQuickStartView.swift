import SwiftUI

struct TherapistQuickStartView: View {
    let player: String
    let focus: String
    let access: FamilyLibraryAccess
    let onPlay: (NativeGame) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var search = ""

    private var games: [NativeGame] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return NativeGame.featured.filter { access.shows($0) && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                focusCard

                VStack(alignment: .leading, spacing: 10) {
                    Text("Choose a game")
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .accessibilityAddTraits(.isHeader)

                    if games.isEmpty {
                        Text(access.selectedGameCount == 0 ? "Choose one of the six current games for this learner first." : "No games match your search.")
                            .font(.body)
                            .foregroundStyle(SonaPalette.muted)
                    } else {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                            ForEach(games) { game in gameButton(game) }
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 740, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(SonaPalette.ink)
        .background(SonaPalette.paper.ignoresSafeArea())
        .navigationTitle("Choose a game")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Find a game")
    }

    private var columns: [GridItem] {
        if typeSize.isAccessibilitySize { return [GridItem(.flexible())] }
        return [GridItem(.adaptive(minimum: 240), spacing: 10)]
    }

    private var focusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(player).privacySensitive()
            } icon: {
                Image(systemName: "person.crop.circle").accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(SonaPalette.muted)
            Text(focus)
                .font(.system(.title2, design: .rounded).weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("session-practice-focus")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SonaPalette.mint, in: RoundedRectangle(cornerRadius: 22))
    }

    private func gameButton(_ game: NativeGame) -> some View {
        let available = access.allows(game)
        return Button { onPlay(game) } label: {
            HStack(spacing: 12) {
                Image(game.cover)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.title).font(.system(.headline, design: .rounded).weight(.bold))
                    if !available {
                        Label("Premium", systemImage: "lock.fill")
                            .font(.subheadline).foregroundStyle(SonaPalette.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if available {
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SonaPalette.teal)
                        .accessibilityHidden(true)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(SonaPressStyle())
        .disabled(!available)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("session-game-\(game.shippingID)")
    }
}
