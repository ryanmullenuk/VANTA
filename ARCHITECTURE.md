# Architecture

VANTA Spatial is a single-target macOS app (macOS 14+), written in Swift 5 with SwiftUI for the UI, AppKit for windows, and Metal for all rendering. There is no server, no account system, and no third-party package dependencies.

## Two ways to build the same sources

| Build | How | Used for | Differences |
|---|---|---|---|
| **App Store** | `VANTA Spatial.xcodeproj`, scheme `VANTA Spatial` | Mac App Store releases | Sandboxed, StoreKit trial/lifetime purchase, App Intents metadata (Shortcuts and Focus filter) extracted by Xcode, bundle ID `com.vanta.spatial` |
| **Direct** | `swift build` via `scripts/build-app.sh` / `scripts/install.sh` | Fast local builds and installs to /Applications | Compiled with `-DDIRECT_BUILD`: StoreKit skipped, everything unlocked. Bundle ID `app.spatialwallpaper.mac`. Shortcuts and Focus filters don't appear, because SwiftPM doesn't extract App Intents metadata |
| **Debug / screenshots** | `swift build -c release -Xswiftc -DDEBUG --build-path .build-shots` | Rendering screenshots and test hooks | Enables the `VANTA_*` environment hooks and the `--scenes` CLI (see BUILD_AND_DEPLOY.md) |

The Xcode project uses **file-system-synchronised groups**, so any new `.swift` file in `Sources/SpatialWallpaper/` is picked up automatically by both builds.

## Source files (`Sources/SpatialWallpaper/`)

| File | Responsibility |
|---|---|
| `SpatialWallpaperApp.swift` | `@main` App: the main window, the menu bar extra, the app delegate, and DEBUG-only hooks (`--extract`, `--render`, `--scenes`, `VANTA_RENDER_WINDOW` off-screen window renders, `prepareScreenshot`) |
| `AppModel.swift` | The single `ObservableObject` (`AppModel.shared`). Holds `WallpaperSettings` (Codable, saved to UserDefaults key `settings`), the library, which photo or scene is showing, per-display assignments, rotation timer, launch at login, Focus filter snapshot/restore, the tour state, `resetEverything()` |
| `ContentView.swift` | The main window: sidebar, Home ("Wallpaper"), Library, Displays & Rotation, Motion, Clock, Power, General pages, the scene picker sheet, and the menu bar menu (`MenuContent`) |
| `Theme.swift` | The design system in code: colours, gradient, fonts, `SoftBackground` (base + haze + `SilkLines` + `Sparkles`), `SoftCard`, `SoftRow`, `GlowButtonStyle`, `SoftButtonStyle`, `PillPicker`, `Eyebrow`, `PageHeader` |
| `Scenes.swift` | Built-in head-tracked scenes. `SceneShape` (Galaxy/space, Orbs, Tunnel, Rings, Grid Room, Pins), `ScenePalette` (6 presets + Time of Day + Custom), `SceneEffect` (Still/Flow/Breathe), the Metal shader source string (`sceneShader`), `SceneRenderer` (shared device/pipeline, uniforms, off-screen `image()`), `TunnelView` (live MTKView), `TunnelPreview`, `SceneThumbnails` cache |
| `SpatialView.swift` | The photo depth-parallax Metal renderer and the in-scene clock |
| `LayerExtractor.swift` | Photo → layers: Depth Anything V2 (Core ML) depth, camera depth when present, guided-filter edge refinement, background-fill layer, clock plane; reads/writes `original.jpg`, `depth.png`, `back.jpg`, `backdepth.png`, `meta.json` |
| `PhotoLibrary.swift` | Library storage and a one-at-a-time background processing queue |
| `WallpaperController.swift` | One borderless desktop-level window per display (below icons, on every Space), crossfades |
| `MotionAndPower.swift` | `HeadTracker` (AVCapture + Vision face detection, on device; raw position + calibration centre and sensitivity), `PowerMonitor` (battery, Low Power Mode) |
| `Store.swift` | StoreKit 2: products `com.vanta.spatial.trial` and `com.vanta.spatial.lifetime` (both non-consumable), the 7-day trial computed from the trial transaction's `originalPurchaseDate`, restore, offer-code redemption |
| `PaywallView.swift` | Trial/unlock sheet and the sidebar `TrialBadge` |
| `Tour.swift` | First-launch guided tour: `TourStep.all` (11 steps), anchor preference key, spotlight overlay and card |
| `Intents.swift` | App Intents: `AppEnum` conformances, intents (set scene, turn on, show photos, next photo, set motion, recentre head), `VantaShortcuts`, `VantaFocusFilter` |
| `Branding.swift` | `VantaLogo` wordmark (drawn from the SVG path) and the `SplashView` intro video |
| `VantaLogoData.swift` | The wordmark's path data |

## Data and storage

- **Settings:** UserDefaults (`settings` as JSON). Other keys: `active`, `currentID`, `assignments`, `lastRotation`, `introSeen`, `loginPromptShown`, `beforeFocus`, `tourSeen`, `migratedToLibrary`.
- **Library:** `~/Library/Application Support/Spatial Wallpaper/Library/<id>/`, or the sandbox container equivalent in the App Store build. Each photo gets its own folder holding the processed layers listed above. Imported photos are copied in, so they survive a restart under the sandbox.
- **Depth model:** `Models/DepthAnythingV2SmallF16.mlpackage`, compiled to `.mlmodelc`. It is **not in git** (95 MB) and is downloaded by `scripts/fetch-model.sh` from Hugging Face (`apple/coreml-depth-anything-v2-small`, Apache-2.0). Both builds bundle it from `Models/`.
- **No network use and no analytics.** Camera frames are processed in memory only.

## Scene shader

The scenes are one fragment shader compiled at runtime from a Swift string. It has to match the Swift `SceneUniforms` byte for byte:

```
struct U { float3 eye; float aspect; float3 surface; float phase; float3 deep; float stepDepth;
           float4 glow; float ratio; int steps; int shape; float time; }
```

- Shape indices: tunnel 0, rings 1, grid 2, pins 3, space (Galaxy) 4, orbs 5. The UI order is different: Galaxy, Orbs, Tunnel, Rings, Grid Room, Pins.
- `phase = -1` means no ripple or float, used for pins and orbs when the effect is Still or Breathe. Breathe modulates `stepDepth`.
- Fog constant per shape: 0.30 by default, 0.24 for grid, 0.9 for pins, 0.14 for orbs.
- Thumbnails are rendered off screen (`MTLTexture` with `.managed` storage plus a blit synchronise, then `CGImage`) and cached in `SceneThumbnails`. The cache is cleared above 150 entries.
- Time of Day blends midnight → sunset → porcelain → sunset → midnight by hour. `TunnelView` redraws once a minute so the colours keep up.

## Head tracking pipeline

`HeadTracker` keeps the **raw** face position. `latest(maxAge:)` returns `(raw − centre) × 2.2 × sensitivity`. The centre comes from `recenterHead()`, which calibrates to where you sit now. Sensitivity is a setting from 0.4 to 2.

## Rendering cost controls

Frame-rate cap (30/60/120). Rendering pauses when the desktop is covered, on battery, or in Low Power Mode (each configurable). `SoftBackground` animations (silk lines and sparkles) pause when `animationPaused` or Reduce Motion is on.
