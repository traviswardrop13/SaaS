#if DEBUG || SONA_STUDIO
import SwiftUI

/// Installed only in the grown-up editor, never on the child's tab.
struct StudioPassportContext {
    let library: StudioLibrary
    let owner: StudioOwner
}

private enum StudioPassportContextKey: EnvironmentKey {
    static let defaultValue: StudioPassportContext? = nil
}

extension EnvironmentValues {
    var studioPassport: StudioPassportContext? {
        get { self[StudioPassportContextKey.self] }
        set { self[StudioPassportContextKey.self] = newValue }
    }
}

@MainActor struct StudioPassportControls: View {
    var suggest: ((String) -> Void)?
    @Environment(\.studioPassport) private var access
    @State private var reviewing = false

    var body: some View {
        if let access, access.library.context?.owner == access.owner {
            VStack(alignment:.leading, spacing:6) {
                if let suggest, let idea = access.library.passport.suggestion(in:access.library.parent) {
                    Button {
                        guard access.library.context?.owner == access.owner,
                              access.library.passport.suggestion(in:access.library.parent) == idea else { return }
                        suggest(idea)
                    } label: {
                        VStack(alignment:.leading,spacing:6) {
                            Label("Try this idea", systemImage:"sparkles")
                                .font(.system(.subheadline,design:.rounded).weight(.heavy))
                                .foregroundStyle(SonaPalette.teal)
                            Text(idea)
                                .font(.system(.body,design:.rounded).weight(.semibold))
                                .foregroundStyle(SonaPalette.ink).fixedSize(horizontal:false,vertical:true)
                        }
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .multilineTextAlignment(.leading)
                        .padding(14)
                        .background(SonaPalette.mint.opacity(0.62), in:RoundedRectangle(cornerRadius:18))
                    }
                    .buttonStyle(SonaPressStyle())
                    .accessibilityHint("Put this idea in the composer. You can edit it before making anything.")
                    .accessibilityIdentifier("studio-next-idea")
                }
                Button { reviewing = true } label: {
                    Label("Interests & memory",systemImage:"heart.text.square")
                        .font(.system(.subheadline,design:.rounded).weight(.bold))
                        .foregroundStyle(SonaPalette.teal)
                        .frame(minHeight:44)
                }
                .buttonStyle(SonaPressStyle())
                .accessibilityIdentifier("studio-memory")
            }
            .privacySensitive()
            .sheet(isPresented:$reviewing) {
                StudioPassportSettings(library:access.library,owner:access.owner)
            }
        }
    }
}

@MainActor struct StudioPassportSettings: View {
    @ObservedObject var library: StudioLibrary
    let owner: StudioOwner
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var pending: Confirmation?
    @State private var issue: String?
    @State private var filter = ""
    @State private var choosing = false

    private enum Confirmation: Int, Identifiable {
        case clear, stop
        var id: Int { rawValue }
    }

    private var book: StudioPassport { library.passport }
    private var favorites: [String] { book.favorites(in:library.parent) }
    private var topics: [StudioInterest] {
        let search = filter.trimmingCharacters(in:.whitespacesAndNewlines)
        return StudioCatalog.shared.interests.filter {
            search.isEmpty || $0.tag.localizedCaseInsensitiveContains(search) ||
                $0.aliases.contains(where:{ $0.localizedCaseInsensitiveContains(search) })
        }.sorted { $0.tag < $1.tag }
    }

    var body: some View {
        VStack(spacing:0) {
            HStack {
                Text("Interests & memory")
                    .font(.system(.title2,design:.rounded).weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength:8)
                Button("Done") { dismiss() }
                    .foregroundStyle(SonaPalette.teal).frame(minWidth:44,minHeight:44)
            }
            .padding(.horizontal,20).padding(.vertical,8)
            if let issue {
                Label(issue,systemImage:"exclamationmark.circle")
                    .foregroundStyle(.red).padding(12)
            }
            ScrollView {
                if library.context?.owner == owner {
                    VStack(alignment:.leading,spacing:18) {
                        preferences
                        if book.remembers { interests }
                        if !book.pages.isEmpty { progress }
                        VStack(alignment:.leading,spacing:4) {
                            Text("Reset this child’s islands")
                                .font(.headline).accessibilityAddTraits(.isHeader)
                            caption("Remove favorites, stars, decorations, bonus results and adventure progress. Saved activities, drawings, illustrations and practice records stay in place.")
                            Button("Clear world memory",role:.destructive) { pending = .clear }
                                .frame(minHeight:44).accessibilityIdentifier("studio-memory-clear")
                        }.padding(16)
                    }.padding(.horizontal,16).padding(.bottom,16)
                    .frame(maxWidth:560)
                    .frame(maxWidth:.infinity)
                } else {
                    Text("Reopen Studio for the selected child.").padding()
                }
            }
        }
        .font(.system(.body,design:.rounded))
        .foregroundStyle(SonaPalette.ink)
        .tint(SonaPalette.teal)
        .background(SonaPalette.paper.ignoresSafeArea())
        .privacySensitive()
        .preferredColorScheme(.light)
        .alert(item:$pending) { decision in
            Alert(title: Text(decision == .stop ? "Clear and stop remembering?" : "Clear world memory?"),
                  message: Text("This clears island progress, adventure progress, story choices and favorite topics on this device. Saved projects and drawings stay. This can’t be undone."),
                  primaryButton:.destructive(Text(decision == .stop ? "Clear and turn off" : "Clear")) {
                      save(decision == .stop ? .remember(false) : .forget)
                      filter = ""
                      choosing = false
                  }, secondaryButton:.cancel())
        }
    }

