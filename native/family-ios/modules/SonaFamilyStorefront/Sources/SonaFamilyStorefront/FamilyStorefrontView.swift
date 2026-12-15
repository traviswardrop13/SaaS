import SonaFamilyAccess

#if os(iOS)
import SwiftUI
import UIKit

/// Copy carried from the family's answers in memory, for the first setup offer.
public struct FamilyStorefrontSetupCopy {
    public let headline: String
    public let subtitle: String

    let covers: [Image]

    public init(headline: String, subtitle: String, covers: [Image] = []) {
        self.headline = headline
        self.subtitle = subtitle
        self.covers = covers
    }
}

/// The plan can open from a locked item, family setup, or Grown-ups Settings.
/// Apple confirms purchases, and the preview bundle cannot transact.
public struct FamilyStorefrontView: View {
    @ObservedObject private var store: FamilyStorefrontStore
    @ObservedObject private var websiteRestore: FamilyEmailRestoreStore
    private let reminderOn: @MainActor (FamilyStoreOffer) -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    private let headline: String
    private let artwork: [String]
    private let mascot: String
    private let setupCopy: FamilyStorefrontSetupCopy?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `headline` names the child or the game that was tapped ("Unlock every
    /// game for Milo"). `artwork` and `mascot` are picture names in the app's
    /// own asset catalog; a missing picture simply draws nothing.
    public init(store: FamilyStorefrontStore, websiteRestore: FamilyEmailRestoreStore? = nil,
                headline: String = "Unlock every game",
                artwork: [String] = ["game-slice", "game-hoops"], mascot: String = "echo-cheer",
                setupCopy: FamilyStorefrontSetupCopy? = nil,
                reminderOn: @escaping @MainActor (FamilyStoreOffer) -> Bool = { _ in false }) {
        self.store = store
        self.reminderOn = reminderOn
        self.headline = headline
        self.artwork = artwork
        self.mascot = mascot
        self.setupCopy = setupCopy
        self.websiteRestore = websiteRestore ?? FamilyEmailRestoreStore(repository: nil, origin: .app)
    }

    // All purchase information shares one scroll surface. The close control
    // stays above it for both the modal and the Grown-ups navigation path.
    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(store.accessHeadline == nil ? "Sona Premium" : "Your plan")
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(ink)
                Spacer()
                closeButton
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: 580)
            offerPage
        }
        .background(paper.ignoresSafeArea())
        .navigationBarHidden(true)
        .tint(teal)
        .task { await store.load() }
        .onChange(of: scenePhase) { phase in
            if phase == .active && store.awaitingApproval { Task { await store.load() } }
        }
        .accessibilityIdentifier("family-storefront")
    }

    private var offerPage: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 16) {
                    Text(store.accessHeadline ?? setupCopy?.headline ?? headline)
                        .font(.system(.title, design: .rounded).weight(.heavy))
                        .foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("family-store-headline")
                        .privacySensitive()
                    if store.phase == .ready, store.accessHeadline == nil, let setupCopy {
                        Text(setupCopy.subtitle).font(.system(.body, design: .rounded))
                            .foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
                            .privacySensitive().accessibilityIdentifier("family-store-setup-summary")
                    }
                    content
                    // The active-plan copy in public/subscribe.html#planCancel gives
                    // both shops conditionally; a legacy grant never guesses its shop.
                    if !store.access.grants.isDisjoint(with: [.apple, .stripe, .legacySubscription]) {
                        Text(.init("To cancel a plan bought on speaksona.com, email [hello@speaksona.com](mailto:hello@speaksona.com?subject=Cancel%20my%20Sona%20plan) and we’ll cancel it for you. A subscription bought on iPhone or iPad: open the phone’s Settings, tap your name, then Subscriptions. A one payment has nothing to cancel."))
                            .font(.footnote).foregroundStyle(muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("family-store-manage-plan")
                    }
                    if let notice = store.notice {
                        Text(notice.text).font(.body).foregroundStyle(ink)
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .background(.white, in: RoundedRectangle(cornerRadius: 16))
                            .accessibilityIdentifier("family-store-status")
                    }
                    if store.needsSaveRetry {
                        Button { Task { await store.retrySave() } } label: {
                            Text("Try saving again").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                        }.buttonStyle(.borderedProminent).disabled(store.busy)
                            .accessibilityIdentifier("family-store-save")
                    }
                    if store.phase == .ready, store.accessHeadline == nil {
                        Divider()
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Included with Premium")
                                .font(.system(.headline, design: .rounded))
                                .accessibilityAddTraits(.isHeader)
                            benefits
                        }
                    }
                    if websiteRestore.isAvailable, !store.freeMode, !store.access.premium {
                        FamilyEmailRestoreView(store: websiteRestore)
                            .disabled(store.busy || store.needsSaveRetry)
                    }
                    footerLinks
                }
                .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 24)
            }
            .frame(maxWidth: 580).frame(maxWidth: .infinity)
        }
    }

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(muted)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.78), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Not now")
        .accessibilityIdentifier("family-store-close")
    }

    private var hero: some View {
        Group {
            if let setupCopy {
                HStack(spacing: 8) {
                    ForEach(Array(setupCopy.covers.enumerated()), id: \.offset) { _, cover in
                        cover.resizable().scaledToFill()
                            .frame(width: 98, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    Image(mascot).resizable().scaledToFit()
                        .frame(width: 62, height: 76)
                }
                .frame(height: 98).frame(maxWidth: .infinity)
            } else {
                ZStack {
                    LinearGradient(colors: [mint, paper], startPoint: .top, endPoint: .bottom)
                    HStack(spacing: -34) {
                        ForEach(Array(artwork.prefix(2).enumerated()), id: \.offset) { index, name in
                            Image(name).resizable().scaledToFill()
                                .frame(width: 168, height: 112).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 18))
                                .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                                .rotationEffect(.degrees(index == 0 ? -6 : 6))
                        }
                    }
                    .padding(.top, 8)
                    Image(mascot).resizable().scaledToFit()
                        .frame(width: 132, height: 132)
                        .offset(y: 26)
                }
                .frame(height: 154).frame(maxWidth: .infinity).clipped()
            }
        }
        .accessibilityHidden(true)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 8) {
            if setupCopy != nil {
                benefit("Play every game in the arcade.")
                benefit("Read every sound book together.")
                benefit("Open the daily story adventure.")
            } else {
                benefit("Every game and every book")
                benefit("Real speech practice in every game")
                benefit("No ads, ever")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func benefit(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(teal).accessibilityHidden(true)
            Text(text).font(.system(.body, design: .rounded).weight(.semibold)).foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footerLinks: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 2) { accountLinks }
            } else {
                HStack(spacing: 18) { accountLinks }
            }
        }
        .font(.footnote.weight(.semibold)).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var accountLinks: some View {
        if store.phase != .preview {
            Button { Task { await store.restore() } } label: {
                HStack(spacing: 6) {
                    if store.operation == .restoring { ProgressView() }
                    Text("Restore Purchases")
                }.frame(minHeight: 44)
            }.disabled(!store.canRestore).accessibilityIdentifier("family-store-restore")
        }
        Link("Terms", destination: URL(string: "https://app.speaksona.com/terms.html")!).frame(minHeight: 44)
        Link("Privacy", destination: URL(string: "https://app.speaksona.com/privacy.html")!).frame(minHeight: 44)
    }

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .preview:
            VStack(alignment: .leading, spacing: 10) {
                Text("Preview only").font(.headline)
                Text("Purchases are turned off in this separate preview app.").font(.body).foregroundStyle(.secondary)
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                .accessibilityIdentifier("family-store-preview")
        case .idle, .loading:
            HStack(spacing: 12) { ProgressView(); Text("Checking the App Store…") }
                .frame(maxWidth: .infinity, minHeight: 90)
                .accessibilityIdentifier("family-store-loading")
        case .alreadyOpen:
            VStack(alignment: .leading, spacing: 12) {
                Label(store.freeMode ? "Every game and book is open." : "You don’t need to buy again.", systemImage: "checkmark.circle.fill")
                    .font(.headline)
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                .accessibilityIdentifier("family-store-owned")
        case .unavailable:
            VStack(alignment: .leading, spacing: 16) {
                Text(store.needsSaveRetry ? "One more step" : "We couldn’t reach the App Store.").font(.headline)
                if !store.needsSaveRetry {
                    Button("Try again") { Task { await store.load() } }
                        .font(.headline).frame(minHeight: 44).disabled(store.busy)
                        .accessibilityIdentifier("family-store-retry")
                }
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 20))
        case .ready:
            let annualAndWeekly = store.offers.map(\.kind) == [.annual, .weekly]
            VStack(spacing: 12) {
                ForEach(store.offers, id: \.productID) { offer in
                    let picked = store.selectedProductID == offer.productID
                    let recommended = annualAndWeekly && offer.kind == .annual
                    Button {
                        guard !picked else { return }
                        UISelectionFeedbackGenerator().selectionChanged()
                        store.selectedProductID = offer.productID
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(systemName: picked ? "largecircle.fill.circle" : "circle")
                                .font(.title3).foregroundStyle(picked ? teal : muted)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(title(offer)).font(.system(.headline, design: .rounded)).foregroundStyle(ink)
                                if recommended && typeSize.isAccessibilitySize { recommendation }
                                if typeSize >= .xLarge { Text(amount(offer)).font(.headline).fixedSize(horizontal: false, vertical: true) }
                                // The disclosure under the selected plan states the exact charge once.
                                if !annualAndWeekly {
                                    Text(rowLine(offer)).font(.subheadline).foregroundStyle(muted)
                                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 4)
                            if typeSize < .xLarge {
                                Text(amount(offer)).font(.system(.headline, design: .rounded)).foregroundStyle(ink)
                                    .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(16).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                        .background(picked && setupCopy != nil ? setupPeach : .white,
                                    in: RoundedRectangle(cornerRadius: setupCopy == nil ? 20 : 29))
                        .overlay(RoundedRectangle(cornerRadius: setupCopy == nil ? 20 : 29)
                            .stroke(picked ? teal : line, lineWidth: picked ? 2.5 : 1))
                        .overlay(alignment: .topLeading) {
                            if recommended && !typeSize.isAccessibilitySize {
                                recommendation.padding(.leading, 24).offset(y: -10)
                            }
                        }
                        .padding(.top, recommended && !typeSize.isAccessibilitySize ? 9 : 0)
                        .scaleEffect(picked || reduceMotion || setupCopy != nil ? 1 : 0.985)
                        .animation(reduceMotion || setupCopy != nil ? nil : .easeOut(duration: 0.12), value: picked)
                    }.buttonStyle(.plain).disabled(store.busy)
                        .accessibilityAddTraits(picked ? .isSelected : [])
                        .accessibilityIdentifier("family-store-product-\(offer.kind.rawValue)")
                }
                if let offer = store.selectedOffer {
                    if let trial = sureTrial(offer) { timeline(offer, days: trial) }
                    Text(offer.purchaseDisclosure)
                        .font(.subheadline).foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("family-store-billing-terms")
                    Button { Task { await store.purchaseSelected() } } label: {
                        HStack {
                            if store.operation == .purchasing { ProgressView().tint(.white) }
                            Text(buttonTitle(offer)).font(.system(.title3, design: .rounded).weight(.heavy))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58).foregroundStyle(.white)
                        .background(RoundedRectangle(cornerRadius: 18).fill(teal)
                            .shadow(color: tealDeep, radius: 0, y: 4))
                    }.buttonStyle(.plain)
                        .disabled(!store.canPurchase || websiteRestore.busy || websiteRestore.needsSaveRetry)
                        .opacity(store.canPurchase ? 1 : 0.6)
                        .padding(.top, 2)
                        .accessibilityHint(offer.purchaseDisclosure)
                        .accessibilityIdentifier("family-store-buy")
                    // The timeline's middle step already says "Reminder"; say it once.
                    if reminderOn(offer), sureTrial(offer) == nil {
                        Text("We'll remind you the day before it ends.").font(.footnote).foregroundStyle(ink)
                            .multilineTextAlignment(.center).accessibilityIdentifier("family-store-reminder")
                    }
                }
            }
        }
    }

    /// Today · the day before · the billing day. Only for a free trial the
    /// store is sure of, counted in days, three or more. Never a date.
    private func timeline(_ offer: FamilyStoreOffer, days: Int) -> some View {
        HStack(spacing: 8) {
            step("Today", "Free")
            step("Day \(days - 1)", reminderOn(offer) ? "Reminder" : "Still free")
            step("After \(days) days", amount(offer))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("family-store-timeline")
    }

    private func step(_ top: String, _ bottom: String) -> some View {
        VStack(spacing: 2) {
            Text(top).font(.system(.footnote, design: .rounded).weight(.heavy)).foregroundStyle(ink)
            Text(bottom).font(.caption).foregroundStyle(muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 9)
        .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 12))
    }

    private var recommendation: some View {
        Text("Recommended")
            .font(.system(.caption, design: .rounded).weight(.heavy))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .foregroundStyle(ink)
            .background(butter, in: RoundedRectangle(cornerRadius: 12))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var paper: Color {
        setupCopy == nil ? Color(red: 1, green: 0.972, blue: 0.927) : Color(red: 1, green: 0.974, blue: 0.937)
    }
    private var ink: Color { Color(red: 0.153, green: 0.137, blue: 0.216) }
    private var muted: Color { Color(red: 0.40, green: 0.36, blue: 0.46) }
    private var line: Color { Color(red: 0.88, green: 0.85, blue: 0.81) }
    private var mint: Color { Color(red: 0.85, green: 0.94, blue: 0.93) }
    private var butter: Color { Color(red: 1, green: 0.84, blue: 0.36) }
    private var setupPeach: Color { Color(red: 1, green: 0.918, blue: 0.831) }
    private var tealDeep: Color {
        setupCopy == nil ? Color(red: 0.04, green: 0.39, blue: 0.41) : Color(red: 0.55, green: 0.18, blue: 0.03)
    }
    private var teal: Color {
        setupCopy == nil ? Color(red: 0.067, green: 0.498, blue: 0.518) : Color(red: 0.741, green: 0.271, blue: 0.047)
    }
    private func title(_ offer: FamilyStoreOffer) -> String {
        switch offer.kind {
        case .monthly: return "Monthly"
        case .annual: return "Yearly"
        case .weekly: return "Weekly"
        case .lifetime: return "Lifetime"
        }
    }
    private func amount(_ offer: FamilyStoreOffer) -> String {
        switch offer.kind {
        case .monthly: return "\(offer.localizedPrice)/mo"
        case .annual: return "\(offer.localizedPrice)/year"
        case .weekly: return "\(offer.localizedPrice)/week"
        case .lifetime: return offer.localizedPrice
        }
    }
    private func dayCount(_ period: FamilyStorePeriod) -> Int? {
        switch period.unit { case .day: return period.count; case .week: return period.count * 7; default: return nil }
    }
    /// The free days of a trial the store is sure of, when they can be drawn
    /// as three steps (three days or more); nil for anything else.
    private func sureTrial(_ offer: FamilyStoreOffer) -> Int? {
        if case .freeTrial(let period, let sure) = offer.terms, sure, let n = dayCount(period), n >= 3 { return n }
        return nil
    }
    private func rowLine(_ offer: FamilyStoreOffer) -> String {
        switch offer.terms {
        case .onePayment: return "One-time payment"
        case .chargedToday: return "Charged today"
        case .freeTrial(let period, let sure):
            let n = period.unit == .week ? period.count * 7 : period.count
            let unit = period.unit == .week ? "day" : period.unit.rawValue
            return sure ? "\(n)-\(unit) free trial" : "\(n)-\(unit) free trial for new subscribers"
        }
    }
    private func buttonTitle(_ offer: FamilyStoreOffer) -> String {
        switch offer.terms {
        case .onePayment: return "Buy lifetime access — \(offer.localizedPrice)"
        case .freeTrial(let period, let sure) where sure: return "Try free for \(FamilyStoreOffer.duration(period))"
        default: return "Subscribe — \(offer.localizedPrice) \(offer.cadence)"
        }
    }
}
#endif

