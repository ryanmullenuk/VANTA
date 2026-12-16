# App Store

## Identifiers

| Item | Value |
|---|---|
| App name | VANTA Spatial |
| Platform | macOS only (14.0+) |
| Bundle ID | `com.vanta.spatial` |
| App Store Connect app ID | `6842972716` |
| Team ID | `82XX49T84C` |
| Primary language | English (U.K.) |
| SKU | `VANTASPATIAL-MAC-001` |
| Category | Utilities (secondary: Graphics & Design) |
| Age rating | 4+ |
| Availability | Free, all 175 regions (consider removing China mainland: it asks for AI-content declarations because of the on-device depth model) |
| Subtitle | Head-tracked 3D wallpapers |
| Version in preparation | 1.0. Build **5** uploaded on 11 Dec 2026; build 4 was attached as of 11 Dec |
| Support URL | https://github.com/ryanmullenuk/VANTA/blob/main/SUPPORT.md (needs the repo to be public; see KNOWN_ISSUES.md) |
| Privacy policy | `PRIVACY.md` in this repo |
| Copyright | 2026 Ryan Mullen |
| Encryption | `ITSAppUsesNonExemptEncryption = NO` |

## Pricing and in-app purchases

- The app itself is **free to download**.
- **`com.vanta.spatial.trial`**: "7-Day Trial", a free non-consumable. Buying it starts the 7-day trial; the start date comes from the transaction's `originalPurchaseDate`, so it survives reinstalls.
- **`com.vanta.spatial.lifetime`**: "Lifetime Access", a non-consumable, **£2.99**.
- No subscription. The trial doesn't renew or charge.
- When the trial ends without a purchase, the wallpaper stops until the user unlocks.
- Offer codes: a "Free Lifetime - Testers" one-time code offer exists in App Store Connect (offer-codes `b6a402af-7491-462a-bf89-faf4572dbe12`). Generating 50 codes is **still to do**. Users redeem in-app (macOS 15+) or via `https://apps.apple.com/redeem?ctx=offercodes&id=6842972716`.

## Listing text (as saved in App Store Connect, 9 Dec 2026)

**Promotional text** (163 of 170 characters):

> Lean in and look around. Head tracking turns your desktop into a window: drift through a starfield, a room of floating orbs, or make any photo 3D. Free for 7 days.

**Keywords:**

> head tracking,wallpaper,live,3D,depth,parallax,desktop,spatial,photo,animated,dynamic,motion

**Description:**

```
The spatial wallpaper your Mac should have come with — and it follows your head.

On iPhone, your Lock Screen photos come alive with depth. VANTA Spatial brings that spatial magic to your Mac desktop, then goes further: with head tracking, your desktop becomes a real window. Lean left and you see around the mountain. Lean in and the scene opens up. No headset, no glasses — just the camera already built into your Mac.

HEAD TRACKING
• Move your head and the scene moves with you, with true 3D parallax
• Works with your Mac's built-in camera or any connected webcam
• Runs entirely on your Mac — video is never recorded, saved or uploaded
• Prefer not to use the camera? Follow your pointer or let it drift gently instead

SPATIAL SCENES, BUILT FOR HEAD TRACKING
Open the app and you're already looking out into a deep, quiet starfield. Lean and look around and everything shifts exactly as a real window would: a living optical illusion on your desktop. Tap the scene button to pick another:
• Six scenes: Galaxy, Orbs, Tunnel, Rings, Grid Room and Pins
• Eight colourways: Porcelain, Midnight, Neon, Sunset, Mint, Graphite, Time of Day (follows the sun) or your own custom colours
• Three effects: Still, Flow (an endless glide inward) and Breathe
• Ready the moment you open the app, no photos needed

ANY PHOTO, NOW SPATIAL
Drop in any photo. VANTA Spatial works out its depth on your Mac, lifts the subject away from the background and fills in what's hidden behind. Landscapes, pets, people, cities — everything gains real depth. iPhone Portrait photos use their own captured depth for even better results.

IT FEELS BUILT IN
• An optional Lock Screen-style clock that sits between the layers
• A different photo on every display, with automatic rotation and shuffle
• Fine-tune depth, focus, zoom and tilt, or add a slow breathing zoom
• Pauses on battery or in Low Power Mode
• Switch scenes, colours and photos right from the menu bar
• Shortcuts actions and Focus filters: change the scene when you start work, or turn it off for a presentation
• A quick guided tour shows you around on first launch
• Hide it from the Dock or menu bar for a clean setup

PRIVATE BY DESIGN
Everything happens on your Mac. Your photos and camera never leave it. No accounts, no tracking, no analytics.

TRY IT FREE
Use every feature, including head tracking, free for 7 days. The trial doesn't renew or charge you. Love it? Keep VANTA Spatial forever with a single one-time purchase. No subscription.
```

