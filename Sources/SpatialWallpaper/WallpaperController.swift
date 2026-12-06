import AppKit

/// A borderless window that sits at desktop level, under the desktop icons, on every Space.
final class WallpaperWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        ignoresMouseEvents = true
        isOpaque = true
        backgroundColor = .black
        hasShadow = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// One wallpaper window per display. Changing a display's photo crossfades to the new one.
@MainActor
final class WallpaperController {
    static let shared = WallpaperController()

    /// What a display shows: a processed photo or the built-in scene.
    enum Content { case photo(SpatialLayers), scene }
    typealias Provider = @MainActor (NSScreen) -> (UUID, Content)?

    private struct Entry {
        let window: WallpaperWindow
        let itemID: UUID
        let frame: CGRect
    }

    private var entries: [String: Entry] = [:]
    private var provider: Provider?

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
    }

    func update(_ provider: @escaping Provider) {
        self.provider = provider
        sync()
    }

    func hide() {
        provider = nil
        entries.values.forEach { $0.window.orderOut(nil) }
        entries.removeAll()
    }

    private func sync() {
        guard let provider else { return }
        var seen = Set<String>()
        for screen in NSScreen.screens {
            let key = screen.displayKey
            seen.insert(key)
            guard let (itemID, content) = provider(screen) else { continue }
            let old = entries[key]
            if let old, old.itemID == itemID, old.frame == screen.frame { continue }

            let window = WallpaperWindow(screen: screen)
            let frame = CGRect(origin: .zero, size: screen.frame.size)
            switch content {
            case .photo(let layers):
                let view = SpatialView(frame: frame)
                view.layers = layers
                window.contentView = view
            case .scene:
                window.contentView = TunnelView(frame: frame)
            }

            if let old, old.frame == screen.frame {
                // New photo underneath, then fade the old one away.
                window.order(.below, relativeTo: old.window.windowNumber)
                let outgoing = old.window
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 1.2
                    outgoing.animator().alphaValue = 0
                }, completionHandler: {
                    outgoing.orderOut(nil)
                })
            } else {
                old?.window.orderOut(nil)
                window.orderFront(nil)
            }
            entries[key] = Entry(window: window, itemID: itemID, frame: screen.frame)
        }
        for (key, entry) in entries where !seen.contains(key) {
            entry.window.orderOut(nil)
            entries[key] = nil
        }
    }
}
