# Build and Deploy

## Requirements

- A Mac running macOS 14 or later with **Xcode 16+**. Builds so far used the current Xcode on macOS 27, with Swift tools 5.10+.
- The depth model, which is not in git: run `./scripts/fetch-model.sh` once. It downloads about 49 MB from Hugging Face into `Models/`, and the build compiles it to `.mlmodelc`.
- For App Store builds: membership of Apple Developer team `82XX49T84C`, signed in under Xcode → Settings → Accounts. Signing is **automatic**, so Xcode creates the certificates and profiles.

There are no API keys, `.env` files or backend services. See `.env.example` for confirmation.

## Fresh machine setup

```bash
git clone git@github.com:ryanmullenuk/VANTA.git
cd VANTA
./scripts/fetch-model.sh
swift build                      # quick compile check
./scripts/install.sh             # builds the DIRECT version and installs to /Applications
```

`install.sh` doesn't pin the app to the Dock. Pass `--pin` if you want it there.

## The three builds

```bash
# 1. Direct build (no StoreKit, everything unlocked); install to /Applications
./scripts/install.sh

# 2. Compile check of the direct build without installing
swift build -c release -Xswiftc -DDIRECT_BUILD --build-path .build-direct-check

# 3. Debug build with screenshot and test hooks
swift build -c release -Xswiftc -DDEBUG --build-path .build-shots
```

## Screenshots and visual testing (DEBUG build only)

The screen can be locked and Metal windows don't capture well, so screenshots are rendered **off screen**. Launch the binary with environment variables:

| Variable | Effect |
|---|---|
| `VANTA_STORAGE=<dir>` | Use a throwaway library folder (start with an empty one for a clean state) |
| `VANTA_PAGE` | Start page: `home`, `library`, `displays`, `motion`, `clock`, `power`, `general` |
| `VANTA_SHAPE` | `space` (Galaxy), `orbs`, `tunnel`, `rings`, `grid`, `pins` |
| `VANTA_SCENE` | Palette: `porcelain`, `midnight`, `neon`, `sunset`, `mint`, `graphite`, `timeOfDay`, `custom` |
| `VANTA_LOOK=x,y` | Fixed viewing angle for the scene preview |
| `VANTA_TOUR=<n>` | Show tour step n |
| `VANTA_PICKER=1` | Show the scene picker sheet |
| `VANTA_RENDER_WINDOW=<out.png>` | Render the window off screen at 2560×1600 to a PNG, then quit (scene previews are drawn as stills) |
| `VANTA_RESET_TEST` | Exercise the reset flow |

Example. The settings suite must be cleared before each run:

```bash
defaults delete com.vanta.spatial.screenshots
VANTA_STORAGE=/tmp/empty VANTA_PAGE=home VANTA_SHAPE=space VANTA_SCENE=midnight VANTA_LOOK=0.55,0.3 \
VANTA_RENDER_WINDOW=/tmp/galaxy.png .build-shots/release/SpatialWallpaper
```

In zsh, split a variable holding several `KEY=value` words with `${=VAR}`.

Other CLI tools:
- `SpatialWallpaper --scenes <outdir> [x y]` renders every shape and palette to PNGs.
- `SpatialWallpaper --extract <photo> <outdir>` writes the depth layers.
- `--render` writes frames at the pointer extremes.

The current App Store screenshots were made this way and are in `marketing/app-store/screenshots/`.

## Tests

There is no XCTest target yet. Verification so far has been:
- compile checks of all three builds;
- off-screen renders of each page, scene and tour step, checked by eye;
- manual use of the installed app.

Adding unit tests (settings migration, trial maths, scene uniforms layout) is on the roadmap.

## Releasing to the Mac App Store

1. Bump **`CURRENT_PROJECT_VERSION`** (the build number) in `VANTA Spatial.xcodeproj/project.pbxproj`, in both configurations. `MARKETING_VERSION` stays `1.0` until 1.0 is live.
2. Archive and upload from the command line. `ExportOptions.plist` contains no secrets; recreate it as below.

```bash
cat > /tmp/ExportOptions.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>teamID</key><string>82XX49T84C</string>
<key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
EOF
xcodebuild -project "VANTA Spatial.xcodeproj" -scheme "VANTA Spatial" -configuration Release \
  -destination "generic/platform=macOS" -archivePath /tmp/VANTA.xcarchive -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath /tmp/VANTA.xcarchive -exportOptionsPlist /tmp/ExportOptions.plist \
  -exportPath /tmp/export -allowProvisioningUpdates
```

You can also use Xcode: Product → Archive, then Distribute App → App Store Connect → Upload.

3. Wait 10–30 minutes for processing. In App Store Connect, open the macOS app → version → Build, remove the old build, add the new one, and Save.
4. Submitting for review is done **by the owner only**.

To check App Intents metadata after an Xcode build: `Metadata.appintents` should list 7 actions, 4 enums and 4 auto shortcuts.

## Signing and secrets (never commit)

| Item | Where it lives | How to restore |
|---|---|---|
| Apple ID / developer account | The owner's Apple account, team `82XX49T84C` | Sign in under Xcode → Settings → Accounts |
| Distribution certificate and private key | The owner's login keychain (created by automatic signing) | Xcode recreates them on a new Mac, or export a `.p12` from Keychain Access and store it in a password manager |
| Provisioning profiles | Apple's servers, managed automatically | `-allowProvisioningUpdates` regenerates them |
| App Store Connect access | The owner's Apple account | — |
| GitHub push access | SSH key on the owner's Mac (`origin` is `git@github.com:ryanmullenuk/VANTA.git`) | Add a new SSH key to GitHub |
