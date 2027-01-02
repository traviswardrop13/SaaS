import CryptoKit
import Foundation
import Network
import Security
import SonaFamilyAccess
import SonaFamilyMigration
import SwiftUI

struct FamilyLibraryAccess {
    private static let configuration = try? FamilyAccessConfiguration.bundled()
    private static let policy = configuration.map(FamilyAccessPolicy.init)
    private let state: FamilyEntitlementState
    private let canSellHere: Bool
    private static let released = Set((configuration?.games ?? []).filter { $0.available && !$0.parked }.map(\.id))
    private let selectedGames: Set<String>?
    private let now = Date()

    init(link: FamilyLink?, state: FamilyEntitlementState = .init(), canSellHere: Bool? = nil, games: [String]? = nil) {
        var merged = state
        if let link {
            merged.verifiedClinician = true
            if let checkedAt = link.coverageCheckedAt {
                merged.apply(.confirmed(active: link.covered), source: .clinician, at: checkedAt)
            }
        }
        self.state = merged
        self.canSellHere = canSellHere ?? false
        // If all assigned games are retired, keep the restriction. Treating
        // that empty intersection as nil would open every other game.
        selectedGames = games.map { Set($0).intersection(Self.released).intersection(NativeGame.featured.map(\.shippingID)) }
    }
    private func inLibrary(_ game: NativeGame) -> Bool {
        NativeGame.featured.contains(game) && Self.released.contains(game.shippingID)
            && (selectedGames?.contains(game.shippingID) ?? true)
    }
    func shows(_ game: NativeGame) -> Bool {
        // Only show a locked tile where its tap can actually open the store.
        offersLockedContent ? inLibrary(game) : allows(game)
    }
    var selectedGameCount: Int? { selectedGames?.count }
    var firstGame: NativeGame? {
        if allows(.slice) { return .slice }
        return NativeGame.featured.first(where: allows)
    }
    var allowsStory: Bool { Self.policy?.story(state, at: now) ?? false }
    var allowsPractice: Bool { Self.policy?.practice(state, canSellHere: canSellHere, at: now) ?? false }
    var offersLockedContent: Bool { Self.policy?.offersLockedContent(state, canSellHere: canSellHere, at: now) ?? false }
    var premium: Bool { state.premium }
    var requiresTrialFirst: Bool { Self.policy?.requiresTrialFirst(state, canSellHere: canSellHere, at: now) ?? false }
    func allows(_ game: NativeGame) -> Bool {
        inLibrary(game) && (Self.policy?.game(game.shippingID, state: state, canSellHere: canSellHere, at: now).allowed ?? false)
    }
    func allowsBook(named title: String) -> Bool {
        Self.policy?.book(title, state: state, canSellHere: canSellHere, at: now) ?? false
    }
}

@MainActor
final class FamilyConnectionStore: ObservableObject {
    private struct SavedConnection: Codable {
        var owner: String?
        var link: FamilyLink
        var needsSharingChoice: Bool
        var homework: FamilyHomework?
        var games: [String]? = nil
        var gamesKnown: Bool? = nil
        var homeworkKnown: Bool? = nil
        var consentDecisionAt: Date? = nil
        var deliveredProgressDigest: Data? = nil
        // A password change invalidates only the private shelf proof. Keep the
        // enrolment for coverage and any previously consented progress.
        var studioLoginExpired: Bool? = nil
    }
    private struct Binding { let owner: FamilyConnectionOwner; let childID: String }
    @Published private var saved: SavedConnection?
    @Published private(set) var change: FamilyConnectionChange?
    @Published private(set) var storageUnavailable = false
    private var pendingChanges: [FamilyConnectionChange] = []
    private let client: FamilyLoginClient
    private let defaults: UserDefaults
    private let storage: any FamilyConnectionStorage
    private var binding: Binding?
    @Published private var baseAccess = FamilyEntitlementState()
    @Published private var canSellHere = false
    private var userOperations = Set<String>()
    private var coverageOperations = Set<String>()
    private var homeworkSync: [String: Date] = [:]
    private var homeworkFlights: [String: Task<Void, Never>] = [:]
    private struct QueuedProgress {
        let snapshot: FamilyEnrollmentSnapshot
        let digest: Data
        let clinicianCode: String
        let consentAt: Date
        var urgent: Bool
    }
    private var queuedProgress: [String: QueuedProgress] = [:]
    private var retryProgress: [String: Task<Void, Never>] = [:]
    private let progressInterval: TimeInterval
    private var lastProgressSent: [String: Date] = [:]
    private var progressFlights: [String: (digest: Data, task: Task<Void, Error>)] = [:]

