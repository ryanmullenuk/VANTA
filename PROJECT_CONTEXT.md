# Project Context

Everything a new developer or AI needs to understand **why** VANTA Spatial is the way it is. Read this first, then CURRENT_STATE.md.

## The idea

A Mac app that brings the iPhone's spatial, depth-layered Lock Screen effect to the Mac desktop, then goes further with **head tracking**, so the desktop behaves like a real window you can lean into and look around.

It started on 4 Dec 2026 as "Spatial Wallpaper": "a desktop app … where user can upload a photo and it has the spatial effect that Apple makes using the layers in a photo". The inspiration was a Windows app (ScreenPlus); nothing was copied from it. The same day the owner renamed it **VANTA Spatial** and supplied the wordmark, icon and intro video.

The defining requirement, from the owner's second message: **true multi-layer depth**, where every person and object moves at its own depth, as on iPhone. A single cut-out subject in front of a smeared background was rejected as "it just paints behind the forefront item". That decision is why the app uses a per-pixel depth model.

## Who it's for

General Mac users on the Mac App Store who want a premium, Apple-quality live wallpaper. This is inferred; the owner never stated an audience. Positioning: **"The spatial wallpaper your Mac should have come with — and it follows your head."** Head tracking is the headline feature. The owner said: "this is great and i want to push it."

## What it does today

- **Built-in head-tracked scenes**, no photos needed: Galaxy (subtle starfield, the default), Orbs, Tunnel, Rings, Grid Room, Pins. Each comes in 6 colourways plus Time of Day and Custom, with Still, Flow or Breathe effects.
- **Any photo made spatial**: on-device depth estimation, background fill behind subjects, and a depth-parallax Metal renderer.
- **Motion from head tracking** (webcam, on device), the pointer, or a gentle drift.
- A Lock Screen-style clock placed between depth layers. Per-display photos, rotation and shuffle. Power saving. A menu bar control. Shortcuts actions and a Focus filter. A first-launch guided tour. Reset to new.

See FEATURES.md for the full list.

## Business model

Free download. A **7-day free trial**, implemented as a free non-consumable IAP so it never renews or charges, then **£2.99 lifetime**, a one-time non-consumable. No subscription, no ads, no accounts, no data collection. See APP_STORE.md and DECISIONS.md.

## Owner's preferences: keep honouring these

**Look**
- The current direction is the **denotch.app** style: dark near-black violet, glass, and a violet → magenta → rose gradient. The earlier direction was a soft "CleanMyMac-like" indigo UI with floating particles, now replaced. See DESIGN_SYSTEM.md.
- **Default scene for new users: Galaxy · Midnight**, and it must stay a *subtle starfield*. The owner disliked a visible spiral galaxy and Milky Way band: "just a subtle starfield like before please".
- Scenes are chosen through **one button that opens a picker sheet**, not a wall of thumbnails.
- Show in Dock off must **really** remove the Dock tile. Both the Dock and menu bar icons can be hidden.
- First-launch tour explaining each section, re-runnable from General.

**Working rules**
- Never press **Submit for Review** or **Add for Review** in App Store Connect. The owner does that.
- Never enter the owner's personal details (name, phone, email) into App Store Connect. The App Privacy **Publish** button is the owner's attestation.
- Never enter passwords. The owner signs in, then says "Signed in, go".
- Ask before downloading files or creating keys.
- App Store screenshots use the built-in scenes or **stock photos (e.g. Pexels), never personal or family photos**.
- After code changes, reinstall the direct build (`./scripts/install.sh`) so the owner can see them.
- Ask before swapping builds or changing the listing, and verify by reloading the page afterwards.
- Avoid marketing copy that names Apple in a way that risks App Review rejection. Mentioning iPhone is fine.

## Where things stand

See **CURRENT_STATE.md**. Short version: 1.0 is fully set up in App Store Connect but not yet submitted. Build 5 (the new look) is uploaded but not attached, and the new screenshots are ready in `marketing/app-store/screenshots/`.

## Knowledge gaps

- Attachments the owner sent (screen recordings, reference images, the CleanMyMac screenshot) are not preserved. Only descriptions of them survive.
- Claude's internal reasoning wasn't recorded. Decisions here come from what was said in the conversation.
- The original conversation (4–16 Dec 2026) exists only in Claude Code's local transcript on the owner's Mac. This documentation is the portable copy of what matters.
