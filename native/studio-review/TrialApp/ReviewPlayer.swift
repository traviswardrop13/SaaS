import SwiftUI

private typealias ReviewField<Value> = SwiftUI.State<Value>

// The two openings are shared. The manuscript stores the rest of path B after path A.
struct ReviewPlayerRoute {
    let index: Int
    let length: Int
    let book: Bool

    var alternate: Bool { book && index >= length }
    var number: Int { alternate ? index - length + 3 : index + 1 }
    var back: Int? { index == 0 ? nil : (book && index == length ? 1 : index - 1) }
    var forward: Int? { (book && index == 1) || number == length ? nil : index + 1 }
    var other: Int { alternate ? 2 : length }
    var shortLabel: String {
        if book && index >= 2 { return "\(alternate ? "B" : "A")\(number)" }
        return "\(number)"
    }
    var title: String {
        let path = book && index >= 2 ? (alternate ? " · Path B" : " · Path A") : ""
        return "\(book ? "Page" : "Round") \(number)\(path)"
    }

    static func resume(count: Int, finished: Set<Int>, flags: [Int]) -> Int {
        flags.first(where: (0..<count).contains) ?? (0..<count).first(where: { !finished.contains($0) }) ?? 0
    }

    static func canReview(count: Int, finished: Set<Int>, flags: [Int]) -> Bool {
        count > 0 && flags.isEmpty && finished.isSuperset(of: 0..<count)
    }
}

private enum ReviewPlayInk {
    static let navy = Color(red: 0.09, green: 0.16, blue: 0.25)
    static let paper = Color(red: 0.99, green: 0.978, blue: 0.938)
    static let pine = Color(red: 0.026, green: 0.36, blue: 0.32)
    static let mint = Color(red: 0.86, green: 0.94, blue: 0.89)
    static let rust = Color(red: 0.63, green: 0.20, blue: 0.10)
    static let peach = Color(red: 1, green: 0.9, blue: 0.83)
    static let slate = Color(red: 0.29, green: 0.35, blue: 0.41)
}

@MainActor struct ReviewPlayer: View {
    let pair: ReviewPair
    @ObservedObject var store: ReviewStore
    let startEarlier: Bool
    let onClose: () -> Void
    let onNext: (Bool) -> Void
    @Binding private var audioEnabled: Bool

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var phase
    @ReviewField private var version: Bool?
    @ReviewField private var index: Int

    init(pair: ReviewPair, store: ReviewStore, startEarlier: Bool,
         onClose: @escaping () -> Void, onNext: @escaping (Bool) -> Void, audioEnabled: Binding<Bool> = .constant(false)) {
        self.pair = pair
        self.store = store
        self.startEarlier = startEarlier
        self.onClose = onClose
        self.onNext = onNext
        self._audioEnabled = audioEnabled
        let evidence = pair.category == "book" ? store.seen(pair.id, earlier: startEarlier)
                                              : store.completed(pair.id, earlier: startEarlier)
        let first = ReviewPlayerRoute.resume(count: pair.current.manuscript.pages.count,
                                             finished: evidence,
                                             flags: store.flaggedPages(pair.id, earlier: startEarlier))
        _index = ReviewField(wrappedValue: first)
    }

    private typealias Ink = ReviewPlayInk
    private var earlier: Bool { version ?? startEarlier }
    private var entry: StudioShowcaseEntry { earlier ? pair.earlier : pair.current }
    private var book: Bool { pair.category == "book" }
    private var count: Int { entry.manuscript.pages.count }
    private var route: ReviewPlayerRoute { route(at: index) }
    private var draft: String { earlier ? "Earlier" : "New" }
    private var token: String { "\(pair.id)-\(earlier)-\(index)" }
    private var done: Set<Int> {
        book ? store.seen(pair.id, earlier: earlier) : store.completed(pair.id, earlier: earlier)
    }
    private var flagged: [Int] { store.flaggedPages(pair.id, earlier: earlier) }
    private var reviewed: Bool { store.verdict(pair.id, earlier: earlier) == .reviewed }
    private var canReview: Bool {
        ReviewPlayerRoute.canReview(count: count, finished: done, flags: flagged)
    }

    private func route(at page: Int) -> ReviewPlayerRoute {
        ReviewPlayerRoute(index: page, length: entry.brief.length, book: book)
    }