    private var preferences: some View {
        VStack(alignment:.leading,spacing:12) {
            Toggle("Remember on this device",isOn:Binding(get:{ book.remembers },set:{ value in
                if value { save(.remember(true)) }
                else { pending = .stop }
            }))
            .font(.system(.headline,design:.rounded).weight(.heavy))
            .accessibilityIdentifier("studio-memory-enabled")
            caption(book.remembers
                ? "Stars, bonus results and decorations stay on this device. Favorite topics come from family activities your child practiced or from your picks below."
                : "You can still play and collect treasures. Suggestions are off. Turning memory back on saves this visit’s family islands.")
            caption("Therapist activities are separate. Their islands last only for this visit and never influence suggestions.")
        }
        .padding(16).background(.white,in:RoundedRectangle(cornerRadius:20))
    }

    private var interests: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(book.pins.isEmpty ? "Topics from practice" : "Your picks")
                .font(.system(.headline,design:.rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            if favorites.isEmpty {
                caption("Pick a few favorites or let Studio learn from the games and books your child practices.")
            } else {
                Text(favorites.map(\.capitalized).joined(separator:" · "))
                    .font(.system(.body,design:.rounded).weight(.bold))
                caption("Studio uses these topics for an editable idea. Nothing is sent when you pick a topic or open an idea.")
            }
            if !book.pins.isEmpty {
                Button("Use topics from practice") { save(.pin([])) }
                    .frame(minHeight:44)
            }
            DisclosureGroup(isExpanded:$choosing) {
                VStack(alignment:.leading,spacing:10) {
                    caption("Choose up to five. Your picks replace automatic topics until you deselect them.")
                    TextField("Find an interest",text:$filter)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Find an interest")
                    if topics.isEmpty { caption("No match. Try another interest.") }
                    LazyVGrid(columns:typeSize.isAccessibilitySize ? [GridItem(.flexible())] :
                                [GridItem(.adaptive(minimum:132),spacing:8)],spacing:8) {
                        ForEach(topics,id:\.tag) { topic in topicButton(topic) }
                    }
                }.padding(.vertical,10)
            } label: {
                Text("Choose interests (\(book.pins.count)/5)").font(.headline)
                    .frame(minHeight:44)
            }
        }.padding(16).background(.white,in:RoundedRectangle(cornerRadius:20))
    }

    private func topicButton(_ topic: StudioInterest) -> some View {
        let selected = book.pins.contains(topic.tag)
        return Button {
            save(.pin(selected ? book.pins.filter { $0 != topic.tag } : book.pins + [topic.tag]))
        } label: {
            HStack(spacing:5) {
                Image(systemName:selected ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
                Text(topic.tag.capitalized).fixedSize(horizontal:false,vertical:true)
            }
            .font(.system(.subheadline,design:.rounded).weight(.bold))
            .multilineTextAlignment(.leading)
            .foregroundStyle(selected ? .white : SonaPalette.ink)
            .padding(.horizontal,8).padding(.vertical,4)
            .frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
            .background(selected ? SonaPalette.teal : SonaPalette.mint.opacity(0.60),
                        in:RoundedRectangle(cornerRadius:12))
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .disabled(!selected && book.pins.count >= 5)
    }

    private var progress: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(book.remembers ? "Family islands" : "This visit")
                .font(.system(.headline,design:.rounded).weight(.heavy)).accessibilityAddTraits(.isHeader)
            caption("Each spoken turn can add one star, up to 99 per island. Bonus puzzles never count as speech practice.")
            ForEach(book.recent,id:\.self) { id in
                if let item = library.parent.first(where: { $0.id == id }), let page = book.pages[id] {
                    Divider()
                    VStack(alignment:.leading,spacing:3) {
                        Text(item.title).font(.headline)
                        caption("\(page.stars) ★  ·  \(page.treasures)/6 treasures  ·  \(page.wins.reduce(0,+)) bonus wins")
                    }.accessibilityElement(children:.combine)
                }
            }
        }.padding(16).background(.white,in:RoundedRectangle(cornerRadius:20))
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(.subheadline,design:.rounded))
            .foregroundStyle(SonaPalette.muted).fixedSize(horizontal:false,vertical:true)
    }

    private func save(_ change: StudioPassportPreference) {
        do {
            try library.setPreferences(change,owner:owner)
            issue = nil
        } catch {
            issue = "This change couldn’t be saved. Please try again."
        }
    }
}
#endif