## In-app purchase metadata

| Product | Display name | Description |
|---|---|---|
| `com.vanta.spatial.trial` | 7-Day Free Trial | Try every feature free for 7 days. No charge. |
| `com.vanta.spatial.lifetime` | Lifetime Access | Unlock VANTA Spatial forever. One-time purchase. |

Both have review notes and a review screenshot (the paywall), and both are attached to the 1.0 submission.

## App Review notes (currently saved; partly stale, see KNOWN_ISSUES.md)

```
VANTA Spatial makes a photo into a live 3D desktop wallpaper. No account or sign-in is needed.

How to test:
1. Open the app. Add a photo with "Add Photos" (or drag one in). It takes a few seconds to process on-device.
2. Press Start on the Wallpaper page. The paywall appears: tap "Start Free Trial" (free non-consumable com.vanta.spatial.trial, £0.00). The wallpaper then runs behind your desktop icons; move the pointer to see the depth.
3. Lifetime Access (non-consumable com.vanta.spatial.lifetime, £2.99) is on the same sheet ("Or unlock now"), along with Restore Purchases. The trial badge in the sidebar reopens the sheet.

The 7-day trial is measured from the trial purchase date in the App Store transaction. It never renews or charges. When it ends, the wallpaper stops until Lifetime Access is bought; the rest of the app stays usable.

Camera: only used if the reviewer turns on Motion > Follow > Head (camera), to track head position on-device. Nothing is recorded or uploaded.
```

Suggested refresh: mention that a head-tracked scene shows straight away with no photo needed, and rename the camera line to "Motion > Follow > Head tracking".

## Builds

| Build | Uploaded | Notes |
|---|---|---|
| 1 | 4 Dec | First App Store build |
| 2 | 6 Dec | Head-tracking push, Redeem Code |
| 3 | 7 Dec | Head-tracked tunnel scenes as default |
| 4 | 7 Dec | More scenes, Shortcuts and Focus, tour, Galaxy default. **Attached to 1.0** |
| 5 | 11 Dec | denotch.app-style restyle. Uploaded, **not attached** |

TestFlight: internal group "Internal" (the account holder only).

## Screenshots

- **Live in App Store Connect (as of 9 Dec 2026):** 8 screenshots in the old indigo style. In order: Galaxy home, scene picker, Orbs, Tunnel (Neon), then four earlier ones (a photo home, Motion, Library, Displays). The older uploads are kept in App Store Connect's Asset Library.
- **Ready to upload (new denotch-style look, build 5):** `marketing/app-store/screenshots/1-galaxy.jpg` … `8-power.jpg`, 2560×1600 JPEG. In order: Galaxy · Midnight home, scene picker, Orbs · Porcelain, Tunnel · Neon, Rings · Sunset, Grid Room · Mint (Motion page), tour step "Try head tracking", Power page. **Not uploaded yet**: blocked on an App Store Connect sign-in on 15–16 Dec 2026.
- Rule from the owner: use stock photos (e.g. Pexels) for any photo screenshots, **never personal or family photos**.

## Release checklist (what's left before 1.0 goes live)

- [ ] Upload the new screenshots above, replacing the old-style ones
- [ ] Attach build 5 to version 1.0 (remove build 4) and save
- [ ] App Review contact details: the owner adds these (Claude must not enter personal details)
- [ ] App Privacy: answers are filled in ("Data Not Collected"); the owner must press **Publish** (it's an attestation)
- [ ] Optionally remove China from availability
- [ ] Generate the 50 tester offer codes
- [ ] Owner presses **Add for Review**, then **Submit for Review**. Claude never presses these.

## Privacy declarations

- Data collected: none. Camera and photos are processed on device only.
- `Xcode/PrivacyInfo.xcprivacy` declares the UserDefaults and file-timestamp required-reason APIs.
- Entitlements: app sandbox, camera, and read-only access to user-selected files.
