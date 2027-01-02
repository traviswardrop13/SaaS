import SwiftUI
import SonaFamilyAccess
import SonaFamilyBackup
import SonaFamilyMigration
import SonaSpeechCore

@main
struct SonaNativePreviewApp: App {
    @AppStorage("sona.preview.welcome") private var hasSeenWelcome = false
    @AppStorage("sona.preview.buddy") private var buddy: PreviewBuddy = .echo
    @AppStorage("sona.preview.sound") private var targetSound = ""
    @AppStorage("sona.preview.gameCompletions") private var completionsData = Data()
    @AppStorage("sona.preview.bookmarks") private var bookmarksData = Data()
    @AppStorage("sona.preview.adventureStart") private var adventureStart = 0.0
    @AppStorage("sona.preview.players.v1") private var savedPlayers = Data()
    @AppStorage("sona.native.reader-microphone-allowed") private var readerMicrophoneAllowed = false

    @State private var reminderExiting = false
    @StateObject private var reminderAudioOwners = NativeReminderAudioOwners()
    @State private var section: Destination = .home
    @State private var experience: Experience?
    @State private var practiceLoad: UUID?
    @State private var practiceLaunch: PracticeLaunch?
    @State private var practiceStatus: String?
    @State private var today = Date()
    @State private var arcadeLevelRevision = 0
    @State private var arcadeLevelLoad: UUID?
    @State private var arcadeLevelChoice: ArcadeLevelChoice?
    #if DEBUG || SONA_STUDIO
    @StateObject private var studio = StudioLibrary()
    @State private var studioVisit = UUID()
    @State private var showingWorld = false
    @State private var catalogRequest: StudioCatalogStart?
    @State private var newStudioRequest: StudioNewRequest?
    #endif
    @StateObject private var family = FamilyConnectionStore()
    @StateObject private var records = NativeFamilyState()
    @StateObject private var trialReminders = NativeTrialReminderStore.appDevice()
    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: FamilySheet?
    @State private var openLoginAfterSettings = false
    @State private var sessionGameAfterSettings: (owner: NativeFamilyChildID, game: NativeGame)?
    @State private var openingFamilyAction = false
    @State private var clearingRemovedPlayers = false
    @State private var setupHandoff: SetupSession?
    @State private var trialReminderPrompt: NativeTrialReminderStep?
    @State private var queuedSetupPractice: SetupSession?
    @State private var firstSetupGuide: NativeSetupHandoff?
    @State private var firstSetupGuidePresented = false
    @State private var setupRewalkOwner: NativeFamilyChildID?
    @State private var childPreparation: Task<NativeFamilyChildID, Error>?
    /// Setup stays on screen while it saves and under the price, so Home never
    /// flashes between the two.
    @State private var holdingSetup = false
    /// The weekly report is offered once, after the first finished game.
    @AppStorage("sona.native.report-ask.v1") private var reportAsk = false
    @State private var reportAskDue = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum FamilySheet: String, Identifiable {
        case grownUps, login, consent, buddies, collection, contentStore, setupStore, arcadeLevels, trialReminder, weeklyReport
        #if DEBUG || SONA_STUDIO
        case studioCatalog
        #endif
        var id: String { rawValue }
    }

    private struct SetupContinuationDestination {
        let id = UUID()
        let owner: NativeFamilyChildID
        let name: String
        let session: SetupSession
        let trialStep: NativeTrialReminderStep?
    }

    // The local plan travels with its expiring profile marker, including when
    // setup skips the store or has to return to it after the microphone step.
    private struct SetupSession: Equatable {
        let marker: NativeSetupHandoff
        let plan: NativeSetupPlanSummary?
        /// Setup had its own try, so the microphone was already offered.
        var triedMicrophone = false

        func firstGame(in access: FamilyLibraryAccess) -> NativeGame? {
            if let id = plan?.firstGameID,
               let game = NativeGame.featured.first(where: { $0.shippingID == id }),
               access.allows(game) { return game }
            return access.firstGame
        }
    }

    private enum Experience: Identifiable {
        case setup(SetupContinuationDestination)
        case daily(DailyRoute)
        case storyReplay(NativeAdventure, owner: NativeFamilyChildID, id: UUID)
        case practice(PracticeDestination)
        case speechGame(SpeechGameDestination)
        #if DEBUG || SONA_STUDIO
        case studio(StudioPassportSeat, owner: StudioOwner, focus: StudioFocus, id: UUID)
        #endif
        case feed(FeedDestination)

        var id: String {
            switch self {
            case .setup(let value): return value.id.uuidString
            case .daily(let route): return route.id.uuidString
            case .storyReplay(_, _, let id): return id.uuidString
            case .practice(let practice): return practice.id.uuidString
            case .speechGame(let speech): return speech.id.uuidString
            #if DEBUG || SONA_STUDIO
            case .studio(_, _, _, let id): return id.uuidString
            #endif
            case .feed(let feed): return feed.id.uuidString
            }
        }
    }

    private struct PracticeDestination: Identifiable {
        let id: UUID
        let owner: NativeFamilyChildID
        let game: NativeGame?
        let playerID: String
        let selection: NativePracticeSelection
        let dinoMemory: NativeDinoCollectionMemory?
        let arcadeRound: NativeArcadeRoundContext?
    }

    private struct ArcadeLevelChoice {
        let game: NativeGame
        let owner: NativeFamilyChildID
        let info: NativeArcadeLevelInfo
    }

    private struct PracticeLaunch {
        let id: UUID
        let content: PracticeFlowContent
    }

    private struct SpeechGameDestination: Identifiable {
        let id: UUID
        let owner: NativeFamilyChildID
        let game: NativeGame
        let playerID: String
        let selection: NativeSpeechGameSelection
        let arcadeRound: NativeArcadeRoundContext?
        let dinoMemory: NativeDinoCollectionMemory?
    }

    private struct FeedDestination: Identifiable {
        let id: UUID
        let owner: NativeFamilyChildID
        let playerID: String
        let selection: NativeFeedSelection
    }

    private func reminderRouteAdmission() -> NativeReminderRouteAdmission {
        guard scenePhase == .active, records.stage != .loading else { return .deferUntilReady }
        guard records.stage == .ready, didOnboard, !family.needsSharingChoice,
              sheet == nil, setupHandoff == nil, queuedSetupPractice == nil,
              setupRewalkOwner == nil, firstSetupGuide == nil,
              !openingFamilyAction, !openLoginAfterSettings, sessionGameAfterSettings == nil,
              childPreparation == nil, practiceStatus == nil else { return .protectedFlow }
        if let experience, case .setup = experience { return .protectedFlow }
        return .allowed
    }

    private func handleReminderOpen() async {
        guard !reminderExiting else { return }
        defer { reminderExiting = false }
        _ = await NativeReminderTapRouter.shared.handle(admission: { reminderRouteAdmission() }, closeOutgoing: {
            reminderExiting = true
            practiceLoad = nil; practiceLaunch = nil
            await reminderAudioOwners.closeCapturedOwners()
        }, showHome: {
            experience = nil
            section = .home
        })
    }

    private func syncRemindersForCurrentRoute() async {
        records.stageReminderUpgrade(into: trialReminders)
        let nonHome = section != .home || experience != nil || sheet != nil
        _ = await trialReminders.syncIfDue(context: nonHome ? .nonHome : .home)
    }

    private var roster: PreviewFamilyRoster {
        if let decoded = try? JSONDecoder().decode(PreviewFamilyRoster.self, from: savedPlayers),
           decoded[decoded.activeID] != nil { return decoded }
        return PreviewFamilyRoster(primary: legacyPreviewPlayer)
    }

    private var legacyPreviewPlayer: PreviewPlayer {
        PreviewPlayer(
            id: "primary", number: 1, buddy: buddy, targetSound: targetSound,
            completedGames: (try? JSONDecoder().decode(Set<String>.self, from: completionsData)) ?? [],
            bookmarks: (try? JSONDecoder().decode([String: BookBookmark].self, from: bookmarksData)) ?? [:],
            adventureStart: adventureStart > 0 ? Date(timeIntervalSince1970: adventureStart) : nil
        )
    }

    private var player: PreviewPlayer {
        let current = roster
        if !records.isPreview, let scope = records.scope,
           let restored = records.playerViews.first(where: { $0.id == scope }) {
            // A personal best may be saved on the very first move of a round.
            return restored
        }
        return current[current.activeID] ?? legacyPreviewPlayer
    }

    private var assignedHomework: FamilyHomework? {
        records.summary?.homework ?? family.assignedHomework(on: today)
    }

    private var selectedSound: String {
        records.summary?.sound ?? player.targetSound
    }

    private var didOnboard: Bool {
        if let owner = records.activeID, setupRewalkOwner == owner { return false }
        if records.isPreview { return hasSeenWelcome }
        guard !records.isPreview, let child = records.activeChild else { return false }
        return NativeFamilyState.profile(of: child)["onboarded"] as? Bool == true
    }

    /// A saved setup receipt and a durably covered household are both needed.
    /// Settings has no handoff marker, so its storefront keeps its own route.
    private var setupStoreContinuationKey: String? {
        guard scenePhase == .active, sheet == .setupStore, let marker = setupHandoff?.marker,
              marker.isValid(currentOwner: records.scope), records.entitlement.premium,
              family.libraryAccess.allowsPractice, !family.needsSharingChoice else { return nil }
        return marker.owner + "/" + String(marker.createdAt.timeIntervalSince1970)
    }

    private var targetSoundBinding: Binding<String> {
        Binding {
            records.summary?.pinnedSound ?? player.targetSound
        } set: { sound in
            guard let owner = records.activeID else { return }
            updateRecords {
                let result: FamilyJSONValue = try await records.write(.targetSound, input: .init(sound: sound), owner: owner)
                if records.isPreview, case .object(let fields) = result, fields["saved"] == .bool(true) {
                    updatePlayer(player.id) { $0.targetSound = sound }
                }
            }
        }
    }

    private func playerBinding<Value>(_ keyPath: WritableKeyPath<PreviewPlayer, Value>) -> Binding<Value> {
        let owner = player
        return Binding {
            if !records.isPreview { return owner[keyPath: keyPath] }
            return (roster[owner.id] ?? owner)[keyPath: keyPath]
        } set: { value in
            updatePlayer(owner.id) { $0[keyPath: keyPath] = value }
        }
    }

    private func updateRoster(_ update: (inout PreviewFamilyRoster) -> Void) {
        var next = roster
        update(&next)
        if let encoded = try? JSONEncoder().encode(next) { savedPlayers = encoded }
    }

    private func updatePlayer(_ id: String, _ update: (inout PreviewPlayer) -> Void) {
        updateRoster { next in
            guard var player = next[id] else { return }
            update(&player)
            next.update(player)
        }
    }

