#if DEBUG || SONA_STUDIO
import SwiftUI

/// Keep the editor and the login repair action out of the child-facing shelf.
struct StudioEntry {
    let editor: @MainActor () -> AnyView
    let subtitle: String
    let needsLogin: Bool
    let retry: (@MainActor () -> Void)?
}

struct StudioShelfItems {
    let activities: [StudioActivity]
    let therapistIDs: Set<String>
    var stars: [String:Int] = [:]
    // The only action the shelf gets is a request to show the grown-ups check.
    var customize: (@MainActor (StudioCatalogSource) -> (@MainActor () -> Void)?)? = nil
    let open: @MainActor (StudioActivity) -> Void
}

struct StudioCatalogSession {
    let start: StudioCatalogStart
    let isCurrent: @MainActor () -> Bool
}

private enum StudioCatalogSessionKey: EnvironmentKey {
    static let defaultValue: StudioCatalogSession? = nil
}

private enum StudioEntryKey: EnvironmentKey {
    static let defaultValue: StudioEntry? = nil
}

private enum StudioShelfKey: EnvironmentKey {
    static let defaultValue: StudioShelfItems? = nil
}

extension EnvironmentValues {
    var studioCatalogSession: StudioCatalogSession? {
        get { self[StudioCatalogSessionKey.self] }
        set { self[StudioCatalogSessionKey.self] = newValue }
    }

    var studioEntry: StudioEntry? {
        get { self[StudioEntryKey.self] }
        set { self[StudioEntryKey.self] = newValue }
    }
    var studioShelf: StudioShelfItems? {
        get { self[StudioShelfKey.self] }
        set { self[StudioShelfKey.self] = newValue }
    }
}

/// Keep the entire original card a single play target. The parent action has
/// its own hit area and VoiceOver label, outside the play button's traits.
struct StudioCustomize: ViewModifier {
    let source: StudioCatalogSource
    let title: String
    @Environment(\.studioShelf) private var shelf

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            content
            if let open = shelf?.customize?(source) {
                Button { open() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").accessibilityHidden(true)
                        Text("Customize with AI").fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(SonaPalette.ink)
                    .padding(.horizontal, 7).padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(SonaPalette.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 15))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Customize \(title) with AI")
                .accessibilityHint("Opens the grown-ups check to make a separate version.")
                .accessibilityIdentifier("customize-" + source.identifier)
            }
        }
    }
}

struct StudioShelf: View {
    let kind: String
    let quietOnly: Bool
    @Environment(\.studioShelf) private var shelf
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric private var width: CGFloat = 178
    @ScaledMetric(relativeTo: .headline) private var titleHeight: CGFloat = 42

    var body: some View {
        if let shelf {
            let activities = shelf.activities.filter { $0.kind == kind && (!quietOnly || $0.play != "sequence") }
            if !activities.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Made for you")
                        .font(.system(.title3, design: .rounded).weight(.heavy))
                        .foregroundStyle(SonaPalette.ink)
                        .accessibilityAddTraits(.isHeader)
                    if typeSize.isAccessibilitySize {
                        ForEach(activities) { card($0, in: shelf) }
                    } else if activities.count <= 2 {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(activities) { activity in
                                card(activity, in: shelf)
                                    .frame(maxWidth: activities.count == 1 ? 310 : 240)
                            }
                        }
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(activities) { activity in
                                    card(activity, in: shelf).frame(width: width)
                                }
                            }.padding(.vertical, 3)
                        }
                    }
                }
                .accessibilityIdentifier("studio-shelf-" + kind)
            }
        }
    }

    private func card(_ activity: StudioActivity, in items: StudioShelfItems) -> some View {
        let shared = items.therapistIDs.contains(activity.id)
        let stars = items.stars[activity.id] ?? 0
        let byline = shared ? "From your therapist" : "From your family"
        return Button { items.open(activity) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let source = activity.steps.first?.script {
                        StudioScriptPoster(source:source,book:activity.kind == "book")
                            .allowsHitTesting(false)
                    } else {
                        StudioPlayScene(activity: activity, index: 0, cover: true)
                    }
                }
                    .frame(height: 110)
                    .overlay(alignment:.topTrailing) {
                        if stars > 0 {
                            Label(String(stars),systemImage:"star.fill")
                                .font(.system(.caption,design:.rounded).weight(.heavy))
                                .foregroundStyle(SonaPalette.ink)
                                .padding(.horizontal,9).padding(.vertical,5)
                                .background(SonaPalette.yellow,in:Capsule()).padding(8)
                        }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(activity.title)
                        .font(.system(.headline, design: .rounded).weight(.heavy))
                        .foregroundStyle(SonaPalette.ink)
                        .frame(minHeight: titleHeight, alignment: .topLeading)
                    Label(byline, systemImage: kind == "book" ? "book.fill" : "play.fill")
                        .font(.system(.caption, design: .rounded).weight(.medium))
                        .foregroundStyle(SonaPalette.muted)
                }.padding(12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(SonaPalette.ink.opacity(0.09)))
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityLabel(Text(activity.title + ". " + byline))
        .accessibilityValue(stars == 0 ? "" : stars == 1 ? "1 island star" : "\(stars) island stars")
        .accessibilityHint(kind == "book" ? "Open this book." : "Play this game.")
        .accessibilityIdentifier("studio-open-" + kind)
    }
}

/// Observe saves and removals even while Settings is covered by navigation.
@MainActor struct StudioEditorHost: View {
    @ObservedObject var library: StudioLibrary
    let owner: StudioOwner
    let label, sound: String
    let focus: StudioFocus
    let sounds: [String]
    let checkSound: @MainActor (String) async throws -> Bool

    var body: some View {
        if library.context?.owner != owner {
            Text("Reopen Studio for your selected child.")
        } else if library.storageFailed {
            Text(StudioFailure.storage.localizedDescription).padding()
        } else {
            StudioEditorView(childLabel: label, sound: sound, focus: focus, allowedSounds: sounds,
                saved: library.parent, shared: library.shared, checkSound: checkSound,
                create: { brief, transaction in
                    guard sounds.contains(brief.sound) else { throw StudioFailure.invalid }
                    return try await library.create(brief, transaction: transaction, owner: owner)
                }, createOriginal: { original, transaction in
                    guard sounds.contains(original.sound),
                          focus.allowsCreation(kind:original.kind, sound:original.sound) else { throw StudioFailure.changed }
                    return try await library.createOriginal(original,transaction:transaction,owner:owner)
                }, save: { activity in
                    guard sounds.contains(activity.sound) else { throw StudioFailure.invalid }
                    try library.save(activity, owner: owner)
                }, remove: { id in try library.remove(id, owner: owner) }, privateArt: { activity, page in
                    library.privateArt(for:activity,owner:owner,page:page)
                }, savePrivateArt: { bytes, activity, page in
                    try library.savePrivateArt(bytes,for:activity,owner:owner,page:page)
                })
                .environment(\.studioPassport, StudioPassportContext(library:library,owner:owner))
        }
    }
}
#endif
