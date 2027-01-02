"""Check the primary purchase and setup surfaces without a StoreKit transaction."""
from pathlib import Path
import sys
root = Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]
app = root/'SonaNativePreview/Sources'
store = root/'modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront'
view = (store/'FamilyStorefrontView.swift').read_text()
offer = view.split('private func familyOffer(', 1)[1].split('private var offerPage:', 1)[0]
words = view.split('enum FamilyStorefrontWords', 1)[1].split('extension FamilyStorefrontStore', 1)[0]
assert 'Create games and books with Studio' not in view, 'Unreleased creator is advertised'
assert not any(s in offer for s in ('ScrollView', 'Billed today', 'Renews at'))
assert offer.count('No commitment · Cancel anytime') == 1 and 'selected?.billingLine' in offer, 'What Apple charges is always under the button'
order = ['familyArtwork', 'Text(headline)', 'familyBenefits(small: small)', 'familyRows(small: small)', 'proof(selected', 'purchaseSelected()', 'No commitment', 'footerLinks']
assert [offer.index(x) for x in order] == sorted(offer.index(x) for x in order)
assert all(x in words for x in ('"Every game and book"', '"Real speech practice"', '"No ads, ever"', '“Makes practicing fun!”', 'Lindi, parent'))
assert 'Text("Best value")' in view and 'Recommended' not in view
assert '.accessibilityHint(selected?.purchaseDisclosure' in view and 'family-store-restore' in view
assert '.privacySensitive()' in offer
app_source = (app/'SonaNativePreviewApp.swift').read_text()
assert '.sheet(item: presentedSheet' in app_source and '.transition(reduceMotion ? .opacity : .move(edge: .trailing))' in app_source, 'The price is the next page of setup, not a sheet'
for file in ('NativeSetupContinuationView','FamilySettingsStyle','ArcadeRoundView','BookShelfView','FamilyLoginViews','HomeView'):
    assert 'EchoAction' in (app/(file+'.swift')).read_text(), file
assert 'EchoAction' in view
print('PASS shared actions, personalized family offer, Restore and one-screen subscription layout')