    private struct DailyRoute {
        let id = UUID()
        let owner: NativeFamilyChildID
        let story: DailyStory
        let round: NativeArcadeRoundContext?
        let dinoMemory: NativeDinoCollectionMemory?

        init(_ story: DailyStory, owner: NativeFamilyChildID, round: NativeArcadeRoundContext? = nil, dinoMemory: NativeDinoCollectionMemory? = nil) {
            self.story = story
            self.owner = owner
            self.round = round
            self.dinoMemory = dinoMemory
        }
    }

    private func bookmarks(_ owner: NativeFamilyChildID) -> DailyStoryBookmarks {
        DailyStoryBookmarks(owner: arcadeOwner(owner))
    }

    /// Today's story comes off the child's own bookshelf. A family that can
    /// open none of its books still sees one, locked.
    private var dailyStory: DailyStory? {
        guard records.activeID != nil, let catalog = try? NativeBookCatalog.bundled.get() else { return nil }
        let access = family.libraryAccess
        let day = ArcadeCalendar.day(today)
        let shelf = catalog.shelf(sound: selectedSound, on: day).filter { $0.isOpen(on: day) }
        let open = shelf.filter { access.allowsBook(named: $0.title) }
        // The prize is a game the child already has, never one still being earned.
        let unlocks = arcadeUnlocks
        return DailyStory.selected(day: day, sound: selectedSound, books: open.isEmpty ? shelf : open,
                                   games: DailyStory.games.filter { access.allows($0) && unlocks.isOpen($0) })
    }

    private var dailyProgress: DailyStoryProgress {
        guard let story = dailyStory, let owner = records.activeID else { return .init() }
        return bookmarks(owner).progress(in: story)
    }

    private func storyAllowed(_ story: DailyStory) -> Bool {
        #if DEBUG
        // The demo child has no Premium, and most review pictures are of Premium books.
        if records.isPreview, ProcessInfo.processInfo.arguments.contains("--picture") { return true }
        #endif
        let access = family.libraryAccess
        return access.allowsPractice && access.allowsBook(named: story.book.title)
    }

    private func openDailyStory() {
        guard experience == nil, let owner = records.activeID, let story = dailyStory else { return }
        guard storyAllowed(story) else { openStoreIfEligible(); return }
        switch bookmarks(owner).next(in: story) {
        case .read: experience = .daily(DailyRoute(story, owner: owner))
        case .play: openDailyGame(story, owner: owner, replacing: nil)
        case .finished: return
        }
    }

    private func openDailyGame(_ story: DailyStory, owner: NativeFamilyChildID, replacing previous: DailyRoute?) {
        guard let game = story.game, !reminderExiting, experience?.id == previous?.id.uuidString, owner == records.activeID,
              practiceLoad == nil, bookmarks(owner).progress(in: story).read else { return }
        guard family.libraryAccess.allows(game) else { experience = nil; return }
        let token = UUID()
        practiceLoad = token
        Task { @MainActor in
            defer { if practiceLoad == token { practiceLoad = nil } }
            do {
                let round = try await capturedArcadeRound(for: game, prepared: nil, retainingLevel: previous?.round?.level)
                guard let round, round.gameID == game.shippingID else { throw NativeFamilyRuleError.playerChanged }
                guard !reminderExiting, experience?.id == previous?.id.uuidString, owner == records.activeID,
                      practiceLoad == token else { return }
                guard family.libraryAccess.allows(game) else { experience = nil; return }
                let memory: NativeDinoCollectionMemory? = game == .dino
                    ? (previous?.dinoMemory ?? NativeDinoCollectionMemory(owner: owner)) : nil
                experience = .daily(DailyRoute(story, owner: owner, round: round, dinoMemory: memory))
            } catch {
                if practiceLoad == token && records.activeID == owner && experience?.id == previous?.id.uuidString {
                    experience = nil
                    practiceStatus = "The game didn’t open. Your story is saved. Tap it on Home to try again."
                }
            }
        }
    }

    @ViewBuilder private func dailyChapter(_ route: DailyRoute) -> some View {
        let owner = route.owner
        let story = route.story
        let current = { !reminderExiting && records.activeID == owner && self.experience?.id == route.id.uuidString }
        let close = {
            if self.experience?.id == route.id.uuidString { self.experience = nil }
        }
        if records.activeID != owner || !storyAllowed(story) {
            Color.clear.onAppear(perform: close)
        } else if let round = route.round, let game = story.game {
            // The story was this run's warm-up, so it opens without a charge
            // and keeps no score.
            let live = { current() && family.libraryAccess.allows(game) }
            NativeGuidedArcadeView(game: game, ledger: ArcadeLedger(owner: arcadeOwner(owner)),
                isCurrent: live, load: {
                    guard live() else { throw NativeFamilyRuleError.playerChanged }
                    return try await records.read(.arcadeCheckpoint, input: .init(
                        sound: story.sound, game: game.shippingID, card: 0))
                }, credit: { saying in
                    guard live() else { throw NativeFamilyRuleError.playerChanged }
                    var accepted = false
                    try await applyPlayRep(saying, owner: owner) { accepted = true }
                    return accepted
                }, onFinish: { _ in
                    // Won or lost, the prize was played.
                    guard live() else { return }
                    bookmarks(owner).finishGame(story)
                    Task { await syncPracticeProgress(owner: owner, flush: true) }
                }, onReplay: {
                    openDailyGame(story, owner: owner, replacing: route)
                }, onExit: close) { finish, loseLife in
                    play(game, onLifeLost: loseLife, onFinish: finish)
                }
                .environment(\.storyReward, true)
                .environment(\.dinoCollectionAccess, route.dinoMemory.map { memory in
                    records.dinoCollectionAccess(owner: owner, memory: memory, isCurrent: live)
                })
                .environment(\.arcadeRoundContext, round)
                .environment(\.arcadeBuddy, selectedArcadeBuddy)
        } else {
            let saved = bookmarks(owner)
            NativeBookReader(book: story.book, bookmark: Binding {
                BookBookmark(page: saved.progress(in: story).page)
            } set: { mark in
                guard current() else { return }
                guard mark.finished else { saved.turn(to: mark.page, in: story); return }
                guard !saved.progress(in: story).read else { return }
                saved.finishReading(story)
                // The same book on the shelf gets its tick.
                readingPlaces.wrappedValue[story.book.id] = mark
                recordBook(story.book.title, owner: owner)
                Task { await syncPracticeProgress(owner: owner, flush: true) }
            }, spokenReading: readingAccess(owner: owner, book: true, isCurrent: current, acceptsRep: { _ in current() }),
               reward: BookReward(game: story.game.flatMap { family.libraryAccess.allows($0) ? $0 : nil }, onPlay: {
                guard current() else { return }
                openDailyGame(story, owner: owner, replacing: route)
            }, onClose: close))
        }
    }

    #if DEBUG
    /// For review pictures of the demo phone: "--picture rosie-red-wagon:3"
    /// opens that page, and "--picture read" shows Home after the story.
    /// "games", "play:glide" and "pause:glide" show the arcade.
    private func openForPicture() {
        let args = ProcessInfo.processInfo.arguments
        guard records.isPreview, let owner = records.activeID, let story = dailyStory,
              let at = args.firstIndex(of: "--picture"), args.indices.contains(at + 1) else { return }
        if args[at + 1] == "read" { bookmarks(owner).finishReading(story); today = Date(); return }
        if args[at + 1] == "games" { section = .games; return }
        let wanted = args[at + 1].split(separator: ":")
        if wanted.count == 2, ["play", "pause"].contains(wanted[0]),
           let game = NativeGame.featured.first(where: { $0.shippingID == String(wanted[1]) }) {
            let prize = DailyStory(day: story.day, sound: story.sound, book: story.book, game: game)
            bookmarks(owner).finishReading(prize)
            openDailyGame(prize, owner: owner, replacing: nil)
            return
        }
        guard wanted.count >= 2, let page = Int(wanted[1]), let catalog = try? NativeBookCatalog.bundled.get(),
              let book = catalog.books.first(where: { $0.id == String(wanted[0]) }) else { return }
        let picture = DailyStory(day: story.day, sound: book.sound, book: book, game: story.game)
        bookmarks(owner).turn(to: page, in: picture)
        experience = .daily(DailyRoute(picture, owner: owner))
    }
    #endif

    /// The old adventures are out of the app (Travis, 30 Dec 2026): the ones
    /// built around a sound are books now. Their code and saved record stay.
    private static let showsFoundAdventures = false

    private var foundStories: [NativeAdventure] {
        guard Self.showsFoundAdventures, let summary = records.summary,
              let catalog = try? NativeAdventureCatalog.bundled.get() else { return [] }
        return summary.found.reversed().compactMap { item in catalog.stories.first { $0.id == item.id } }
    }

