import SonaFamilyAccess

#if os(iOS)
import SwiftUI
import UIKit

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
    private let displayFont: String
    private let celebrates: Bool
    private let onClose: (@MainActor () -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `headline` names the child ("Unlock Sona for Milo"). `artwork` and
    /// `mascot` are picture names in the app's own asset catalog; a missing
    /// picture simply draws nothing. `displayFont` is a font the app has
    /// registered. At the end of setup this is the next page rather than a
    /// sheet, so `onClose` leaves it and `celebrates` says well done after a sale.
    public init(store: FamilyStorefrontStore, websiteRestore: FamilyEmailRestoreStore? = nil,
                headline: String = "Unlock Sona",
                artwork: [String] = ["game-slice", "game-dino", "game-tiles", "game-glide"], mascot: String = "echo-cheer",
                displayFont: String = "", celebrates: Bool = false, onClose: (@MainActor () -> Void)? = nil,
                reminder: @escaping @MainActor (FamilyStoreOffer) -> FamilyTrialReminderPromise = { _ in .none }) {
        self.store = store
        self.reminder = reminder
        self.headline = headline
        self.artwork = artwork
        self.mascot = mascot
        self.displayFont = displayFont
        self.celebrates = celebrates
        self.onClose = onClose
        self.websiteRestore = websiteRestore ?? FamilyEmailRestoreStore(repository: nil, origin: .app)
    }

    @State private var statusMessage: String?
    @State private var chooseRestore = false
    @State private var showWebsiteRestore = false

    public var body: some View {
        Group {
            if celebrates, store.phase == .alreadyOpen {
                welcomeIn
            } else if showsFamilyOffer {
                familyOffer(store.selectedOffer)
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text(store.accessHeadline == nil ? "Sona Premium" : "Your plan")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(ink)
                        Spacer()
                        closeButton(onPurple: false)
                    }
                    .padding(.leading, 22).padding(.trailing, 14)
                    .frame(maxWidth: 580)
                    offerPage
                }
                .background(Color.white.ignoresSafeArea())
            }
        }
        .navigationBarHidden(true)
        .interactiveDismissDisabled(showsFamilyOffer)
        .tint(teal)
        .task { await store.open() }
        .onChange(of: scenePhase) { phase in
            if phase == .active && store.awaitingApproval { Task { await store.load() } }
        }
        .onChange(of: store.notice) { notice in
            if let notice, notice != .cancelled, showsFamilyOffer { statusMessage = notice.text }
        }
        .alert("Sona Premium", isPresented: Binding(get: { statusMessage != nil },
                                                   set: { if !$0 { statusMessage = nil } })) {
            Button("OK", role: .cancel) { statusMessage = nil }
        } message: { Text(statusMessage ?? "") }
        .accessibilityIdentifier("family-storefront")
    }

    private var isFamilyOffer: Bool {
        store.phase == .ready && store.accessHeadline == nil && !store.needsSaveRetry && store.offers.leadWithYearly
    }
    /// The same page while the App Store answers, so nothing jumps when it does.
    private var showsFamilyOffer: Bool {
        isFamilyOffer || (store.leadsWithYearly && store.accessHeadline == nil && !store.needsSaveRetry
                          && (store.phase == .idle || store.phase == .loading))
    }

    private func display(_ size: CGFloat) -> Font {
        displayFont.isEmpty ? .system(size: size, weight: .heavy, design: .rounded) : .custom(displayFont, fixedSize: size)
    }

    // Everything keeps one place whichever plan is picked and however late
    // Apple answers. Only the pictures give up room on a shorter phone.
    private func familyOffer(_ selected: FamilyStoreOffer?) -> some View {
        GeometryReader { area in
            let small = area.size.height < 690
            // An iPad held upright draws the same page bigger.
            let z: CGFloat = area.size.width >= 700 && area.size.height >= 960
                ? max(1, min(1.5, area.size.width / 580, area.size.height / 800)) : 1
            let pictures = max(0, min(176 * z, area.size.height - (small ? 528 : 590 * z)))
            VStack(spacing: 0) {
                familyArtwork
                    .frame(width: 390, height: 176)
                    .scaleEffect(pictures < 70 ? 0 : pictures / 176)
                    .frame(width: area.size.width, height: pictures)
                offerSheet(selected, small: small, z: z)
                    .frame(maxWidth: 560 * z)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(OfferSheetShape().fill(Color.white)
                        .shadow(color: purpleDeep.opacity(0.45), radius: 14, y: -5)
                        .ignoresSafeArea(edges: .bottom))
            }
            .overlay(alignment: .topTrailing) {
                closeButton(onPurple: true).padding(.trailing, 10)
            }
        }
        .background(purple.ignoresSafeArea())
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityIdentifier("family-store-plans")
    }

    private func offerSheet(_ selected: FamilyStoreOffer?, small: Bool, z: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(headline)
                .font(display(z * (small ? 28 : 32)))
                .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                .frame(height: z * (small ? 36 : 42))
                .accessibilityAddTraits(.isHeader)
                .privacySensitive()
                .accessibilityIdentifier("family-store-headline")
            familyBenefits(small: small, z: z)
                .padding(.top, z * (small ? 2 : 4))
            familyRows(small: small, z: z)
                .padding(.top, z * (small ? 14 : 18))
            Spacer(minLength: small ? 4 : 8)
            proof(selected, small: small, z: z)
            Button { Task { await store.purchaseSelected() } } label: {
                HStack(spacing: 10) {
                    if store.operation == .purchasing { ProgressView().tint(.white) }
                    Text(selected?.buttonTitle ?? "One moment…").font(display(z * (small ? 23 : 25)))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: z * (small ? 50 : 58))
                .background(Capsule().fill(coral).shadow(color: coralDeep, radius: 0, y: 5))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!store.canPurchase || websiteRestore.busy || websiteRestore.needsSaveRetry)
            .opacity(store.canPurchase || store.operation == .purchasing ? 1 : 0.6)
            .padding(.top, z * (small ? 8 : 12))
            .accessibilityHint(selected?.purchaseDisclosure ?? "")
            .accessibilityIdentifier("family-store-buy")
            VStack(spacing: 1) {
                Text("No commitment · Cancel anytime")
                    .font(.system(size: 15 * z, weight: .bold, design: .rounded)).foregroundStyle(ink)
                    .accessibilityIdentifier("family-store-cancellation")
                Text(selected?.billingLine ?? " ")
                    .font(.system(size: 13.5 * z, weight: .semibold, design: .rounded)).foregroundStyle(muted)
                    .accessibilityIdentifier("family-store-billing-terms")
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.top, z * (small ? 11 : 14))
            footerLinks
        }
        .padding(.horizontal, 20)
        .padding(.top, z * (small ? 10 : 16))
    }

    private func familyBenefits(small: Bool, z: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: z * (small ? 2 : 5)) {
            ForEach(FamilyStorefrontWords.benefits, id: \.self) { text in
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").font(.system(size: 14 * z, weight: .black))
                        .foregroundStyle(green).accessibilityHidden(true)
                    Text(text).font(.system(size: z * (small ? 16 : 17.5), weight: .bold, design: .rounded)).foregroundStyle(ink)
                }
                .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func familyRows(small: Bool, z: CGFloat) -> some View {
        VStack(spacing: 10) {
            if store.offers.isEmpty {
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 22).fill(rowFill).frame(height: z * (small ? 58 : 66))
                }
                .accessibilityHidden(true)
            }
            ForEach(store.offers, id: \.productID) { offer in
                familyRow(offer, picked: store.selectedProductID == offer.productID, small: small, z: z)
            }
        }
    }

    private func familyRow(_ offer: FamilyStoreOffer, picked: Bool, small: Bool, z: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button {
            guard !picked else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            store.selectedProductID = offer.productID
        } label: {
            HStack(spacing: 13) {
                ZStack {
                    Circle().fill(picked ? coral : Color.white)
                    Circle().strokeBorder(picked ? coral : outline, lineWidth: 2.5)
                    if picked { Image(systemName: "checkmark").font(.system(size: 12 * z, weight: .black)).foregroundColor(.white) }
                }
                .frame(width: 26 * z, height: 26 * z).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title(offer)).font(display(21 * z)).foregroundStyle(ink)
                    Text(offer.rowWords)
                        .font(.system(size: 14 * z, weight: .bold, design: .rounded))
                        .foregroundStyle(picked ? coralDeep : muted)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(offer.localizedPrice + offer.priceSuffix).font(display(20 * z)).foregroundStyle(ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity).frame(height: z * (small ? 58 : 66))
            .background(shape.fill(picked ? pickedFill : rowFill))
            .overlay(shape.strokeBorder(picked ? coral : outline, lineWidth: picked ? 3.5 : 2))
            .overlay(alignment: .topTrailing) {
                if offer.kind == .annual {
                    Text("Best value").font(.system(size: 13 * z, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                        .padding(.horizontal, 12).padding(.vertical, 3)
                        .background(Capsule().fill(yellow))
                        .offset(x: -18 * z, y: -12 * z)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain).disabled(store.busy)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("family-store-product-\(offer.kind.rawValue)")
    }

    /// One fixed height for both plans: the review always, and the free week's
    /// three steps above it.
    private func proof(_ selected: FamilyStoreOffer?, small: Bool, z: CGFloat) -> some View {
        // With no timeline the review has the room to itself, so it is bigger.
        let days = selected.flatMap(timelineDays), alone = days == nil
        return VStack(spacing: z * (small ? 6 : 12)) {
            Spacer(minLength: 0)
            if let selected, let days { familyTimeline(selected, days: days, z: z) }
            VStack(spacing: alone ? 6 : 1) {
                HStack(spacing: alone ? 5 : 3) {
                    ForEach(0..<5, id: \.self) { _ in Image(systemName: "star.fill") }
                }
                .font(.system(size: z * (small ? 15 : 18) + (alone ? 8 * z : 0))).foregroundStyle(star)
                (Text(FamilyStorefrontWords.review).fontWeight(.bold).foregroundColor(ink)
                 + Text("  " + FamilyStorefrontWords.reviewer).foregroundColor(muted))
                    .font(.system(size: z * (alone ? 18 : 15), weight: .medium, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Five star App Store review. " + FamilyStorefrontWords.review + " " + FamilyStorefrontWords.reviewer)
            .accessibilityIdentifier("family-store-review")
            if alone { Spacer(minLength: 0) }
        }
        .frame(height: z * (small ? 104 : 122))
    }

    private func familyTimeline(_ offer: FamilyStoreOffer, days: Int, z: CGFloat) -> some View {
        let steps = offer.trialSteps(days: days, reminder: reminder(offer))
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                VStack(spacing: 1) {
                    Circle().fill([coral, peach, peachPale][index]).frame(width: 20 * z, height: 20 * z).padding(.bottom, 2)
                    Text(step.0).font(.system(size: 14 * z, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                    Text(step.1).font(.system(size: 13 * z, weight: .semibold, design: .rounded)).foregroundStyle(muted)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
            }
        }
        .background(alignment: .top) {
            Rectangle().fill(peachPale).frame(height: 4).padding(.horizontal, 58 * z).offset(y: 8 * z)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("family-store-timeline")
    }

    private var familyArtwork: some View {
        ZStack {
            ForEach(Array(artwork.prefix(4).enumerated()), id: \.offset) { index, name in
                let spot = [(-142, -24, -7), (142, -26, 7), (-78, 36, -3), (80, 38, 5)][index]
                Image(name).resizable().scaledToFill()
                    .frame(width: 140, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(4).background(RoundedRectangle(cornerRadius: 20).fill(Color.white))
                    .shadow(color: purpleDeep.opacity(0.5), radius: 8, y: 5)
                    .rotationEffect(.degrees(Double(spot.2)))
                    .offset(x: CGFloat(spot.0), y: CGFloat(spot.1))
            }
            Image(mascot).resizable().scaledToFit().frame(width: 166, height: 166).offset(y: 10)
        }
        .accessibilityHidden(true)
    }

    private var welcomeIn: some View {
        VStack(spacing: 14) {
            Image(mascot).resizable().scaledToFit().frame(maxWidth: 260).accessibilityHidden(true)
            Text("You’re all set!").font(display(42)).foregroundColor(.white)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(purple.ignoresSafeArea())
        .accessibilityIdentifier("family-store-welcome")
    }

    private var offerPage: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 16) {
                    Text(store.accessHeadline ?? headline)
                        .font(.system(.title, design: .rounded).weight(.heavy))
                        .foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("family-store-headline")
                        .privacySensitive()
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

    private func closeButton(onPurple: Bool) -> some View {
        Button { if let onClose { onClose() } else { dismiss() } } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .heavy))
                .foregroundColor(onPurple ? .white : muted)
                .frame(width: 44, height: 44)
                .background(Circle().fill(onPurple ? purpleDeep.opacity(0.6) : rowFill).padding(5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Not now")
        .accessibilityIdentifier("family-store-close")
    }

    private var hero: some View {
        ZStack {
            LinearGradient(colors: [EchoAction.wash, .white], startPoint: .top, endPoint: .bottom)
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
        .accessibilityHidden(true)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(FamilyStorefrontWords.benefits, id: \.self) { text in
                HStack(spacing: 11) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 19, weight: .bold))
                        .foregroundStyle(teal).accessibilityHidden(true)
                    Text(text).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(ink)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var footerLinks: some View {
        Group {
            if !showsFamilyOffer && typeSize.isAccessibilitySize {
                VStack(spacing: 2) { accountLinks }
            } else {
                HStack(spacing: 19) { accountLinks }
            }
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
        .tint(showsFamilyOffer ? muted : teal)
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
                    Text(showsFamilyOffer ? "Restore" : "Restore Purchases")
                }.frame(minHeight: 44)
            }.disabled(!store.canRestore).accessibilityLabel("Restore Purchases").accessibilityIdentifier("family-store-restore")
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
                planRows
                if let offer = store.selectedOffer {
                    if let trial = timelineDays(offer) { timeline(offer, days: trial) }
                    Text(offer.purchaseDisclosure)
                        .font(.subheadline).foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("family-store-billing-terms")
                    purchaseButton(offer)
                    // The timeline's middle step already says "Reminder"; say it once.
                    if let promise = reminder(offer).text, timelineDays(offer) == nil {
                        Text(promise).font(.footnote).foregroundStyle(ink)
                            .multilineTextAlignment(.center).accessibilityIdentifier("family-store-reminder")
                    }
                }
            }
        }
    }

    /// Older plan lists (no yearly in front) and Your plan keep plain rows.
    private var planRows: some View {
        ForEach(store.offers, id: \.productID) { offer in
            let picked = store.selectedProductID == offer.productID
            Button {
                guard !picked else { return }
                UISelectionFeedbackGenerator().selectionChanged()
                store.selectedProductID = offer.productID
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: picked ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(picked ? teal : muted.opacity(0.6))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title(offer)).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(ink).lineLimit(1)
                        if typeSize >= .xLarge { Text(amount(offer)).font(.headline).fixedSize(horizontal: false, vertical: true) }
                        Text(rowLine(offer)).font(.subheadline).foregroundStyle(muted)
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    if typeSize < .xLarge {
                        Text(amount(offer)).font(.system(.headline, design: .rounded)).foregroundStyle(ink)
                            .multilineTextAlignment(.trailing).lineLimit(2).minimumScaleFactor(0.8)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(picked ? teal : outline, lineWidth: picked ? 2.5 : 1.5))
            }.buttonStyle(.plain).disabled(store.busy)
                .accessibilityAddTraits(picked ? .isSelected : [])
                .accessibilityIdentifier("family-store-product-\(offer.kind.rawValue)")
        }
    }

    private func purchaseButton(_ offer: FamilyStoreOffer) -> some View {
        Button { Task { await store.purchaseSelected() } } label: {
            HStack {
                if store.operation == .purchasing { ProgressView().tint(EchoAction.ink) }
                Text("Start practicing!").font(.system(size: 21, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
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

    private static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    private var purple: Color { Self.color(0x6a45d9) }
    private var purpleDeep: Color { Self.color(0x2c1670) }
    private var coral: Color { Self.color(0xf25a34) }
    private var coralDeep: Color { Self.color(0xbd3d17) }
    private var yellow: Color { Self.color(0xffcf4d) }
    private var green: Color { Self.color(0x17935a) }
    private var star: Color { Self.color(0xf5a300) }
    private var peach: Color { Self.color(0xffb35c) }
    private var peachPale: Color { Self.color(0xffd9c9) }
    private var pickedFill: Color { Self.color(0xfff3d1) }
    private var rowFill: Color { Self.color(0xf6f4fb) }
    private var outline: Color { Self.color(0xded7ef) }
    private var ink: Color { Color(red: 0.153, green: 0.137, blue: 0.216) }
    private var muted: Color { Color(red: 0.40, green: 0.36, blue: 0.46) }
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

/// Round at the top, straight into the bottom edge of the phone.
private struct OfferSheetShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: rect, byRoundingCorners: [.topLeft, .topRight],
                          cornerRadii: CGSize(width: 34, height: 34)).cgPath)
    }
}
#endif

/// The offer's fixed words, in one place. The review is a real one, from the
/// App Store: Lindi, "Makes practicing fun!", five stars.
enum FamilyStorefrontWords {
    static let benefits = ["Every game and book", "Real speech practice", "No ads, ever"]
    static let review = "“Makes practicing fun!”"
    static let reviewer = "Lindi, parent"
}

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
    /// Under the name of the plan, one short line.
    var rowWords: String {
        if let sureTrial { return "\(Self.duration(sureTrial)) free" }
        return kind == .annual ? perMonthWords ?? "Cancel anytime" : "Cancel anytime"
    }
    var buttonTitle: String {
        guard let sureTrial else { return "Start practicing!" }
        return Self.duration(sureTrial) == "7 days" ? "Start my free week" : "Start my free trial"
    }
    /// What Apple charges and when, in the store's own price.
    var billingLine: String {
        if let sureTrial { return "\(Self.duration(sureTrial)) free, then \(localizedPrice)\(priceSuffix)." }
        // While Apple has not answered: true for every buyer, and promises nothing.
        if terms == .unconfirmed { return "Apple shows your exact terms before you confirm." }
        switch kind {
        case .annual: return "\(localizedPrice) today, then yearly."
        case .monthly: return "\(localizedPrice) today, then monthly."
        case .weekly: return "\(localizedPrice) today, then weekly."
        case .lifetime: return "\(localizedPrice) today, once."
        }
    }
    /// Today · two days before the end · the billing day. Never a date.
    func trialSteps(days: Int, reminder: FamilyTrialReminderPromise) -> [(String, String)] {
        [("Today", localizedPrice.contains("$") ? "$0" : "Free"), ("Day \(days - FamilyTrialReminderPromise.daysBefore)", reminder.step),
         ("Day \(days)", localizedPrice + priceSuffix)]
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
