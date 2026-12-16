# Handover

How a new developer, a new Claude account, or another AI platform takes over VANTA Spatial without the owner having to explain anything again.

## What you're inheriting
- A finished macOS app, version 1.0. It is set up in App Store Connect but not yet submitted. See `CURRENT_STATE.md`.
- One repo, `github.com/ryanmullenuk/VANTA`, branch `main`. There are no other branches, submodules or LFS.
- No backend, no API keys, no database. Everything runs on device.

## What is NOT in GitHub (and how to get it)
| Thing | Where | Recovery |
|---|---|---|
| Depth model (95 MB) | Hugging Face `apple/coreml-depth-anything-v2-small` | `./scripts/fetch-model.sh` |
| Apple Developer account, team `82XX49T84C` | The owner's Apple account | The owner signs in to Xcode; automatic signing recreates certificates and profiles |
| App Store Connect record (app 6842972716), IAPs, offer codes, TestFlight, Asset Library | Apple | The owner's Apple account; the configuration is documented in `APP_STORE.md` |
| GitHub access | The owner's GitHub account | Add a new SSH key or token on the new machine |
| The owner's own photo library and settings | `~/Library/Application Support/Spatial Wallpaper/` on their Mac | Personal; never commit |
| Original conversation history (4–16 Dec 2026) | Claude Code's local transcript on the owner's Mac | Not needed: the knowledge is captured in these docs |

## Restore a working environment
```bash
git clone git@github.com:ryanmullenuk/VANTA.git && cd VANTA
./scripts/fetch-model.sh
swift build -c release -Xswiftc -DDIRECT_BUILD      # should succeed with no errors
./scripts/install.sh                                 # optional: install the direct build to /Applications
open "VANTA Spatial.xcodeproj"                       # App Store build; sign in to the Apple account in Xcode first
```
A clean-clone build was verified on 16 Dec 2026 (see the bottom of this file).

## Recovery prompt (copy this into a new Claude account or another AI coding tool)

```
You are taking over development of "VANTA Spatial", a macOS head-tracked spatial live-wallpaper app
(Swift / SwiftUI / AppKit / Metal / Core ML, macOS 14+), sold on the Mac App Store.

1. Clone the repository: git clone git@github.com:ryanmullenuk/VANTA.git  (or https://github.com/ryanmullenuk/VANTA)
   and work on branch main.
2. Read, in this order: CURRENT_STATE.md, PROJECT_CONTEXT.md, AGENTS.md, CLAUDE.md, ARCHITECTURE.md,
   DESIGN_SYSTEM.md, DECISIONS.md, FEATURES.md, KNOWN_ISSUES.md, ROADMAP.md, BUILD_AND_DEPLOY.md, APP_STORE.md,
   CHANGELOG.md. Treat them as the project's memory: they contain the owner's preferences, the reasons
   behind past decisions, and rules you must follow (for example, never press Submit for Review, never
   enter personal details or passwords, never use personal photos in screenshots).
3. Summarise back to me in a few lines: what the app is, the current architecture, and exactly where
   development stopped (from CURRENT_STATE.md), so I can confirm you've understood.
4. Restore the environment: run ./scripts/fetch-model.sh (ask me first, as it downloads ~49 MB), then build
   with `swift build -c release -Xswiftc -DDIRECT_BUILD` and confirm it succeeds. For App Store work I
   will sign in to Xcode with my Apple Developer account.
5. Check for anything broken: build errors, missing files, and the open items in KNOWN_ISSUES.md.
6. Then continue from the "Recommended next steps" in CURRENT_STATE.md. Do not rebuild, redesign or
   replace existing systems. Extend them, and keep the established design system (DESIGN_SYSTEM.md).
7. Follow the permanent workflow in AGENTS.md: commit and push regularly, keep unfinished work on feature
   branches, and update CURRENT_STATE.md and the other docs after every significant session. GitHub is
   the single source of truth; don't rely on your own memory between sessions.
```

## Recovery verification log
- **16 Dec 2026:** recovery from a fresh clone was tested. The result is recorded in `CURRENT_STATE.md` under "Recovery check".
