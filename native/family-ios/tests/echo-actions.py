"""Check the primary purchase and setup surfaces without a StoreKit transaction."""
from pathlib import Path
import sys
root = Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]
app = root/'SonaNativePreview/Sources'
store = root/'modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront'
view = (store/'FamilyStorefrontView.swift').read_text()
offer = view.split('private func familyOffer(', 1)[1].split('private var offerPage:', 1)[0]
assert 'Create games and books with Studio' not in view, 'Unreleased creator is advertised'
assert not any(s in offer for s in ('ScrollView', 'Billed today', 'Renews at'))
assert offer.count('No commitment · Cancel anytime') == 1
assert offer.index('Unlock every game') < offer.index('benefits') < offer.index('planRows') < offer.index('No commitment · Cancel anytime') < offer.index('purchaseButton') < offer.index('footerLinks')
assert 'selected.shortTerms ??' in offer and 'reminder(selected)' in offer
assert 'Text("Best Offer")' in view and 'Recommended' not in view
assert '.accessibilityHint(offer.purchaseDisclosure)' in view and 'family-store-restore' in view
# Setup is the same offer as everywhere else, plus the first-session card.
assert offer.index('benefits') < offer.index('if let setupCopy') < offer.index('setupSummary(setupCopy') < offer.index('planRows')
assert view.count('family-store-setup-summary') == 1 and '.privacySensitive()' in view.split('private func setupSummary(', 1)[1].split('private var familyArtwork', 1)[0]
assert 'familyArtwork' in offer and 'artwork: [String] = ["game-slice", "game-tiles"], mascot: String = "echo-cheer"' in view
host = (app/'NativeStorefrontHost.swift').read_text()
assert not any(s in view + host for s in ('setupGameCover', 'toy-box-echo')) and not any(s in host for s in ('mascot:', 'artwork:')), 'Setup has its own picture again'
assert 'setupPlan.map { .init(headline: $0.title, subtitle: $0.paywallSubtitle) }' in host
shell = (app/'SonaNativePreviewApp.swift').read_text()
assert 'namesChild: destination != .setupStore' in shell and 'childName: namesChild ? player.displayName : nil' in shell
for file in ('NativeFamilySetupView','NativeSetupContinuationView','DailyStoryView','FamilySettingsStyle','ArcadeRoundView','BookShelfView','FamilyLoginViews','HomeView'):
    assert 'EchoAction' in (app/(file+'.swift')).read_text(), file
assert 'EchoAction' in view
print('PASS shared actions, standard artwork, Restore, one-screen subscription layout and setup first-session card')
