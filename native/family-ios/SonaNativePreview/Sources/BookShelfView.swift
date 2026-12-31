import SwiftUI
import UIKit
import ImageIO

/// Reading position only. Finishing a book never creates a speech-practice rep.
struct BookBookmark: Codable, Equatable {
    var page: Int
    var finished: Bool

    init(page: Int = 0, finished: Bool = false) {
        self.page = page
        self.finished = finished
    }
}

struct BookShelfView: View {
    let targetSound: String
    let access: FamilyLibraryAccess
    var preferredPosition: String?
    var assignedPosition: String?
    var readTitles: [String] = []
    var oldReadSounds: [String] = []
    var onFinished: (String) -> Void = { _ in }
    var onLocked: () -> Void = {}
    var spokenReading: NativeReadingAccess?
    @Binding var bookmarks: [String: BookBookmark]

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var catalog: NativeBookCatalog?
    @State private var catalogFailed = false
    @State private var selectedBook: NativeBook?
    @State private var position: BookPosition?
    @State private var today = Date()

    private var sound: String {
        targetSound.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    private var visibleBooks: [NativeBook] {
        catalog?.filtered(sound: sound, position: position, day: BookCalendar.day(today)) ?? []
    }

    private var hasPositions: Bool {
        catalog?.books.contains { $0.position != nil && (sound.isEmpty || $0.sound == sound) } == true
    }

    private var homeworkPosition: BookPosition? {
        hasPositions ? assignedPosition.flatMap(BookPosition.init(rawValue:)) : nil
    }

    private func resetPosition() {
        selectedBook = nil
        position = hasPositions ? (assignedPosition ?? preferredPosition).flatMap(BookPosition.init(rawValue:)) : nil
    }

    private var continuingBook: NativeBook? {
        visibleBooks.first {
            guard $0.isOpen(on: BookCalendar.day(today)), access.allowsBook(named: $0.title),
                  let mark = bookmarks[$0.id] else { return false }
            return !mark.finished && mark.page > 0 && mark.page < $0.pages.count
        }
    }

    var body: some View {
        SonaNavigation {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    shelfHeading

                    #if DEBUG || SONA_STUDIO
                    if position == nil { StudioShelf(kind: "book", quietOnly: false) }
                    #endif

                    if catalogFailed {
                        emptyShelf("Stories couldn’t open", message: "Please try again.", symbol: "book.closed")
                        Button("Try again", action: loadCatalog)
                    } else if visibleBooks.isEmpty {
                        emptyShelf(
                            "No stories here yet",
                            message: "There aren’t any available books for this sound today.",
                            symbol: "books.vertical"
                        )
                    } else {
                        if let book = continuingBook {
                            continueCard(book)
                        }

                        LazyVGrid(
                            columns: typeSize.isAccessibilitySize
                                ? [GridItem(.flexible())]
                                : [GridItem(.adaptive(minimum: 130, maximum: 240), spacing: 18, alignment: .top)],
                            alignment: .leading, spacing: 25
                        ) {
                            ForEach(visibleBooks) { book in
                                bookCard(book)
                                    #if DEBUG || SONA_STUDIO
                                    .modifier(StudioCustomize(source: .book(book.id), title: book.title))
                                    #endif
                            }
                        }
                    }
                }
                .padding(22)
                .frame(maxWidth: 840)
                .frame(maxWidth: .infinity)
            }
            .background(BookPalette.paper)
            .navigationTitle("Books")
            .modifier(BookBarBackground())
            .fullScreenCover(item: $selectedBook) { book in
                NativeBookReader(
                    book: book,
                    bookmark: Binding(
                        get: { bookmarks[book.id] ?? BookBookmark() },
                        set: { bookmark in
                            let newlyFinished = bookmark.finished && bookmarks[book.id]?.finished != true
                            bookmarks[book.id] = bookmark
                            if newlyFinished { onFinished(book.title) }
                        }
                    ),
                    spokenReading: spokenReading
                )
            }
        }
        .tint(BookPalette.teal)
        .preferredColorScheme(.light)
        .task { if catalog == nil { loadCatalog() } }
        .onChange(of: targetSound) { _ in resetPosition() }
        .onChange(of: preferredPosition) { _ in resetPosition() }
        .onChange(of: assignedPosition) { _ in resetPosition() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { today = Date() }
        }
    }

    private func emptyShelf(_ title: String, message: String, symbol: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 37))
                .accessibilityHidden(true)
            Text(title).font(.system(.headline, design: .rounded).weight(.heavy))
            Text(message).font(.system(.subheadline, design: .rounded))
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(BookPalette.secondary)
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var shelfHeading: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(hasPositions && homeworkPosition == nil ? "Where do you hear the sound?" : "Choose a story to read.")
                .font(.system(.title3, design: .rounded).weight(.medium))
                .foregroundStyle(BookPalette.secondary)

            HStack(spacing: 8) {
                Image(systemName: "books.vertical")
                Text(sound.isEmpty ? "All sounds" : NativeBook.soundLabel(sound) + " sound stories")
            }
            .font(.system(.subheadline, design: .rounded).weight(.bold))
            .foregroundStyle(BookPalette.teal)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(BookPalette.mint, in: Capsule())
            .accessibilityIdentifier("books-current-sound")
            .accessibilityHint("Your current sound. Changes belong in Grown-ups.")

            if let homeworkPosition {
                Label("Homework · " + homeworkPosition.label + " of a word", systemImage: "lock.fill")
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(BookPalette.ink)
            } else if hasPositions {
                let count = typeSize.isAccessibilitySize ? 1 : (typeSize > .large ? 2 : 4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: count), spacing: 8) {
                    positionButton(nil)
                    ForEach(BookPosition.allCases, id: \.self) { positionButton($0) }
                }
            }
        }
    }

    private func positionButton(_ choice: BookPosition?) -> some View {
        let active = choice == position
        let label = choice?.label ?? "All"
        return Button { position = choice } label: {
            VStack(spacing: 6) {
                HStack(spacing: 3) {
                    ForEach(BookPosition.allCases, id: \.self) { part in
                        Capsule()
                            .fill(active ? Color.white : BookPalette.teal)
                            .opacity(choice == nil || choice == part ? 1 : 0.23)
                            .frame(width: 11, height: 5)
                    }
                }
                .accessibilityHidden(true)
                Text(label)
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(active ? .white : BookPalette.ink)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(active ? BookPalette.ink : Color.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(BookPalette.line))
        }
        .buttonStyle(BookPressStyle())
        .accessibilityLabel(choice == nil ? "All word positions" : label + " of a word")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("books-position-" + (choice?.rawValue ?? "all"))
    }

    private func continueCard(_ book: NativeBook) -> some View {
        Button {
            selectedBook = book
        } label: {
            HStack(spacing: 16) {
                BookArtwork(path: book.cover, emoji: book.emoji, mode: .fill, retryable: false)
                    .frame(width: 76, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 6) {
                    Text("CONTINUE READING")
                        .font(.system(.caption, design: .rounded).weight(.heavy))
                        .tracking(0.8)
                        .foregroundStyle(BookPalette.teal)
                    Text(book.title)
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(BookPalette.ink)
                    Text("Page \((bookmarks[book.id]?.page ?? 0) + 1) of \(book.pages.count)")
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(BookPalette.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.right")
                    .foregroundStyle(BookPalette.teal)
            }
            .padding(14)
            .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(BookPalette.line))
        }
        .buttonStyle(BookPressStyle())
        .accessibilityIdentifier("books-continue")
    }

    private func bookCard(_ book: NativeBook) -> some View {
        let released = book.isOpen(on: BookCalendar.day(today))
        let open = released && access.allowsBook(named: book.title)
        let status = released ? "Premium" : "Coming " + BookCalendar.label(book.opens ?? "")
        let finished = bookmarks[book.id]?.finished == true || readTitles.contains(book.title)
            || (oldReadSounds.contains(book.sound.uppercased()) && catalog?.containsLegacyTitle(book.id) == true)

        return Button {
            guard open else { if released { onLocked() }; return }
            selectedBook = book
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                BookArtwork(path: book.cover, emoji: book.emoji, mode: .fill, retryable: false)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(alignment: .topTrailing) {
                        if finished {
                            Image(systemName: "checkmark")
                                .font(.system(.caption, design: .rounded).weight(.heavy))
                                .foregroundStyle(.white)
                                .padding(9)
                                .background(BookPalette.teal, in: Circle())
                                .padding(9)
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(BookPalette.line.opacity(0.5)))

                Text(book.title)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(BookPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(book.positionSummary + (open ? "\(book.pages.count) pages" : status))
                    .font(.system(.caption, design: .rounded).weight(.medium))
                    .foregroundStyle(BookPalette.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .opacity(open ? 1 : 0.55)
            .contentShape(Rectangle())
        }
        .buttonStyle(BookPressStyle())
        .disabled(!open && (!released || !access.offersLockedContent))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(book.title + (finished ? ", finished" : "") + ", " + book.positionSummary + "\(book.pages.count) pages")
        .accessibilityHint(open ? (finished ? "Read again" : "Open story") : status)
        .accessibilityIdentifier("book-" + book.id)
    }

    #if DEBUG || SONA_STUDIO
    // Re-read release and seasonal boundaries when the adult unlocks Studio.
    static func customizableBook(id: String, on day: String) -> (title: String, sound: String)? {
        guard let catalog = try? NativeBookCatalog.bundled.get(),
              let book = catalog.books.first(where: { $0.id == id }),
              book.inSeason(on: day), book.isOpen(on: day) else { return nil }
        return (book.title, book.sound)
    }
    #endif

    private func loadCatalog() {
        do {
            catalog = try NativeBookCatalog.bundled.get()
            resetPosition()
            catalogFailed = false
        } catch {
            catalogFailed = true
        }
    }
}

extension BookCalendar {
    static func label(_ day: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.calendar = Calendar(identifier: .gregorian)
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: day) else { return day }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}

/// What waits after the last page. Only Today's story has one: a game.
struct BookReward {
    let game: NativeGame?
    let onPlay: () -> Void
    let onClose: () -> Void
}

struct NativeBookReader: View {
    let book: NativeBook
    let spokenReading: NativeReadingAccess?
    let reward: BookReward?
    @Binding var bookmark: BookBookmark
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var page: Int
    @State private var readOnly = false
    @State private var unavailableMicrophonePage: Int?
    @State private var processedPage: Int?
    @State private var closing = false
    @StateObject private var playback = NativeReadingPlayback()

    init(book: NativeBook, bookmark: Binding<BookBookmark>, spokenReading: NativeReadingAccess?, reward: BookReward? = nil) {
        self.book = book
        self.spokenReading = spokenReading
        self.reward = reward
        self._bookmark = bookmark
        let mark = bookmark.wrappedValue
        self._page = State(initialValue: mark.finished || mark.page <= 0 ? -1 : min(mark.page, book.pages.count - 1))
    }

    private var isCover: Bool { page < 0 }
    private var isEnd: Bool { page >= book.pages.count }
    private var currentPage: NativeBookPage { book.pages[min(max(0, page), book.pages.count - 1)] }
    private var waitingForWord: Bool {
        spokenReading != nil && !readOnly && !isCover && !isEnd && currentPage.key != nil &&
            (processedPage != page || playback.moment != nil)
    }
    private var shownWord: AttributedString {
        NativeSpeechEmphasis.formatted(playback.promptPieces, fallback: currentPage.key ?? "")
    }

    var body: some View {
        GeometryReader { geometry in
            if typeSize.isAccessibilitySize || geometry.size.height < 450 {
                ScrollView {
                    leaf(minimumArt: 260, wide: geometry.size.width > 600)
                        .frame(minHeight: geometry.size.height)
                }
            } else {
                leaf(minimumArt: 120, wide: geometry.size.width > 600)
            }
        }
        .background(BookPalette.paper.ignoresSafeArea())
        .preferredColorScheme(.light)
        .onChange(of: page) { value in
            unavailableMicrophonePage = nil
            guard value >= 0 else { return }
            bookmark = BookBookmark(page: min(value, book.pages.count), finished: bookmark.finished || value >= book.pages.count)
        }
        .task(id: page) { await preparePage() }
        .task(id: page + 1) {
            let next = page + 1
            guard book.pages.indices.contains(next) else { return }
            let line = book.pages[next]
            _ = try? await NativeArtworkLoader.shared.image(path: line.art, crop: line.crop)
        }
        .nativeReminderAudioOwner(playback) { $0.leaveReader() }
        .onDisappear { playback.leaveReader() }
        .onChange(of: scenePhase) { if $0 != .active { playback.pauseNarration() } }
    }

    /// The picture has the whole screen down to a small card with the words.
    private func leaf(minimumArt: CGFloat, wide: Bool) -> some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: minimumArt, maxHeight: .infinity)
                .background {
                    BookArtwork(
                        path: isCover ? book.cover : currentPage.art,
                        crop: isCover ? nil : currentPage.crop,
                        emoji: isCover ? book.emoji : currentPage.emoji,
                        mode: .fit, bleed: true,
                        imageDescription: isCover ? book.coverAlt : (isEnd ? "" : currentPage.alt)
                    )
                    .padding(.bottom, -30) // Behind the card's round corners.
                    .ignoresSafeArea(edges: .top)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 40).onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    if value.translation.width < -40 { nextPage() }
                    else if value.translation.width > 40 { previousPage() }
                })
                .overlay(alignment: .top) { readerHeader }
            VStack(spacing: 12) {
                words(wide: wide)
                readingControls
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 8)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous).fill(BookPalette.paper)
                    .padding(.bottom, -28)
                    .ignoresSafeArea(edges: .bottom)
            }
        }
    }

    @ViewBuilder private func words(wide: Bool) -> some View {
        Group {
            if isCover {
                Text(book.title)
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
            } else if isEnd {
                VStack(spacing: 10) {
                    Text("The End")
                        .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("book-finished")
                    if let game = reward?.game {
                        HStack(spacing: 14) {
                            Image(game.cover).resizable().scaledToFill().frame(width: 84, height: 84)
                                .clipShape(RoundedRectangle(cornerRadius: 20)).accessibilityHidden(true)
                            Text("You read the whole story! Now you get to play \(game.title).")
                                .font(.system(.headline, design: .rounded).weight(.bold))
                                .multilineTextAlignment(.leading)
                        }
                    } else {
                        Text("You finished \(book.title).")
                            .font(.system(.body, design: .rounded))
                            .foregroundStyle(BookPalette.secondary)
                    }
                }
            } else {
                Text(NativeSpeechEmphasis.formatted(playback.captionPieces, fallback: currentPage.text))
                    .font(.system(wide ? .largeTitle : .title2, design: .rounded).weight(.semibold))
                    .accessibilityIdentifier("book-page-text")
            }
        }
        .foregroundStyle(BookPalette.ink)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    #if DEBUG
    /// "--picture rosie-red-wagon:5:1" is that page with the microphone on and
    /// one saying heard, which a cloud Mac with no microphone cannot reach.
    private static let pictureSayings: Int? = {
        let args = ProcessInfo.processInfo.arguments
        guard let at = args.firstIndex(of: "--picture"), args.indices.contains(at + 1) else { return nil }
        let parts = args[at + 1].split(separator: ":")
        return parts.count == 3 ? Int(parts[2]) : nil
    }()
    #endif

    @ViewBuilder private var readingControls: some View {
        #if DEBUG
        if let said = Self.pictureSayings, !isCover, !isEnd {
            BookWordRow(word: shownWord, spoken: currentPage.key ?? "", status: "", symbol: "mic.fill",
                        done: said, total: 2, onTap: {}, onSkip: {})
        } else { liveControls }
        #else
        liveControls
        #endif
    }

    @ViewBuilder private var liveControls: some View {
        if let moment = playback.moment, let spokenReading {
            ReadingSpeechMomentView(plan: moment, isCurrent: {
                spokenReading.isCurrent() && playback.moment?.id == moment.id
            }, creditPlayRep: spokenReading.credit, onAdvance: { _ in finishMoment() }, onReadOnly: { scope in
                if scope == .visit { readOnly = true }
                else { unavailableMicrophonePage = page }
                playback.stop(keepCaptionReplay: true)
                processedPage = page
            }, onExit: leave, onMicrophoneAllowed: spokenReading.rememberPermission,
               onSkip: finishMoment, acousticCarry: playback.acousticCarry, voice: playback.narration,
               emphasizedWord: NativeSpeechEmphasis.formatted(playback.promptPieces, fallback: moment.word),
               closing: closing)
            .id(moment.id)
        } else if playback.needsResume {
            Button("Resume reading") { Task { await preparePage() } }
                .buttonStyle(EchoAction.Style())
        } else if waitingForWord {
            BookWordRow(word: shownWord, spoken: currentPage.key ?? "", status: "",
                        symbol: "waveform", total: 2, keepsSkipPlace: true)
        } else {
            VStack(spacing: 8) {
                // No microphone: a grown-up can still ask.
                if !isCover, !isEnd, let key = currentPage.key {
                    BookWordRow(word: shownWord, spoken: key, status: "Say it out loud!", symbol: "bubble.left.fill")
                }
                readerControls
            }
        }
    }

    private func preparePage(asCaptionOnly: Bool = false) async {
        playback.stop()
        guard let spokenReading, !isEnd else { return }
        let current = page
        let line = currentPage
        let input = NativeReadingPageInput(title: book.title, sound: book.sound, caption: line.text,
                                           word: line.key, captions: book.pages.map(\.text),
                                           position: book.position?.rawValue)
        if isCover {
            if scenePhase == .active { await playback.prepareCover(input, using: spokenReading) }
            return
        }
        await playback.prepare(input, using: spokenReading, mode: .book,
                               readOnly: readOnly || unavailableMicrophonePage == current || asCaptionOnly,
                               nextCaption: book.pages.indices.contains(current + 1) ? book.pages[current + 1].text : nil)
        if page == current && !Task.isCancelled { processedPage = current }
    }

    private func finishMoment() {
        playback.stop()
        processedPage = page
        nextPage()
    }

    private func leave() {
        if let reward { reward.onClose() } else { dismiss() }
    }

    private var readerHeader: some View {
        HStack {
            Button {
                // The question puts the microphone away first, then leaves.
                if playback.moment != nil { closing = true } else { leave() }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 46, height: 46)
                    .background(BookPalette.paper.opacity(0.94), in: Circle())
                    .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
            }
            .accessibilityLabel(reward == nil ? "Back to Books" : "Back to Home")
            .accessibilityIdentifier("book-close")
            Spacer()
            if !isCover && !isEnd {
                Text("\(page + 1) / \(book.pages.count)")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .padding(.horizontal, 13).frame(height: 34)
                    .background(BookPalette.paper.opacity(0.94), in: Capsule())
                    .accessibilityLabel("Page \(page + 1) of \(book.pages.count)")
                    .accessibilityIdentifier("book-page-count")
            }
        }
        .foregroundStyle(BookPalette.ink)
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    private var readerControls: some View {
        HStack(spacing: 12) {
            // A cover has nothing before it, and Today's story goes on to its game.
            if !isCover, !(isEnd && reward != nil) {
            Button {
                if isEnd { page = -1 } else { previousPage() }
            } label: {
                Group {
                    if isEnd { Text("Read again") }
                    else { Image(systemName: "arrow.left") }
                }
                .font(.system(.body, design: .rounded).weight(.bold))
                .foregroundStyle(BookPalette.ink)
                .padding(.horizontal, isEnd ? 15 : 20)
                .frame(minHeight: 52)
                .background(.white, in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(BookPalette.line))
            }
            .accessibilityLabel(isEnd ? "Read again" : "Previous page")
            .accessibilityIdentifier("book-previous")
            }

            if !isCover, !isEnd, playback.canReplayCaption {
                Button {
                    Task { await preparePage(asCaptionOnly: true) }
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.body.weight(.bold))
                        .foregroundStyle(BookPalette.ink)
                        .frame(width: 48, height: 52)
                        .background(.white, in: RoundedRectangle(cornerRadius: 17))
                }
                .accessibilityLabel("Hear it")
                .accessibilityIdentifier("book-caption-replay")
            }

            Button {
                if !isEnd { nextPage() }
                else if let reward, reward.game != nil { reward.onPlay() }
                else { leave() }
            } label: {
                HStack(spacing: 10) {
                    Text(nextTitle)
                    Spacer(minLength: 4)
                    Image(systemName: !isEnd ? "arrow.right" : reward == nil ? "books.vertical" : reward?.game == nil ? "house.fill" : "gamecontroller.fill")
                }
                .font(.system(.body, design: .rounded).weight(.bold))
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 52)
                .modifier(EchoAction())
            }
            .accessibilityIdentifier("book-next")
        }
        .buttonStyle(BookPressStyle())
    }

    private var nextTitle: String {
        if isCover { return "Open story" }
        if isEnd { return reward == nil ? "Books" : reward?.game == nil ? "Back to Home" : "Play!" }
        return page == book.pages.count - 1 ? "Finish story" : "Next"
    }

    private func nextPage() {
        guard !isEnd, !waitingForWord else { return }
        playback.stop()
        page += 1
    }

    private func previousPage() {
        guard page >= 0, playback.moment == nil else { return }
        playback.stop()
        page -= 1
    }
}

