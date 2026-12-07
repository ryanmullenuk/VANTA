import AppIntents
import Foundation

// Shortcuts actions and a Focus filter, so the wallpaper can change with automations and Focus modes.

// MARK: - Values Shortcuts can pick from

extension SceneShape: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Scene" }
    static var caseDisplayRepresentations: [SceneShape: DisplayRepresentation] {
        [.orbs: "Orbs", .tunnel: "Tunnel", .rings: "Rings", .grid: "Grid Room", .pins: "Pins", .space: "Deep Space"]
    }
}

extension ScenePalette: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Colour" }
    static var caseDisplayRepresentations: [ScenePalette: DisplayRepresentation] {
        [.porcelain: "Porcelain", .midnight: "Midnight", .neon: "Neon", .sunset: "Sunset", .mint: "Mint",
         .graphite: "Graphite", .timeOfDay: "Time of Day", .custom: "Custom"]
    }
}

extension SceneEffect: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Effect" }
    static var caseDisplayRepresentations: [SceneEffect: DisplayRepresentation] {
        [.still: "Still", .flow: "Flow", .breathe: "Breathe"]
    }
}

extension MotionSource: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Motion" }
    static var caseDisplayRepresentations: [MotionSource: DisplayRepresentation] {
        [.pointer: "Pointer", .head: "Head Tracking", .drift: "Gentle Drift"]
    }
}

// MARK: - Actions

struct SetSceneIntent: AppIntent {
    static var title: LocalizedStringResource { "Set Spatial Scene" }
    static var description: IntentDescription { "Shows a built-in head-tracked scene as your wallpaper." }

    @Parameter(title: "Scene") var shape: SceneShape?
    @Parameter(title: "Colour") var palette: ScenePalette?
    @Parameter(title: "Effect") var effect: SceneEffect?

    static var parameterSummary: some ParameterSummary {
        Summary("Show the \(\.$shape) scene in \(\.$palette)") { \.$effect }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        if let effect { model.settings.sceneEffect = effect }
        model.selectScene(palette, shape: shape)
        if !model.isActive { model.setActive(true) }
        return .result()
    }
}

struct TurnOnWallpaperIntent: AppIntent {
    static var title: LocalizedStringResource { "Turn Spatial Wallpaper On or Off" }
    static var description: IntentDescription { "Starts or stops the VANTA Spatial wallpaper." }

    @Parameter(title: "On", default: true) var on: Bool

    static var parameterSummary: some ParameterSummary { Summary("Turn spatial wallpaper \(\.$on)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.setActive(on)
        return .result()
    }
}

struct ShowPhotosIntent: AppIntent {
    static var title: LocalizedStringResource { "Show My Photos" }
    static var description: IntentDescription { "Switches the wallpaper from a scene back to your photos." }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        if let id = model.currentID ?? model.library.readyItems.first?.id { model.select(id) }
        return .result()
    }
}

struct NextPhotoIntent: AppIntent {
    static var title: LocalizedStringResource { "Next Spatial Photo" }
    static var description: IntentDescription { "Moves on to the next photo in your VANTA Spatial library." }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.advance()
        return .result()
    }
}

struct SetMotionIntent: AppIntent {
    static var title: LocalizedStringResource { "Set Spatial Motion" }
    static var description: IntentDescription { "Chooses what moves the scene: your head, the pointer or a gentle drift." }

    @Parameter(title: "Follow") var source: MotionSource

    static var parameterSummary: some ParameterSummary { Summary("Follow \(\.$source)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.settings.motionSource = source
        return .result()
    }
}

struct RecenterHeadIntent: AppIntent {
    static var title: LocalizedStringResource { "Recentre Head Tracking" }
    static var description: IntentDescription { "Makes where you're sitting now the middle of the view." }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.recenterHead()
        return .result()
    }
}

struct VantaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SetSceneIntent(), phrases: ["Change scene in \(.applicationName)", "Set \(.applicationName) scene"],
                    shortTitle: "Set Scene", systemImageName: "square.3.layers.3d")
        AppShortcut(intent: TurnOnWallpaperIntent(), phrases: ["Turn on \(.applicationName)", "Start \(.applicationName)"],
                    shortTitle: "Turn On or Off", systemImageName: "power")
        AppShortcut(intent: NextPhotoIntent(), phrases: ["Next photo in \(.applicationName)"],
                    shortTitle: "Next Photo", systemImageName: "forward")
        AppShortcut(intent: RecenterHeadIntent(), phrases: ["Recentre \(.applicationName)", "Recenter \(.applicationName)"],
                    shortTitle: "Recentre", systemImageName: "scope")
    }
}

// MARK: - Focus filter

/// Pick a scene (or turn the wallpaper off) for each Focus. When the Focus ends, the previous wallpaper comes back.
struct VantaFocusFilter: SetFocusFilterIntent {
    static var title: LocalizedStringResource { "Set Spatial Wallpaper" }
    static var description: IntentDescription? { "Choose a scene for this Focus, or turn the wallpaper off." }

    @Parameter(title: "Scene") var shape: SceneShape?
    @Parameter(title: "Colour") var palette: ScenePalette?
    @Parameter(title: "Effect") var effect: SceneEffect?
    @Parameter(title: "Turn Off Wallpaper", default: false) var turnOff: Bool

    var displayRepresentation: DisplayRepresentation {
        if turnOff { return "Wallpaper off" }
        let parts = [shape.map { SceneShape.caseDisplayRepresentations[$0]?.title }, palette.map { ScenePalette.caseDisplayRepresentations[$0]?.title }]
            .compactMap { $0 ?? nil }.map { String(localized: $0) }
        return DisplayRepresentation(title: parts.isEmpty ? "No change" : "\(parts.joined(separator: ", "))")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        if turnOff || shape != nil || palette != nil || effect != nil {
            model.focusBegan()
            if turnOff {
                model.setActive(false)
            } else {
                if let effect { model.settings.sceneEffect = effect }
                model.selectScene(palette, shape: shape)
                if !model.isActive { model.setActive(true) }
            }
        } else {
            // The Focus ended: the system calls the filter again with empty values.
            model.focusEnded()
        }
        return .result()
    }
}
