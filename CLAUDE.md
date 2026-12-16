# CLAUDE.md

Persistent instructions for Claude working on **VANTA Spatial**. **Follow `AGENTS.md` too.** It has the reading order, ground rules, the never-do list and the permanent workflow, and all of it applies to Claude.

## Start of every session
1. Read `CURRENT_STATE.md`, then `PROJECT_CONTEXT.md`. Skim `KNOWN_ISSUES.md` and `ROADMAP.md`.
2. Run `git status -sb` and `git log --oneline -5`, and `git pull` if behind.
3. If `Models/` is missing, ask before running `./scripts/fetch-model.sh` (it downloads about 49 MB).

## End of every significant session
1. Commit and push. Confirm `git status -sb` shows `main...origin/main` with nothing ahead.
2. Update `CURRENT_STATE.md`, and `CHANGELOG.md`, `FEATURES.md`, `DECISIONS.md`, `KNOWN_ISSUES.md` and `ROADMAP.md` where relevant. Push again.
3. Never treat Claude's memory or this conversation as the record. The repo is the record.

## Working with the owner
- They prefer short, plain-English updates and to see the result. Send screenshots of UI changes, and reinstall with `./scripts/install.sh`.
- They make product calls quickly ("do 4,5,6,7,8", "Yes, swap it in"). Offer numbered options, then do what they pick.
- App Store Connect is automated through Claude in Chrome (or the in-app browser). React fields need the native value setter plus `input` and `change` events.
  - If the page shows the sign-in form, stop and ask the owner to sign in in **that** browser.
  - After every change, reload and verify.
- Never press Submit or Add for Review, never enter personal details or passwords, and never publish App Privacy.

## Useful commands
```bash
./scripts/install.sh                                                       # build the direct copy and install to /Applications
swift build -c release -Xswiftc -DDIRECT_BUILD --build-path .build-direct-check   # compile check
swift build -c release -Xswiftc -DDEBUG --build-path .build-shots          # screenshot/debug build
```
Off-screen renders and the App Store upload commands are in `BUILD_AND_DEPLOY.md`.

## Permanent development workflow
These are the same rules as in AGENTS.md, repeated so they're never missed:
- Commit and push completed work to GitHub regularly. Unfinished work goes on a pushed `feature/…` branch, not into `main`.
- Update the documentation whenever a significant decision is made. Record new bugs and tasks.
- Maintain `CURRENT_STATE.md` after every significant session. Keep the roadmap, changelog and feature docs current.
- Record the owner's design preferences and feedback.
- Never leave important knowledge only in Claude's conversation history, and never assume Claude's memory will be there next time.
- Don't report a backup as complete until the push to `origin` is verified.
- No force-push, history rewriting or branch deletion.