    var link: FamilyLink? { saved?.link }
    var needsSharingChoice: Bool { saved?.needsSharingChoice ?? false }
    #if DEBUG || SONA_STUDIO
    var needsStudioLogin: Bool { saved?.studioLoginExpired == true }

    // Access to a shared activity is independent of consent to report progress.
    // Do not reuse a prior sibling's credential while the new binding loads.
    func studioConnection(for child: NativeFamilyChildID, preview: Bool) -> StudioConnection? {
        guard let binding, binding.owner.child == child, binding.owner.isPreview == preview,
              let saved, !saved.needsSharingChoice, !needsStudioLogin, saved.owner == binding.owner.account,
              saved.link.childID == binding.childID, !saved.link.user.isEmpty else { return nil }
        return StudioConnection(ticket: saved.link.ticket, code: saved.link.code)
    }
    #endif

    var libraryAccess: FamilyLibraryAccess {
        FamilyLibraryAccess(link: link, state: accessState, canSellHere: canSellHere,
                            games: link?.consentAt != nil && !needsSharingChoice ? saved?.games : nil)
    }

    private var accessState: FamilyEntitlementState {
        #if DEBUG && targetEnvironment(simulator)
        // The review pictures show Premium books and games. Without this the
        // demo family is turned away, and every picture is of Home.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--demo-roster"), arguments.contains("--picture") {
            var state = baseAccess
            state.grants.insert(.founder)
            return state
        }
        #endif
        return baseAccess
    }

    init(client: FamilyLoginClient = FamilyLoginClient(), defaults: UserDefaults = .standard,
         storage: (any FamilyConnectionStorage)? = nil, progressInterval: TimeInterval = 60) {
        self.progressInterval = progressInterval
        self.client = client
        self.defaults = defaults
        self.storage = storage ?? FamilyKeychain()
        // No device-wide credential is read before the host names its owner.
    }

    func bind(child: NativeFamilyChild, household: NativeFamilyOrigin, isPreview: Bool,
              access: FamilyEntitlementState? = nil, canSellHere: Bool? = nil) {
        let owner = FamilyConnectionOwner(child: child.id, isPreview: isPreview, generation: UUID())
        guard child.id.origin == household.origin, household.slots.contains(child.id.slot) else {
            binding = nil; saved = nil; storageUnavailable = true; return
        }
        let merged = access ?? (binding?.owner.sameChild(as: owner) == true ? baseAccess : .init())
        if baseAccess != merged { baseAccess = merged }
        if let canSellHere, self.canSellHere != canSellHere { self.canSellHere = canSellHere }
        if binding?.owner.sameChild(as: owner) == true && !storageUnavailable { return }
        if let previous = binding, queuedProgress[previous.owner.account] != nil {
            // Finish the old child's already captured totals with that child's
            // credential, even when a therapist immediately selects a sibling.
            queuedProgress[previous.owner.account]?.urgent = true
            Task { await deliverProgress(owner: previous.owner) }
        }
        binding = nil
        saved = nil
        let archived = ArchivedFamilyConnection(child: child, household: household)
        do {
            var restored = try read(owner: owner)
            if restored == nil && owner.canReadOriginalPreview,
               let legacyData = try storage.read(account: "therapist-connection-v1") {
                let legacy = try JSONDecoder().decode(SavedConnection.self, from: legacyData)
                let oldID = defaults.string(forKey: "sona.preview.family.childID")
                let matchingID = archived.childID ?? oldID
                if matchingID == nil || matchingID == legacy.link.childID { restored = legacy }
            }
            let idKey = "sona.native.family.childID." + owner.account
            let candidate = archived.childID ?? restored?.link.childID ?? defaults.string(forKey: idKey)
            let childID = candidate.flatMap { ArchivedFamilyConnection.validChildID($0) ? $0 : nil }
                ?? UUID().uuidString.lowercased()
            if let restored, restored.link.childID != childID { throw FamilyConnectionError.storage }
            if restored == nil, let link = archived.link {
                restored = SavedConnection(owner: owner.account, link: link,
                                           needsSharingChoice: archived.requiresConsentRepair,
                                           homework: link.consentAt != nil ? archived.selection?.hw : nil)
            }
            if var restored {
                restored.owner = owner.account
                if restored.gamesKnown != true, restored.link.consentAt != nil,
                   let prior = archived.link, sameCredential(prior, restored.link, ticket: false), let selection = archived.selection {
                    restored.games = selection.games
                    restored.gamesKnown = true
                }
                // A scoped, durable adult choice can be newer than the native
                // document after an interrupted handoff. Never roll Yes back
                // merely because that document still has an older No flag.
                if archived.sharingDeclined && restored.consentDecisionAt == nil && restored.link.consentAt == nil {
                    restored.homework = nil
                    restored.games = nil
                }
                try storage.write(JSONEncoder().encode(restored), account: owner.account)
                saved = restored
            }
            defaults.set(childID, forKey: idKey)
            binding = Binding(owner: owner, childID: childID)
            storageUnavailable = false
            if archived.childID == nil { emit(owner: owner, pilotPatch: ["childId": .string(childID)]) }
            // Reconcile durable scoped credentials after a host crash before its
            // repository acknowledged a prior handoff. No network call or enrollment.
            if let restored {
                var pilot: [String: FamilyJSONValue] = ["childId": .string(childID)]
                if let date = restored.link.consentAt {
                    pilot.merge(consentPatch(restored.link, date: date)) { _, new in new }
                }
                var profile: [String: FamilyJSONValue] = ["slpCode": .string(restored.link.code)]
                if !restored.needsSharingChoice { profile["slpShare"] = .bool(restored.link.consentAt != nil) }
                var household = credentialValues(restored.link)
                if let date = restored.link.coverageCheckedAt {
                    household["sona.caseplan.v1"] = try coverageJSON(restored.link, checkedAt: date)
                }
                let known = restored.homeworkKnown == true || restored.gamesKnown == true || restored.homework != nil
                    || (!restored.needsSharingChoice && restored.link.consentAt == nil)
                let childValues = known ? ["sona.homework.v1": try homeworkJSON(restored.homework, games: restored.games)] : [:]
                emit(owner: owner, household: household, child: childValues, pilotPatch: pilot, profilePatch: profile)
            }
        } catch {
            // An inaccessible/corrupt scoped Keychain is a hold, never a fresh child.
            binding = nil; saved = nil; storageUnavailable = true
        }
    }

    func acknowledgeChange(_ id: UUID) {
        guard pendingChanges.first?.id == id else { return }
        pendingChanges.removeFirst()
        change = pendingChanges.first
    }

    func discardRemovedChild(_ child: NativeFamilyChildID, isPreview: Bool) throws {
        let owner = FamilyConnectionOwner(child: child, isPreview: isPreview, generation: UUID())
        let key = owner.account
        guard binding?.owner.sameChild(as: owner) != true, !userOperations.contains(key),
              !coverageOperations.contains(key), homeworkFlights[key] == nil, progressFlights[key] == nil else {
            progressFlights[key]?.task.cancel()
            throw FamilyConnectionError.ownerChanged
        }
        try storage.delete(account: key)
        pendingChanges.removeAll { $0.child == child && $0.isPreview == isPreview }
        change = pendingChanges.first
        clearQueuedProgress(key)
        homeworkSync.removeValue(forKey: key)
        lastProgressSent.removeValue(forKey: key)
    }
    func assignedHomework(on date: Date) -> FamilyHomework? {
        guard let saved, saved.link.consentAt != nil, !saved.needsSharingChoice,
              let assignment = saved.homework, assignment.isCurrent(on: date) else { return nil }
        return assignment
    }

    func signIn(username: String, password: String) async throws {
        let bound = try requireBinding()
        try beginUserOperation(bound.owner)
        defer { userOperations.remove(bound.owner.account) }
        await homeworkFlights[bound.owner.account]?.value
        let previous = try latest(owner: bound.owner)
        var fresh = try await client.login(username: username, password: password, childID: bound.childID)
        if let previous, previous.link.code == fresh.code, previous.link.childID == fresh.childID {
            fresh.covered = previous.link.covered
            fresh.coverageCheckedAt = previous.link.coverageCheckedAt
            fresh.consentAt = previous.link.consentAt
        }
        let prior = previous?.link.code == fresh.code ? previous : nil
        // Persist verification before asking separately about coverage.
        try save(SavedConnection(owner: bound.owner.account, link: fresh, needsSharingChoice: true, homework: prior?.homework,
                                 games: prior?.games, gamesKnown: prior?.gamesKnown, homeworkKnown: prior?.homeworkKnown,
                                 consentDecisionAt: prior?.consentDecisionAt), owner: bound.owner)
        emit(owner: bound.owner, household: credentialValues(fresh), child: prior == nil ? ["sona.homework.v1": try homeworkJSON(nil)] : [:],
             pilotPatch: ["childId": .string(bound.childID)],
             profilePatch: ["slpCode": .string(fresh.code)])
        await refreshCoverage(owner: bound.owner, force: true)
    }

    func chooseSharing(_ share: Bool, snapshot: FamilyEnrollmentSnapshot? = nil) async throws {
        let bound = try requireBinding()
        guard let current = saved, current.needsSharingChoice else { return }
        if share && snapshot == nil { throw FamilyClientError.snapshotRequired }
        try beginUserOperation(bound.owner)
        defer { userOperations.remove(bound.owner.account) }
        await homeworkFlights[bound.owner.account]?.value
        let result = try await client.setSharing(current.link, consent: share ? .yes : .no, snapshot: share ? snapshot : nil)
        guard let latest = try latest(owner: bound.owner), sameCredential(latest.link, current.link, ticket: false) else { return }
        var updated = result.link
        updated.covered = latest.link.covered
        updated.coverageCheckedAt = latest.link.coverageCheckedAt
        updated.ticket = latest.link.ticket
        try save(SavedConnection(owner: bound.owner.account, link: updated, needsSharingChoice: false,
                                 homework: share ? latest.homework : nil,
                                 games: share ? latest.games : nil, gamesKnown: share ? latest.gamesKnown : true,
                                 homeworkKnown: share ? latest.homeworkKnown : true, consentDecisionAt: Date(),
                                 deliveredProgressDigest: result.inviteStatus == .retryNeeded ? nil : try snapshot.map(progressDigest),
                                 studioLoginExpired: latest.studioLoginExpired),
                 owner: bound.owner)
        let pilot = share ? updated.consentAt.map { consentPatch(updated, date: $0) } ?? [:] : [:]
        emit(owner: bound.owner, child: share ? [:] : ["sona.homework.v1": try homeworkJSON(nil)],
             pilotPatch: pilot, profilePatch: ["slpCode": .string(updated.code), "slpShare": .bool(share)])
        if share && result.inviteStatus != .retryNeeded {
            await loadHomework(owner: bound.owner, force: true)
        }
    }

    func changePassword(current: String, replacement: String) async throws {
        let bound = try requireBinding()
        guard let link = saved?.link, !link.user.isEmpty else { throw FamilyConnectionError.notSignedIn }
        try beginUserOperation(bound.owner)
        defer { userOperations.remove(bound.owner.account) }
        let replacementTicket = try await client.changePassword(link, currentPassword: current, newPassword: replacement)

        // The password is already changed. A legacy enrolment has no Studio
        // proof to rotate. Never adopt a new identity or start sharing here.
        guard let priorProof = ArchivedFamilyConnection.loginProof(link) else {
            guard binding?.owner == bound.owner else { throw FamilyConnectionError.ownerChanged }
            return
        }
        guard binding?.owner == bound.owner, var latest = saved, latest.owner == bound.owner.account,
              sameCredential(latest.link, link, ticket: false), latest.link.user == link.user,
              ArchivedFamilyConnection.loginProof(latest.link) == priorProof else {
            throw FamilyPasswordRefreshError()
        }

        // A coverage check may have renewed the same proof while we waited.
        // Keep the latest coverage, invite, consent, homework and outbox.
        if let ticket = replacementTicket, ticket.utf8.count < 4096 {
            var renewed = latest
            renewed.link.ticket = ticket
            renewed.studioLoginExpired = nil
            if let proof = ArchivedFamilyConnection.loginProof(renewed.link), proof != priorProof,
               (try? save(renewed, owner: bound.owner)) != nil {
                emit(owner: bound.owner, household: credentialValues(renewed.link))
                return
            }
        }
        // Enrolment still works. Drop only the invalidated shelf credential,
        // including in memory if Keychain is temporarily unavailable.
        latest.studioLoginExpired = true
        saved = latest
        try? save(latest, owner: bound.owner)
        throw FamilyPasswordRefreshError()
    }

    func stopSharing() async throws {
        let bound = try requireBinding()
        guard let current = saved, current.link.consentAt != nil, !current.needsSharingChoice else { return }
        try beginUserOperation(bound.owner)
        defer { userOperations.remove(bound.owner.account) }
        // A claim lifts a server-side deletion mark. Finish any earlier claim
        // before deleting, so a late claim cannot re-enrol a withdrawn family.
        await homeworkFlights[bound.owner.account]?.value
        _ = try await client.setSharing(current.link, consent: .no)
        guard var latest = try latest(owner: bound.owner), sameCredential(latest.link, current.link, ticket: false) else { return }
        latest.link.consentAt = nil
        latest.link.invite = ""
        latest.deliveredProgressDigest = nil
        latest.homework = nil
        latest.games = nil
        latest.gamesKnown = true
        latest.homeworkKnown = true
        latest.consentDecisionAt = Date()
        try save(latest, owner: bound.owner)
        // Shipping withdrawal keeps the consent record/ticket for access; this
        // explicit profile flag stops sends and the private assignment is cleared.
        emit(owner: bound.owner, child: ["sona.homework.v1": try homeworkJSON(nil)], profilePatch: ["slpShare": .bool(false)])
    }

    func refreshHomework(force: Bool = false) async {
        guard let owner = binding?.owner, !userOperations.contains(owner.account) else { return }
        await loadHomework(owner: owner, force: force)
    }

    private func loadHomework(owner: FamilyConnectionOwner, force: Bool) async {
        let key = owner.account
        if let flight = homeworkFlights[key] { await flight.value; return }
        guard let current = try? latest(owner: owner), !current.needsSharingChoice,
              let consent = current.link.consentAt else { return }
        if !force, current.link.invite.isEmpty, let last = homeworkSync[key],
           Date().timeIntervalSince(last) < 3600 { return }
        let flight = Task { @MainActor in
            defer { homeworkFlights[key] = nil }
            do {
                if !current.link.invite.isEmpty {
                    let result = try await client.claimInvite(current.link)
                    guard result != .retryNeeded, var latest = try latest(owner: owner),
                          sameCredential(latest.link, current.link, ticket: false),
                          latest.link.invite == current.link.invite, latest.link.consentAt == consent,
                          !latest.needsSharingChoice else { return }
                    latest.link.invite = ""
                    try save(latest, owner: owner)
                    homeworkSync[key] = nil
                }
                guard let selection = try await client.fetchHomework(for: current.link) else { return }
                guard var latest = try latest(owner: owner), sameCredential(latest.link, current.link, ticket: false),
                      latest.link.consentAt == consent, !latest.needsSharingChoice else { return }
                latest.homework = selection.hw
                latest.games = selection.games
                latest.gamesKnown = true
                latest.homeworkKnown = true
                try save(latest, owner: owner)
                homeworkSync[key] = Date()
                emit(owner: owner, child: ["sona.homework.v1": try homeworkJSON(selection.hw, games: selection.games)])
            } catch { /* Keep the assignment and let the next refresh retry. */ }
        }
        homeworkFlights[key] = flight
        await flight.value
    }

    func refreshCoverage() async {
        guard let bound = binding else { return }
        await refreshCoverage(owner: bound.owner, force: false)
    }

    var canShareProgress: Bool {
        guard let connection = saved, let owner = binding?.owner else { return false }
        return !storageUnavailable && !userOperations.contains(owner.account) && !connection.needsSharingChoice
            && connection.link.consentAt != nil && !connection.link.ticket.isEmpty && connection.link.invite.isEmpty
    }

    /// The ledger is the durable outbox. Only its last acknowledged fingerprint is
    /// kept with the consented account, so a relaunch can recover a just-saved rep.
    private func progressDigest(_ snapshot: FamilyEnrollmentSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return Data(SHA256.hash(data: try encoder.encode(snapshot)))
    }

    @discardableResult
    func shareProgress(snapshot: FamilyEnrollmentSnapshot, owner: NativeFamilyChildID,
                       manual: Bool = false, flush: Bool = false) async -> Bool {
        guard canShareProgress, let bound = binding, bound.owner.child == owner, let link = saved?.link,
              let consentAt = link.consentAt, let digest = try? progressDigest(snapshot) else { return false }
        let key = bound.owner.account
        // An overlapping read of the in-flight totals must never erase a newer
        // snapshot that already arrived while that request was waiting.
        if progressFlights[key]?.digest == digest { return false }
        if progressFlights[key] == nil, !manual, saved?.deliveredProgressDigest == digest {
            clearQueuedProgress(key)
            return false
        }
        queuedProgress[key] = QueuedProgress(snapshot: snapshot, digest: digest, clinicianCode: link.code,
                                             consentAt: consentAt, urgent: manual || flush || queuedProgress[key]?.urgent == true)
        return await deliverProgress(owner: bound.owner)
    }

    private func deliverProgress(owner: FamilyConnectionOwner) async -> Bool {
        let key = owner.account
        guard let queued = queuedProgress[key], progressFlights[key] == nil else { return false }
        guard !userOperations.contains(key), let connection = try? latest(owner: owner), !connection.needsSharingChoice,
              connection.link.consentAt == queued.consentAt, connection.link.code == queued.clinicianCode,
              connection.link.invite.isEmpty, !connection.link.ticket.isEmpty else {
            clearQueuedProgress(key)
            return false
        }
        let delay = lastProgressSent[key].map { progressInterval - Date().timeIntervalSince($0) } ?? 0
        if !queued.urgent, delay > 0 {
            if retryProgress[key] == nil {
                retryProgress[key] = Task { [weak self] in
                    do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) } catch { return }
                    self?.retryProgress[key] = nil
                    _ = await self?.deliverProgress(owner: owner)
                }
            }
            return false
        }
        clearQueuedProgress(key)
        lastProgressSent[key] = Date()
        let task = Task { try await client.sendProgress(connection.link, snapshot: queued.snapshot) }
        progressFlights[key] = (queued.digest, task)
        var delivered = false
        do {
            try await task.value
            if var latest = try latest(owner: owner), !latest.needsSharingChoice,
               sameCredential(latest.link, connection.link, ticket: false), latest.link.consentAt == connection.link.consentAt {
                latest.deliveredProgressDigest = queued.digest
                try save(latest, owner: owner)
                delivered = true
            }
        } catch let error as FamilyClientError {
            let retryable: Bool
            switch error {
            case .connection: retryable = true
            case .server(let status, _): retryable = status == 429 || (500...599).contains(status)
            default: retryable = false
            }
            if retryable, binding?.owner == owner, canShareProgress, queuedProgress[key] == nil {
                var retry = queued
                retry.urgent = false
                queuedProgress[key] = retry
                lastProgressSent[key] = Date()
            }
        } catch { /* The next foreground check re-reads any unacknowledged ledger. */ }
        progressFlights[key] = nil
        if queuedProgress[key] != nil { _ = await deliverProgress(owner: owner) }
        return delivered
    }

    private func clearQueuedProgress(_ key: String) {
        retryProgress.removeValue(forKey: key)?.cancel()
        queuedProgress[key] = nil
    }

    static func networkAvailability() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { continuation.yield($0.status == .satisfied) }
            continuation.onTermination = { _ in monitor.pathUpdateHandler = nil; monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "com.speaksona.family-connectivity"))
        }
    }
    private func refreshCoverage(owner: FamilyConnectionOwner, force: Bool) async {
        guard !coverageOperations.contains(owner.account), let current = try? latest(owner: owner) else { return }
        var state = FamilyEntitlementState()
        state.clinicianCheckedAt = current.link.coverageCheckedAt
        let due = (try? FamilyAccessConfiguration.bundled()).map {
            FamilyStoreCompatibility.clinicianRefreshDue(state: state, configuration: $0, at: Date())
        } ?? true
        guard force || due else { return }
        coverageOperations.insert(owner.account)
        defer { coverageOperations.remove(owner.account) }
        guard let checked = try? await client.checkCoverage(current.link),
              var latest = try? latest(owner: owner), sameCredential(latest.link, current.link, ticket: true) else { return }
        latest.link.covered = checked.covered
        latest.link.coverageCheckedAt = checked.coverageCheckedAt
        latest.link.ticket = checked.ticket
        do {
            try save(latest, owner: owner)
            emit(owner: owner, household: ["sona.caseplan.v1": try coverageJSON(checked, checkedAt: checked.coverageCheckedAt ?? Date()), "sona.slpticket": checked.ticket])
        } catch { /* Storage failure never applies a new unpersisted grant. */ }
    }

    private func requireBinding() throws -> Binding {
        guard !storageUnavailable, let binding else { throw FamilyConnectionError.storage }
        return binding
    }
    private func beginUserOperation(_ owner: FamilyConnectionOwner) throws {
        guard userOperations.insert(owner.account).inserted else { throw FamilyConnectionError.busy }
        // Stop/No blocks both a new send and an already waiting URLSession turn.
        clearQueuedProgress(owner.account)
        progressFlights[owner.account]?.task.cancel()
    }
    private func read(owner: FamilyConnectionOwner) throws -> SavedConnection? {
        guard let data = try storage.read(account: owner.account) else { return nil }
        let value = try JSONDecoder().decode(SavedConnection.self, from: data)
        guard value.owner == owner.account, ArchivedFamilyConnection.validChildID(value.link.childID),
              !value.link.code.isEmpty, !value.link.ticket.isEmpty else { throw FamilyConnectionError.storage }
        return value
    }
    private func latest(owner: FamilyConnectionOwner) throws -> SavedConnection? {
        if binding?.owner.sameChild(as: owner) == true { return saved }
        return try read(owner: owner)
    }
    private func save(_ value: SavedConnection, owner: FamilyConnectionOwner) throws {
        var scoped = value
        scoped.owner = owner.account
        try storage.write(JSONEncoder().encode(scoped), account: owner.account)
        if binding?.owner.sameChild(as: owner) == true { saved = scoped }
    }
    private func credentialValues(_ link: FamilyLink) -> [String: String] {
        var values = ["sona.slp": link.code, "sona.slpok": link.code, "sona.slpunlock": "1", "sona.slpticket": link.ticket]
        if !link.user.isEmpty { values["sona.login"] = link.user }
        return values
    }
    private func sameCredential(_ a: FamilyLink, _ b: FamilyLink, ticket: Bool) -> Bool {
        a.code == b.code && a.childID == b.childID && (!ticket || a.ticket == b.ticket)
    }
    private func emit(owner: FamilyConnectionOwner, household: [String: String] = [:], child: [String: String] = [:],
                      pilotPatch: [String: FamilyJSONValue] = [:], profilePatch: [String: FamilyJSONValue] = [:]) {
        pendingChanges.append(FamilyConnectionChange(child: owner.child, isPreview: owner.isPreview, householdValues: household,
                                                     childValues: child, pilotPatch: pilotPatch, profilePatch: profilePatch))
        if change == nil { change = pendingChanges.first }
    }
    private func consentPatch(_ link: FamilyLink, date: Date) -> [String: FamilyJSONValue] {
        ["code": .string(link.code), "childId": .string(link.childID), "consent": .bool(true),
         "consentAt": .string(Self.isoString(date)), "ver": .number(1)]
    }
    private func homeworkJSON(_ assignment: FamilyHomework?, games: [String]? = nil) throws -> String {
        struct Wrapper: Encodable {
            let hw: FamilyHomework?; let games: [String]?; let at: Double
            enum CodingKeys: String, CodingKey { case hw, games, at }
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(hw, forKey: .hw)
                try c.encode(games, forKey: .games)
                try c.encode(at, forKey: .at)
            }
        }
        return String(decoding: try JSONEncoder().encode(Wrapper(hw: assignment, games: games, at: Date().timeIntervalSince1970 * 1000)), as: UTF8.self)
    }
    private func coverageJSON(_ link: FamilyLink, checkedAt: Date) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: ["active": link.covered, "code": link.code,
            "checked": checkedAt.timeIntervalSince1970 * 1000], options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }
    private static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