private enum BookPalette {
    static let paper = Color(red: 1, green: 0.969, blue: 0.933)
    static let ink = Color(red: 0.153, green: 0.137, blue: 0.216)
    static let secondary = Color(red: 0.40, green: 0.37, blue: 0.43)
    static let mint = Color(red: 0.88, green: 0.96, blue: 0.93)
    static let line = Color(red: 0.84, green: 0.82, blue: 0.78)
    static let teal = Color(red: 0.067, green: 0.498, blue: 0.518)
}

private struct BookPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.84 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// A bounded native image cache for the original Sona book and story art.
/// Catalog paths resolve into the app bundle, including on a fresh offline install.
actor NativeArtworkLoader {
    static let shared = NativeArtworkLoader()
    private let images = NSCache<NSString, UIImage>()
    private let data = NSCache<NSString, NSData>()
    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
        images.totalCostLimit = 24 * 1024 * 1024
        images.countLimit = 40
        data.totalCostLimit = 12 * 1024 * 1024
    }

    func image(path: String, crop: BookArtCrop? = nil) async throws -> UIImage {
        guard path.range(of: #"^/assets/(books|adventure|crafted)/[a-z0-9/_-]+\.webp$"#, options: .regularExpression) != nil,
              let resources = bundle.resourceURL else { throw BookArtworkError.unavailable }
        let key = (path + "|" + String(describing: crop)) as NSString
        if let cached = images.object(forKey: key) { return cached }

        let bytes: Data
        if let cached = data.object(forKey: path as NSString) {
            bytes = cached as Data
        } else {
            let resourcePath = String(path.dropFirst("/assets/".count))
            let url = resources.appendingPathComponent(resourcePath, isDirectory: false)
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
            guard let size, size > 0, size <= 12 * 1024 * 1024 else { throw BookArtworkError.unavailable }
            bytes = try Data(contentsOf: url, options: .mappedIfSafe)
            data.setObject(bytes as NSData, forKey: path as NSString, cost: bytes.count)
        }
        try Task.checkCancellation()
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { throw BookArtworkError.unavailable }
        let decoded: CGImage
        if let crop {
            guard crop.columns > 0, crop.rows > 0, crop.column >= 0, crop.row >= 0,
                  crop.column < crop.columns, crop.row < crop.rows,
                  let original = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary) else {
                throw BookArtworkError.unavailable
            }
            // Match library.html cutScenes: floor each of the 3×2 cell sizes.
            let width = original.width / crop.columns, height = original.height / crop.rows
            guard width > 0, height > 0,
                  let scene = original.cropping(to: CGRect(x: crop.column * width, y: crop.row * height, width: width, height: height)) else {
                throw BookArtworkError.unavailable
            }
            decoded = Self.resized(scene, maximum: 1400)
        } else {
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1400,
                kCGImageSourceShouldCacheImmediately: true
            ] as CFDictionary) else { throw BookArtworkError.unavailable }
            decoded = image
        }
        let image = UIImage(cgImage: decoded)
        images.setObject(image, forKey: key, cost: decoded.bytesPerRow * decoded.height)
        return image
    }

    private static func resized(_ image: CGImage, maximum: CGFloat) -> CGImage {
        let scale = min(1, maximum / CGFloat(max(image.width, image.height)))
        guard scale < 1 else { return image }
        let width = max(1, Int(CGFloat(image.width) * scale)), height = max(1, Int(CGFloat(image.height) * scale))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }
}

