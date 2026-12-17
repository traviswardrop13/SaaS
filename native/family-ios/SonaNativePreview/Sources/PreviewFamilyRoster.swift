import SwiftUI

struct PreviewPlayer: Codable, Identifiable {
    let id: String
    let number: Int
    var buddy: PreviewBuddy = .echo
    var targetSound = ""
    var completedGames: Set<String> = []
    var bookmarks: [String: BookBookmark] = [:]
    var adventureStart: Date?
    var displayName: String?

    var label: String { displayName.flatMap { $0.isEmpty ? nil : $0 } ?? "Player \(number)" }
}

/// Preview players have local reading and gameplay records. They do not
/// represent server caseload children or receive a server child ID.
struct PreviewFamilyRoster: Codable {
    private(set) var players: [PreviewPlayer]
    private(set) var activeID: String

    init(primary: PreviewPlayer) {
        players = [primary]
        activeID = primary.id
    }

    subscript(id: String) -> PreviewPlayer? {
        players.first { $0.id == id }
    }

    mutating func update(_ player: PreviewPlayer) {
        guard let index = players.firstIndex(where: { $0.id == player.id }) else { return }
        players[index] = player
    }

    mutating func select(_ id: String) {
        guard self[id] != nil else { return }
        activeID = id
    }

    mutating func addPlayer() {
        let number = (players.map(\.number).max() ?? 0) + 1
        let player = PreviewPlayer(id: UUID().uuidString, number: number, adventureStart: Date())
        players.append(player)
        activeID = player.id
    }
}

struct PreviewPlayersView: View {
    let players: [PreviewPlayer]
    let activeID: String
    let onSelect: (String) -> Void
    let onAdd: () -> Void
    var onRemove: ((String) async throws -> Bool)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var removing: PreviewPlayer?
    @State private var working = false
    @State private var message = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FamilySettingsGroup(title: "Choose a player") {
                    ForEach(players) { player in
                        if player.id != players.first?.id { Divider().padding(.leading, 16) }
                        HStack(spacing: 6) {
                            Button {
                                onSelect(player.id)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    if !typeSize.isAccessibilitySize {
                                        Image(player.buddy.asset).resizable().scaledToFit()
                                            .frame(width: 44, height: 44)
                                            .background(GrownUpsPalette.mint, in: Circle())
                                            .clipShape(Circle())
                                            .accessibilityHidden(true)
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(player.label)
                                            .font(.system(.headline, design: .rounded).bold())
                                            .privacySensitive()
                                        if !player.targetSound.isEmpty {
                                            Text("Practice sound · \(player.targetSound == "THV" ? "TH (voiced)" : player.targetSound)")
                                                .font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                                        }
                                    }
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                    if activeID == player.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title3).foregroundStyle(GrownUpsPalette.teal)
                                            .accessibilityLabel("Current player")
                                    }
                                }
                                .frame(minHeight: 44)
                                .padding(13)
                                .background(activeID == player.id ? GrownUpsPalette.mint.opacity(0.46) : Color.clear)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(FamilySettingsPress())
                            .accessibilityAddTraits(activeID == player.id ? .isSelected : [])
                            .accessibilityIdentifier("preview-player-\(player.number)")
                            if onRemove != nil, player.id != activeID, players.count > 1 {
                                Button(role: .destructive) { removing = player } label: {
                                    Image(systemName: "trash").font(.body.weight(.medium))
                                        .foregroundStyle(GrownUpsPalette.danger)
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(SonaPressStyle())
                                .padding(.trailing, 6)
                                .accessibilityLabel("Remove \(player.label)")
                            }
                        }
                    }
                }
                Text("Each player has separate practice sounds, a buddy, reading progress and game history on this device.")
                    .font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    onAdd()
                    dismiss()
                } label: {
                    Label("Add a player", systemImage: "person.badge.plus")
                }
                .buttonStyle(FamilySettingsButton())
                .accessibilityIdentifier("preview-add-player")
                if working { ProgressView("Removing player…") }
                if !message.isEmpty { Text(message).font(.footnote).accessibilityAddTraits(.updatesFrequently) }
            }
            .familySettingsContent()
        }
        .foregroundStyle(GrownUpsPalette.ink)
        .background(GrownUpsPalette.paper.ignoresSafeArea())
        .disabled(working)
        .navigationTitle("Players")
        .alert("Remove \(removing?.label ?? "this player")?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { player in
            Button("Cancel", role: .cancel) { removing = nil }
            Button("Remove", role: .destructive) {
                guard let onRemove else { return }
                removing = nil
                working = true
                Task {
                    defer { working = false }
                    do {
                        message = try await onRemove(player.id) ? "Player removed." :
                            "Player removed. Sona will finish clearing older copies when the app opens again."
                    } catch { message = "Sona couldn’t remove this player. Try again." }
                }
            }
        } message: { _ in
            Text("Their practice history is deleted from this device and can't be undone.")
        }
    }
}
