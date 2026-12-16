# Features

Status key: ✅ implemented and checked · 🟡 implemented but not verified live · 🧪 partial or experimental · 📋 planned or suggested, not started

## Wallpaper engine
- ✅ Desktop-level windows on every display and every Space, below the icons, with a 1.2 s crossfade
- 🟡 Photo mode also sets the system desktop picture (`setDesktopImageURL`) so the login screen and Mission Control match. Untested under the App Store sandbox
- ✅ Frame-rate cap 30/60/120. Stops drawing when the desktop is covered
- 🟡 Pause on battery (default off) and in Low Power Mode (default on). Not verified for the scene Flow and Breathe effects

## Built-in spatial scenes (default wallpaper)
- ✅ Six shapes: Galaxy (subtle layered starfield, the default), Orbs (seven glossy pastel spheres in a soft room), Tunnel (stepped white tunnel illusion), Rings, Grid Room, Pins
- ✅ Palettes: Porcelain, Midnight (default), Neon, Sunset, Mint, Graphite
- ✅ Time of Day palette (follows the clock) and Custom (walls, depth, glow colour and glow strength)
- ✅ Effects: Still, Flow (endless glide inward, ripple or float), Breathe
- ✅ One "Scene" button on Home and Library that opens the picker sheet
- ✅ Off-screen rendered thumbnails, cached

## Photos made spatial
- ✅ Depth Anything V2 Small (Core ML, on device). Guided-filter edge refinement; percentile normalisation
- 🟡 Blends in iPhone camera depth (Portrait or dual camera), 55% model / 45% camera. Untested, as no sample photo was available
- ✅ Background-fill layer for disocclusion (no stretching behind people). Fine hair can be a little jagged
- ✅ Depth-parallax renderer with depth-aware zoom, tilt and an optional breathing zoom
- ✅ Large photos (6000 px and up) load correctly, using a manual texture upload
- ✅ Library: add photos or folders (up to 500), processed one at a time in the background, resumable
- ✅ Rotation: every 15 min, hourly, daily or at login; shuffle; Next Photo
- 🟡 Same photo on all displays, or a different photo on each. Not tested on multiple displays

## Motion
- ✅ Pointer, with drift when idle
- 🟡 Head tracking: webcam plus Vision face detection on device, about 20 Hz. **Never tested live with a camera.** The direction may need flipping
- 🟡 Recentre and sensitivity (Subtle to Strong) for head tracking
- ✅ Gentle drift
- ✅ Depth amount; and for photos: focus (far/near), zoom and tilt, breathing zoom

## Clock
- ✅ Lock Screen-style clock at a real depth between the subject and the background (photo mode): size, position and depth bias

## App shell and UI
- ✅ denotch.app-style dark glass UI (see DESIGN_SYSTEM.md)
- ✅ Intro video on first launch, and optionally every launch
- 🟡 First-launch guided tour (11 steps, spotlight) and Show Tour Again. Checked in renders, not clicked through live
- ✅ Reset VANTA Spatial (removes the app's photo copies and all settings, then relaunches). The relaunch hasn't been watched live
- ✅ Show in Dock / Show in menu bar toggles. The direct build also unpins a kept Dock tile
- ✅ Menu bar menu: Turn On/Off, Scene, Colour, Effect, Follow, Show My Photos / Next Photo, Recentre
- ✅ Launch at login (SMAppService), offered once after the first unlock
- 🟡 Shortcuts actions (set scene, turn on/off, show photos, next photo, set motion, recentre) and a **Focus filter** (scene or off per Focus, restored afterwards). Metadata verified; not tried in the Shortcuts app. App Store build only

## Purchases (App Store build)
- 🟡 7-day free trial (free non-consumable), then £2.99 Lifetime Access. Paywall, sidebar trial badge, Restore Purchases, Redeem Code. Not yet exercised in the sandbox or TestFlight
- 📋 50 one-time "Free Lifetime - Testers" offer codes. These can only be generated after Apple approves the app

## Suggested, not started (📋)
- App Preview video for the App Store
- US English listing localisation
- Unit test target
- Landing page and Product Hunt launch
- Endless staircase scene
- Sharper photo edges using Vision person masks
- Clock styles; widgets at depth; depth touch-up brush; choose the clock's subject; crop and position
- Export to video or Live Photo
- Developer ID–signed direct download with auto-updates
