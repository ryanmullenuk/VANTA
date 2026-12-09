import AppKit
import Combine
import ServiceManagement
import UniformTypeIdentifiers

enum MotionSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case pointer, head, drift
    var id: Self { self }
    var label: String {
        switch self {
        case .pointer: return "Pointer"
        case .head: return "Head tracking"
        case .drift: return "Gentle drift"
        }
    }
}

enum RotationInterval: Int, Codable, CaseIterable, Identifiable {
    case never = 0, quarterHour = 15, hourly = 60, daily = 1440, login = -1
    var id: Self { self }
    var label: String {
        switch self {
        case .never: return "Never"
        case .quarterHour: return "Every 15 minutes"
        case .hourly: return "Every hour"
        case .daily: return "Every day"
        case .login: return "At login"
        }
    }
}

enum DisplayMode: String, Codable, CaseIterable, Identifiable {
    case same, different
    var id: Self { self }
}

struct WallpaperSettings: Codable, Equatable {
    // Motion
    var motionSource: MotionSource = .pointer
    var intensity: Double = 0.6
    /// Depth that stays still while everything else moves (0 = far, 1 = near).
    var focus: Double = 0.5
    var zoomTilt: Bool = true
    var breathing: Bool = false
    var idleMotion: Bool = true
    /// Head tracking: how far the scene moves for a given head movement, and where "straight ahead" is.
    var headSensitivity: Double = 1.0
    var headCenter: CGPoint = .zero
    // Clock
    var showClock: Bool = true
    var clockScale: Double = 1.0
    var clockPosition: Double = 0.0
    /// Nudges the automatic clock depth nearer (+) or farther (-).
    var clockDepthBias: Double = 0
    // Library
    var rotation: RotationInterval = .never
    var shuffle: Bool = false
    var displayMode: DisplayMode = .same
    // Power
    var pauseOnBattery: Bool = false
    var pauseInLowPower: Bool = true
    var frameRate: Int = 60
    /// Play the intro every time the window opens (it always plays on the very first launch).
    var showIntro = false
    // Wallpaper content: the built-in head-tracked scene is the default until a photo is chosen.
    var wallpaperKind: WallpaperKind = .scene
    var sceneShape: SceneShape = .space
    var scenePalette: ScenePalette = .midnight
    var customColors = CustomSceneColors()
    var sceneEffect: SceneEffect = .still
    var showDockIcon = true
    var showMenuBarIcon = true

