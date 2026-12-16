# Current State

**Last updated: 16 Dec 2026.** Update this at the end of every significant session.

## Code
- Branch `main` is the only branch, and it is the stable line. All work is committed and pushed to `github.com/ryanmullenuk/VANTA`.
- Version **1.0**, build number **5** (`CURRENT_PROJECT_VERSION` in the Xcode project).
- Latest app-code commit: `9f41858`, "Build 5; hide scroll indicator in scene picker". Everything after that is documentation.
- The owner's Mac has the direct build installed at `/Applications/VANTA Spatial.app`, matching `a560af7` (the new look).

## App Store Connect (app 6842972716)
- Version 1.0 is in **Prepare for Submission** and has never been submitted.
- **Build 4 is attached.** Build 5 (new look) was uploaded on 11 Dec ("Upload succeeded"). Its processing status hasn't been checked, and it is **not attached yet**.
- Listing text was updated on 9 Dec for Galaxy, the scene picker, Orbs, Shortcuts, Focus and the tour (see APP_STORE.md).
- The screenshots in App Store Connect are the **old indigo style**. The new set is in `marketing/app-store/screenshots/` and **not uploaded yet**.

## Last completed tasks
1. Restyled the app to match denotch.app, installed it locally, uploaded build 5.
2. Rendered the new App Store screenshots.
3. 16 Dec: full backup and handover. Wrote all project docs, backed up the screenshots and the look previews, audited the repo, and tested recovery from a clean clone.

## Blocked
- Swapping in build 5 and uploading the new screenshots. Claude's browsers (Claude in Chrome tab group and the in-app browser pane) weren't signed in to App Store Connect on 11 and 15 Dec. The owner needs to sign in **in the browser Claude is driving**.

## Recommended next steps
1. Owner signs in to App Store Connect in Claude's browser. Then Claude replaces the screenshots with `marketing/app-store/screenshots/1-…8-*.jpg` in that order, removes build 4, adds build 5, saves, and reloads to verify.
2. Owner completes the App Review contact details (and refreshes the review notes), publishes App Privacy, and decides on China.
3. Run a TestFlight pass (see ROADMAP.md, "Now").
4. Owner submits for review.

## Recovery check (16 Dec 2026)
This was run from a fresh `git clone https://github.com/ryanmullenuk/VANTA.git` into an empty folder, at commit `993eb5b`.
- `./scripts/fetch-model.sh`: the model downloaded from Hugging Face. ✅
- `swift build -c release -Xswiftc -DDIRECT_BUILD`: build complete. ✅
- `./scripts/build-app.sh`: packaged `VANTA Spatial.app` with the model, icon and splash. ✅
- `xcodebuild … -scheme "VANTA Spatial" -configuration Release CODE_SIGNING_ALLOWED=NO build`: **BUILD SUCCEEDED**. The bundle contains the compiled model, `Assets.car`, the privacy manifest, `Splash.mp4`, and App Intents metadata (7 actions, 4 enums, 4 shortcuts). ✅
- Tests: none exist yet (no test target). ⚠️
- Not covered: a signed archive and upload from the clone. That needs the owner's Apple account in Xcode; the same project archived and uploaded fine on 11 Dec.
