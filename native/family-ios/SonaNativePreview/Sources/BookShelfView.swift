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

private struct NativeBookCatalog: Decodable {
    struct Addition: Decodable { let bookIDs: [String] }
    let version: Int
    let books: [NativeBook]
    let nativeAdditions: [Addition]?

    // A sound-level reading record predates native-only titles and cannot complete them.
    func containsLegacyTitle(_ id: String) -> Bool {
        !(nativeAdditions ?? []).contains { $0.bookIDs.contains(id) }
    }

    func filtered(sound: String, position: BookPosition?, day: String) -> [NativeBook] {
        books.filter {
            (sound.isEmpty || $0.sound.uppercased() == sound) && $0.inSeason(on: day)
                && (position == nil || $0.position == position)
        }.sorted { first, second in
            let firstOpen = first.isOpen(on: day), secondOpen = second.isOpen(on: day)
            if firstOpen != secondOpen { return firstOpen }
            if !firstOpen { return (first.opens ?? "") < (second.opens ?? "") }
            return false
        }
    }

    static let bundled = Result {
        let url = Bundle.main.url(forResource: "Books", withExtension: "json", subdirectory: "Content")
            ?? Bundle.main.url(forResource: "Books", withExtension: "json")
        guard let url else { throw BookArtworkError.unavailable }
        let catalog = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard catalog.version == 1, !catalog.books.isEmpty,
              Set(catalog.books.map(\.id)).count == catalog.books.count,
              catalog.books.allSatisfy({ !$0.pages.isEmpty }) else { throw BookArtworkError.unavailable }
        #if DEBUG || SONA_POSITION_BOOKS
        // Keep the original shelf usable even if a review bundle is missing or malformed.
        let supplement = Bundle.main.url(forResource: "PositionBooks", withExtension: "json", subdirectory: "Content")
            ?? Bundle.main.url(forResource: "PositionBooks", withExtension: "json")
        guard let supplement,
              let stories = try? JSONDecoder().decode(PositionStories.self, from: Data(contentsOf: supplement))
        else { return catalog }
        return stories.adding(to: catalog) ?? catalog
        #else
        return catalog
        #endif
    }
}

private enum BookPosition: String, Decodable, CaseIterable {
    case initial = "i", medial = "m", final = "f"
    var label: String {
        switch self {
        case .initial: return "Beginning"
        case .medial: return "Middle"
        case .final: return "End"
        }
    }
}

// Reuse the original accessible illustrations, never their audio or reading history.
private struct PositionStories: Decodable {
    struct Story: Decodable {
        struct Line: Decodable {
            let scene: Int
            let text, key: String
        }
        let id, title, sound, source: String
        let position: BookPosition
        let coverPage: Int
        let pages: [Line]
    }
    let version: Int
    let initialIDs: Set<String>
    let descriptions: [String: [String]]
    let books: [Story]

    func adding(to catalog: NativeBookCatalog) -> NativeBookCatalog? {
        let art = Dictionary(uniqueKeysWithValues: catalog.books.map { ($0.id, $0) })
        let sounds = Set(catalog.books.map(\.sound))
        var ids = Set(art.keys)
        var titles = Set(catalog.books.map { $0.title.lowercased() })
        guard version == 1, !books.isEmpty, initialIDs.isSubset(of: ids) else { return nil }
        var result = catalog.books
        for index in result.indices where initialIDs.contains(result[index].id) {
            result[index].position = .initial
        }
        for story in books {
            guard let source = art[story.source], source.season == nil, source.opens == nil,
                  sounds.contains(story.sound), ids.insert(story.id).inserted,
                  titles.insert(story.title.lowercased()).inserted else { return nil }
            let descriptions = descriptions[story.source]
            guard descriptions == nil || descriptions?.count == source.pages.count else { return nil }
            var pages: [NativeBookPage] = []
            for line in story.pages {
                guard line.scene > 0, line.scene <= source.pages.count,
                      !line.text.isEmpty, !line.key.isEmpty else { return nil }
                let scene = source.pages[line.scene - 1]
                let alt = scene.alt.isEmpty ? descriptions?[line.scene - 1] : scene.alt
                guard let alt, !alt.isEmpty else { return nil }
                pages.append(NativeBookPage(text: line.text, art: scene.art, alt: alt,
                                            emoji: scene.emoji, crop: scene.crop, key: line.key))
            }
            guard let index = story.pages.firstIndex(where: { $0.scene == story.coverPage }) else { return nil }
            let cover = pages[index]
            result.append(NativeBook(id: story.id, title: story.title, sound: story.sound,
                                     emoji: cover.emoji, cover: cover.art, coverAlt: cover.alt,
                                     pages: pages, opens: nil, season: nil, position: story.position))
        }
        let additions = (catalog.nativeAdditions ?? []) + [.init(bookIDs: books.map(\.id))]
        return NativeBookCatalog(version: catalog.version, books: result, nativeAdditions: additions)
    }
}

private struct NativeBook: Decodable, Identifiable {
    let id: String
    let title: String
    let sound: String
    let emoji: String
    let cover: String
    let coverAlt: String
    let pages: [NativeBookPage]
    let opens: String?
    let season: NativeBookSeason?
    var position: BookPosition?
    var positionSummary: String { position.map { $0.label + " · " } ?? "" }

    func inSeason(on day: String) -> Bool {
        guard let season else { return true }
        return season.startsOn <= day && day <= season.endsOn
    }

    func isOpen(on day: String) -> Bool { opens.map { $0 <= day } ?? true }

