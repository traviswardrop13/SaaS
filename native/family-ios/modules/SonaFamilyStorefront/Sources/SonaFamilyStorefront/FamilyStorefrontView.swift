import SonaFamilyAccess

#if os(iOS)
import SwiftUI
import UIKit

/// Copy carried from the family's answers in memory, for the first setup offer.
public struct FamilyStorefrontSetupCopy {
    public let headline: String
    public let subtitle: String

    let gameCover: String?
    let covers: [Image]

    public init(headline: String, subtitle: String, covers: [Image] = [], gameCover: String? = nil) {
        self.headline = headline
        self.subtitle = subtitle
        self.covers = covers
        self.gameCover = gameCover
    }
}

/// The plan can open from a locked item, family setup, or Grown-ups Settings.
/// Apple confirms purchases, and the preview bundle cannot transact.
public struct FamilyStorefrontView: View {
    @ObservedObject private var store: FamilyStorefrontStore
    @ObservedObject private var websiteRestore: FamilyEmailRestoreStore
    private let reminder: @MainActor (FamilyStoreOffer) -> FamilyTrialReminderPromise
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
                artwork: [String] = ["game-slice", "game-tiles"], mascot: String = "echo-cheer",
                setupCopy: FamilyStorefrontSetupCopy? = nil,
                reminder: @escaping @MainActor (FamilyStoreOffer) -> FamilyTrialReminderPromise = { _ in .none }) {
        self.store = store
        self.reminder = reminder
        self.headline = headline
        self.artwork = artwork
        self.mascot = mascot
        self.setupCopy = setupCopy
        self.websiteRestore = websiteRestore ?? FamilyEmailRestoreStore(repository: nil, origin: .app)
    }

    @State private var statusMessage: String?
    @State private var chooseRestore = false
    @State private var showWebsiteRestore = false

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                if isFamilyOffer {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(accent).accessibilityHidden(true)
                }
                Text(store.accessHeadline == nil ? "Sona Premium" : "Your plan")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(ink)
                Spacer()
                closeButton
            }
            .padding(.leading, 22).padding(.trailing, 14)
            .frame(maxWidth: 580)
            if isFamilyOffer, let offer = store.selectedOffer {
                familyOffer(offer)
            } else {
                offerPage
            }
        }
        .background {
            if isFamilyOffer {
                LinearGradient(stops: [.init(color: wash, location: 0),
                                       .init(color: paper, location: 0.45)],
                               startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            } else {
                paper.ignoresSafeArea()
            }
        }
        .navigationBarHidden(true)
        .interactiveDismissDisabled(isFamilyOffer)
        .tint(isFamilyOffer ? accent : teal)
        .task { await store.open() }
        .onChange(of: scenePhase) { phase in
            if phase == .active && store.awaitingApproval { Task { await store.load() } }
        }
        .accessibilityIdentifier("family-storefront")
    }

    // Yearly and the plan under it stay on one screen. The illustration takes
    // the remaining height, so a different price never moves the controls.
    private var isFamilyOffer: Bool {
        store.phase == .ready && store.accessHeadline == nil && !store.needsSaveRetry && store.offers.leadWithYearly
    }

    private func familyOffer(_ selected: FamilyStoreOffer) -> some View {
        GeometryReader { area in
            let small = area.size.height < 635 || area.size.width < 360
            let tight = area.size.height < 520
            let gap: CGFloat = tight ? 7 : (small ? 11 : 16)
            VStack(spacing: 0) {
                // All controls keep their intrinsic height. The artwork alone
                // yields space on smaller phones and with larger text.
                GeometryReader { space in
                    familyArtwork
                        .frame(width: 360, height: 188)
                        .scaleEffect(max(0, min(1.15, space.size.width / 360, space.size.height / 188)))
                        .position(x: space.size.width / 2, y: space.size.height / 2)
                }
                .frame(maxHeight: 244)
                .clipped()
                VStack(spacing: 0) {
                    Text("Unlock every game")
                        .font(.system(size: small ? 28 : 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.78)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("family-store-headline")
                    benefits
                        .padding(.top, gap).padding(.bottom, tight ? 5 : gap)
                    if let setupCopy {
                        VStack(spacing: 3) {
                            Text(setupCopy.headline)
                                .font(.system(size: small ? 16 : 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(accent).multilineTextAlignment(.center)
                                .lineLimit(2).minimumScaleFactor(0.8)
                            Text(setupCopy.subtitle)
                                .font(.system(size: small ? 14 : 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(ink)
                                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.88)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 6).padding(.vertical, tight ? 5 : (small ? 8 : 11))
                        .background(selection, in: RoundedRectangle(cornerRadius: 16))
                        .padding(.bottom, gap)
                        .accessibilityElement(children: .combine)
                        .privacySensitive().accessibilityIdentifier("family-store-setup-summary")
                    }
                    VStack(spacing: small ? 10 : 14) {
                        planRows(compact: small, family: true)
                    }
                    VStack(spacing: 3) {
                        Text(selected.shortTerms ?? "No commitment · Cancel anytime")
                            .foregroundStyle(selected.sureTrial == nil ? muted : ink)
                            .accessibilityIdentifier("family-store-cancellation")
                        // Monthly always keeps this line's room, so choosing a
                        // plan or a late answer from Apple moves nothing under
                        // a finger.
                        if store.offers.contains(where: { $0.kind == .monthly }) {
                            let promise = reminder(selected).text
                            let second = promise ?? selected.termsNote
                            Text(second ?? " ").foregroundStyle(muted)
                                .accessibilityHidden(second == nil)
                                .accessibilityIdentifier(promise == nil ? "family-store-terms-note" : "family-store-reminder")
                        }
                    }
                    .font(.system(size: small ? 14 : 15, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.top, gap)
                    purchaseButton(selected, compact: small)
                        .padding(.top, small ? 8 : 12)
                    footerLinks
                        .padding(.top, tight ? 6 : (small ? 8 : 15))
                }
                .padding(.horizontal, small ? 16 : 22)
                .padding(.bottom, small ? 2 : 6)
                .fixedSize(horizontal: false, vertical: true)
            }
            .dynamicTypeSize(...(small ? DynamicTypeSize.large : .xxLarge))
            .frame(maxWidth: 510, maxHeight: .infinity, alignment: .center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityIdentifier("family-store-plans")
        .onChange(of: store.notice) { notice in
            if let notice, notice != .cancelled, isFamilyOffer { statusMessage = notice.text }
        }
        .alert("Sona Premium", isPresented: Binding(get: { statusMessage != nil },
                                                   set: { if !$0 { statusMessage = nil } })) {
            Button("OK", role: .cancel) { statusMessage = nil }
        } message: { Text(statusMessage ?? "") }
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
                    if store.phase == .ready, store.accessHeadline == nil {
                        benefits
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
                        }.buttonStyle(EchoAction.Style()).disabled(store.busy)
                            .accessibilityIdentifier("family-store-save")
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
                .background(Circle().fill(.white.opacity(0.84)).padding(5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Not now")
        .accessibilityIdentifier("family-store-close")
    }

    private var familyArtwork: some View {
        let covers = setupCopy?.covers ?? []
        // Avoid duplicating the selected game when only one cover was supplied.
        let fallback = artwork.first(where: { $0 != setupCopy?.gameCover })
        return ZStack {
            HStack(spacing: 22) {
                ForEach(0..<2, id: \.self) { index in
                    let art = covers.indices.contains(index) ? covers[index] :
                        (covers.isEmpty ? (artwork.indices.contains(index) ? Image(artwork[index]) : nil) : fallback.map { Image($0) })
                    if let art {
                        art.resizable().scaledToFill()
                            .frame(width: 137, height: 99)
                            .clipShape(RoundedRectangle(cornerRadius: 17))
                            .padding(4)
                            .background(.white, in: RoundedRectangle(cornerRadius: 21))
                            .shadow(color: ink.opacity(0.16), radius: 7, y: 5)
                            .rotationEffect(.degrees(index == 0 ? -10 : 10))
                    }
                }
            }.offset(y: -7)
            Image(mascot).resizable().scaledToFit()
                .frame(width: 155, height: 155)
                .offset(y: 15)
        }.accessibilityHidden(true)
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
        VStack(alignment: .leading, spacing: isFamilyOffer ? 10 : 6) {
            benefit("Every game and every book")
            benefit("Practice your child’s speech sounds")
            benefit("No ads, ever")
        }
        .accessibilityElement(children: .combine)
    }

    private func benefit(_ text: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 19, weight: .bold))
                .foregroundStyle(isFamilyOffer ? accent : teal).accessibilityHidden(true)
            Text(text).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(ink)
                .lineLimit(1).minimumScaleFactor(0.76)
        }
    }

    private var footerLinks: some View {
        Group {
            if !isFamilyOffer && typeSize.isAccessibilitySize {
                VStack(spacing: 2) { accountLinks }
            } else {
                HStack(spacing: 19) { accountLinks }
            }
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
        .tint(isFamilyOffer ? muted : teal)
        .confirmationDialog("Restore Purchases", isPresented: $chooseRestore) {
            Button("App Store") { Task { await store.restore() } }
            Button("Paid on speaksona.com") { showWebsiteRestore = true }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showWebsiteRestore) {
            NavigationView {
                ScrollView {
                    FamilyEmailRestoreView(store: websiteRestore, expanded: true).padding()
                }
                .navigationTitle("Website purchase")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { showWebsiteRestore = false } }
            }
            .navigationViewStyle(.stack)
        }
    }

    @ViewBuilder private var accountLinks: some View {
        if store.phase != .preview {
            Button {
                if isFamilyOffer && websiteRestore.isAvailable { chooseRestore = true }
                else { Task { await store.restore() } }
            } label: {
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
            VStack(spacing: 12) {
                planRows(compact: false, family: store.offers.leadWithYearly)
                if let offer = store.selectedOffer {
                    if let trial = timelineDays(offer) { timeline(offer, days: trial) }
                    Text(offer.purchaseDisclosure)
                        .font(.subheadline).foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("family-store-billing-terms")
                    purchaseButton(offer, compact: false)
                    // The timeline's middle step already says "Reminder"; say it once.
                    if let promise = reminder(offer).text, timelineDays(offer) == nil {
                        Text(promise).font(.footnote).foregroundStyle(ink)
                            .multilineTextAlignment(.center).accessibilityIdentifier("family-store-reminder")
                    }
                }
            }
        }
    }

    private func planRows(compact: Bool, family: Bool) -> some View {
        ForEach(store.offers, id: \.productID) { offer in
            let picked = store.selectedProductID == offer.productID
            let best = family && offer.kind == .annual
            Button {
                guard !picked else { return }
                UISelectionFeedbackGenerator().selectionChanged()
                store.selectedProductID = offer.productID
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: picked ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(picked ? (family ? accent : teal) : muted.opacity(0.6))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title(offer)).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(ink).lineLimit(1)
                        if !family && typeSize >= .xLarge { Text(amount(offer)).font(.headline).fixedSize(horizontal: false, vertical: true) }
                        if family, offer.kind == .monthly {
                            // One line in every state, so the row never changes height.
                            let free = offer.sureTrial != nil
                            Text(free ? rowLine(offer) : "Cancel anytime")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(free ? accent : muted).lineLimit(1).minimumScaleFactor(0.85)
                        }
                        if !family {
                            Text(rowLine(offer)).font(.subheadline).foregroundStyle(muted)
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 4)
                    if family || typeSize < .xLarge {
                        if family {
                            (Text(offer.localizedPrice).font(.system(size: 19, weight: .heavy, design: .rounded))
                             + Text(offer.priceSuffix)
                                .font(.system(size: 15, weight: .semibold, design: .rounded)))
                                .foregroundStyle(ink).multilineTextAlignment(.trailing)
                                .lineLimit(2).minimumScaleFactor(0.78)
                        } else {
                            Text(amount(offer)).font(.system(.headline, design: .rounded)).foregroundStyle(ink)
                                .multilineTextAlignment(.trailing).lineLimit(2).minimumScaleFactor(0.8)
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, compact ? 9 : 12)
                .frame(maxWidth: .infinity, minHeight: compact ? 52 : 66, alignment: .leading)
                .background(picked ? (family ? selection : (setupCopy != nil ? setupPeach : .white)) : .white,
                            in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .stroke(picked ? (family ? accent : teal) : (family ? outline : line), lineWidth: picked ? 2.5 : 1.5))
                .overlay(alignment: .topLeading) {
                    if best {
                        bestOffer.padding(.leading, 46).offset(y: -11)
                    }
                }
                .padding(.top, best ? 10 : 0)
                .scaleEffect(family || picked || reduceMotion || setupCopy != nil ? 1 : 0.985)
                .animation(reduceMotion || setupCopy != nil ? nil : .easeOut(duration: 0.12), value: picked)
            }.buttonStyle(.plain).disabled(store.busy)
                .accessibilityAddTraits(picked ? .isSelected : [])
                .accessibilityIdentifier("family-store-product-\(offer.kind.rawValue)")
        }
    }

    private func purchaseButton(_ offer: FamilyStoreOffer, compact: Bool) -> some View {
        Button { Task { await store.purchaseSelected() } } label: {
            HStack {
                if store.operation == .purchasing { ProgressView().tint(EchoAction.ink) }
                Text("Start practicing!").font(.system(size: 21, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 48 : 58)
            .modifier(EchoAction())
        }.buttonStyle(.plain)
            .disabled(!store.canPurchase || websiteRestore.busy || websiteRestore.needsSaveRetry)
            .opacity(store.canPurchase ? 1 : 0.6)
            .padding(.top, 2)
            .accessibilityHint(offer.purchaseDisclosure)
            .accessibilityIdentifier("family-store-buy")
    }

    /// Today · two days before the end · the billing day. Only for a free trial
    /// the store is sure of, counted in days, four or more. Never a date.
    private func timeline(_ offer: FamilyStoreOffer, days: Int) -> some View {
        HStack(spacing: 8) {
            step("Today", "Free")
            step("Day \(days - FamilyTrialReminderPromise.daysBefore)", reminder(offer).step)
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

    private var bestOffer: some View {
        Text("Best Offer")
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .padding(.horizontal, 11).padding(.vertical, 4)
            .foregroundStyle(.white)
            .background(accent, in: Capsule())
            .fixedSize()
    }

    private var accent: Color { EchoAction.accent }
    private var wash: Color { EchoAction.wash }
    private var selection: Color { EchoAction.selection }
    private var outline: Color { Color(red: 0.855, green: 0.84, blue: 0.90) }

    private var paper: Color {
        if isFamilyOffer { return Color(red: 1, green: 0.99, blue: 0.98) }
        return setupCopy == nil ? Color(red: 1, green: 0.972, blue: 0.927) : Color(red: 1, green: 0.974, blue: 0.937)
    }
    private var ink: Color { Color(red: 0.153, green: 0.137, blue: 0.216) }
    private var muted: Color { Color(red: 0.40, green: 0.36, blue: 0.46) }
    private var line: Color { Color(red: 0.88, green: 0.85, blue: 0.81) }
    private var mint: Color { Color(red: 0.85, green: 0.94, blue: 0.93) }
    private var setupPeach: Color { Color(red: 1, green: 0.918, blue: 0.831) }
    private var teal: Color { EchoAction.accent }
    private func title(_ offer: FamilyStoreOffer) -> String {
        switch offer.kind {
        case .monthly: return "Monthly"
        case .annual: return "Yearly"
        case .weekly: return "Weekly"
        case .lifetime: return "Lifetime"
        }
    }
    private func amount(_ offer: FamilyStoreOffer) -> String {
        offer.localizedPrice + offer.priceSuffix
    }
    /// The free days, when they can be drawn as three steps; nil otherwise.
    private func timelineDays(_ offer: FamilyStoreOffer) -> Int? {
        guard let period = offer.sureTrial else { return nil }
        let days: Int
        switch period.unit { case .day: days = period.count; case .week: days = period.count * 7; default: return nil }
        return days >= 4 ? days : nil
    }
    private func rowLine(_ offer: FamilyStoreOffer) -> String {
        switch offer.terms {
        case .onePayment: return "One-time payment"
        case .chargedToday: return "Charged today"
        case .unconfirmed: return "Cancel anytime"
        case .freeTrial(let period, let sure):
            let n = period.unit == .week ? period.count * 7 : period.count
            let unit = period.unit == .week ? "day" : period.unit.rawValue
            return sure ? "\(n)-\(unit) free trial" : "\(n)-\(unit) free trial for new subscribers"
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

/// What the screen may say about a trial reminder before the purchase. The
/// permission question itself comes only after Apple confirms the trial.
public enum FamilyTrialReminderPromise: Equatable, Sendable {
    /// Not a confirmed trial, or notifications are off on this phone.
    case none
    /// The parent has not been asked yet, so this is a choice, not a promise.
    case optional
    case on

    static let daysBefore = 2
    var text: String? {
        switch self {
        case .none: return nil
        case .optional: return "We can remind you \(Self.daysBefore) days before it ends."
        case .on: return "We’ll remind you \(Self.daysBefore) days before it ends."
        }
    }
    var step: String {
        switch self {
        case .none: return "Still free"
        case .optional: return "Optional reminder"
        case .on: return "Reminder"
        }
    }
}

extension Array where Element == FamilyStoreOffer {
    var leadWithYearly: Bool {
        first?.kind == .annual && allSatisfy {
            $0.kind != .lifetime && ($0.terms == .chargedToday || $0.terms == .unconfirmed || $0.sureTrial != nil)
        }
    }
}

extension FamilyStoreOffer {
    /// Only a trial Apple has confirmed this buyer will be given.
    var sureTrial: FamilyStorePeriod? {
        if case .freeTrial(let period, confirmedEligible: true) = terms { return period }
        return nil
    }
    var priceSuffix: String {
        switch kind {
        case .monthly: return "/month"
        case .annual: return "/year"
        case .weekly: return "/week"
        case .lifetime: return ""
        }
    }
    /// The visible line under the plans. Yearly keeps the screen's own words.
    var shortTerms: String? {
        if let sureTrial {
            return "\(Self.duration(sureTrial)) free, then \(localizedPrice)\(priceSuffix) until you cancel."
        }
        return kind == .monthly && terms == .chargedToday ? "Charged today · Cancel anytime" : nil
    }
    /// While Apple has not answered: true for every buyer, and promises nothing.
    var termsNote: String? {
        terms == .unconfirmed ? "Apple shows your exact terms before you confirm." : nil
    }
    var purchaseDisclosure: String {
        let renewal = "Renews at \(localizedPrice) \(cadence) unless cancelled. Manage or cancel in your Apple Account settings."
        switch terms {
        case .onePayment:
            return "One payment of \(localizedPrice), billed today. No subscription."
        case .freeTrial(let period, let sure):
            let duration = Self.duration(period)
            if sure { return "\(duration) free. " + renewal }
            return "Only new subscribers get \(duration) free. Otherwise Apple charges \(localizedPrice) today. " + renewal + " Apple shows your exact terms before you confirm."
        case .unconfirmed:
            return renewal + " Apple shows your exact terms before you confirm."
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
