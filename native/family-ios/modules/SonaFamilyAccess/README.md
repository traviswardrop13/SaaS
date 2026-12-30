# Native family access compatibility

Pure Swift rules and store-answer parsing for the separate native rebuild. No purchase, restore, network call, tracking, price UI, audio, or source-data write runs in this module.

`Resources/FamilyAccessCatalog.json` combines the web access snapshot with native sale settings. It contains catalog tiers/parking, free-book titles, story keys, restore product IDs, sale flags, and existing clock bounds. It contains no hand-typed storefront price or introductory-offer eligibility.

```sh
swift test --package-path native/family-ios/modules/SonaFamilyAccess
```

## Integration

1. Link the local `SonaFamilyAccess` package. Load `FamilyAccessConfiguration.bundled()`; an unreadable catalog is a build/configuration error, not a reason to guess access or prices.
2. After verified same-device migration, derive access from `FamilyEntitlementState.legacy(origin.evaluatingLegacyPromises(), configuration: config)`. This reuses `SonaFamilyMigration.LegacyPromiseCompatibility`; it does not duplicate the five sweeps. Keep origins separate. Ordinary family backup JSON must never enter this trusted path. Persist derived state only with the host's verified native-data transaction; leave captured web state untouched.
3. Use `FamilyAccessPolicy` for practice, each catalog game, books, and daily stories. `canSellHere` means the build has a functioning purchase integration, not that the latest product request happened to succeed. A failed product lookup must not silently reclassify a selling build as an old no-purchase build.
4. Pass actual, independently verified Apple/Stripe/clinician answers through `state.apply`. A failed/refused/unreadable response is `.unavailable`: it revokes nothing and stamps no check clock. An authoritative no removes only that source. A negative Stripe result needs the same cached account. Clinician access and sharing consent are separate; this module contains no consent state.
5. An already-earned game/run must be explicit `FamilyGamePermission`, created by the in-memory turn coordinator. Library entry uses `.library`; URL text, backups, an unrelated game, or a finished turn must never become that permission. Check access at entry; do not interrupt an authorized round halfway through.
6. `FamilyStoreCompatibility.offers` takes localized store metadata and RevenueCat product IDs. The native annual and monthly catalog requires a yearly package without an introductory offer, states the monthly trial only for a confirmed eligible buyer, and keeps weekly and lifetime for restoration.

## Verification

Use the family storefront tests to verify annual, monthly, weekly and older offers, including restoration, invalid terms, cancellation, and pending purchases. Verify the separate StoreKit and RevenueCat configuration in the iPhone sandbox. The preview app does not make purchases.
