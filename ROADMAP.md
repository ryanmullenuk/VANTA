# Roadmap

Priorities as of 16 Dec 2026. Update this whenever priorities change.

## Now: ship 1.0
1. Upload the new-look screenshots (`marketing/app-store/screenshots/`) and attach **build 5** to version 1.0. This needs the owner signed in to App Store Connect in the browser Claude uses.
2. Owner: add the App Review contact details and refresh the stale review notes (see KNOWN_ISSUES.md); publish App Privacy; decide on China mainland availability.
3. **TestFlight pass on the real App Store build**:
   - head tracking with a camera (direction, recentre, sensitivity)
   - trial, Lifetime, Restore and Redeem Code
   - Start under the sandbox
   - Shortcuts and the Focus filter
   - multiple displays and battery pause
4. Fix whatever TestFlight finds, cut build 6 if needed, and include the scroll-indicator fix.
5. Owner presses Add for Review, then Submit for Review.

## Next: after approval
- Generate the 50 "Free Lifetime - Testers" offer codes.
- Decide on hosting the privacy and support pages outside this repo, so the repo can go private.
- Add an XCTest target: settings Codable and migration, trial date maths, scene uniforms layout, palette blending.
- Add a `.storekit` configuration for local purchase testing.
- An App Preview video (head tracking in action is the hook).
- US English localisation of the listing.

## Later: ideas the owner has seen but not chosen
- Endless staircase scene, and more scenes in general (the shader makes these cheap).
- Sharper photo edges with Vision person masks; generative fill for disocclusions.
- Clock styles; widgets at depth; a depth touch-up brush; crop and position.
- Export to video or Live Photo.
- A Developer ID direct-download version with auto-updates.
- Landing page and Product Hunt launch.
