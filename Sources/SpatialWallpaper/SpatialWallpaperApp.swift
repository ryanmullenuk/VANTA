import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { AppModel.shared.applyDockIcon() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // Renders the paywall to a PNG (for App Review screenshots) and quits.
        if let out = ProcessInfo.processInfo.environment["VANTA_RENDER_PAYWALL"] {
            MainActor.assumeIsolated { Self.renderPaywall(to: URL(fileURLWithPath: out)) }
            return
        }
        if ProcessInfo.processInfo.environment["VANTA_STORAGE"] != nil {
            MainActor.assumeIsolated { Self.prepareScreenshot() }
        }
        #endif
        MainActor.assumeIsolated { AppModel.shared.restore() }
    }

    #if DEBUG
    /// Screenshot mode: skip the intro, add VANTA_ADD photos (colon-separated) and size the window to 1280x800.
    @MainActor private static func prepareScreenshot() {
        let env = ProcessInfo.processInfo.environment
        let model = AppModel.shared
        model.introPlayed = true
        if let scene = env["VANTA_SCENE"], let palette = ScenePalette(rawValue: scene) { model.selectScene(palette) }
        if let add = env["VANTA_ADD"], model.library.items.isEmpty {
            model.addPhotos(add.split(separator: ":").map { URL(fileURLWithPath: String($0)) })
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            for w in NSApp.windows where w.identifier?.rawValue.hasPrefix("main") == true {
                w.setFrame(NSRect(x: 40, y: 40, width: 1280, height: 800), display: true)
                w.center()
            }
        }
    }

    @MainActor private static func renderPaywall(to url: URL) {
        let host = NSHostingView(rootView: PaywallView().environmentObject(AppModel.shared))
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            Store.shared.message = nil
            window.setContentSize(host.fittingSize)
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: url)
            }
            NSApp.terminate(nil)
        }
    }
    #endif

    // Opening the app again (from Applications, Spotlight or the Dock) shows the settings window,
    // which is the way back in when both icons are hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainActor.assumeIsolated { AppModel.shared.showMainWindow() } }
        return true
    }

    // Photos dropped on the Dock icon or opened with the app.
    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { AppModel.shared.addPhotos(urls) }
    }

    // Keep the wallpaper running after the settings window is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct SpatialWallpaperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel.shared

    init() {
        // Debug: `SpatialWallpaper --extract <photo> <outdir>` writes the depth map;
        // `--render <photo> <outdir>` also writes frames at the left/right/up/down extremes.
        let args = CommandLine.arguments
        if let i = args.firstIndex(where: { $0 == "--extract" || $0 == "--render" }), args.count > i + 2 {
            do {
                let start = Date()
                let l = try LayerExtractor.extract(from: URL(fileURLWithPath: args[i + 1]))
                let out = URL(fileURLWithPath: args[i + 2])
                try ImageIOHelper.write(l.depth, to: out.appendingPathComponent("depth.png"), type: .png)
                print("ok \(l.original.width)x\(l.original.height) clockDepth=\(l.clockDepth) source=\(l.depthSource) in \(String(format: "%.2f", Date().timeIntervalSince(start)))s")
                if args[i] == "--render" {
                    let view = SpatialView(frame: CGRect(x: 0, y: 0, width: 1512, height: 945))
                    view.layers = l
                    try ImageIOHelper.write(l.backColor, to: out.appendingPathComponent("back.png"), type: .png)
                    try ImageIOHelper.write(l.backDepth, to: out.appendingPathComponent("backdepth.png"), type: .png)
                    for (name, p) in [("left", CGPoint(x: -1, y: 0)), ("right", CGPoint(x: 1, y: 0)),
                                      ("up", CGPoint(x: 0, y: 1)), ("down", CGPoint(x: 0, y: -1))] {
                        if let img = view.snapshot(size: CGSize(width: 1512, height: 945), pointer: p) {
                            try ImageIOHelper.write(img, to: out.appendingPathComponent("frame-\(name).png"), type: .png)
                        }
                    }
                }
                exit(0)
            } catch {
                print("error: \(error.localizedDescription)")
                exit(1)
            }
        }
    }

    /// MenuBarExtra writes its isInserted value back on every update. Only pass real changes through,
    /// otherwise each write republishes the settings and SwiftUI redraws forever.
    private var menuBarBinding: Binding<Bool> {
        Binding(get: { model.settings.showMenuBarIcon },
                set: { if model.settings.showMenuBarIcon != $0 { model.settings.showMenuBarIcon = $0 } })
    }

    var body: some Scene {
        Window("VANTA Spatial", id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 980, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1140, height: 760)

        MenuBarExtra("VANTA Spatial", systemImage: "square.3.layers.3d", isInserted: menuBarBinding) {
            MenuContent().environmentObject(model)
        }
    }
}
