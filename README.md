# Spatial Wallpaper

A macOS app that turns any photo into a live, depth-layered desktop wallpaper.

- **Per-pixel depth**: Depth Anything V2 (Apple's Core ML conversion, on-device) estimates how far away every pixel is. If the photo has camera depth (iPhone Portrait, dual camera, LiDAR), it's blended in.
- **Edge refinement**: a guided filter snaps depth edges onto the photo's real edges.
- **Background fill**: a second, background-only layer is built per photo (near objects removed, filled sideways from the surrounding background). The renderer switches to it wherever the front layer would stretch across a gap.
- **Depth-parallax renderer**: a Metal shader ray-marches the depth map per screen pixel, with depth-aware zoom (near grows faster than far), a slight perspective tilt and an optional breathing zoom.
- **Motion sources**: pointer, head tracking through the webcam (Vision face detection, on-device), or a gentle drift.
- **Clock in the scene**: a Lock Screen-style clock placed at a real depth between the subject and the background.
- **Photo library**: add photos or whole folders; processing runs in the background, one at a time.
- **Rotation**: every 15 minutes, hourly, daily or at login, optionally shuffled, with a crossfade.
- **Displays**: the same photo on all displays or a different one on each.
- **Power**: pause on battery or in Low Power Mode, a 30/60/120 fps cap, and no rendering while the desktop is covered.
- Runs at desktop level under your icons, on every Space. Menu bar control, launch at login.

Requires macOS 14 or later.

## Build

```bash
./scripts/fetch-model.sh   # once: downloads the ~49 MB depth model
./scripts/build-app.sh
open "build/Spatial Wallpaper.app"
```

The app is ad-hoc signed. To share it with others you'd need a Developer ID signature and notarization.

## Layout

| File | What it does |
|---|---|
| `LayerExtractor.swift` | Depth estimation, camera depth, guided filter, background layer, clock plane |
| `SpatialView.swift` | Metal depth-parallax renderer and clock |
| `WallpaperController.swift` | Desktop-level windows, one per display, crossfades |
| `AppModel.swift` | Settings, rotation, per-display assignment, wallpaper on/off |
| `PhotoLibrary.swift` | Library storage (`~/Library/Application Support/Spatial Wallpaper/Library`), background processing queue |
| `MotionAndPower.swift` | Webcam head tracker, power/battery monitor |
| `ContentView.swift` | Main window and menu bar UI |

Debug: `SpatialWallpaper --extract <photo> <outdir>` writes the depth map; `--render` also writes frames at the pointer extremes.