private struct BookArtwork: View {
    let path: String
    var crop: BookArtCrop? = nil
    let emoji: String
    let mode: ContentMode
    /// A reading page: the picture runs down behind the words and as wide as it
    /// can go, losing at most a twelfth of each side. A tall phone has room left
    /// above a square picture, and the picture's own top edge, stretched and
    /// softened, carries its sky (or wall) on up there.
    var bleed = false
    var retryable = true
    var imageDescription = ""

    @State private var image: UIImage?
    @State private var failed = false
    @State private var retry = 0

    private var requestID: String { path + "|" + String(describing: crop) + "|\(retry)" }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                BookPalette.mint.opacity(0.55)
                if let image {
                    let room = geometry.size
                    let whole = min(room.width / image.size.width, room.height / image.size.height)
                    let filled = max(room.width / image.size.width, room.height / image.size.height)
                    let scale = bleed ? min(filled, whole * 1.2) : mode == .fill ? filled : whole
                    let height = image.size.height * scale
                    let above = bleed ? room.height - height : 0
                    let blend = above > 1 ? CGFloat(0.14) : 0
                    if above > 1, let edge = image.topEdge {
                        Image(uiImage: edge).resizable().scaleEffect(y: -1)
                            .frame(width: image.size.width * scale, height: above + height * blend)
                            .blur(radius: 14, opaque: true)
                            .frame(width: room.width, height: room.height, alignment: .top)
                            .clipped().accessibilityHidden(true)
                    } else if bleed && scale < filled {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: room.width, height: room.height)
                            .scaleEffect(1.15).blur(radius: 24, opaque: true)
                            .clipped().accessibilityHidden(true)
                    }
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: image.size.width * scale, height: height)
                        .mask(LinearGradient(stops: [
                            .init(color: blend > 0 ? .clear : .black, location: 0),
                            .init(color: .black, location: blend),
                            .init(color: .black, location: 1)
                        ], startPoint: .top, endPoint: .bottom))
                        .frame(width: room.width, height: room.height, alignment: above > 1 ? .bottom : .center)
                        .clipped()
                        .accessibilityLabel(Text(imageDescription))
                        .accessibilityHidden(imageDescription.isEmpty)
                } else if failed {
                    VStack(spacing: 8) {
                        Text(emoji).font(.system(size: min(54, max(25, geometry.size.width * 0.25))))
                            .accessibilityHidden(true)
                        if retryable {
                            Button("Load picture") { retry += 1 }
                                .font(.system(.caption, design: .rounded).weight(.bold))
                                .foregroundStyle(BookPalette.teal)
                                .padding(8)
                                .frame(minHeight: 44)
                        }
                    }
                } else {
                    ProgressView().tint(BookPalette.teal)
                        .accessibilityLabel("Loading picture")
                }
            }
        }
        .task(id: requestID) {
            failed = false
            do {
                let loaded = try await NativeArtworkLoader.shared.image(path: path, crop: crop)
                guard !Task.isCancelled else { return }
                image = loaded
            } catch {
                guard !Task.isCancelled else { return }
                image = nil
                failed = true
            }
        }
    }
}

private extension UIImage {
    /// The first few rows of the picture.
    var topEdge: UIImage? {
        guard let picture = cgImage,
              let rows = picture.cropping(to: CGRect(x: 0, y: 0, width: picture.width, height: max(2, picture.height / 25)))
        else { return nil }
        return UIImage(cgImage: rows)
    }
}

private struct BookBarBackground: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16, *) {
            content.toolbarBackground(BookPalette.paper, for: .navigationBar)
        } else {
            content
        }
    }
}
