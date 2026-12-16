# Instructions for AI coding agents

This file is for any AI agent (Claude, Codex, Cursor, Copilot and others) working on **VANTA Spatial**, a macOS spatial and head-tracked live wallpaper app for the Mac App Store.

## Read first, in this order
1. `CURRENT_STATE.md`: where development stopped and what to do next
2. `PROJECT_CONTEXT.md`: purpose, the owner's preferences, working rules
3. `ARCHITECTURE.md`: how the code fits together
4. `DESIGN_SYSTEM.md`: the visual language (don't drift from it)
5. `DECISIONS.md`, `KNOWN_ISSUES.md`, `FEATURES.md`, `ROADMAP.md` as needed
6. `BUILD_AND_DEPLOY.md` and `APP_STORE.md` before building or touching App Store Connect

## Ground rules
- **Don't rebuild, redesign or replace existing systems** unless the owner asks. Extend what's there.
- Keep both builds compiling. Check with:
  - `swift build -c release -Xswiftc -DDIRECT_BUILD --build-path .build-direct-check` (direct)
  - an Xcode archive, or `xcodebuild … build` (App Store)
- Keep the shader `struct U` and the Swift `SceneUniforms` in lockstep.
- Use `Theme` tokens and the shared components (`SoftCard`, `SoftRow`, `GlowButtonStyle`, `SoftButtonStyle`, `PillPicker`, `Eyebrow`). No ad-hoc colours.
- UK English in user-facing text.
- After code changes the owner wants to see, run `./scripts/install.sh` so their installed copy updates.
- Check UI changes with the DEBUG off-screen renders (`VANTA_RENDER_WINDOW`; see BUILD_AND_DEPLOY.md) and look at the images.

## Things you must never do
- Press **Submit for Review** or **Add for Review** in App Store Connect.
- Enter the owner's personal details (name, phone, email) anywhere, or enter passwords. The owner signs in themselves.
- Publish the App Privacy attestation.
- Use personal or family photos in screenshots. Use built-in scenes or stock photos.
- Download files or create keys or accounts without asking.
- Commit secrets, certificates, provisioning profiles, the `Models/` folder, or anything from the owner's photo library.
- Force-push, rewrite history or delete branches.

## Permanent development workflow
GitHub (`github.com/ryanmullenuk/VANTA`, branch `main`) is the **single source of truth**. Never assume chat history or AI memory will exist next time.

- Commit and push completed work to GitHub regularly, with clear messages. Don't report anything as backed up until `git status -sb` shows `main...origin/main` with nothing ahead.
- Keep unfinished or experimental work on a feature branch (`feature/<name>`) and push it. Merge to `main` only when it builds and works.
- When a significant decision is made, add it to `DECISIONS.md`.
- Record new bugs and limitations in `KNOWN_ISSUES.md`, and new or changed tasks in `ROADMAP.md`.
- Keep `FEATURES.md` and `CHANGELOG.md` current (each uploaded build gets a CHANGELOG section).
- Record the owner's design preferences and feedback in `PROJECT_CONTEXT.md` or `DESIGN_SYSTEM.md`.
- **Update `CURRENT_STATE.md` at the end of every significant session**: last completed task, what's blocked, next steps.
- Keep App Store listing text and screenshots in `APP_STORE.md` and `marketing/app-store/` whenever they change in App Store Connect.
- Never leave important project knowledge only in a conversation.
- The repo is **public**. Don't put private business details, personal information or credentials in docs.
