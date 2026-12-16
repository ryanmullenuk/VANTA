# Changelog

All builds are version 1.0 and none is released yet. Dates are 2026.

## Unreleased (after build 5)
- Scene picker hides its scroll indicator (9f41858).
- Project documentation and handover files; App Store screenshots backed up to `marketing/app-store/screenshots/` (16 Dec).

## Build 5: uploaded 11 Dec (not yet attached to 1.0)
- **New look in the style of denotch.app** (a560af7):
  - near-black violet base, violet → magenta → rose gradient headlines and primary pill button ("▶ Start on Desktop")
  - glass cards, white-pill segmented controls (`PillPicker`), cyan eyebrows
  - gradient selection rings, flowing silk-line background
  - the floating glow orbs are gone
- Scene picker sheet owned by the model, and shorter unless Custom colours are open (376ea2b).
- Debug: still scene previews for off-screen screenshot renders.

## Build 4: uploaded 7 Dec (attached to 1.0 as of 16 Dec)
- Head tracking Recentre and Sensitivity (7d52957).
- New scenes: Rings, Grid Room, Pins, Galaxy, then Orbs (fd02656).
- Custom colours and Time of Day palette.
- Menu bar controls for scene, colour, effect, follow and recentre.
- Shortcuts actions and a Focus filter (App Intents).
- Reset VANTA Spatial (ae29b3f).
- Galaxy · Midnight default; one Scene button opening a picker sheet (141589f). Galaxy reverted to a subtle starfield (197a410).
- First-launch guided tour and Show Tour Again (543face).
- Build number 4 (78bc32a).

## Build 3: uploaded 7 Dec
- Head-tracked stepped tunnel scenes become the default wallpaper: 6 colourways, Still/Flow/Breathe effects (670bdd5).
- Scene picker on Home and in Library.
- Show in Dock off fully unpins the tile (direct build). `install.sh` pins only on first install.

## Build 2: uploaded 6 Dec
- Head tracking pushed as the headline: first paywall feature, a "Try head tracking" button, and the setting renamed (a809835).
- Redeem Code (offer codes).
- Open at Login prompt after the first unlock.
- Intro video on first launch only, with an option to play it every time.
- Live StoreKit prices only.
- First-launch "how it works" steps.

## Build 1: uploaded 4 Dec
- First App Store build:
  - sandbox; StoreKit 7-day trial plus £2.99 lifetime paywall
  - VANTA Spatial wordmark, icon and splash video
  - soft indigo UI with floating particles
  - Dock and menu bar toggles
  - large-photo fix
  - (3c0151a, ee30088)

## Pre-release development: 4 Dec
- "Spatial Wallpaper" prototype:
  - Vision subject cut-out with 3 layers (rejected as too flat)
  - replaced with per-pixel Depth Anything V2 depth, a background-fill layer and a depth-parallax Metal renderer
- Added background fill, iPhone embedded depth, zoom and tilt, photo library and rotation, motion sources (pointer, head, drift), per-display photos, and power options.
- Soft CleanMyMac-inspired UI; renamed to VANTA Spatial; Xcode project for the Mac App Store.