    var body: some View {
        GeometryReader { size in
            let wide = size.size.width >= 816 && !textSize.isAccessibilitySize
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 28))
                              : AnyLayout(VStackLayout(spacing: 18))
            VStack(spacing: 0) {
                header
                ScrollViewReader { reader in
                    ScrollView {
                        layout {
                            playArea.frame(maxWidth: 500)
                            sidebar.frame(maxWidth: wide ? 342 : 500)
                        }
                        .padding(.horizontal, wide ? 24 : 14)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                        .id("review-top")
                    }
                    .onChange(of: token) { _ in reader.scrollTo("review-top", anchor: .top) }
                }
            }
        }
        .font(.system(.body, design: .rounded))
        .foregroundColor(Ink.navy)
        .background(Ink.paper.ignoresSafeArea())
        .tint(Ink.pine)
        .buttonStyle(.plain)
        .preferredColorScheme(.light)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onClose) {
                Image(systemName: "chevron.left").font(.headline.bold())
                    .frame(width: 44, height: 44).background(.white, in: Circle())
            }
            .accessibilityLabel("Back to the shelf")
            .accessibilityIdentifier("review-close")
            VStack(alignment: .leading, spacing: 3) {
                Text("\(pair.category.capitalized) \(pair.id)  ·  /\(entry.brief.sound.lowercased())/")
                    .font(.caption.bold()).foregroundColor(Ink.pine)
                Text(entry.manuscript.title)
                    .font(.system(.headline, design: .rounded).weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            if !book {
                Button { audioEnabled.toggle() } label: {
                    Image(systemName:audioEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .frame(width:44,height:44).background(.white,in:Circle())
                }
                .accessibilityLabel(audioEnabled ? "Mute game sounds" : "Enable game sounds")
            }
            Button { onNext(earlier) } label: {
                Image(systemName: "chevron.right.2").font(.headline.bold())
                    .frame(width: 44, height: 44).background(Ink.mint, in: Circle())
            }
            .accessibilityLabel("Next project")
            .accessibilityIdentifier("review-next-project")
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var playArea: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                versionChoice("New", original: false)
                versionChoice("Earlier", original: true)
            }
            .padding(4).background(Ink.navy.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
            if entry.manuscript.pages.indices.contains(index) {
                let page = entry.manuscript.pages[index]
                HStack {
                    Text(route.title).font(.subheadline.bold())
                    Spacer(minLength: 4)
                    if pair.words.indices.contains(index) {
                        Text("Word  ·  \(pair.words[index])")
                            .font(.subheadline.bold()).foregroundColor(Ink.pine)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Ink.mint, in: Capsule())
                            .accessibilityLabel("Practice word, \(pair.words[index])")
                    }
                }
                .padding(.horizontal, 4)
                if !book { caption(page.text) }
                board(source: page.script, page: index, original: earlier, id: pair.id)
                    .id(token)
                if book { caption(page.text) }
                stepControls
            }
        }
    }

    private func caption(_ line: String) -> some View {
        var text=AttributedString(line)
        if pair.words.indices.contains(index) {
            let token=NSRegularExpression.escapedPattern(for:pair.words[index])
            if let match=line.range(of:"\\b"+token+"\\b",options:[.regularExpression,.caseInsensitive]),
               let range=Range(match,in:text) {
                text[range].foregroundColor=Ink.pine
                text[range].backgroundColor=Ink.mint
                text[range].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return Text(text)
            .font(.system(book ? .title3 : .callout, design: .rounded).weight(book ? .bold : .medium))
            .lineSpacing(3).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
    }

    private func versionChoice(_ name: String, original: Bool) -> some View {
        let selected = original == earlier
        return Button { version = original } label: {
            Text(name).font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundColor(selected ? .white : Ink.navy)
                .background(selected ? Ink.navy : Color.clear, in: RoundedRectangle(cornerRadius: 15))
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(original ? "review-first" : "review-current")
    }

    // Bind each callback to the instance that presented it, even during a version switch.
    private func board(source: String, page: Int, original: Bool, id: String) -> some View {
        let reading = book
        return StudioScriptBoard(source: source, book: reading) { won in
            if won && !reading { store.complete(id, earlier: original, page: page) }
        }
        .task(id: phase) {
            guard reading, phase == .active, !Task.isCancelled,
                  StudioOriginal.start(source, book: true) != nil else { return }
            store.visit(id, earlier: original, page: page)
        }
    }

    private var stepControls: some View {
        VStack(spacing: 9) {
            if book && index == 1 {
                Text("Choose a path").font(.headline)
                action("A · " + entry.manuscript.left, icon: "arrow.turn.up.right", primary: true) { index = 2 }
                action("B · " + entry.manuscript.right, icon: "arrow.turn.up.right") { index = entry.brief.length }
            }
            HStack(spacing: 9) {
                if let previous = route.back {
                    Button { index = previous } label: {
                        Image(systemName: "arrow.left").font(.headline)
                            .frame(width: 48, height: 48)
                            .background(.white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityLabel(book ? "Previous page" : "Previous round")
                }
                if let next = route.forward {
                    action(book ? "Turn page" : "Next round", icon: "arrow.right", primary: true) { index = next }
                } else if book && index != 1 {
                    action("Read path \(route.alternate ? "A" : "B")", icon: "arrow.triangle.branch", primary: true) {
                        index = route.other
                    }
                } else if !book {
                    if let missing = (0..<count).first(where: { !done.contains($0) && $0 != index }) {
                        action("Try round \(missing + 1)", icon: "arrow.uturn.backward") { index = missing }
                    } else {
                        action("Next project", icon: "arrow.right", primary: true) { onNext(earlier) }
                    }
                } else {
                    Spacer()
                }
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            progress
            issuePanel
            finishPanel
            VStack(alignment: .leading, spacing: 9) {
                Label("Sample request", systemImage: "quote.opening").font(.headline)
                Text(verbatim: pair.current.brief.idea).font(.callout).fixedSize(horizontal: false, vertical: true)
                if !earlier && !pair.note.isEmpty {
                    Divider()
                    Label("What changed", systemImage: "pencil").font(.headline)
                    Text(verbatim: pair.note).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                Text(earlier ? "An independent version of the same idea." : (pair.first == "clear" ? "The first draft passed the code checks." : pair.first == "trapped" ? "The first draft had a dead end. The fix passed." : "The first draft could not load. The fix passed."))
                    .font(.footnote).foregroundColor(Ink.slate)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
            Label("Offline preview. No microphone or practice credit.", systemImage: "mic.slash")
                .font(.footnote).foregroundColor(Ink.slate)
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 10) {
            let checked = done
            let flaggedSet = Set(flagged)
            HStack {
                Text(draft).font(.headline)
                Spacer()
                Text("\(checked.count) of \(count) \(book ? "read" : "won")")
                    .font(.subheadline.bold()).foregroundColor(Ink.pine)
            }
            if book {
                Text("Both paths share the first two pages.")
                    .font(.footnote).foregroundColor(Ink.slate)
            }
            let columns = textSize.isAccessibilitySize ? 3 : (count == 6 ? 3 : min(count,5))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 44), spacing: 6), count: columns), spacing: 7) {
                ForEach(0..<count, id: \.self) { page in
                    pageButton(page, checked: checked.contains(page), warning: flaggedSet.contains(page))
                }
            }
        }
    }

    private func pageButton(_ page: Int, checked: Bool, warning: Bool) -> some View {
        let selected = page == index
        let label = route(at: page)
        let background = warning ? Ink.peach : (checked ? Ink.mint : Color.white)
        let ink = warning ? Ink.rust : (checked ? Ink.pine : Ink.navy)
        return Button { index = page } label: {
            VStack(spacing: 2) {
                Text(label.shortLabel).font(.system(.subheadline, design: .rounded).bold())
                Image(systemName: warning ? "flag.fill" : (checked ? "checkmark" : "circle"))
                    .font(.system(size: 10, weight: .bold))
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundColor(ink).background(background, in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(selected ? Ink.navy : Color.clear, lineWidth: 2))
        }
        .accessibilityLabel(label.title)
        .accessibilityValue(warning ? "Flagged" : (checked ? (book ? "Read" : "Won") : "Unchecked"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("review-scene-\(page)")
    }

    private var issuePanel: some View {
        let selected = store.flags(pair.id, earlier: earlier, page: index)
        return VStack(alignment: .leading, spacing: 9) {
            Label("Flag \(route.title.lowercased())", systemImage: "flag").font(.headline)
            let columns = textSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
                ForEach(ReviewFlag.allCases) { flag in
                    let active = selected.contains(flag)
                    Button { store.flip(flag, id: pair.id, earlier: earlier, page: index) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: active ? "flag.fill" : "plus")
                            Text(flag.title).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(active ? Ink.rust : Ink.slate)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(active ? Ink.peach : Color.white, in: RoundedRectangle(cornerRadius: 13))
                    }
                    .accessibilityLabel("\(flag.title), \(draft), \(route.title)")
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .accessibilityIdentifier("review-flag-\(flag.rawValue)")
                }
            }
        }
    }

    private var finishPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let first = flagged.first {
                action("Revisit \(route(at: first).title.lowercased())", icon: "flag.fill") { index = first }
            }
            action(reviewed ? "Undo review" : "Mark as reviewed",
                   icon: reviewed ? "arrow.uturn.backward" : "checkmark.circle", primary: true) {
                if reviewed || canReview { store.mark(pair.id, earlier: earlier, reviewed: !reviewed) }
            }
            .disabled(!reviewed && !canReview)
            .opacity(reviewed || canReview ? 1 : 0.55)
            .accessibilityIdentifier("review-mark")
            if reviewed {
                Label("\(draft) reviewed", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.bold()).foregroundColor(Ink.pine)
            } else if !canReview {
                Text(!flagged.isEmpty ? "Resolve all flags before finishing this review." :
                     (book ? "Read both paths to finish this review." : "Win every round to finish this review."))
                    .font(.footnote).foregroundColor(Ink.slate)
            }
        }
    }

    private func action(_ title: String, icon: String, primary: Bool = false, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: icon).font(.system(.callout, design: .rounded).bold())
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundColor(primary ? .white : Ink.pine)
                .background(primary ? Ink.pine : Ink.mint, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}