struct FamilyPasswordRefreshError: LocalizedError {
    var errorDescription: String? {
        "Your password changed. Log in again with the new password to reconnect shared activities."
    }
}

private enum FamilyConnectionError: LocalizedError {
    case notSignedIn, storage, busy, ownerChanged
    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Sign in with your family login first."
        case .storage: return "Sona couldn’t open this child’s connection on this phone. Please try again."
        case .busy: return "Please let the current connection finish first."
        case .ownerChanged: return "The selected child changed. Open their settings to continue."
        }
    }
}

struct FamilyKeychain: FamilyConnectionStorage {
    private func identity(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.speaksona.family.native-preview",
         kSecAttrAccount as String: account, kSecAttrSynchronizable as String: false]
    }
    func read(account: String) throws -> Data? {
        var request = identity(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data else { throw FamilyConnectionError.storage }
        return data
    }
    func write(_ data: Data, account: String) throws {
        let status = SecItemUpdate(identity(account) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw FamilyConnectionError.storage }
        var added = identity(account)
        added[kSecValueData as String] = data
        added[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(added as CFDictionary, nil) == errSecSuccess else { throw FamilyConnectionError.storage }
    }
    func delete(account: String) throws {
        let status = SecItemDelete(identity(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw FamilyConnectionError.storage }
    }
}