    var body: some Scene {
        WindowGroup {
            appContent
            .environment(\.nativeReminderAudioOwners, reminderAudioOwners)
            .disabled(reminderExiting)
            .preferredColorScheme(.light)
            .fullScreenCover(item: $experience, onDismiss: experienceDismissed) { item in
                experienceContent(item)
                    .id(item.id) // Replays start with a fresh board and microphone owner.
                    .environment(\.nativeReminderAudioOwners, reminderAudioOwners)
                    .disabled(reminderExiting)
            }
            .onChange(of: experience?.id) { _ in
                if case .practice(let destination) = experience,
                   destination.game != nil,
                   firstSetupGuide?.isValid(currentOwner: records.scope) == true {
                    firstSetupGuidePresented = true
                }
            }
            .alert("Sona practice", isPresented: Binding(get: { practiceStatus != nil }, set: { if !$0 { practiceStatus = nil } })) {
                Button("OK", role: .cancel) { practiceStatus = nil }
            } message: { Text(practiceStatus ?? "") }
            .sheet(item: presentedSheet, onDismiss: routeAfterSheet, content: sheetContent)
            .onChange(of: sheet == .setupStore) { open in if !open { setupStoreClosed() } }
            .task(id: setupStoreContinuationKey) {
                guard let key = setupStoreContinuationKey, let marker = setupHandoff?.marker else { return }
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard !Task.isCancelled, setupStoreContinuationKey == key, setupHandoff?.marker == marker,
                      marker.afterStore(currentOwner: records.scope,
                          allowsPractice: family.libraryAccess.allowsPractice) == .microphone else { return }
                sheet = nil
            }
            .onReceive(NativeReminderTapRouter.shared.$pending) { event in
                if event != nil { Task { await handleReminderOpen() } }
            }
            .task {
                await openRecords()
                #if DEBUG
                openForPicture()
                #endif
                records.trialReminders = trialReminders
                records.stageReminderUpgrade(into: trialReminders)
                await handleReminderOpen()
                if family.needsSharingChoice {
                    sheet = .consent
                } else if family.link != nil {
                    try? await enterApp()
                } else if hasSeenWelcome, player.adventureStart == nil {
                    updatePlayer(player.id) { $0.adventureStart = Date() }
                }
                await refreshClinicianConnection()
                await records.refreshAppleAccess()
                await records.retireOldRecordings()
                await clearRemovedPlayers()
                await syncRemindersForCurrentRoute()
            }
            #if DEBUG || SONA_STUDIO
            .onChange(of: studioSeats) { seats in
                if seats.isEmpty { showingWorld = false }
                if case .studio(let seat, _, _, _) = experience, !seats.contains(seat) { experience = nil }
            }
            .onChange(of: studioFocus) { focus in
                if case .studio(_, _, let old, _) = experience, old != focus { experience = nil }
            }
            .task(id: studioRefresh) {
                let scope = studioContext
                studio.bind(scope)
                guard scenePhase == .active, let scope else { return }
                await studio.refresh(scope)
            }
            #endif
            .task(id: parentRefreshScope) {
                guard scenePhase == .active, let origin = records.document?.primaryOrigin else { return }
                bindCurrentChild()
                while !Task.isCancelled {
                    try? await records.parentPremium.refresh(origin: origin)
                    do { try await Task.sleep(nanoseconds: 120_000_000_000) }
                    catch { return }
                }
            }
            .task(id: family.link?.consentAt) {
                guard family.link?.consentAt != nil else { return }
                var wasOffline = false
                for await online in FamilyConnectionStore.networkAvailability() {
                    if online && wasOffline && scenePhase == .active {
                        await refreshClinicianConnection()
                    }
                    wasOffline = !online
                }
            }
            .task(id: experience?.id) {
                // Only remember successfully opened Arcade routes. Browsing Home,
                // a locked card, standalone practice and a cancelled chooser earn no history.
                switch experience {
                case .practice(let turn):
                    if let game = turn.game { try? await records.rememberGame(game, owner: turn.owner) }
                case .speechGame(let turn): try? await records.rememberGame(turn.game, owner: turn.owner)
                case .feed(let turn): try? await records.rememberGame(.feed, owner: turn.owner)
                default: break
                }
            }
            .onChange(of: records.stage) { _ in Task { await handleReminderOpen() } }
            .onChange(of: records.activeID) { _ in
                #if DEBUG || SONA_STUDIO
                showingWorld = false
                if case .studio = experience { experience = nil }
                #endif
                if case .daily = experience { experience = nil }
                arcadeLevelLoad = nil; arcadeLevelChoice = nil
                sessionGameAfterSettings = nil
                if sheet == .arcadeLevels || sheet == .contentStore { sheet = nil }
                if setupHandoff?.marker.owner != records.scope {
                    setupHandoff = nil
                    if sheet == .setupStore { sheet = nil }
                }
                if case .setup(let destination) = experience, destination.owner != records.activeID { experience = nil }
                if queuedSetupPractice?.marker.owner != records.scope { queuedSetupPractice = nil }
                if firstSetupGuide?.owner != records.scope { firstSetupGuide = nil; firstSetupGuidePresented = false }
                if setupRewalkOwner != records.activeID { setupRewalkOwner = nil }
                bindCurrentChild()
                if family.needsSharingChoice { sheet = .consent }
                Task {
                    await refreshClinicianConnection()
                }
            }
            .onChange(of: records.entitlement) { _ in bindCurrentChild() }
            .onChange(of: family.change) { change in
                if change != nil { updateRecords { try await flushFamilyChanges() } }
            }
            .onChange(of: experience?.id) { id in
                if id == nil {
                    records.flushWeeklyReportOnLeavingPractice()
                    if let owner = records.activeID { Task { await syncPracticeProgress(owner: owner, flush: true) } }
                }
                Task { await syncRemindersForCurrentRoute() }
            }
            .onChange(of: section) { destination in
                #if DEBUG || SONA_STUDIO
                if destination != .games { showingWorld = false }
                #endif
                if destination != .books { records.flushWeeklyReportOnLeavingPractice() }
                Task { await syncRemindersForCurrentRoute() }
            }
            .onChange(of: sheet) { _ in Task { await syncRemindersForCurrentRoute() } }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    Task { await handleReminderOpen() }
                    today = Date()
                    Task {
                        try? await records.refresh()
                        await refreshClinicianConnection()
                        await records.refreshAppleAccess()
                        await records.retireOldRecordings()
                        await clearRemovedPlayers()
                        await syncRemindersForCurrentRoute()
                    }
                } else if phase == .background {
                    sessionGameAfterSettings = nil
                    records.flushWeeklyReportOnLeavingPractice()
                    if let owner = records.activeID { Task { await syncPracticeProgress(owner: owner, flush: true) } }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                today = Date()
                Task { try? await records.refresh() }
            }
        }
    }

    private var appContent: some View {
        ZStack {
            Group {
            #if DEBUG
            if let setupPicture, records.stage == .ready {
                setupPicturePage(setupPicture)
            } else { currentPage }
            #else
            currentPage
            #endif
            }
            .accessibilityHidden(sheet == .setupStore)
            // The price is setup's next page: it slides in over the same purple
            // instead of a sheet rising over Home.
            if sheet == .setupStore, let storefront = storefront(onClose: { sheet = nil }) {
                storefront()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing))
                    .zIndex(1)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: sheet == .setupStore)
    }

    #if DEBUG
    /// "--picture setup:hard" and "--picture store:monthly".
    private var setupPicture: [String]? {
        let args = ProcessInfo.processInfo.arguments
        guard records.isPreview, let at = args.firstIndex(of: "--picture"), args.indices.contains(at + 1) else { return nil }
        let wanted = args[at + 1].split(separator: ":").map(String.init)
        return wanted.count == 2 && ["setup", "store"].contains(wanted[0]) ? wanted : nil
    }
    @ViewBuilder private func setupPicturePage(_ wanted: [String]) -> some View {
        if wanted[0] == "store" {
            if let page = NativeStorefrontHost.picture(wanted[1], childName: "Milo") { page }
        } else {
            NativeFamilySetupView(records: records, picture: wanted[1], firstBook: firstSetupBook,
                onPrepare: prepareFamilyChild, onComplete: { _, _, _ in }, onTherapistLogin: {})
        }
    }
    #endif

    @ViewBuilder private var currentPage: some View {
            if records.stage == .loading || records.stage == .chooseOrigin || records.stage == .unavailable {
                startupStatus
            } else if didOnboard && !holdingSetup {
                mainTabs
            } else if records.isPreview {
                FirstRunView(
                    buddy: playerBinding(\.buddy),
                    buddies: [.echo, .fox, .frog],
                    onExplore: { updateRecords { try await enterApp() } },
                    onTherapistLogin: startTherapistLogin
                )
            } else {
                NativeFamilySetupView(records: records, rewalk: setupRewalkOwner != nil && setupRewalkOwner == records.activeID,
                    priceFollows: family.libraryAccess.requiresTrialFirst,
                    reminders: trialReminders, firstBook: firstSetupBook,
                    makeStoreProbe: makeSetupStoreProbe,
                    onPrepare: prepareFamilyChild,
                    onComplete: completeFamilySetup, onTherapistLogin: startTherapistLogin)
            }
    }

    /// Every sheet but the price at the end of setup, which is a page.
    private var presentedSheet: Binding<FamilySheet?> {
        Binding { sheet == .setupStore ? nil : sheet } set: { next in
            if next != nil || sheet != .setupStore { sheet = next }
        }
    }

    private func setupStoreClosed() {
        holdingSetup = false
        if sheet == nil { routeAfterSheet() }
    }

    /// The book Home will show today for this sound once the family is in.
    private func firstSetupBook(_ sound: String) -> NativeBook? {
        guard let catalog = try? NativeBookCatalog.bundled.get() else { return nil }
        let day = ArcadeCalendar.day(today)
        return DailyStory.selected(day: day, sound: sound,
            books: catalog.shelf(sound: sound, on: day).filter { $0.isOpen(on: day) }, games: [])?.book
    }

    #if DEBUG || SONA_STUDIO
    private struct StudioRefresh: Equatable {
        let context: StudioContext?
        let active: Bool
        let tab: Destination
    }

    // Every way into the AI builder needs this. A Debug build compiles Studio
    // for its own checks but, like the released app, never shows it.
    private var studioContext: StudioContext? {
        #if SONA_STUDIO
        guard didOnboard, let child = records.activeID, let owner = records.studioOwner else { return nil }
        return StudioContext(owner: owner, connection: family.studioConnection(for: child, preview: records.isPreview))
        #else
        return nil
        #endif
    }

    private var studioRefresh: StudioRefresh {
        StudioRefresh(context: studioContext, active: scenePhase == .active, tab: section)
    }

    private var studioFocus: StudioFocus {
        let profile = records.activeChild.map(NativeFamilyState.profile(of:))
        let position = profile?["wordPosition"] as? String ?? ""
        let assignment = assignedHomework
        let assigned = assignment?.pos ?? ""
        let activePosition = assigned.isEmpty ? position : assigned
        return StudioFocus(sound: selectedSound.uppercased(), position: activePosition.isEmpty ? "i" : activePosition,
                           assignedWords: assignment?.words ?? [],
                           assignment: assignment.map { .init(id:$0.id, start:$0.start, due:$0.due) })
    }

    private var studioActivities: [StudioActivity] {
        guard let scope = studioContext, studio.context == scope else { return [] }
        let focus = studioFocus
        // A significant time change refreshes the native summary asynchronously.
        // Never start a stale activity in the interval before that result lands.
        guard focus.assignment == nil || focus.covers(FamilyHomework.localDay(today)) else { return [] }
        let published = Set(studio.shared.map(\.id))
        return (studio.shared + studio.parent.filter { !published.contains($0.id) }).filter(focus.shows)
    }

    private var studioEntry: StudioEntry? {
        guard let scope = studioContext, studio.context == scope else { return nil }
        let focus = studioFocus
        let sounds = assignedHomework?.sounds.isEmpty == false ? [focus.sound] : GrownUpsView.sounds
        let hidden = (studio.parent + studio.shared).contains { !focus.shows($0) }
        let subtitle = hidden
            ? "Create games and books with Premium. Saved activities appear when their sounds and words match the practice plan."
            : "Create games and books about things your child loves. Included with Premium."
        var retry: (@MainActor () -> Void)?
        if studio.syncFailed {
            retry = { Task { await studio.refresh(scope) } }
        }
        return StudioEntry(editor: {
            AnyView(StudioEditorHost(library: studio, records: records, owner: scope.owner, label: player.label,
                                     sound: focus.sound, focus: focus, sounds: sounds,
                                     storefront: storefront(allowsWebsiteRestore: true), checkSound: { sound in
                guard studioContext == scope, studioFocus == focus, sounds.contains(sound),
                      let word = StudioCatalog.shared.words[sound]?.first?.word else { throw StudioFailure.changed }
                let selection: NativeReadingSelection = try await records.read(.bookWord, input:
                    .init(sound:sound,word:word,title:"",captions:[word],caption:word))
                guard studioContext == scope, studioFocus == focus else { throw StudioFailure.changed }
                return selection.sound == sound && selection.word?.lowercased() == word
            }).id(scope.owner.file))
        }, subtitle: subtitle, needsLogin: studio.needsLogin || family.needsStudioLogin, retry: retry)
    }

    private var studioSeats: [StudioPassportSeat] {
        guard let owner = studioContext?.owner else { return [] }
        return studioActivities.compactMap { studio.seat(for:$0,owner:owner) }
    }

    private var studioShelf: StudioShelfItems? {
        guard let current = studioContext, studio.context == current else { return nil }
        let seats = studioSeats
        let stars = Dictionary(uniqueKeysWithValues:seats.map { ($0.activity.id, studio.page(for:$0)?.stars ?? 0) })
        return StudioShelfItems(activities: studioActivities, therapistIDs: Set(studio.shared.map(\.id)), stars: stars,
                                create: { newStudioAction($0) }, customize: catalogAction) { activity in
            guard experience == nil, sheet == nil, !reminderExiting, records.activeID != nil,
                  studioContext == current, studioActivities.contains(activity),
                  let seat = seats.first(where: { $0.activity == activity }),
                  studio.page(for:seat) != nil else { return }
            experience = .studio(seat, owner: current.owner, focus: studioFocus, id: UUID())
        }
    }

    private struct StudioNewRequest: Equatable {
        let owner: StudioOwner
        let focus: StudioFocus
        let kind: String
    }

    private func newStudioStart(_ kind: String) -> StudioNewRequest? {
        guard kind == "book" || kind == "game", let scope = studioContext,
              studio.context == scope, !studio.storageFailed else { return nil }
        let focus = studioFocus
        guard focus.covers(FamilyHomework.localDay(Date())),
              focus.allowsCreation(kind: kind, sound: focus.sound) else { return nil }
        return StudioNewRequest(owner: scope.owner, focus: focus, kind: kind)
    }

    private func newStudioAction(_ kind: String) -> (@MainActor () -> Void)? {
        guard let request = newStudioStart(kind) else { return nil }
        return { [self] in
            guard sheet == nil, experience == nil, !reminderExiting,
                  newStudioStart(kind) == request else { return }
            catalogRequest = nil
            newStudioRequest = request
            sheet = .studioCatalog
        }
    }

    // Resolve by ID against the current catalog instead of trusting an old
    // card's title, ownership or access state after a profile switch.
    private func catalogStart(_ source: StudioCatalogSource) -> StudioCatalogStart? {
        guard let scope = studioContext, studio.context == scope, !studio.storageFailed else { return nil }
        let access = family.libraryAccess
        let day = FamilyHomework.localDay(Date())
        let focus = studioFocus
        let title: String
        var kind = "game"
        var bookSound: String?
        switch source {
        case .game(let key):
            guard let game = NativeGame.featured.first(where: { $0.shippingID == key }),
                  access.allows(game) else { return nil }
            title = game.title
        case .adventure(let key):
            guard access.allowsStory, let story = foundStories.first(where: { $0.game == key }) else { return nil }
            title = story.gameName
            if story.talk {
                kind = "book"
                bookSound = story.sound
            }
        case .book(let id):
            guard let book = BookShelfView.customizableBook(id: id, on: day),
                  access.allowsBook(named: book.title) else { return nil }
            title = book.title
            kind = "book"
            bookSound = book.sound
        }
        return StudioCatalogStart(source: source, title: title, kind: kind, bookSound: bookSound,
                                  owner: scope.owner, focus: focus, today: day)
    }

    private func catalogAction(_ source: StudioCatalogSource) -> (@MainActor () -> Void)? {
        guard let selection = catalogStart(source) else { return nil }
        return { [self] in
            guard sheet == nil, experience == nil, !reminderExiting,
                  catalogStart(source) == selection else { return }
            newStudioRequest = nil
            catalogRequest = selection
            sheet = .studioCatalog
        }
    }

    private func studioPlay(_ seat: StudioPassportSeat, owner: StudioOwner, focus: StudioFocus, id: UUID) -> some View {
        let activity = seat.activity
        let current: @MainActor () -> Bool = {
            !reminderExiting && experience?.id == id.uuidString && studioContext?.owner == owner &&
                studioFocus == focus && studioActivities.contains(activity) && studio.page(for:seat) != nil
        }
        return StudioPlayView(activity: activity,
            reading: readingAccess(owner: records.activeID, book: true, isCurrent: current, acceptsRep: { credit in
                focus.acceptsCredit(for:activity, gameID:credit.gameID, sound:credit.sound,
                                    day:FamilyHomework.localDay(Date()))
            }, afterNewRep: { credit in
                studio.earned(gate:credit.gateID, sequence:credit.sequence, for:seat)
            }),
            loadGame: {
                guard current() else { throw NativeFamilyRuleError.playerChanged }
                return try await records.read(.speechGame, input: .init(game: "treasure"))
            }, onExit: {
                if experience?.id == id.uuidString { experience = nil }
            }, useAssignedWords: !focus.assignedWords.isEmpty || focus.position != "i",
            initialPaints: studio.paints(for: activity, owner: owner),
            savePaints: { colors in current() && studio.savePaints(colors, for: activity, owner: owner) },
            privateArt: { page in
                guard current(), !seat.borrowed else { return nil }
                return studio.privateArt(for:activity,owner:owner,page:page)
            })
            .environment(\.studioIslandShortcut, StudioPassportShortcut(library:studio,seat:seat) {
                guard current(), sheet == nil, studio.chooseIsland(seat,earnedOnly:true) else { return }
                studioVisit = UUID()
                section = .games
                showingWorld = true
                experience = nil
            })
            .id(id)
    }
    #endif

    private func arcadeOwner(_ id: NativeFamilyChildID) -> String {
        let familyKey = records.document?.sourceFingerprints[id.origin.rawValue] ?? "local"
        return (records.isPreview ? "preview-" : "") + familyKey + "|" + NativeFamilyState.scope(of: id)
    }

    private var dailyArcade: DailyArcadeContext? {
        guard let child = records.activeID else { return nil }
        let unlocks = arcadeUnlocks
        return DailyArcadeContext(owner: arcadeOwner(child),
                                  dates: Set(records.summary?.practiceDates ?? []),
                                  games: NativeGame.featured.filter { family.libraryAccess.allows($0) && unlocks.isOpen($0) })
    }

    private var arcadeUnlocks: ArcadeUnlocks {
        guard ArcadeUnlocks.on, let child = records.activeID, let summary = records.summary else { return ArcadeUnlocks() }
        // A game this child has already played, or was given, stays open.
        var kept = Set(summary.bestGameIDs).union(summary.preferredGameIDs ?? [])
        for day in ArcadeLedger(owner: arcadeOwner(child)).history.values { kept.formUnion(day.games.keys) }
        for game in NativeGame.featured where player.completedGames.contains(game.id) { kept.insert(game.shippingID) }
        return ArcadeUnlocks(reps: summary.totalReps, kept: kept)
    }

    private var gamesShelf: some View {
        NativeArcadeLevelCards(access: arcadeLevelsAccess, refresh: experience?.id ?? "") {
            GamesView(completed: player.completedGames, access: family.libraryAccess,
                      preferredGameIDs: Set(records.summary?.preferredGameIDs ?? []), foundStories: foundStories,
                      onReplayStory: { openFoundStory($0) }, onWorld: worldAction,
                      unlocks: arcadeUnlocks, onRead: { section = .books }, onPlay: openGame)
        }
    }

    private var worldAction: (() -> Void)? {
        #if DEBUG || SONA_STUDIO
        guard !studioSeats.isEmpty else { return nil }
        return { if !studioSeats.isEmpty { showingWorld = true } }
        #else
        return nil
        #endif
    }

    @ViewBuilder private var gamesTab: some View {
        #if DEBUG || SONA_STUDIO
        if showingWorld, let shelf = studioShelf, !studioSeats.isEmpty, let owner = studioContext?.owner {
            VStack(spacing: 0) {
                Button { showingWorld = false } label: {
                    Label("Games", systemImage: "chevron.left").font(.headline)
                        .padding(.horizontal).frame(minHeight: 44)
                }.frame(maxWidth: .infinity, alignment: .leading)
                StudioPassportHome(library: studio, owner: owner, seats: studioSeats,
                                   simple: records.summary?.playStyle == "simple", open: shelf.open)
                    .id(owner.file + studioVisit.uuidString)
            }.background(SonaPalette.paper.ignoresSafeArea())
        } else {
            gamesShelf
        }
        #else
        gamesShelf
        #endif
    }

    private var mainTabs: some View {
        TabView(selection: $section) {
            HomeView(
                buddy: records.activeChild.flatMap { NativeFamilyState.profile(of: $0)["character"] as? String }
                    .flatMap(PreviewBuddy.init(rawValue:)) ?? player.buddy,
                hasGames: NativeGame.featured.contains(where: family.libraryAccess.shows),
                dailyStory: dailyStory,
                dailyProgress: dailyProgress,
                hasHomework: assignedHomework.map { $0.isCurrent(on: today) && (!$0.sounds.isEmpty || $0.repsPerDay > 0) } ?? false,
                onHomework: { startPractice() },
                storyAccess: dailyStory.map(storyAllowed) ?? false,
                onStory: openDailyStory,
                onOpen: { section = $0 },
                onGrownUps: { sheet = .grownUps },
                onBuddy: { sheet = .buddies },
                onRewards: { sheet = .collection }
            )
            .tag(Destination.home)
            .tabItem { Label("Home", systemImage: "house.fill") }

            gamesTab
                .tag(Destination.games)
                .tabItem { Label("Games", systemImage: "gamecontroller.fill") }

            BookShelfView(targetSound: records.summary?.bookSound ?? selectedSound, access: family.libraryAccess,
                          readTitles: records.summary?.booksRead ?? [],
                          oldReadSounds: records.summary?.oldReadSounds ?? [],
                          onFinished: { [owner = records.activeID] title in recordBook(title, owner: owner) },
                          onLocked: openStoreIfEligible,
                          spokenReading: readingAccess(owner: records.activeID, book: true, isCurrent: { section == .books }),
                          bookmarks: readingPlaces)
                .id(player.id)
                .tag(Destination.books)
                .tabItem { Label("Books", systemImage: "book.fill") }

        }
        #if DEBUG || SONA_STUDIO
        .environment(\.studioShelf, studioShelf)
        #endif
        .tint(SonaPalette.teal)
        .environment(\.dailyArcade, dailyArcade)
    }

    @ViewBuilder private func experienceContent(_ experience: Experience) -> some View {
        switch experience {
        #if DEBUG || SONA_STUDIO
        case .studio(let seat, let owner, let focus, let id):
            studioPlay(seat, owner: owner, focus: focus, id: id)
        #endif
        case .setup(let destination):
            NativeSetupContinuationView(childName: destination.name, trialStep: destination.trialStep,
                asksMicrophone: !destination.session.triedMicrophone,
                enableTrialReminder: { await trialReminders.enableTrialReminder(for: $0) },
                isCurrent: { !reminderExiting && records.activeID == destination.owner && self.experience?.id == destination.id.uuidString },
                onPlay: { finishSetupHandoff(destination) })
                .id(destination.id)
        case .daily(let route):
            dailyChapter(route)
        case .storyReplay(let story, let owner, let id):
            if story.talk {
                AdventureView(targetSound: story.sound ?? "", day: story.day, storyID: story.id,
                    isSimple: records.summary?.playStyle == "simple",
                    spokenReading: readingAccess(owner: owner, book: false, isCurrent: { self.experience?.id == id.uuidString })) {
                        self.experience = nil
                    }
            } else {
                NativeStoryPlayHost(game: story.game, access: replayAccess(story: story, owner: owner, id: id),
                    onFinish: {}, onExit: { self.experience = nil },
                    onReplay: { openFoundStory(story) }) {
                        foundStoryBoard(story.game)
                    }
            }
        case .practice(let destination):
            if let launch = practiceLaunch, launch.id == destination.id, let game = destination.game {
                let live = { !reminderExiting && records.activeID == destination.owner && self.experience?.id == destination.id.uuidString }
                NativeGuidedArcadeView(game: game, ledger: ArcadeLedger(owner: arcadeOwner(destination.owner)),
                    isCurrent: live, load: {
                    guard live() else { throw NativeFamilyRuleError.playerChanged }
                    return try await records.read(.arcadeCheckpoint, input: .init(
                        sound: launch.content.target.sound, game: game.shippingID, card: 0,
                        boostLevel: launch.content.rung.rawValue, boostAsk: launch.content.target.word,
                        boostPosition: destination.selection.practicePosition))
                }, credit: { saying in
                    guard live() else { throw NativeFamilyRuleError.playerChanged }
                    var accepted = false
                    try await applyPlayRep(saying, owner: destination.owner) { accepted = true }
                    return accepted
                }, onFinish: { won in
                    finishVerifiedGame(game, after: destination, won: won)
                }, onReplay: {
                    startPractice(game, replacing: destination.id, retainingLevel: destination.arcadeRound?.level, dinoMemory: destination.dinoMemory)
                }, onExit: {
                    self.experience = nil
                }) { finish, loseLife in
                    play(game, stage: 0, onLifeLost: loseLife, onFinish: finish)
                }
                .environment(\.dinoCollectionAccess, destination.dinoMemory.map { memory in
                    records.dinoCollectionAccess(owner: destination.owner, memory: memory,
                        isCurrent: { live() && family.libraryAccess.allows(.dino) })
                })
                .environment(\.arcadeRoundContext, destination.arcadeRound)
                .environment(\.arcadeBuddy, selectedArcadeBuddy)
                .id(destination.id)
            } else {
                GuidedPracticeView(plan: destination.selection.plan, game: destination.game,
                    isCurrent: { !reminderExiting && records.activeID == destination.owner && self.experience?.id == experience.id },
                    apply: { effect in try await applyPractice(effect, to: destination) },
                    onReady: { ready in
                        firstSetupGuide = nil; firstSetupGuidePresented = false
                        if destination.game == nil { self.experience = nil }
                        else { practiceLaunch = PracticeLaunch(id: destination.id, content: ready.content) }
                    })
                    .environment(\.arcadeBuddy, selectedArcadeBuddy)
            }
        case .speechGame(let speech):
            NativeSayPlayRound(gameID: speech.game.shippingID, selection: speech.selection,
                isCurrent: { !reminderExiting && records.activeID == speech.owner && self.experience?.id == speech.id.uuidString },
                credit: { credit in try await applyPlayRep(credit, owner: speech.owner) },
                onFinish: {
                    if records.isPreview { finish(speech.game, playerID: speech.playerID) }
                    saveQuestCompletion(speech.game, owner: speech.owner, id: speech.id)
                },
                onReplay: { startSpeechGame(speech.game, replacing: speech.id, retainingLevel: speech.arcadeRound?.level, retainingDinoMemory: speech.dinoMemory) },
                onExit: { self.experience = nil }) {
                    play(speech.game) { }
                }
                .environment(\.arcadeRoundContext, speech.arcadeRound)
                .environment(\.arcadeBuddy, selectedArcadeBuddy)
                .environment(\.dinoCollectionAccess, dinoCollectionAccess(for: speech))
        case .feed(let feed):
            NativeFeedRound(selection: feed.selection,
                isCurrent: { !reminderExiting && records.activeID == feed.owner && self.experience?.id == feed.id.uuidString },
                credit: { credit in try await applyPlayRep(credit, owner: feed.owner) },
                onFeed: { move in try await storeFeedBite(move, for: feed) },
                onFinish: {
                    if records.isPreview { finish(.feed, playerID: feed.playerID) }
                    saveQuestCompletion(.feed, owner: feed.owner, id: feed.id)
                },
                onReplay: { startFeed(replacing: feed.id) },
                onExit: { self.experience = nil })
                .environment(\.arcadeBuddy, selectedArcadeBuddy)
        }
    }

    private var selectedArcadeBuddy: String {
        records.activeChild.flatMap { NativeFamilyState.profile(of: $0)["character"] as? String } ?? "fox"
    }

    @ViewBuilder private func sheetContent(_ destination: FamilySheet) -> some View {
        switch destination {
        case .buddies:
            NativeBuddyShopView(records: records)
        case .collection:
            NativeRewardsHost(records: records, arcadeLevels: arcadeLevelsAccess)
        case .arcadeLevels:
            if let choice = arcadeLevelChoice, choice.owner == records.activeID {
                NativeArcadeLevelSheet(title: choice.game.title, info: choice.info, choose: { level in
                    guard let access = arcadeLevelsAccess, choice.owner == records.activeID else { throw CancellationError() }
                    let round = try await NativeArcadeLevels(access: access).chooseForLaunch(gameID: choice.game.shippingID, level: level)
                    guard choice.owner == records.activeID, sheet == .arcadeLevels else { throw CancellationError() }
                    arcadeLevelChoice = nil; sheet = nil
                    launchGame(choice.game, round: round)
                }, close: { arcadeLevelChoice = nil; sheet = nil })
            }
        case .setupStore: // a page, never a sheet: see appContent
            EmptyView()
        case .contentStore:
            SonaNavigation {
                if let storefront = storefront() { storefront() }
            }
        case .weeklyReport:
            SonaNavigation {
                Group { if let weeklyReport { weeklyReport() } }
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { sheet = nil }.accessibilityIdentifier("first-report-done")
                        }
                    }
            }
        case .trialReminder:
            if let step = trialReminderPrompt {
                NativeTrialReminderGate(step: step,
                    enable: { await trialReminders.enableTrialReminder(for: $0) }) { sheet = nil }
            }
        #if DEBUG || SONA_STUDIO
        case .studioCatalog:
            if let request = catalogRequest, let entry = studioEntry, catalogStart(request.source) == request {
                StudioCatalogGate(entry: entry)
                    .environment(\.studioCatalogSession, StudioCatalogSession(start: request) {
                        sheet == .studioCatalog && catalogRequest == request &&
                            !reminderExiting && catalogStart(request.source) == request
                    })
            } else if let request = newStudioRequest, let entry = studioEntry,
                      newStudioStart(request.kind) == request {
                StudioCatalogGate(entry: entry)
                    .environment(\.studioNewActivityKind, request.kind)
            } else {
                VStack(spacing: 16) {
                    Text("This activity is no longer available for the current practice plan.")
                    Button("Back to the shelf") { sheet = nil }.frame(minHeight: 44)
                }.padding()
            }
        #endif
        case .grownUps:
            GrownUpsView(
                targetSound: targetSoundBinding,
                player: player,
                players: records.isPreview ? roster.players : records.playerViews,
                onSwitchPlayer: switchPlayer,
                onAddPlayer: addPlayer,
                onRemovePlayer: records.isPreview ? nil : { try await removePlayer($0) },
                familyUsername: family.link?.user.isEmpty == false ? family.link?.user : nil,
                sharingProgress: family.link?.consentAt != nil,
                homework: assignedHomework,
                selectedGameCount: family.libraryAccess.selectedGameCount,
                displayedSound: selectedSound,
                practice: records.summary,
                onSendProgress: family.link?.consentAt != nil && !family.needsSharingChoice
                    ? { await sendParentProgress() } : nil,
                focusOptions: records.summary?.soundChoices ?? [],
                onToggleFocus: toggleFocus,
                sessionQuickStart: sessionQuickStart,
                playerSettings: { AnyView(NativeFamilyPreferencesView(records: records)) },
                onFamilyLogin: {
                    openLoginAfterSettings = true
                    sheet = nil
                },
                onChangePassword: { current, replacement in
                    try await family.changePassword(current: current, replacement: replacement)
                },
                onStopSharing: {
                    try await family.stopSharing()
                    try await flushFamilyChanges()
                },
                storefront: storefront(allowsWebsiteRestore: true),
                parentPremiumRestore: parentPremiumRestore,
                movingPhones: movingPhones,
                weeklyReport: weeklyReport
            )
            #if DEBUG || SONA_STUDIO
            .environment(\.studioEntry, studioEntry)
            #endif
        case .login:
            FamilyLoginView { user, password in
                bindCurrentChild()
                try await family.signIn(username: user, password: password)
                try await flushFamilyChanges()
            }
        case .consent:
            FamilyConsentView(
                clinicianName: family.link?.clinician ?? "",
                hasCoverage: family.link?.covered ?? false
            ) { shares in
                let snapshot: FamilyEnrollmentSnapshot? = shares ? try await records.read(.enrollmentSnapshot) : nil
                try await family.chooseSharing(shares, snapshot: snapshot)
                try await flushFamilyChanges()
                try await enterApp()
            }
            .interactiveDismissDisabled()
        }
    }

    private func routeAfterSheet() {
        #if DEBUG || SONA_STUDIO
        catalogRequest = nil
        newStudioRequest = nil
        #endif
        let sessionGame = sessionGameAfterSettings
        sessionGameAfterSettings = nil
        trialReminderPrompt = nil
        if family.needsSharingChoice {
            sheet = .consent
        } else if openLoginAfterSettings {
            openLoginAfterSettings = false
            sheet = .login
        } else if let session = setupHandoff {
            setupHandoff = nil
            if records.entitlement.premium,
               session.marker.afterStore(currentOwner: records.scope, allowsPractice: family.libraryAccess.allowsPractice) == .microphone {
                presentSetupContinuation(session)
            }
        } else if let sessionGame, sessionGame.owner == records.activeID, sheet == nil,
                  family.libraryAccess.allows(sessionGame.game) {
            openGame(sessionGame.game)
        } else if sheet == nil, experience == nil, let step = trialReminders.takeTrialStep() {
            // A trial started outside setup: a child may be holding the phone,
            // so the question waits behind the grown-ups check.
            trialReminderPrompt = step
            sheet = .trialReminder
        }
    }

    private var sessionQuickStart: (() -> TherapistQuickStartView)? {
        guard let owner = records.activeID, let focus = records.summary?.sessionFocus else { return nil }
        let name = player.label
        return {
            TherapistQuickStartView(player: name, focus: focus, access: family.libraryAccess) { game in
                guard sheet == .grownUps, records.activeID == owner, family.libraryAccess.allows(game) else { return }
                sessionGameAfterSettings = (owner, game)
                sheet = nil
            }
        }
    }

    private func enterApp() async throws {
        section = .home
        if !records.isPreview {
            // Login/consent is independent of a child's saved setup. A kept
            // family goes Home; a new child still supplies their choices.
            _ = try await prepareFamilyChild()
            return
        }
        if player.adventureStart == nil { updatePlayer(player.id) { $0.adventureStart = Date() } }
        hasSeenWelcome = true
    }

    private func completeFamilySetup(_ draft: NativeSetupDraft, form: NativeSetupForm,
                                     owner: NativeFamilyChildID) async throws {
        guard owner == records.activeID else { throw NativeFamilyRuleError.playerChanged }
        holdingSetup = true
        defer { if sheet != .setupStore { holdingSetup = false } }
        let receipt = "setup/" + draft.receipt.uuidString
        var input = NativeRuleFields(name: draft.name, age: draft.age, focusSounds: draft.focusSounds,
            mode: draft.mode, pathReason: draft.pathReason, minutes: draft.minutes, character: draft.character)
        input.rewalk = form.rewalk
        input.interests = form.showSales && draft.interests != form.interests ? draft.interests : nil
        // Setup no longer asks for an email. The weekly report is offered after
        // the first finished game, so nothing here was shown or accepted.
        let consent = NativeFamilySetupConsent(askQuestions: form.askQuestions,
            therapy: form.askQuestions ? draft.therapy : "", displayedUpdates: false,
            acceptedReportEmail: nil)
        do {
            _ = try await records.completeFamilySetup(input: input, consent: consent, owner: owner, receipt: receipt)
        } catch NativeFamilyRuleError.replayed {
            try await records.refresh()
        }
        try Task.checkCancellation()
        guard records.activeID == owner,
              records.activeChild.map({ NativeFamilyState.profile(of: $0)["onboarded"] as? Bool == true }) == true
        else { throw NativeFamilyRuleError.playerChanged }
        setupRewalkOwner = nil; section = .home
        guard !form.isClinician else { return }
        reportAsk = reportAsk || form.askUpdates
        let scope = NativeFamilyState.scope(of: owner)
        let session = SetupSession(marker: NativeSetupHandoff(owner: scope),
                                   plan: form.usesToyBoxQuiz ? draft.planSummary : nil,
                                   triedMicrophone: form.order.contains(.demo))
        switch NativeSetupHandoff.afterSave(owner: scope, currentOwner: records.scope,
            requiresTrialFirst: family.libraryAccess.requiresTrialFirst, allowsPractice: family.libraryAccess.allowsPractice) {
        case .store:
            setupHandoff = session
            sheet = .setupStore
        case .microphone:
            presentSetupContinuation(session)
        default:
            break
        }
    }

    private func makeSetupStoreProbe(_ owner: NativeFamilyChildID) -> NativeSetupStoreProbe? {
        guard let configuration = try? FamilyAccessConfiguration.bundled(),
              let client = NativeStorefrontHost.makeClient() else { return nil }
        return NativeSetupStoreProbe(client: client, configuration: configuration,
            readRevision: { try await records.appleAccessRevision(for: owner.origin) },
            persist: { patch in
                _ = try await records.recordAppleAccess(active: patch.active, checkedAt: patch.lastAuthoritativeRefresh,
                                                       origin: owner.origin, source: patch.source)
            }, trial: records.trialEligibility, trialOwner: NativeFamilyState.scope(of: owner),
            isCurrent: { records.activeID == owner })
    }

    private func presentSetupContinuation(_ session: SetupSession) {
        guard session.marker.isValid(currentOwner: records.scope), let owner = records.activeID,
              sheet == nil, experience == nil, !family.needsSharingChoice, family.libraryAccess.allowsPractice else { return }
        let trialStep = trialReminders.takeTrialStep()
        if session.triedMicrophone && trialStep == nil {
            // Straight into the first game.
            queuedSetupPractice = session
            experienceDismissed()
            return
        }
        let name = records.activeChild.map { NativeFamilyState.profile(of: $0)["childName"] as? String ?? "" } ?? ""
        experience = .setup(.init(owner: owner, name: name.isEmpty ? "your child" : name, session: session,
                                   trialStep: trialStep))
    }

    private func finishSetupHandoff(_ destination: SetupContinuationDestination) {
        guard records.activeID == destination.owner, experience?.id == destination.id.uuidString else { return }
        // Let the full-screen cover dismiss before presenting a game or reopening the store.
        queuedSetupPractice = destination.session
        experience = nil
    }

    private func experienceDismissed() {
        guard experience == nil else { return }
        if let session = queuedSetupPractice {
            queuedSetupPractice = nil
            guard scenePhase == .active, sheet == nil, !family.needsSharingChoice, !reminderExiting else { return }
            let access = family.libraryAccess
            let marker = session.marker
            switch marker.afterHandoff(currentOwner: records.scope,
                requiresTrialFirst: access.requiresTrialFirst, allowsPractice: access.allowsPractice) {
            case .store:
                setupHandoff = session
                sheet = .setupStore
            case .fruitSlice:
                guard let first = session.firstGame(in: access) else { section = .games; return }
                if first.guidedPracticeFile != nil {
                    startPractice(first, setupGuide: marker)
                } else {
                    openGame(first)
                }
            default:
                break
            }
            return
        }
        if reportAskDue, sheet == nil {
            reportAskDue = false; reportAsk = false
            sheet = .weeklyReport
        }
        guard firstSetupGuidePresented else { return }
        firstSetupGuidePresented = false
        if firstSetupGuide?.isValid(currentOwner: records.scope) == true, let owner = records.activeID {
            setupRewalkOwner = owner; section = .home
        }
        firstSetupGuide = nil
    }

    private func prepareFamilyChild() async throws -> NativeFamilyChildID {
        if let childPreparation { return try await childPreparation.value }
        let preparation = Task { @MainActor in
            if records.stage == .needsSetup, records.activeID == nil {
                try await records.addChild(name: "", age: "", operationID: UUID())
            }
            guard let owner = records.activeID else { throw NativeFamilyRuleError.playerChanged }
            bindCurrentChild()
            return owner
        }
        childPreparation = preparation
        defer { childPreparation = nil }
        return try await preparation.value
    }

    private func startTherapistLogin() {
        guard !openingFamilyAction else { return }
        openingFamilyAction = true
        updateRecords {
            defer { openingFamilyAction = false }
            _ = try await prepareFamilyChild()
            sheet = .login
        }
    }

    private func openStoreIfEligible() {
        guard family.libraryAccess.offersLockedContent else { return }
        sheet = .contentStore
    }

    private func toggleFocus(_ sound: String) {
        guard let owner = records.activeID else { return }
        updateRecords {
            let _: NativePracticeSummary = try await records.write(.changeFocus, input: .init(sound: sound), owner: owner)
        }
    }

    private func updateRecords(_ work: @escaping @MainActor () async throws -> Void) {
        Task {
            do { try await work() }
            catch { practiceStatus = "Sona couldn’t update this player. Try again." }
        }
    }

    @ViewBuilder
    private var startupStatus: some View {
        switch records.stage {
        case .loading:
            ProgressView("Opening Sona")
        case .unavailable:
            VStack(spacing: 15) {
                Text("Sona couldn’t open the family records.").font(.headline)
                Button("Try again") { Task { await openRecords() } }
            }
            .padding(24)
        case .chooseOrigin:
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Choose a saved family").font(.largeTitle.weight(.heavy))
                    ForEach(records.document?.families.filter { !$0.slots.isEmpty } ?? [], id: \.origin) { saved in
                        Button {
                            updateRecords { try await records.selectOrigin(saved.origin) }
                        } label: {
                            let names = saved.children.compactMap {
                                NativeFamilyState.profile(of: $0)["childName"] as? String
                            }.filter { !$0.isEmpty }.joined(separator: ", ")
                            Text(names.isEmpty ? "\(saved.slots.count) players" : names)
                                .frame(minHeight: 44)
                        }
                    }
                }
                .padding(24)
            }
        case .ready, .needsSetup:
            EmptyView()
        }
    }

    private func openRecords() async {
        await records.open(sounds: GrownUpsView.sounds, preferredSound: player.targetSound)
        if records.isPreview, let index = roster.players.firstIndex(where: { $0.id == roster.activeID }) {
            try? await records.selectPreviewPlayer(index + 1, sounds: GrownUpsView.sounds, preferredSound: player.targetSound)
        }
        bindCurrentChild()
        try? await flushFamilyChanges()
    }

    private func bindCurrentChild() {
        guard let child = records.activeChild, let origin = records.document?.primaryFamily else { return }
        if NativeFamilyState.profile(of: child)["onboarded"] as? Bool == true {
            NativeSetupDraftStore(defaults: .standard, owner: NativeFamilyState.scope(of: child.id)).remove()
        }
        family.bind(child: child, household: origin, isPreview: records.isPreview,
                    access: records.entitlement, canSellHere: NativeStorefrontHost.canSell)
    }

    private func flushFamilyChanges() async throws {
        while let change = family.change {
            try await records.applyClinicianChange(change)
            family.acknowledgeChange(change.id)
        }
    }

    private func storefront(allowsWebsiteRestore: Bool = false, onClose: (@MainActor () -> Void)? = nil) -> (() -> AnyView)? {
        guard let origin = records.document?.primaryOrigin,
              let configuration = try? FamilyAccessConfiguration.bundled() else { return nil }
        return {
            AnyView(NativeStorefrontHost(records: records, configuration: configuration, origin: origin,
                allowsWebsiteRestore: allowsWebsiteRestore, reminders: trialReminders,
                childName: player.displayName, onClose: onClose)
                .id(origin))
        }
    }

    private var parentRefreshScope: String? {
        guard scenePhase == .active, let family = records.document?.primaryFamily else { return nil }
        return family.origin.rawValue + "|" + family.sourceFingerprint
    }

    private var parentPremiumRestore: (() -> AnyView)? {
        guard let household = records.document?.primaryFamily else { return nil }
        return {
            AnyView(NativeParentPremiumRestoreView(store: records.parentPremium, origin: household.origin)
                .id(household.origin.rawValue + "|" + household.sourceFingerprint))
        }
    }

    private var movingPhones: (() -> AnyView)? {
        guard let origin = records.document?.primaryOrigin, let service = records.movingPhonesService(for: origin) else { return nil }
        return { AnyView(NativeMovingPhonesHost(service: service).id(origin)) }
    }

    private var weeklyReport: (() -> AnyView)? {
        guard let origin = records.document?.primaryOrigin, let store = records.weeklyReportStore(for: origin) else { return nil }
        return { AnyView(NativeWeeklyReportHost(store: store, premium: family.libraryAccess.premium).id(origin)) }
    }

    private func switchPlayer(_ id: String) {
        section = .home
        if records.isPreview {
            updateRoster { $0.select(id) }
            if let index = roster.players.firstIndex(where: { $0.id == id }) {
                updateRecords { try await records.selectPreviewPlayer(index + 1, sounds: GrownUpsView.sounds, preferredSound: player.targetSound) }
            }
        } else if let child = records.document?.primaryFamily?.children.first(where: { NativeFamilyState.scope(of: $0.id) == id }) {
            updateRecords { try await records.selectChild(child.id) }
        }
    }

    private func addPlayer() {
        section = .home
        if records.isPreview {
            updateRoster { $0.addPlayer() }
            switchPlayer(roster.activeID)
        } else {
            updateRecords { try await records.addChild(name: "", age: "", operationID: UUID()) }
        }
    }

    private func removePlayer(_ scope: String) async throws -> Bool {
        guard let owner = records.document?.primaryFamily?.children.first(where: { NativeFamilyState.scope(of: $0.id) == scope })?.id
        else { throw NativeFamilyRuleError.playerChanged }
        try await records.removeChild(owner)
        await clearRemovedPlayers()
        await syncRemindersForCurrentRoute()
        return records.document?.pendingLocalPlayerRemovals?.contains(owner) != true
    }

    private func clearRemovedPlayers() async {
        guard !clearingRemovedPlayers, !records.isPreview,
              let pending = records.document?.pendingLocalPlayerRemovals, !pending.isEmpty else { return }
        clearingRemovedPlayers = true
        defer { clearingRemovedPlayers = false }
        for child in pending {
            do {
                #if DEBUG || SONA_STUDIO
                guard let fingerprint = records.document?.sourceFingerprints[child.origin.rawValue] else { continue }
                try studio.erase(StudioOwner(origin: child.origin.rawValue, slot: child.slot,
                                             fingerprint: fingerprint, preview: false))
                #endif
                ArcadeLedger(owner: arcadeOwner(child)).erase()
                bookmarks(child).erase()
                try family.discardRemovedChild(child, isPreview: false)
                NativeSetupDraftStore(defaults: .standard, owner: NativeFamilyState.scope(of: child)).remove()
                try await records.removeObsoletePlayerCopies(child)
            } catch { /* The persisted owner stays queued for the next launch. */ }
        }
    }

    private func recordBook(_ title: String, owner: NativeFamilyChildID?) {
        guard let owner else { return }
        updateRecords {
            let _: NativePracticeSummary = try await records.write(.bookRead, input: .init(title: title), owner: owner)
        }
    }

    private func readingAccess(owner: NativeFamilyChildID?, book: Bool,
                               isCurrent: @escaping @MainActor () -> Bool,
                               acceptsRep: (@MainActor (GameSayingCredit) -> Bool)? = nil,
                               afterNewRep: (@MainActor (GameSayingCredit) -> Void)? = nil) -> NativeReadingAccess? {
        guard let owner else { return nil }
        return NativeReadingAccess(selection: { input in
            guard records.activeID == owner, isCurrent() else { throw NativeFamilyRuleError.playerChanged }
            return try await records.read(book ? .bookWord : .storyWord,
                input: .init(sound: input.sound.uppercased(), word: input.word, title: input.title,
                             captions: input.captions, caption: input.caption, anyAge: book ? true : nil))
        }, isCurrent: { !reminderExiting && records.activeID == owner && isCurrent() }, consent: {
            readerMicrophoneAllowed || records.document?.primaryFamily?.storage["sona.micok"] == "1" ? .allowed : .ask
        }, rememberPermission: { readerMicrophoneAllowed = true }, credit: { credit in
            if let acceptsRep {
                guard isCurrent(), acceptsRep(credit) else { throw NativeFamilyRuleError.playerChanged }
            }
            try await applyPlayRep(credit, owner: owner) {
                guard let afterNewRep, records.activeID == owner, isCurrent() else { return }
                afterNewRep(credit)
            }
        })
    }

    private func openFoundStory(_ story: NativeAdventure) {
        guard let owner = records.activeID, family.libraryAccess.allowsStory,
              foundStories.contains(where: { $0.id == story.id }) else { return }
        experience = .storyReplay(story, owner: owner, id: UUID())
    }

    private func replayAccess(story: NativeAdventure, owner: NativeFamilyChildID, id: UUID) -> NativeAdventureGameAccess {
        NativeAdventureGameAccess(load: { game in
            guard records.activeID == owner, family.libraryAccess.allowsStory,
                  foundStories.contains(where: { $0.id == story.id && $0.game == game }) else {
                throw NativeFamilyRuleError.playerChanged
            }
            return try await records.read(.speechGame, input: .init(game: game))
        }, isCurrent: { !reminderExiting && records.activeID == owner && experience?.id == id.uuidString },
           credit: { try await applyPlayRep($0, owner: owner) }, finish: { _, _ in })
    }

    @ViewBuilder private func foundStoryBoard(_ key: String) -> some View {
        if let game = NativeStoryGame(rawValue: key) {
            StoryGamesView(game: game) { experience = nil }
        } else if let game = StoryVillageGame(rawValue: key) {
            StoryVillageGamesView(game: game) {}
        } else if let game = StoryWorkshopGame(rawValue: key) {
            StoryWorkshopGamesView(game: game) {}
        }
    }

    private var readingPlaces: Binding<[String: BookBookmark]> {
        guard !records.isPreview, let owner = records.activeID else { return playerBinding(\.bookmarks) }
        return Binding {
            records.document?.bookmarks(for: owner).mapValues { BookBookmark(page: $0.page, finished: $0.finished) } ?? [:]
        } set: { marks in
            let saved = records.document?.bookmarks(for: owner) ?? [:]
            updateRecords {
                for (bookID, bookmark) in marks where saved[bookID] != NativeFamilyReadingPlace(page: bookmark.page, finished: bookmark.finished) {
                    try await records.recordReadingPlace(bookmark, bookID: bookID, owner: owner)
                }
            }
        }
    }

    private func finish(_ game: NativeGame, playerID: String) {
        updatePlayer(playerID) { $0.completedGames.insert(game.id) }
    }

    private func finishVerifiedGame(_ game: NativeGame, after practice: PracticeDestination, won: Bool) {
        guard practiceLaunch?.id == practice.id, records.activeID == practice.owner else { return }
        if won && records.isPreview { finish(game, playerID: practice.playerID) }
        if reportAsk, weeklyReport != nil { reportAskDue = true }
        // A completed daily outing can still earn its sticker on a loss.
        // Only a win adds a Finished star to the games shelf.
        saveQuestCompletion(game, owner: practice.owner, id: practice.id, won: won)
    }

    private func saveQuestCompletion(_ game: NativeGame, owner: NativeFamilyChildID, id: UUID, won: Bool = true) {
        updateRecords {
            let _: FamilyJSONValue = try await records.write(.questFinish, input: .init(game: game.shippingID), owner: owner,
                receipt: "\(id.uuidString)/game", gameCompletion: won ? game.id : nil)
        }
    }

    private var arcadeLevelsAccess: NativeArcadeLevelsAccess? {
        guard let owner = records.activeID else { return nil }
        return records.arcadeLevelsAccess(owner: owner, revision: arcadeLevelRevision, canOpen: { key in
            guard let game = NativeGame.featured.first(where: { $0.shippingID == key }) else { return false }
            return family.libraryAccess.allows(game)
        }, didChange: { arcadeLevelRevision += 1 })
    }

    private func openGame(_ game: NativeGame) {
        guard family.libraryAccess.shows(game) else { return }
        guard family.libraryAccess.allows(game) else { openStoreIfEligible(); return }
        guard arcadeUnlocks.isOpen(game) else { section = .games; return }
        guard arcadeLevelLoad == nil, practiceLoad == nil, experience == nil,
              let owner = records.activeID, let access = arcadeLevelsAccess else { return }
        let token = UUID(); arcadeLevelLoad = token
        Task { @MainActor in
            defer { if arcadeLevelLoad == token { arcadeLevelLoad = nil } }
            do {
                let preparation = try await NativeArcadeLevels(access: access).prepare(gameID: game.shippingID, askIfNew: false)
                guard records.activeID == owner, arcadeLevelLoad == token, experience == nil else { return }
                switch preparation {
                case .choose(let info):
                    arcadeLevelChoice = ArcadeLevelChoice(game: game, owner: owner, info: info)
                    sheet = .arcadeLevels
                case .launch(let round): launchGame(game, round: round)
                }
            } catch is CancellationError { }
            catch { practiceStatus = "Sona couldn’t open this game. Try again." }
        }
    }

    private func launchGame(_ game: NativeGame, round: NativeArcadeRoundContext) {
        guard family.libraryAccess.allows(game), round.gameID == game.shippingID else { return }
        if game.guidedPracticeFile != nil { startPractice(game, preparedRound: round) }
        else if game == .feed { startFeed() }
        else { startSpeechGame(game, preparedRound: round) }
    }

    private func capturedArcadeRound(for game: NativeGame?, prepared: NativeArcadeRoundContext?, retainingLevel: Int?) async throws -> NativeArcadeRoundContext? {
        guard let game else { return nil }
        if let prepared { return prepared }
        guard let access = arcadeLevelsAccess else { throw CancellationError() }
        switch try await NativeArcadeLevels(access: access).prepare(gameID: game.shippingID, askIfNew: false, retainingLevel: retainingLevel) {
        case .launch(let round): return round
        case .choose: throw NativeArcadeLevels.Failure.invalidProjection
        }
    }

    private func startFeed(replacing previous: UUID? = nil) {
        guard family.libraryAccess.shows(.feed) else { return }
        guard practiceLoad == nil, let owner = records.activeID else { return }
        let id = UUID(), playerID = player.id
        practiceLoad = id
        Task {
            defer { if practiceLoad == id { practiceLoad = nil } }
            do {
                let selection: NativeFeedSelection = try await records.read(.feedGame)
                guard records.activeID == owner, experience?.id == previous?.uuidString, practiceLoad == id else { return }
                guard selection.isSupported else { throw NativeFamilyRuleError.invalidKey }
                experience = .feed(FeedDestination(id: id, owner: owner, playerID: playerID, selection: selection))
            } catch {
                practiceStatus = "Sona couldn’t open Feed Echo. Try again."
            }
        }
    }

    private func storeFeedBite(_ move: UUID, for feed: FeedDestination) async throws -> Int {
        guard records.activeID == feed.owner, experience?.id == feed.id.uuidString else {
            throw NativeFamilyRuleError.playerChanged
        }
        do {
            return try await records.write(.feedGrowth, owner: feed.owner, receipt: "\(move.uuidString)/feed")
        } catch NativeFamilyRuleError.replayed {
            guard records.activeID == feed.owner else { throw NativeFamilyRuleError.playerChanged }
            return try await records.read(.feedCount)
        }
    }

    private func startSpeechGame(_ game: NativeGame, replacing previous: UUID? = nil, preparedRound: NativeArcadeRoundContext? = nil, retainingLevel: Int? = nil, retainingDinoMemory: NativeDinoCollectionMemory? = nil) {
        guard family.libraryAccess.shows(game) else { return }
        guard practiceLoad == nil, let owner = records.activeID else { return }
        let id = UUID(), playerID = player.id
        practiceLoad = id
        Task {
            defer { if practiceLoad == id { practiceLoad = nil } }
            do {
                let round = try await capturedArcadeRound(for: game, prepared: preparedRound, retainingLevel: retainingLevel)
                let selection: NativeSpeechGameSelection? = try await records.read(.speechGame, input: .init(game: game.shippingID))
                guard records.activeID == owner, experience?.id == previous?.uuidString, practiceLoad == id else { return }
                guard let selection, !selection.targets.isEmpty else { throw NativeFamilyRuleError.invalidKey }
                experience = .speechGame(SpeechGameDestination(id: id, owner: owner, game: game, playerID: playerID, selection: selection, arcadeRound: round, dinoMemory: game == .dino ? (retainingDinoMemory.flatMap { $0.owner == owner ? $0 : nil } ?? NativeDinoCollectionMemory(owner: owner)) : nil))
            } catch {
                practiceStatus = "Sona couldn’t open this game. Try again."
            }
        }
    }

    private func dinoCollectionAccess(for destination: SpeechGameDestination) -> NativeDinoCollectionAccess? {
        guard destination.game == .dino, let memory = destination.dinoMemory else { return nil }
        return records.dinoCollectionAccess(owner: destination.owner, memory: memory,
            isCurrent: { experience?.id == destination.id.uuidString && family.libraryAccess.allows(.dino) })
    }

    private func applyPlayRep(_ credit: GameSayingCredit, owner: NativeFamilyChildID,
                              afterNewRep: @MainActor () -> Void = {}) async throws {
        guard owner == records.activeID else { throw NativeFamilyRuleError.playerChanged }
        do {
            let _: FamilyJSONValue = try await records.write(.gameRep, input: .init(sound: credit.sound), owner: owner,
                receipt: "\(credit.gateID.uuidString)/saying/\(credit.sequence)")
            afterNewRep()
        } catch NativeFamilyRuleError.replayed {
            try await records.refresh()
        }
    }

    private func startPractice(_ game: NativeGame? = nil, replacing previous: UUID? = nil,
                               preparedRound: NativeArcadeRoundContext? = nil, retainingLevel: Int? = nil,
                               setupGuide: NativeSetupHandoff? = nil, dinoMemory: NativeDinoCollectionMemory? = nil) {
        if let game, !family.libraryAccess.allows(game) { return }
        guard family.libraryAccess.allowsPractice else { openStoreIfEligible(); return }
        guard practiceLoad == nil, let owner = records.activeID else { return }
        let id = UUID(), playerID = player.id
        if let setupGuide {
            firstSetupGuide = setupGuide
            firstSetupGuidePresented = false
        }
        practiceLoad = id
        Task {
            defer {
                if practiceLoad == id { practiceLoad = nil }
                if let setupGuide, firstSetupGuide == setupGuide, experience?.id != id.uuidString {
                    firstSetupGuide = nil
                    firstSetupGuidePresented = false
                }
            }
            do {
                let round = try await capturedArcadeRound(for: game, prepared: preparedRound, retainingLevel: retainingLevel)
                let selection: NativePracticeSelection = try await records.read(.practiceTarget, input: .init(game: game?.guidedPracticeFile))
                guard records.activeID == owner, experience?.id == previous?.uuidString, practiceLoad == id else { return }
                if let game, !family.libraryAccess.allows(game) { return }
                if let setupGuide {
                    guard firstSetupGuide == setupGuide, setupGuide.isValid(currentOwner: records.scope),
                          scenePhase == .active, sheet == nil, !family.needsSharingChoice, !reminderExiting,
                          family.libraryAccess.allowsPractice else { return }
                }
                practiceLaunch = nil
                let memory = game == .dino ? (dinoMemory.flatMap { $0.owner == owner ? $0 : nil } ?? NativeDinoCollectionMemory(owner: owner)) : nil
                experience = .practice(PracticeDestination(id: id, owner: owner, game: game, playerID: playerID, selection: selection,
                                                          dinoMemory: memory, arcadeRound: round))
            } catch {
                practiceStatus = "Sona couldn’t open this practice. Try again."
            }
        }
    }

    private func refreshClinicianConnection() async {
        await family.refreshCoverage()
        await family.refreshHomework()
        try? await flushFamilyChanges()
        if let owner = records.activeID { await syncPracticeProgress(owner: owner, flush: true) }
    }

    private func sendParentProgress() async -> Bool {
        guard let owner = records.activeID else { return false }
        return await syncPracticeProgress(owner: owner, manual: true)
    }

    @discardableResult
    private func syncPracticeProgress(owner: NativeFamilyChildID, manual: Bool = false, flush: Bool = false) async -> Bool {
        guard family.canShareProgress, owner == records.activeID,
              let snapshot: FamilyEnrollmentSnapshot = try? await records.read(.enrollmentSnapshot),
              owner == records.activeID else { return false }
        return await family.shareProgress(snapshot: snapshot, owner: owner, manual: manual, flush: flush)
    }

    private func applyPractice(_ effect: PracticeFlowMachine.Effect, to destination: PracticeDestination) async throws {
        guard records.activeID == destination.owner, experience?.id == destination.id.uuidString else {
            throw NativeFamilyRuleError.playerChanged
        }
        let owner = destination.owner
        do {
            switch effect {
            case .saveVerifiedAttempt(let attempt):
                let content = attempt.content, result = attempt.result
                guard result.reps > 0, result.verdict != .unknown else { return }
                let input = NativeRuleFields(sound: content.target.sound, word: content.target.word, level: content.rung.rawValue,
                                             pos: content.position, pass: result.verdict == .pass, reps: result.reps)
                let _: NativePracticeSummary = try await records.write(.attempt, input: input, owner: owner,
                    receipt: "\(destination.id.uuidString)/attempt/\(attempt.id.sequence)")
                Task { await syncPracticeProgress(owner: owner) }
            case .recordRungWin(let content):
                let input = NativeRuleFields(sound: content.target.sound, pos: destination.selection.practicePosition, rung: content.rung.index)
                let _: FamilyJSONValue = try await records.write(.rungWin, input: input, owner: owner,
                    receipt: "\(destination.id.uuidString)/rung")
            case .readyForGame(let ready):
                let input = NativeRuleFields(sound: ready.content.target.sound, advance: ready.advanceRing, sessionTries: ready.practiceSessionTries)
                let _: NativePracticeSummary = try await records.write(.roundReady, input: input, owner: owner,
                    receipt: "\(destination.id.uuidString)/ready")
                Task { await syncPracticeProgress(owner: owner, flush: true) }
            case .beginTurn, .cancelTurn, .showQuiet:
                break
            }
        } catch NativeFamilyRuleError.replayed {
            try await records.refresh()
        }
    }

    @ViewBuilder
    private func play(_ game: NativeGame, stage: Int = 0, onLifeLost: (() -> Void)? = nil,
                      onFinish: @escaping () -> Void) -> some View {
        switch game {
        case .slice:
            FruitSliceView(stage: stage, onLifeLost: onLifeLost, onRoundFinished: onFinish)
        case .glide:
            FlyingGamesView(game: .glide, stage: stage, onLifeLost: onLifeLost, onRoundFinished: onFinish)
        case .rise:
            FlyingGamesView(game: .rise, stage: stage, onLifeLost: onLifeLost, onRoundFinished: onFinish)
        case .sprint:
            SprintView(onRoundFinished: onFinish, stage: stage, onLifeLost: onLifeLost)
        case .bubbles:
            DiscoveryGamesView(game: .bubbles, onRoundFinished: onFinish)
        case .peekaboo:
            DiscoveryGamesView(game: .peekaboo, onRoundFinished: onFinish)
        case .dino:
            DiscoveryGamesView(game: .dino, onRoundFinished: onFinish)
        case .feed:
            JourneyGamesView(game: .feed, onRoundFinished: onFinish)
        case .racecar:
            JourneyGamesView(game: .racecar, onRoundFinished: onFinish)
        case .treasure:
            JourneyGamesView(game: .treasure, onRoundFinished: onFinish)
        case .space:
            JourneyGamesView(game: .space, onRoundFinished: onFinish)
        case .balloon, .flower, .rocket, .snowman, .train, .stars, .cake:
            if let meadow = MeadowGame(rawValue: game.rawValue) {
                MeadowGamesView(game: meadow, onRoundFinished: onFinish)
            }
        case .robot:
            MakerGamesView(game: .robot, onRoundFinished: onFinish)
        case .castle:
            MakerGamesView(game: .castle, onRoundFinished: onFinish)
        case .pizza:
            MakerGamesView(game: .pizza, onRoundFinished: onFinish)
        case .tiles, .stack, .hoops, .soccer:
            ArcadeRoundView(game: game, onRoundFinished: onFinish, stage: stage, onLifeLost: onLifeLost)
        }
    }
}

enum Destination: Hashable {
    case home, games, books
}

@MainActor private struct NativeMovingPhonesHost: View {
    @StateObject private var service: FamilyMovingPhonesService

    init(service: FamilyMovingPhonesService) {
        _service = StateObject(wrappedValue: service)
    }

    var body: some View { FamilyMovingPhonesView(service: service) }
}

@MainActor private struct NativeWeeklyReportHost: View {
    let store: NativeFamilyReportStore
    let premium: Bool

    var body: some View {
        Form { NativeFamilyReportView(store: store, premium: premium) }
            .navigationTitle("Weekly progress report")
    }
}