    static func soundLabel(_ sound: String) -> String { sound == "THV" ? "TH (voiced)" : sound }
}

private struct NativeBookSeason: Decodable {
    let startsOn: String
    let endsOn: String
}

private struct NativeBookPage: Decodable {
    let text: String
    let art: String
    let alt: String
    let emoji: String
    let crop: BookArtCrop?
    let key: String?
}

struct BookArtCrop: Decodable, Hashable, Sendable {
    let column: Int
    let row: Int
    let columns: Int
    let rows: Int
}

private enum BookCalendar {
    static func day(_ date: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = .current
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: date)
    }

    static func label(_ day: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.calendar = Calendar(identifier: .gregorian)
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: day) else { return day }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}

private struct NativeBookReader: View {
    let book: NativeBook
    let spokenReading: NativeReadingAccess?
    @Binding var bookmark: BookBookmark
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var page: Int
    @State private var readOnly = false
    @State private var unavailableMicrophonePage: Int?
    @State private var processedPage: Int?
    @StateObject private var playback = NativeReadingPlayback()

    init(book: NativeBook, bookmark: Binding<BookBookmark>, spokenReading: NativeReadingAccess?) {
        self.book = book
        self.spokenReading = spokenReading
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

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                readerHeader

                if typeSize.isAccessibilitySize || geometry.size.height < 450 {
                    ScrollView {
                        readerContent(artHeight: 240)
                            .padding(.vertical, 8)
                    }
                } else {
                    readerContent(artHeight: nil)
                        .frame(maxHeight: .infinity)
                }

                readingControls
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 12)
            }
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    @ViewBuilder private var readingControls: some View {
        if let moment = playback.moment, let spokenReading {
            ReadingSpeechMomentView(plan: moment, isCurrent: {
                spokenReading.isCurrent() && playback.moment?.id == moment.id
            }, creditPlayRep: spokenReading.credit, onAdvance: { _ in finishMoment() }, onReadOnly: { scope in
                if scope == .visit { readOnly = true }
                else { unavailableMicrophonePage = page }
                playback.stop(keepCaptionReplay: true)
                processedPage = page
            }, onExit: { dismiss() }, onMicrophoneAllowed: spokenReading.rememberPermission,
               onSkip: finishMoment, acousticCarry: playback.acousticCarry, voice: playback.narration,
               emphasizedWord: NativeSpeechEmphasis.formatted(playback.promptPieces, fallback: moment.word))
            .id(moment.id)
        } else if playback.needsResume {
            Button("Resume reading") { Task { await preparePage() } }
                .buttonStyle(EchoAction.Style())
        } else if waitingForWord {
            ReadingEchoTurn(speaking: playback.narrating)
        } else {
            readerControls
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

    private var readerHeader: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(.body, design: .rounded).weight(.bold))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.8), in: Circle())
            }
            .accessibilityLabel("Back to Books")
            .accessibilityIdentifier("book-close")
            .disabled(playback.moment != nil)

            Text(book.title)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !isCover && !isEnd {
                Text("\(page + 1) / \(book.pages.count)")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .accessibilityLabel("Page \(page + 1) of \(book.pages.count)")
                    .accessibilityIdentifier("book-page-count")
            }
        }
        .foregroundStyle(BookPalette.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func readerContent(artHeight: CGFloat?) -> some View {
        VStack(spacing: 14) {
            BookArtwork(
                path: isCover ? book.cover : currentPage.art,
                crop: isCover ? nil : currentPage.crop,
                emoji: isCover ? book.emoji : currentPage.emoji,
                mode: .fit,
                imageDescription: isCover ? book.coverAlt : (isEnd ? "" : currentPage.alt)
            )
            .frame(height: artHeight)
            .frame(maxWidth: .infinity, maxHeight: artHeight == nil ? .infinity : nil)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 40).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if value.translation.width < -40 { nextPage() }
                else if value.translation.width > 40 { previousPage() }
            })

            VStack(spacing: 10) {
                if isCover {
                    Text(book.title)
                        .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                    Text("A picture book to enjoy together.")
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(BookPalette.secondary)
                } else if isEnd {
                    Text("The End")
                        .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("book-finished")
                    Text("You finished \(book.title).")
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(BookPalette.secondary)
                } else {
                    Text(NativeSpeechEmphasis.formatted(playback.captionPieces, fallback: currentPage.text))
                        .font(.system(.title2, design: .rounded).weight(.semibold))
                        .accessibilityIdentifier("book-page-text")
                }
            }
            .foregroundStyle(BookPalette.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 22))
        }
        .padding(.horizontal, 20)
    }

    private var readerControls: some View {
        HStack(spacing: 12) {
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
            .disabled(isCover)
            .opacity(isCover ? 0 : 1)
            .accessibilityHidden(isCover)
            .accessibilityLabel(isEnd ? "Read again" : "Previous page")
            .accessibilityIdentifier("book-previous")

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
                if isEnd { dismiss() } else { nextPage() }
            } label: {
                HStack(spacing: 10) {
                    Text(isCover ? "Open story" : isEnd ? "Books" : page == book.pages.count - 1 ? "Finish story" : "Next")
                    Spacer(minLength: 4)
                    Image(systemName: isEnd ? "books.vertical" : "arrow.right")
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

private enum BookArtworkError: Error { case unavailable }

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
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: mode)
                        .frame(width: geometry.size.width, height: geometry.size.height)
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

private struct BookBarBackground: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16, *) {
            content.toolbarBackground(BookPalette.paper, for: .navigationBar)
        } else {
            content
        }
    }
}
