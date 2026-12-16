# VANTA Spatial

**The spatial wallpaper your Mac should have come with, and it follows your head.**

VANTA Spatial is a macOS app (14+) that turns your desktop into a window. Built-in head-tracked scenes (Galaxy, Orbs, Tunnel, Rings, Grid Room, Pins) and any photo you add are given real depth. They move as you lean and look around (webcam head tracking, on device), or follow the pointer. It's sold on the Mac App Store with a 7-day free trial, then £2.99 lifetime.

![VANTA Spatial](docs/images/new-look-home.png)

## Quick start

```bash
./scripts/fetch-model.sh   # once: downloads the ~49 MB depth model (not in git)
./scripts/install.sh       # builds the direct (unlocked) version and installs it to /Applications
```

The App Store version is built from `VANTA Spatial.xcodeproj`. See [BUILD_AND_DEPLOY.md](BUILD_AND_DEPLOY.md).

## Documentation

| File | What's in it |
|---|---|
| [CURRENT_STATE.md](CURRENT_STATE.md) | Exactly where development is, and what's next |
| [HANDOVER.md](HANDOVER.md) | Taking over the project, plus a ready-made recovery prompt for a new AI |
| [PROJECT_CONTEXT.md](PROJECT_CONTEXT.md) | Purpose, audience, the owner's preferences and working rules |
| [ARCHITECTURE.md](ARCHITECTURE.md) | How the code fits together |
| [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md) | Colours, type, components, visual direction |
| [FEATURES.md](FEATURES.md) | Implemented, unverified, partial and planned features |
| [ROADMAP.md](ROADMAP.md) | Priorities |
| [DECISIONS.md](DECISIONS.md) | Why things are the way they are |
| [KNOWN_ISSUES.md](KNOWN_ISSUES.md) | Bugs, limitations, untested areas |
| [CHANGELOG.md](CHANGELOG.md) | Build-by-build history |
| [BUILD_AND_DEPLOY.md](BUILD_AND_DEPLOY.md) | Building, screenshots, signing, uploading |
| [APP_STORE.md](APP_STORE.md) | App Store Connect configuration and listing text |
| [AGENTS.md](AGENTS.md) / [CLAUDE.md](CLAUDE.md) | Instructions for AI coding agents |
| [PRIVACY.md](PRIVACY.md) / [SUPPORT.md](SUPPORT.md) | Public privacy policy and support page (linked from the App Store) |

## Repository layout

```
Sources/SpatialWallpaper/   all Swift sources (shared by both builds)
VANTA Spatial.xcodeproj     App Store build (sandboxed, StoreKit, App Intents)
Xcode/                      Info.plist, entitlements, privacy manifest, asset catalogue (app icon)
Resources/                  icon source, wordmark SVG, intro video
scripts/                    fetch-model, build-app, install, make-icon
marketing/app-store/        App Store screenshots
docs/images/                look previews used in the docs
Models/                     depth model (gitignored; fetched by script)
```

## Privacy

Everything runs on your Mac. Photos and camera frames never leave it. No accounts, analytics or tracking. See [PRIVACY.md](PRIVACY.md).
