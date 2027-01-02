import Foundation
import SonaFamilyAccess

/// Whether Apple will give this buyer the monthly free days. Setup asks early
/// so the answer is usually here before the price is. Held in memory for one
/// owner only, never saved, and forgotten after any purchase or restore.
@MainActor public final class FamilyTrialEligibility {
    private var owner: String?
    private var answer = FamilyIntroEligibility.unknown
    private var asking: (id: UUID, task: Task<Void, Never>)?
    private let limit: Double

    nonisolated public init(limit: Double = 20) { self.limit = limit }

    /// Apple's definite answer for this owner; nil while there is none.
    public func known(for owner: String?) -> FamilyIntroEligibility? {
        owner != nil && owner == self.owner && answer != .unknown ? answer : nil
    }

    /// Joins a check already on its way. `again` asks even when an answer is
    /// held; an unanswered check never replaces a definite one.
    public func check(for owner: String?, again: Bool = false,
                      ask: @escaping @Sendable () async -> FamilyIntroEligibility) async {
        guard let owner else { return }
        if owner != self.owner { forget(); self.owner = owner }
        if let asking { return await asking.task.value }
        guard again || answer == .unknown else { return }
        let id = UUID(), limit = self.limit
        let task = Task { [weak self] in
            let value = await FamilyStoreDeadline.value(within: limit, ask) ?? .unknown
            guard let self, self.asking?.id == id else { return }
            self.asking = nil
            if value != .unknown { self.answer = value }
        }
        asking = (id, task)
        await task.value
    }

    public func forget() { owner = nil; answer = .unknown; asking = nil }
}