extension FamilyStorefrontStore {
    var accessHeadline: String? {
        if freeMode { return "Sona is free right now" }
        return access.premium ? "Your family already has access" : nil
    }
}

extension FamilyStoreOffer {
    var purchaseDisclosure: String {
        let renewal = "Renews at \(localizedPrice) \(cadence) unless cancelled. Manage or cancel in your Apple Account settings."
        switch terms {
        case .onePayment:
            return "One payment of \(localizedPrice), billed today. No subscription."
        case .freeTrial(let period, let sure):
            let duration = Self.duration(period)
            if sure { return "\(duration) free. " + renewal }
            return "Only new subscribers get \(duration) free. Otherwise Apple charges \(localizedPrice) today. " + renewal + " Apple shows your exact terms before you confirm."
        case .chargedToday:
            return "Apple charges \(localizedPrice) today. " + renewal
        }
    }
    fileprivate static func duration(_ period: FamilyStorePeriod) -> String {
        let n = period.unit == .week ? period.count * 7 : period.count
        let unit = period.unit == .week ? "day" : period.unit.rawValue
        return "\(n) \(unit)\(n == 1 ? "" : "s")"
    }

    var cadence: String {
        switch kind {
        case .annual: return "a year"
        case .weekly: return "a week"
        case .monthly: return "a month"
        case .lifetime: return "once"
        }
    }
}
