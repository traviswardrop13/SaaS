"""Drive real setup routing and catalog policy without using the mic, purchases or a real profile."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
src = root / 'SonaNativePreview/Sources'
access = root / 'modules/SonaFamilyAccess/Sources/SonaFamilyAccess'
app = (src / 'SonaNativePreviewApp.swift').read_text()

def block(start, end, source=app):
    i = source.index(start)
    return source[i:source.index(end, i)]

step_view = (src / 'NativeTrialReminderStepView.swift').read_text()
gate = block('struct NativeTrialReminderGate:', '.background(', step_view)
assert 'if unlocked {' in gate and gate.index('NativeTrialReminderStepView(') < gate.index('GrownUpsCodeCheck {')
assert 'childName' not in step_view
# The route never opens iOS's permission box: only the parent's tap in setup does.
policy = src / 'NativeTrialReminderPolicy.swift'
# Compile the actual state transitions. Fake only persistence, presentation and the final game launch.
code = (access / 'FamilyAccessPolicy.swift').read_text().replace('import SonaFamilyMigration','').replace('Bundle.module','Bundle.main')
code += block('enum NativeGame:', 'struct GamesView:', (src / 'GamesView.swift').read_text())
code += block('struct FamilyLibraryAccess {', '@MainActor', (src / 'FamilyConnectionStore.swift').read_text())
code += r'''
public struct FamilyStoreProducts: Codable, Sendable {}
public struct LegacyPromiseCompatibility {
    let hasFreeEraPromise = false, hasFoundingPromise = false, keepsFreeVersion = false
    let storage: [String:String] = [:]
}
struct FamilyLink { let coverageCheckedAt: Date?; let covered: Bool }
typealias NativeFamilyChildID = String
enum NativeFamilyRuleError: Error { case replayed, playerChanged, failed }
struct NativeRuleFields {
    var name: String, age: String, focusSounds: [String], mode: String, pathReason: String, minutes: Int?, character: String
    var rewalk = false, interests: [String]?
}
struct NativeFamilySetupConsent {
    let askQuestions: Bool, therapy: String, displayedUpdates: Bool, acceptedReportEmail: String?
}
class NativeFamilyState {
    var activeID: String? = "test"
    var scope: String? { activeID }
    var activeChild: String? { activeID }
    static func scope(of child: String) -> String { child }
    static func profile(of child: String) -> [String: Any] { ["onboarded":true] }
    var entitlement = FamilyEntitlementState()
    var error: NativeFamilyRuleError?
    func completeFamilySetup(input: NativeRuleFields, consent: NativeFamilySetupConsent, owner: String, receipt: String) async throws {
        if let error { throw error }
    }
    func refresh() async throws {}
}
@main class Routing {
    enum Phase { case active, background }
    enum Sheet { case setupStore, contentStore, consent, login, trialReminder, weeklyReport }
    enum Tab { case home, games }
    var scenePhase = Phase.active, section = Tab.home, sheet: Sheet?
    private enum Experience {
        case setup(SetupContinuationDestination)
        var id: String { switch self { case .setup(let item): return item.id.uuidString } }
    }
    private var experience: Experience?
    var family = (libraryAccess: FamilyLibraryAccess(link:nil,canSellHere:true), needsSharingChoice:false)
    var records = NativeFamilyState(), openLoginAfterSettings = false, reminderExiting = false
    var sessionGameAfterSettings: (owner: String, game: NativeGame)?
    var opened: [NativeGame] = []
    struct Reminders {
        var step: NativeTrialReminderStep?
        mutating func takeTrialStep() -> NativeTrialReminderStep? { defer { step = nil }; return step }
    }
    var trialReminders = Reminders()
    var holdingSetup = false, reportAsk = false, reportAskDue = false
    func storeClosed() { setupStoreClosed() }
    static let trial = NativeTrialReminderStep(trial: .init(endsAt: Date(timeIntervalSince1970: 1_800_000_000), renewalPrice: "CHF 9.90/month"))
    var setupTrialStep: NativeTrialReminderStep? {
        guard case .setup(let value) = experience else { return nil }
        return value.trialStep
    }
    func openGame(_ game: NativeGame) { opened.append(game) }
    func startPractice(_ game: NativeGame, setupGuide: NativeSetupHandoff) { opened.append(game) }
'''
code += '\n'.join((
    block('@State private var setupHandoff:', '@State private var childPreparation:').replace('@State ', ''),
    block('private struct SetupContinuationDestination', 'private enum Experience:'),
    block('private var setupStoreContinuationKey:', 'private var targetSoundBinding:'),
    block('private func routeAfterSheet()', 'private var sessionQuickStart:'),
    block('private func setupStoreClosed()', '/// The book Home will show'),
    block('private func completeFamilySetup(', 'private func makeSetupStoreProbe('),
    block('private func presentSetupContinuation(', 'private func prepareFamilyChild()'),
))
# Run the actual automatic dismissal task, yielding only to the test's event callback.
automatic = block('.task(id: setupStoreContinuationKey) {', '.onReceive(NativeReminderTapRouter')
automatic = automatic.replace('.task(id: setupStoreContinuationKey) {', 'func checkPurchase(duringWait: () -> Void = {}) {')
code += automatic.replace('try? await Task.sleep(nanoseconds: 1_200_000_000)', 'duringWait()')
code += r'''
    func grant(_ grant: FamilyPremiumGrant, games: [String]? = nil) {
        records.entitlement.grants.insert(grant)
        family.libraryAccess = FamilyLibraryAccess(link:nil, state:records.entitlement, canSellHere:true, games:games)
    }
    func save(_ interest: String, clinician: Bool = false) async throws {
        let form = NativeSetupForm(showSales:true, askQuestions:true, showTherapistLogin:true, isClinician:clinician)
        var draft = form.initialDraft
        draft.interests = interest.isEmpty ? [] : [interest]
        try await completeFamilySetup(draft, form:form, owner:"test")
    }
    func dismissStore() { sheet = nil; routeAfterSheet() }
    func play() {
        // Setup's own try already offered the microphone, so only a new trial's
        // question stands between the price and the first game.
        guard case .setup(let value) = experience else { return }
        finishSetupHandoff(value)
        experienceDismissed()
        experienceDismissed()
    }
    static func main() async throws {
        for interest in NativeSetupDraft.interestIDs {
            let app = Routing()
            try await app.save(interest)
            precondition(app.sheet == .setupStore && app.setupStoreContinuationKey == nil)
            app.checkPurchase()
            precondition(app.sheet == .setupStore)
            app.grant(.apple)
            app.checkPurchase()
            precondition(app.sheet == nil && app.experience == nil && app.holdingSetup, "Setup stays under the price")
            app.storeClosed()
            precondition(app.experience == nil && !app.holdingSetup, "No second microphone page")
            app.play()
            var draft = NativeSetupDraft()
            draft.interests = interest.isEmpty ? [] : [interest]
            precondition(app.opened.count == 1 && app.opened.first?.shippingID == draft.planSummary.firstGameID,
                         "Wrong first game for " + interest)
        }
        let started = Routing()
        try await started.save("sports")
        started.trialReminders.step = Routing.trial
        started.grant(.apple)
        started.checkPurchase()
        started.routeAfterSheet()
        precondition(started.setupTrialStep == Routing.trial && started.trialReminders.step == nil && started.sheet == nil,
                     "A new trial asks once, in the parent's part of setup")
        started.play()
        precondition(started.opened == [.sprint] && started.sheet == nil)
        let annual = Routing()
        try await annual.save("sports")
        annual.grant(.apple)
        annual.checkPurchase()
        annual.routeAfterSheet()
        precondition(annual.setupTrialStep == nil && annual.sheet == nil, "Annual goes straight to the microphone")
        let locked = Routing()
        locked.grant(.apple)
        locked.sheet = .contentStore
        locked.trialReminders.step = Routing.trial
        locked.dismissStore()
        precondition(locked.sheet == .trialReminder && locked.trialReminderPrompt == Routing.trial && locked.experience == nil)
        locked.dismissStore()
        precondition(locked.sheet == nil && locked.trialReminderPrompt == nil, "The question is asked once")
        let owned = Routing()
        owned.grant(.stripe)
        try await owned.save("sports")
        owned.play()
        precondition(owned.opened == [.sprint])
        let skipped = Routing()
        skipped.grant(.freeEra)
        try await skipped.save("")
        skipped.play()
        precondition(skipped.opened == [.slice])
        let noStore = Routing()
        noStore.family.libraryAccess = FamilyLibraryAccess(link:nil, canSellHere:false)
        try await noStore.save("music")
        noStore.play()
        precondition(noStore.opened == [.tiles])
        let limited = Routing()
        limited.grant(.apple, games:["tiles"])
        try await limited.save("sports")
        limited.play()
        precondition(limited.opened == [.tiles])
        let empty = Routing()
        empty.grant(.apple, games:["stack"])
        try await empty.save("sports")
        empty.play()
        precondition(empty.opened.isEmpty && empty.section == .games)
        let closed = Routing()
        try await closed.save("music")
        closed.dismissStore()
        closed.grant(.apple)
        closed.routeAfterSheet()
        precondition(closed.experience == nil && closed.opened.isEmpty)
        let switched = Routing()
        try await switched.save("music")
        switched.grant(.apple)
        switched.checkPurchase { switched.records.activeID = "other" }
        precondition(switched.sheet == .setupStore && switched.setupStoreContinuationKey == nil)
        switched.dismissStore()
        precondition(switched.experience == nil)
        let changedAtMic = Routing()
        changedAtMic.grant(.apple)
        changedAtMic.trialReminders.step = Routing.trial
        try await changedAtMic.save("music")
        changedAtMic.records.activeID = "other"
        changedAtMic.play()
        precondition(changedAtMic.opened.isEmpty)
        let restored = Routing()
        restored.grant(.apple)
        restored.trialReminders.step = Routing.trial
        try await restored.save("sports")
        restored.records.entitlement = FamilyEntitlementState()
        restored.family.libraryAccess = FamilyLibraryAccess(link:nil, canSellHere:true)
        restored.play()
        precondition(restored.opened.isEmpty && restored.sheet == .setupStore)
        restored.grant(.apple)
        restored.dismissStore()
        restored.play()
        precondition(restored.opened == [.sprint])
        let retry = Routing()
        retry.records.error = .failed
        do { try await retry.save("music"); fatalError("Expected write to fail") } catch NativeFamilyRuleError.failed {}
        precondition(retry.sheet == nil && retry.experience == nil)
        retry.records.error = .replayed
        try await retry.save("music")
        retry.grant(.apple)
        retry.family.needsSharingChoice = true
        precondition(retry.setupStoreContinuationKey == nil)
        retry.family.needsSharingChoice = false
        retry.checkPurchase { retry.scenePhase = .background }
        precondition(retry.sheet == .setupStore && retry.setupStoreContinuationKey == nil)
        retry.scenePhase = .active
        retry.checkPurchase()
        precondition(retry.sheet == nil)
        retry.routeAfterSheet()
        retry.play()
        precondition(retry.opened == [.tiles])
        let clinician = Routing()
        clinician.grant(.apple)
        try await clinician.save("sports", clinician:true)
        precondition(clinician.sheet == nil && clinician.experience == nil)
        let report = Routing()
        report.reportAsk = true; report.reportAskDue = true
        report.experienceDismissed()
        precondition(report.sheet == .weeklyReport && !report.reportAsk, "The weekly report is offered once, after a finished game")
        report.sheet = nil
        report.experienceDismissed()
        precondition(report.sheet == nil)
        print("PASS first-session choices, Premium, existing plan, restrictions, trial reminder order, dismissal, retry and profile guards")
    }
}
'''
with tempfile.TemporaryDirectory(prefix='sona-first-game-') as tmp:
    folder = Path(tmp)
    script = folder / 'Routing.swift'
    script.write_text(code)
    catalog = json.loads((access / 'Resources/FamilyAccessCatalog.json').read_text())
    catalog['freeMode'] = False
    (folder / 'FamilyAccessCatalog.json').write_text(json.dumps(catalog))
    subprocess.run(['swiftc','-module-cache-path',folder/'modules',src/'NativeSetupFlow.swift',policy,script,'-o',folder/'check'],check=True)
    subprocess.run([folder/'check'],check=True)
