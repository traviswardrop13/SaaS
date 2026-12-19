# Sona for SLPs, in Swift (SLPSWIFT1, 20 Nov 2026)

Travis: "I want to do a Swift build of the mobile app. For the SLP dashboard.
This one shouldn't be nearly as intensive as the kids app." Asked, he chose
**I write it, he builds it on his Mac**, and these screens for version one:
**Sign in, Today, Caseload (and a child's page), Add a family, Settings and
the chat.** Session games stay on the web dashboard for now.

This SwiftUI app (iOS 17+, iPhone and iPad) uses the same server as the
web dashboard (app.speaksona.com). Creator Program runs in its own private
WebKit view. The other tabs are native. It replaces the Capacitor shell
in `native/slp-ios` (same bundle id, `com.speaksona.slp`).

## Build it on the Mac (one time)

```bash
brew install xcodegen
```

```bash
cd native/slp-swift && xcodegen
```

```bash
open SonaSLP.xcodeproj
```

In Xcode: target **SonaSLP** › **Signing & Capabilities** › pick your team.
Then pick an iPhone simulator (or your phone) and press **Run** (⌘R).

To try it against a Vercel preview instead of the live site, in Xcode:
**Product › Scheme › Edit Scheme › Run › Arguments › Environment Variables**,
add `SONA_API_BASE` = the preview's address (debug builds only).

## What it does

- **Sign in** with the 6-digit code from the email (`/api/slp/auth/request`
  with `wantCode`, then `/api/slp/auth/code`). The session cookie lives in the
  app's cookie store, so it stays signed in.
- **A new account** picks its name, clinic and code once (`/api/slp/account`).
- **My app login** opens automatically on the first verified sign-in, even
  before clinic setup. It shows the clinician's own Sona username, a
  one-time password display and Download Sona. Reopen it on Welcome or
  in Settings to see the username or confirm a password reset. Copy
  stays on the device and expires after two minutes or when the sheet
  closes. Family invitations stay separate.
- **Today**: how many children practiced in the last 7 days, then Gone quiet,
  Homework ending soon or missed, Practiced in the last 7 days, and invites
  not joined yet. The same rules as the web (`Derive.swift` mirrors
  `derive()` in `public/slp.html`): no ranking, no caseload average.
- **Caseload**: search, All / Needs attention / Practiced, archived on a
  switch. A child's page: last practiced, last 7 days, a pass rate only from
  20 attempts (`SMALL_N`), homework, eight weeks, and **Copy note** (the web's
  note with its hedge; the position breakdown and homework-target line are
  left out for now).
- **Add a family**: the parent's email, and only if given initials, an age
  and up to three sounds, never a name (`/api/slp/family`). The username and
  password show once, with Copy message, Text it and Share. The message
  matches the web dashboard and explains that every game is included free.
- **Settings**: who is signed in, Message the Sona team, Privacy, Terms, Sign
  out, **Delete my account** (Apple requires it; `/api/slp/account` DELETE,
  the email typed back).
- **Creator Program** is the tab immediately after Caseload. It's also
  available on Welcome before clinic setup. Apply opens the public Google
  Form in the system browser. The clinician's sign-in stays in the app.
  The script editor, screenshot picker and creator tools are available
  once the server confirms approval.
- **The chat** (the speech bubble on the native tabs): Help / Idea /
  Problem and a text box. The mic is the keyboard's own dictation key; the app
  never listens itself, so it asks for no microphone.
- **Free access** for every signed-in clinician and every family who joins
  through their link. Existing subscriptions stay unchanged. A clinician
  with a renewing subscription can contact hello@speaksona.com to cancel
  it before deleting their account.

## Check personal app login

Run `node tests/slppersonalswifttest.mjs` from the repository root. On a
Mac it uses synthetic session responses to check the app's requests,
password display, account changes and sign-out. For a device check, use
a new verified test account on a trusted preview. Check that Download
Sona opens the correct App Store listing, then return and close the sheet.
Check that Settings shows only the username until a reset is confirmed.

## Check Creator Program

Run `node tests/creatorswifttest.mjs` at the repo root. On a Mac this also
tests real Foundation cookies and URL checks with synthetic data.

For a device check, use a debug build and a trusted HTTPS Vercel preview.
Open Creator Program with an unapproved test account. Tap Apply and check
that the browser opens the Google Form. Return to the app and check that
the creator tools stay closed. With an approved test account, switch
between all five sections, copy a script, choose a screenshot and open
the team chat. Switch to Today and back while editing to check the draft
remains. Sign out and sign in with a different test account to check that
prior messages, drafts and earnings are gone.

## Not in version one

Session games, assigning homework, archiving, notes and the clinic page
are available on the web dashboard.

## App Store

Use the App Review sign-in instructions in `native/slp-ios/README.md`.
The Swift app has no Session games or microphone features. Its review
note should describe this version of the app.

> Sona for SLPs is free for every speech therapist and every family
> they invite. Sign in with the emailed code to view your caseload,
> see home practice, and invite a family. You can delete your account
> in Settings.

Version 2.0, build 1 (`project.yml`).
