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
assert 'family-store-setup-summary' not in view, 'The first-session summary belongs on the plan screen only'
assert 'setupGameCover' in view and 'familyArtwork' in offer, 'Keep the selected game in the artwork'
for file in ('NativeFamilySetupView','NativeSetupContinuationView','DailyStoryView','FamilySettingsStyle','ArcadeRoundView','BookShelfView','FamilyLoginViews','HomeView'):
    assert 'EchoAction' in (app/(file+'.swift')).read_text(), file
assert 'EchoAction' in view
print('PASS shared actions, game artwork, Restore and one-screen subscription layout without a recap')
