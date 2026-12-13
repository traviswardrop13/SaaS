# Imagine for clinicians

Imagine builds activities locally from a short description and a fixed set of design choices. A clinician selects a current family login, chooses a sound, describes the idea and reviews a private preview. A follow-up can change one round, switch between a game and a branching book, change the cast or adjust the difficulty. Continue through adult review before assigning a version. A family can play the assigned activity without a creator subscription.

## Private staging

The feature is off by default. Use the existing Studio sign-in, roster, paid access checks, private storage, signing setup and rate limits. See [STUDIO.md](STUDIO.md). Set both `SONA_STUDIO_ENABLED=1` and `SONA_STUDIO_IMAGINE=1` only on a private test deployment. Use a fictional roster. The dashboard must have access and the clinician must have a separate creation grant. The family app must support the matching scene language, including music, motion and paint. Confirm compatibility before allowing publication to real families.

Try “My kid loves dinosaurs and race cars. Make a space game for R.” Then “Make round two a swipe.” Check that the other rounds are unchanged. Next try “Turn it into a mystery book.” Inspect both paths. Assign the approved version to a test login, confirm the free family shelf can play it, then remove it. Repeat with two different family logins to verify isolation.

## Request and cost boundaries

The browser interprets the request locally. Typed conversation, profile information, photos and voice are excluded from the design. As with the existing Studio actions, the signed-in dashboard supplies the current roster reference and recipient binding. The server accepts the following eleven design fields under `imagine` on a Studio create action.

- `kind`, `sound` and `plot` describe the format, practice sound and narrative.
- `hero`, `friend` and `object` are three distinct keys from the shared art set.
- `setting` and `color` select the environment and optional lead tint.
- `difficulty`, `music` and `actions` control the challenge level, audible cues and four primary gestures.

The server rejects extra fields and recreates the manuscript from those choices. It checks the resulting programs, assigns a new activity ID and signs a temporary preview tied to the selected family. Publication and removal use the standard Studio routes. Disabling the Imagine flag stops new Imagine builds. Existing assignments remain playable and removable. A previously signed draft can still be published until it expires under the normal Studio rules.

Imagine uses no paid model or job worker. Authentication, server compute and storage still apply. The separately configured open-ended author and background worker are documented in [ORIGINALS-API.md](ORIGINALS-API.md) and [JOBS.md](JOBS.md). Clinical review, a private deployment and a physical-device test remain outstanding before release.

## Checks

Run the three Imagine tests listed in `tests/run-all.mjs`. The route test uses synthetic accounts and simulated storage. The dashboard test uses a local test transport. For byte parity with the Swift resource, run `node tests/studioImagineParitytest.mjs /path/to/sona-worlds-18`. After editing a shared script, update the corresponding file in the Swift checkout's Review folder and run `python3 Review/bundle-imagine.py` in that checkout.
