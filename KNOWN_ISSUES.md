# Known Issues and Limitations

Updated 16 Dec 2026.

## Not verified on real hardware or in the real App Store build
These are the riskiest before release. TestFlight is recommended for them.

- **Head tracking with a real camera**: direction (left and right may need flipping), Recentre and Sensitivity.
- **StoreKit**: trial start, Lifetime purchase, Restore, Redeem Code, and trial expiry stopping the wallpaper.
- **Start in the sandboxed App Store build**: the wallpaper windows and `setDesktopImageURL`.
- Shortcuts actions and the Focus filter in the Shortcuts and Focus settings. Only their metadata was checked.
- Multiple displays, rotation timing, battery pause, and the Show in menu bar off state.
- Whether the scene Flow and Breathe effects pause correctly on battery or in Low Power Mode, and how much energy they use.
- The iPhone embedded-depth path, as no test photo was available.
- The guided tour clicked through live, and the automatic relaunch after Reset.

## Quality limitations
- Photo background fill is a smooth blend, not generated detail. Fine hair against a bright sky can look slightly jagged at strong depth.
- Processing takes about 13 seconds per photo, on device.

## App Store listing and metadata
- The live App Store screenshots and build (4) show the **old indigo look**. Build 5 and `marketing/app-store/screenshots/` have the new look but aren't attached or uploaded yet.
- The **App Review notes are stale**. They say "Head (camera)" instead of "Head tracking", and don't mention that a default scene shows with no photo. Editing them makes App Store Connect require contact details first, so the owner should update them while adding those details.
- The Lifetime IAP review note mentions an "Or unlock now for £2.99" button. Since build 2 the price shown is live from StoreKit.
- The listing is English (U.K.) only.

## Housekeeping and risks
- **The GitHub repo `ryanmullenuk/VANTA` is public.** The App Store Privacy Policy and Support URLs point at `PRIVACY.md` and `SUPPORT.md` on GitHub, so making the repo private would break them. To make it private, first host those two pages elsewhere (e.g. GitHub Pages from a separate public repo, or a website), update both URLs in App Store Connect, then switch the repo to private.
- There's no XCTest target, so there are no automated tests.
- No `.storekit` configuration file exists for local StoreKit testing in Xcode.
- The direct build (`app.spatialwallpaper.mac`) and the App Store build (`com.vanta.spatial`) keep separate settings and libraries.
- Existing installs keep their saved scene choice and don't pick up new defaults. The owner's own Mac kept Tunnel · Porcelain; Reset fixes it.
- An old Xcode debug copy named "SpatialWallpaper" was once seen running alongside the installed app. Two copies would both draw wallpaper.
- The scene picker's hidden-scrollbar fix (commit 9f41858) is not in build 5.
