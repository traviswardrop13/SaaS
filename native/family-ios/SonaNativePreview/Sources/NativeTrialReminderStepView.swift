import SwiftUI

/// The one trial question. iOS is asked only by the parent's own tap, and
/// every answer leads on, so this can never hold up access or practice.
@MainActor final class NativeTrialReminderStepController: ObservableObject {
    enum Phase: Equatable { case asking, requesting, off, notScheduled, finished }
    @Published private(set) var phase: Phase
    @Published private(set) var settling = true
    let trial: NativeConfirmedTrial
    private let isCurrent: () -> Bool
    private let enable: (NativeConfirmedTrial) async -> NativeTrialReminderOutcome
    private let wait: (Double) async -> Void
    private let onDone: () -> Void
    private var settle: Task<Void, Never>?

    init(step: NativeTrialReminderStep, isCurrent: @escaping () -> Bool,
         enable: @escaping (NativeConfirmedTrial) async -> NativeTrialReminderOutcome,
         wait: @escaping (Double) async -> Void = { ms in try? await Task.sleep(nanoseconds: UInt64(max(0, ms) * 1_000_000)) },
         onDone: @escaping () -> Void) {
        trial = step.trial
        switch step.outcome {
        case nil: phase = .asking
        case .notificationsOff: phase = .off
        case .scheduled, .notScheduled: phase = .notScheduled
        }
        self.isCurrent = isCurrent; self.enable = enable
        self.wait = wait; self.onDone = onDone
    }
    deinit { settle?.cancel() }

    func begin() { applySettle() }
    func turnOn() {
        guard isCurrent(), !settling, phase == .asking else { return }
        phase = .requesting
        Task {
            let outcome = await enable(trial)
            guard isCurrent(), phase == .requesting else { return }
            switch outcome {
            case .scheduled: finish()
            case .notificationsOff: phase = .off; applySettle()
            case .notScheduled: phase = .notScheduled; applySettle()
            }
        }
    }
    func notNow() {
        guard isCurrent(), !settling, phase == .asking else { return }
        phase = .off; applySettle()
    }
    func goOn() {
        guard isCurrent(), !settling, phase == .off || phase == .notScheduled else { return }
        finish()
    }
    private func finish() { phase = .finished; onDone() }
    private func applySettle() {
        settling = true; settle?.cancel()
        let wait = self.wait
        settle = Task { [weak self] in
            await wait(450)
            guard !Task.isCancelled else { return }
            self?.settling = false
        }
    }
}

@MainActor struct NativeTrialReminderStepView: View {
    @StateObject private var controller: NativeTrialReminderStepController

    init(step: NativeTrialReminderStep, isCurrent: @escaping () -> Bool = { true },
         enable: @escaping (NativeConfirmedTrial) async -> NativeTrialReminderOutcome, onDone: @escaping () -> Void) {
        _controller = StateObject(wrappedValue: .init(step: step, isCurrent: isCurrent, enable: enable, onDone: onDone))
    }

    private var asking: Bool { [.asking, .requesting].contains(controller.phase) }
    private var ends: String { controller.trial.endsAt.formatted(.dateTime.month(.wide).day()) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(asking ? "Turn on a reminder for your trial?" : "Your trial has started")
                        .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("trial-reminder-title")
                    if asking {
                        Text("Your monthly trial ends on \(ends). If you allow notifications, we’ll remind you 2 days before. It then renews at \(controller.trial.renewalPrice) unless you cancel.")
                            .accessibilityIdentifier("trial-reminder-terms")
                        notification
                    } else {
                        Text(controller.phase == .notScheduled
                             ? "The reminder couldn’t be set, so Sona won’t send one."
                             : "Notifications are off, so Sona won’t send a reminder.")
                            .font(.system(.headline, design: .rounded))
                            .accessibilityIdentifier("trial-reminder-status")
                        Text("Your monthly trial ends on \(ends). It then renews at \(controller.trial.renewalPrice) unless you cancel. Manage or cancel in your Apple Account settings.")
                            .accessibilityIdentifier("trial-reminder-terms")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 500, alignment: .leading).frame(maxWidth: .infinity)
                .padding(24)
            }
            VStack(spacing: 12) {
                if asking {
                    Button { controller.turnOn() } label: {
                        HStack(spacing: 8) {
                            if controller.phase == .requesting { ProgressView().tint(EchoAction.ink) }
                            Text("Turn on reminder")
                        }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(EchoAction.Style()).accessibilityIdentifier("setup-reminders-yes")
                    Button { controller.notNow() } label: {
                        Text("Not now").font(.system(.headline, design: .rounded).weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(EchoAction.accent, lineWidth: 1.5))
                            .foregroundStyle(EchoAction.accent)
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("setup-reminders-no")
                } else {
                    Button { controller.goOn() } label: { Text("Continue").frame(maxWidth: .infinity) }
                        .buttonStyle(EchoAction.Style()).accessibilityIdentifier("trial-reminder-continue")
                }
            }
            .disabled(controller.phase == .requesting || controller.phase == .finished)
            .frame(maxWidth: 500).padding(24)
        }
        .background(SonaPalette.paper.ignoresSafeArea()).foregroundStyle(SonaPalette.ink)
        .allowsHitTesting(!controller.settling)
        .onAppear { controller.begin() }
    }

    /// The real notification, word for word.
    private var notification: some View {
        HStack(alignment: .top, spacing: 10) {
            NativeSetupArtworkImage(path: "/icon-192.png").frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(NativeTrialReminderPolicy.trialTitle).font(.subheadline.weight(.bold))
                Text(NativeTrialReminderPolicy.trialBody).font(.subheadline)
            }
            Spacer(minLength: 0)
        }
        .padding(13).background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// For a trial started from a locked game or Settings, where a child may have
/// the phone. Closing the check is the same as Not now.
struct NativeTrialReminderGate: View {
    let step: NativeTrialReminderStep
    let enable: (NativeConfirmedTrial) async -> NativeTrialReminderOutcome
    let onDone: () -> Void
    @State private var unlocked = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        SonaNavigation {
            Group {
                if unlocked {
                    NativeTrialReminderStepView(step: step, enable: enable, onDone: onDone)
                } else {
                    GrownUpsCodeCheck { unlocked = true }
                }
            }
            .background(SonaPalette.paper.ignoresSafeArea())
            .navigationTitle("Grown-ups").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if !unlocked {
                        Button("Not now", action: onDone).accessibilityIdentifier("trial-reminder-close")
                    }
                }
            }
            .onChange(of: phase) { if $0 == .background { unlocked = false } }
        }
    }
}