    /// Decodes saved settings, filling anything missing (from older versions) with defaults.
    static func load(_ data: Data?) -> WallpaperSettings {
        guard let data,
              let defaults = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(WallpaperSettings())) as? [String: Any],
              let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let merged = try? JSONSerialization.data(withJSONObject: defaults.merging(saved) { $1 }),
              let settings = try? JSONDecoder().decode(WallpaperSettings.self, from: merged)
        else { return WallpaperSettings() }
        return settings
    }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let library: PhotoLibrary
    let power = PowerMonitor()

    /// The photo shown in the preview.
    @Published var selectedID: UUID?
    /// The wallpaper photo (same-on-all-displays mode, and the base for rotation).
    @Published private(set) var currentID: UUID?
    /// Per-display photos (different-on-each-display mode), keyed by NSScreen.displayKey.
    @Published private(set) var assignments: [String: UUID] = [:]
    @Published private(set) var isActive = false
    /// Shown when the wallpaper needs the trial or lifetime unlock.
    @Published var showPaywall = false
    @Published var errorMessage: String?
    /// The intro animation plays once per launch.
    var introPlayed = false
    /// True until the intro has been seen once on this Mac.
    var isFirstLaunch: Bool { !defaults.bool(forKey: "introSeen") }
    func markIntroSeen() { defaults.set(true, forKey: "introSeen") }
    /// The scene picker sheet.
    @Published var showScenePicker = false
    /// The guided tour's current step, or nil when it isn't showing.
    @Published var tourStep: Int?
    var tourSeen: Bool { defaults.bool(forKey: "tourSeen") }
    func startTour() { tourStep = 0 }
    func endTour() {
        tourStep = nil
        defaults.set(true, forKey: "tourSeen")
    }
    /// Asks once, after the first unlock, whether to open at login (needs the user's consent).
    @Published var showLoginPrompt = false
    func accessGranted() {
        guard !defaults.bool(forKey: "loginPromptShown"), !launchAtLogin else { return }
        defaults.set(true, forKey: "loginPromptShown")
        // Wait for the paywall sheet to finish closing before showing the alert.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.showLoginPrompt = true }
    }
    @Published var previewVisible = false { didSet { updateHeadTracking() } }
    @Published var settings: WallpaperSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: Keys.settings) }
            NotificationCenter.default.post(name: .spatialSettingsChanged, object: nil)
            if settings.displayMode != oldValue.displayMode { refreshWallpaper() }
            if settings.rotation != oldValue.rotation { defaults.set(Date(), forKey: Keys.lastRotation) }
            if settings.showDockIcon != oldValue.showDockIcon { applyDockIcon() }
            if settings.wallpaperKind != oldValue.wallpaperKind { refreshWallpaper() }
            if settings.headCenter != oldValue.headCenter || settings.headSensitivity != oldValue.headSensitivity {
                HeadTracker.shared.calibrate(center: settings.headCenter, sensitivity: settings.headSensitivity)
            }
            updateHeadTracking()
        }
    }

    /// Makes where your head is right now the middle of the view. Returns false if no face is in view.
    @discardableResult
    func recenterHead() -> Bool {
        guard let raw = HeadTracker.shared.latestRaw() else {
            errorMessage = "Couldn't see your face. Sit where you normally do, facing the screen, and try again."
            return false
        }
        errorMessage = nil
        settings.headCenter = raw
        return true
    }

    private enum Keys {
        static let settings = "settings"
        static let active = "active"
        static let current = "currentID"
        static let assignments = "assignments"
        static let lastRotation = "lastRotation"
        static let migrated = "migratedToLibrary"
    }

    private let defaults: UserDefaults
    private let storage: URL
    private var cancellables = Set<AnyCancellable>()
    private var rotationTimer: Timer?
    private var headTrackingOn = false

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var storage = base.appendingPathComponent("Spatial Wallpaper", isDirectory: true)
        var defaults = UserDefaults.standard
        #if DEBUG
        // Screenshot mode: a separate library and settings, so real photos never appear.
        if let path = ProcessInfo.processInfo.environment["VANTA_STORAGE"] {
            storage = URL(fileURLWithPath: path, isDirectory: true)
            defaults = UserDefaults(suiteName: "com.vanta.spatial.screenshots") ?? .standard
        }
        #endif
        self.storage = storage
        self.defaults = defaults
        try? FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        library = PhotoLibrary(root: storage.appendingPathComponent("Library", isDirectory: true))
        settings = WallpaperSettings.load(defaults.data(forKey: Keys.settings))
        currentID = defaults.string(forKey: Keys.current).flatMap(UUID.init(uuidString:))
        if let data = defaults.data(forKey: Keys.assignments),
           let saved = try? JSONDecoder().decode([String: UUID].self, from: data) {
            assignments = saved
        }

        library.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        power.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        library.onItemReady = { [weak self] id in self?.itemReady(id) }
        power.onChange = { [weak self] in self?.powerChanged() }
        HeadTracker.shared.calibrate(center: settings.headCenter, sensitivity: settings.headSensitivity)
    }

    var animationPaused: Bool {
        (settings.pauseOnBattery && power.onBattery) || (settings.pauseInLowPower && power.lowPower)
    }

    var selectedLayers: SpatialLayers? { selectedID.flatMap { library.layers(for: $0) } }

    // MARK: - Lifecycle

    /// Shows or hides the Dock icon. Hiding it makes VANTA Spatial an "accessory" app: no Dock icon,
    /// no app menu, but windows and the wallpaper keep working.
    func applyDockIcon() {
        let policy: NSApplication.ActivationPolicy = settings.showDockIcon ? .regular : .accessory
        #if DIRECT_BUILD
        if !settings.showDockIcon { Self.unpinFromDock() }
        #endif
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        // Changing policy deactivates the app; bring the settings window back to the front.
        DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
    }

    #if DIRECT_BUILD
    /// A pinned ("Keep in Dock") tile stays even when the app hides its icon, so take it out of the Dock too.
    /// Only possible outside the App Store sandbox; App Store users unpin it from the Dock's own menu.
    private static func unpinFromDock() {
        let dock = "com.apple.dock" as CFString
        guard let apps = CFPreferencesCopyAppValue("persistent-apps" as CFString, dock) as? [[String: Any]] else { return }
        let path = Bundle.main.bundleURL.standardizedFileURL.path
        let bundleID = Bundle.main.bundleIdentifier
        let kept = apps.filter { tile in
            let data = tile["tile-data"] as? [String: Any]
            if let id = data?["bundle-identifier"] as? String, id == bundleID { return false }
            if let url = (data?["file-data"] as? [String: Any])?["_CFURLString"] as? String,
               let tileURL = URL(string: url), tileURL.standardizedFileURL.path == path { return false }
            return true
        }
        guard kept.count != apps.count else { return }
        CFPreferencesSetAppValue("persistent-apps" as CFString, kept as CFArray, dock)
        CFPreferencesAppSynchronize(dock)
        let killall = Process()
        killall.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        killall.arguments = ["Dock"]
        try? killall.run()
    }
    #endif

    /// Set by the UI so the app can reopen its window when there is no Dock or menu bar icon.
    var openMainWindow: (() -> Void)?

    func showMainWindow() {
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true || $0.title == "VANTA Spatial" }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func restore() {
        // Stop the wallpaper if the trial runs out or a purchase is refunded.
        Store.shared.onAccessChange = { [weak self] in
            guard let self else { return }
            let store = Store.shared
            if store.checked && !store.hasAccess && self.isActive {
                self.setActive(false)
                self.showPaywall = true
            }
        }
        migrateSinglePhoto()
        if let c = currentID, library.item(c) == nil { currentID = nil }
        if currentID == nil { currentID = library.readyItems.first?.id }
        selectedID = currentID ?? library.items.first?.id
        if defaults.bool(forKey: Keys.active) {
            if settings.rotation == .login { advance() }
            setActive(true)
        }
        startRotationTimer()
        updateHeadTracking()
    }

    /// Version 1 kept a single photo in the app's folder; bring it into the library.
    private func migrateSinglePhoto() {
        guard !defaults.bool(forKey: Keys.migrated) else { return }
        defaults.set(true, forKey: Keys.migrated)
        let old = storage.appendingPathComponent("original.jpg")
        if library.items.isEmpty, FileManager.default.fileExists(atPath: old.path) {
            selectedID = library.add([old]).first
        }
    }

    // MARK: - Library

    func addPhotos(_ urls: [URL]) {
        let ids = library.add(urls)
        guard let first = ids.first else {
            errorMessage = "No images were found there."
            return
        }
        errorMessage = nil
        selectedID = first
        settings.wallpaperKind = .photo
    }

    func choosePhotos() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.message = "Choose photos. People, pets and scenes with clear depth work best."
        if panel.runModal() == .OK { addPhotos(panel.urls) }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose a folder. Every photo in it will be added."
        if panel.runModal() == .OK { addPhotos(panel.urls) }
    }

    var showsScene: Bool { settings.wallpaperKind == .scene || library.readyItems.isEmpty }

    /// Uses the built-in scene, optionally changing its shape or colours.
    func selectScene(_ palette: ScenePalette? = nil, shape: SceneShape? = nil) {
        if let palette { settings.scenePalette = palette }
        if let shape { settings.sceneShape = shape }
        settings.wallpaperKind = .scene
        refreshWallpaper()
    }

    func select(_ id: UUID) {
        settings.wallpaperKind = .photo
        selectedID = id
        if settings.displayMode == .same, library.isReady(id) { setCurrent(id) }
    }

    func remove(_ id: UUID) {
        library.remove(id)
        if currentID == id { setCurrent(library.readyItems.first?.id) }
        if selectedID == id { selectedID = currentID ?? library.items.first?.id }
        assignments = assignments.filter { $0.value != id }
        saveAssignments()
        refreshWallpaper()
    }

    private func itemReady(_ id: UUID) {
        let currentMissing = currentID.map { !library.isReady($0) } ?? true
        if currentMissing || (settings.displayMode == .same && selectedID == id) {
            setCurrent(id)
        } else {
            refreshWallpaper()
        }
    }

    private func setCurrent(_ id: UUID?) {
        currentID = id
        defaults.set(id?.uuidString, forKey: Keys.current)
        refreshWallpaper()
    }

    // MARK: - Displays

    func itemID(for screen: NSScreen) -> UUID? {
        let ready = library.readyItems.map(\.id)
        guard !ready.isEmpty else { return nil }
        let base = currentID.flatMap { ready.contains($0) ? $0 : nil } ?? ready[0]
        guard settings.displayMode == .different else { return base }
        if let assigned = assignments[screen.displayKey], ready.contains(assigned) { return assigned }
        // Default: consecutive photos across displays.
        let index = NSScreen.screens.firstIndex(of: screen) ?? 0
        let start = ready.firstIndex(of: base) ?? 0
        return ready[(start + index) % ready.count]
    }

    func assign(_ id: UUID, to screen: NSScreen) {
        assignments[screen.displayKey] = id
        saveAssignments()
        refreshWallpaper()
    }

    private func saveAssignments() {
        defaults.set(try? JSONEncoder().encode(assignments), forKey: Keys.assignments)
    }

    // MARK: - Wallpaper

    func setActive(_ on: Bool) {
        let store = Store.shared
        if on && store.checked && !store.hasAccess {
            showPaywall = true
            return
        }
        isActive = on
        defaults.set(on, forKey: Keys.active)
        if on { refreshWallpaper() } else { WallpaperController.shared.hide() }
        updateHeadTracking()
    }

    func refreshWallpaper() {
        guard isActive else { return }
        if showsScene {
            WallpaperController.shared.update { _ in (builtInSceneID, .scene) }
            return
        }
        WallpaperController.shared.update { [weak self] screen in
            guard let self, let id = self.itemID(for: screen), let layers = self.library.layers(for: id) else { return nil }
            return (id, .photo(layers))
        }
        // Match the system wallpaper so login, Mission Control and app-off states look the same.
        for screen in NSScreen.screens where !showsScene {
            if let id = itemID(for: screen) {
                try? NSWorkspace.shared.setDesktopImageURL(library.originalURL(id), for: screen, options: [:])
            }
        }
    }

    // MARK: - Focus

    /// What the wallpaper looked like before a Focus filter changed it.
    private struct BeforeFocus: Codable {
        var kind: WallpaperKind, shape: SceneShape, palette: ScenePalette, effect: SceneEffect, active: Bool
    }

    /// Remembers the wallpaper before a Focus changes it (only the first time, if Focus modes switch directly).
    func focusBegan() {
        guard defaults.data(forKey: "beforeFocus") == nil else { return }
        let before = BeforeFocus(kind: settings.wallpaperKind, shape: settings.sceneShape, palette: settings.scenePalette,
                                 effect: settings.sceneEffect, active: isActive)
        defaults.set(try? JSONEncoder().encode(before), forKey: "beforeFocus")
    }

    /// Puts the wallpaper back how it was before the Focus.
    func focusEnded() {
        guard let data = defaults.data(forKey: "beforeFocus"),
              let before = try? JSONDecoder().decode(BeforeFocus.self, from: data) else { return }
        defaults.removeObject(forKey: "beforeFocus")
        settings.sceneShape = before.shape
        settings.scenePalette = before.palette
        settings.sceneEffect = before.effect
        settings.wallpaperKind = before.kind
        if before.active != isActive { setActive(before.active) } else { refreshWallpaper() }
    }

    // MARK: - Rotation

    func advance() {
        let ready = library.readyItems.map(\.id)
        guard ready.count > 1 else { return }
        settings.wallpaperKind = .photo
        func next(after id: UUID?) -> UUID {
            if settings.shuffle { return ready.filter { $0 != id }.randomElement() ?? ready[0] }
            let i = id.flatMap { ready.firstIndex(of: $0) } ?? -1
            return ready[(i + 1) % ready.count]
        }
        if settings.displayMode == .different {
            for screen in NSScreen.screens { assignments[screen.displayKey] = next(after: itemID(for: screen)) }
            saveAssignments()
        }
        currentID = next(after: currentID)
        defaults.set(currentID?.uuidString, forKey: Keys.current)
        if settings.displayMode == .same { selectedID = currentID }
        defaults.set(Date(), forKey: Keys.lastRotation)
        refreshWallpaper()
    }

    private func startRotationTimer() {
        rotationTimer?.invalidate()
        rotationTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkRotation() }
        }
    }

    private func checkRotation() {
        guard isActive, settings.rotation.rawValue > 0, !showsScene else { return }
        let last = defaults.object(forKey: Keys.lastRotation) as? Date ?? .distantPast
        if Date().timeIntervalSince(last) >= Double(settings.rotation.rawValue) * 60 { advance() }
    }

    // MARK: - Motion & power

    private func powerChanged() {
        NotificationCenter.default.post(name: .spatialSettingsChanged, object: nil)
        updateHeadTracking()
    }

    private func updateHeadTracking() {
        let want = settings.motionSource == .head && !animationPaused && (isActive || previewVisible)
        guard want != headTrackingOn else { return }
        headTrackingOn = want
        if want {
            HeadTracker.shared.start { [weak self] error in
                guard let error else { return }
                Task { @MainActor in
                    self?.errorMessage = error
                    self?.headTrackingOn = false
                }
            }
        } else {
            HeadTracker.shared.stop()
        }
    }

    // MARK: - Reset

    /// Puts VANTA Spatial back to how it was when first installed: removes its copies of your photos and every
    /// setting, then reopens it so the intro plays. The free trial and purchase are kept by the App Store.
    func resetEverything() {
        setActive(false)
        for item in library.items { library.remove(item.id) }
        if launchAtLogin { launchAtLogin = false }
        for key in [Keys.settings, Keys.active, Keys.current, Keys.assignments, Keys.lastRotation,
                    "introSeen", "loginPromptShown", "beforeFocus", "tourSeen"] {
            defaults.removeObject(forKey: key)
        }
        defaults.set(true, forKey: Keys.migrated)   // don't re-import the old version-1 photo
        assignments = [:]
        currentID = nil
        selectedID = nil
        errorMessage = nil
        showPaywall = false
        settings = WallpaperSettings()
        introPlayed = false
        tourStep = nil

        // Reopen as a fresh launch (only possible from the installed app, not a development build).
        let app = Bundle.main.bundleURL
        guard app.pathExtension == "app" else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: app, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    // MARK: - Login item

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                errorMessage = "Couldn't change Launch at Login: \(error.localizedDescription)"
            }
            objectWillChange.send()
        }
    }
}
