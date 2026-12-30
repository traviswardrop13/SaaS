import Foundation
import Combine
import SonaFamilyAccess
import SonaFamilyMigration
import SonaFamilyStorefront

/// Ready quietly asks whether this Apple Account already has Premium. A
/// timeout releases Continue; a late answer only updates access.
@MainActor final class NativeSetupPreflight: ObservableObject {
    @Published private(set) var busy = false
    private var owner: String?
    private var generation: UUID?
    private var job: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private let wait: (Double) async -> Void

    init(wait: @escaping (Double) async -> Void = { milliseconds in
        try? await Task.sleep(nanoseconds: UInt64(max(0, milliseconds) * 1_000_000))
    }) { self.wait = wait }

    deinit { job?.cancel(); deadline?.cancel() }

    func start(owner: String, eligiblePath: Bool, ownership: @escaping () async -> Void) {
        guard self.owner != owner else { return }
        reset()
        self.owner = owner
        guard eligiblePath else { return }
        let token = UUID()
        generation = token; busy = true
        let wait = self.wait
        deadline = Task { [weak self] in
            await wait(2_500)
            guard !Task.isCancelled else { return }
            self?.release(token)
        }
        job = Task { [weak self] in
            await ownership()
            self?.release(token)
        }
    }

    func reset() {
        generation = nil; owner = nil
        job?.cancel(); job = nil
        deadline?.cancel(); deadline = nil
        busy = false
    }

    private func release(_ token: UUID) {
        guard generation == token else { return }
        deadline?.cancel(); deadline = nil
        busy = false
    }
}

/// Uses the existing configured identity, catalog validation and persistent
/// Apple revision fence. This quiet probe never calls Restore or purchase.
@MainActor final class NativeSetupStoreProbe {
    private let client: (any FamilyStorefrontClient)?
    private let configuration: FamilyAccessConfiguration
    private let readRevision: () async throws -> UUID?
    private let persist: (FamilyAppleAccessUpdate) async throws -> Void
    private let trial: FamilyTrialEligibility?
    private let trialOwner: String?
    private let isCurrent: () -> Bool
    private let now: () -> Date
    private var configuring: Task<Void, Error>?

    init(client: (any FamilyStorefrontClient)?, configuration: FamilyAccessConfiguration,
         readRevision: @escaping () async throws -> UUID?,
         persist: @escaping (FamilyAppleAccessUpdate) async throws -> Void,
         trial: FamilyTrialEligibility? = nil, trialOwner: String? = nil,
         isCurrent: @escaping () -> Bool, now: @escaping () -> Date = { Date() }) {
        self.client = client; self.configuration = configuration
        self.trial = trial; self.trialOwner = trialOwner
        self.readRevision = readRevision; self.persist = persist
        self.isCurrent = isCurrent; self.now = now
    }

    private func configured() async throws -> any FamilyStorefrontClient {
        guard let client else { throw FamilyPurchaseFailure.unavailable }
        if configuring == nil { configuring = Task { try await client.configurePreservingIdentity() } }
        try await configuring!.value
        try Task.checkCancellation()
        return client
    }

    /// Asked while the parent is still answering setup, so the price screen
    /// usually has Apple's answer. Nothing waits for it.
    func checkTrial() async {
        guard let client, configuration.offersMonthlyTrial, isCurrent() else { return }
        let configuration = self.configuration
        await trial?.check(for: trialOwner) { await client.monthlyTrialEligibility(configuration: configuration) }
    }

    func checkOwnership() async {
        do {
            let revision = try await readRevision()
            let client = try await configured()
            let info = try await client.customerInfo()
            try Task.checkCancellation()
            guard isCurrent() else { return }
            try await persist(.init(active: info.hasFullEntitlement, lastAuthoritativeRefresh: now(),
                                    source: .refresh(expectedRevision: revision)))
        } catch { /* An unanswered lookup never becomes a negative answer. */ }
    }
}
