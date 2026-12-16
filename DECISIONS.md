# Decisions

Why things are the way they are. Newest first within each section. Add a line here whenever a meaningful decision is made.

## Product and design
- **11 Dec 2026: adopt the denotch.app visual style.** The owner: "i want the overall look and feel to match this style … love the ui". Tokens were taken from the site's stylesheet: base `#07060b`, gradient `#8b5cf6 → #c62fdd → #f43f76`, cyan eyebrows, glass cards, white-pill segmented controls, tight SF Pro headlines, and silk-line background. This replaced the indigo look with rounded fonts and glowing orbs.
- **7 Dec: Galaxy · Midnight is the default for new users, as a *subtle starfield*.** The owner first accepted Orbs as the default, then chose Galaxy with Midnight. A visible spiral galaxy and Milky Way band were tried (141589f) and rejected, so the starfield was restored (197a410). The name "Galaxy" was kept.
- **7 Dec: scenes open from one button into a picker sheet**, rather than showing every thumbnail on Home. Owner request.
- **7 Dec: first-launch guided tour**, re-runnable from General. Owner request.
- **7 Dec: Reset to new** in General. It keeps the purchase and trial, and the user's original photos.
- **6 Dec: head-tracked scenes ship as the default wallpaper**, so the app is impressive before any photo is added. Inspired by the stepped-tunnel ARKit optical illusion. Head tracking became the headline of the paywall, subtitle, promo text, description and keywords ("make a big deal about the head tracking feature").
- **6 Dec: the intro video plays on first launch only**, with an option to play it every time. A long intro on every launch risks irritating users and App Review.
- **4 Dec: Show in Dock and Show in menu bar can both be turned off.** Turning off Dock must really remove a kept tile. The direct build edits the Dock's preferences; the sandboxed build can't, so it explains how instead.
- **4 Dec: the name is VANTA Spatial**, with the owner's wordmark, icon and splash video. Internal names (`SpatialWallpaper` target, `Spatial Wallpaper` storage folder, `app.spatialwallpaper.mac` direct bundle ID) were kept, so existing libraries carry over.

## Commercial
- **4 Dec: 7-day free trial, then £2.99 lifetime, with no subscription.** The owner: "free trial for a week and then 2.99 lifetime". App Store free trials normally belong to subscriptions, so the trial is a **free non-consumable IAP** whose transaction date starts a 7-day clock. It never renews or charges, and survives reinstalls. When it ends, the wallpaper stops; the rest of the app stays usable.
- **6 Dec: no hard-coded price in the UI.** The paywall shows StoreKit's `displayPrice`, because "£2.99" would be wrong for reviewers in other storefronts.
- **6 Dec: offer codes, not TestFlight, for giving testers free lifetime access.** The owner chose to "Wait for approval": codes can only be generated after the IAP is approved.
- **4 Dec: privacy policy and support pages are hosted as Markdown in this GitHub repo.** This was the quickest path. It is why the repo is currently public.
- **Mac App Store, not iOS.** iOS and iPadOS don't allow apps to set the wallpaper.

## Technical
- **Per-pixel depth from Depth Anything V2 Small (Apple's Core ML conversion), on device**, replacing Vision subject cut-out. That approach was too flat; the owner wanted iPhone-like multi-layer depth. The model is Apache-2.0, about 49 MB, downloaded by script and not committed, because 95 MB with the compiled copy is too heavy for git.
- **Background-fill layer** built per photo. Failed attempts:
  - Plain push-pull bled people's colours into the fill.
  - "Far-side" weighting filled everything with sky.
  - 8-direction copying made starburst streaks.
  The current method is a mostly-horizontal donor-weighted fill. Better than this would need generative inpainting.
- **Manual texture upload for large photos**: `MTKTextureLoader` silently fails at about 6000 px and above, which showed black.
- **Per-pixel stretch test** to switch to the background layer. It replaced a per-quad `dfdx` test that caused jagged edges.
- **Scenes as one runtime-compiled Metal shader**, with off-axis "window into a box" ray casting. The screen is the z = 0 plane and the eye position comes from the head or pointer. One pipeline serves every shape, so new scenes are cheap to add.
- **Head tracking**: Vision face rectangles, about 20 Hz, entirely on device and never recorded. Calibration is a stored centre plus sensitivity: `(raw − centre) × 2.2 × sensitivity`.
- **`DIRECT_BUILD` flag**: the owner's own copy is built with SwiftPM, fully unlocked, and can unpin the Dock tile. The App Store build is sandboxed with StoreKit. Same sources.
- **Sandbox import fix**: sandboxed apps lose access to user-picked files when they quit, so each import is copied into the container until processing finishes.
- **Menu bar `isInserted` binding loop** caused 100% CPU. It now only sets the value when it actually changes.
- **Off-screen window renders for screenshots** (DEBUG `VANTA_RENDER_WINDOW`). The screen is often locked during automation, and Metal views capture blank, so scene previews render as stills in this mode.
- **GitHub over SSH**: the `gh` CLI login never completed, so pushes use an SSH key on the owner's Mac.

## Process
- **16 Dec: GitHub is the single source of truth.** All knowledge lives in these docs; Claude's memory is never relied on. See CLAUDE.md and AGENTS.md.
- **Claude never presses Submit for Review or Add for Review, never enters personal details or passwords, and asks before downloads.**
