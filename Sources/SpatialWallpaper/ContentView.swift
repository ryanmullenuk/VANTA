import SwiftUI
import UniformTypeIdentifiers

struct SpatialPreview: NSViewRepresentable {
    let layers: SpatialLayers

    func makeNSView(context: Context) -> SpatialView {
        let view = SpatialView(frame: .zero)
        view.layers = layers
        return view
    }

    func updateNSView(_ view: SpatialView, context: Context) {
        view.layers = layers
    }
}

enum Page: String, CaseIterable, Identifiable {
    case home, library, displays, motion, clock, power, general
    var id: Self { self }

    var title: String {
        switch self {
        case .home: return "VANTA Spatial"
        case .library: return "Library"
        case .displays: return "Displays & Rotation"
        case .motion: return "Motion"
        case .clock: return "Clock"
        case .power: return "Power"
        case .general: return "General"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "square.3.layers.3d"
        case .library: return "photo.on.rectangle.angled"
        case .displays: return "display.2"
        case .motion: return "move.3d"
        case .clock: return "clock"
        case .power: return "leaf"
        case .general: return "gearshape"
        }
    }
}

struct ContentView: View {
    #if DEBUG
    static var startPage: Page { Page(rawValue: ProcessInfo.processInfo.environment["VANTA_PAGE"] ?? "") ?? .home }
    #else
    static let startPage: Page = .home
    #endif
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var page: Page = ContentView.startPage
    @State private var showSplash = false
    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(page: $page)
                .frame(width: 232)
            ZStack {
                switch page {
                case .home: HomePage(page: $page)
                case .library: LibraryPage()
                case .displays: DisplaysPage()
                case .motion: MotionPage()
                case .clock: ClockPage()
                case .power: PowerPage()
                case .general: GeneralPage()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.18), value: page)
        }
        .background(SoftBackground())
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.brand, style: StrokeStyle(lineWidth: 2.5, dash: [10, 7]))
                    .padding(10)
                    .shadow(color: Theme.magenta.opacity(0.6), radius: 10)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.addPhotos(urls)
            return !urls.isEmpty
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if showSplash {
                SplashView {
                    withAnimation(.easeInOut(duration: 0.7)) { showSplash = false }
                    if !model.tourSeen {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if model.tourStep == nil && !model.tourSeen { model.startTour() } }
                    }
                }
                .transition(.opacity)
            }
        }
        .overlayPreferenceValue(TourAnchorKey.self) { anchors in
            GeometryReader { proxy in
                if let index = model.tourStep, !showSplash, TourStep.all.indices.contains(index) {
                    let step = TourStep.all[index]
                    TourOverlay(index: index, target: step.anchor.flatMap { anchors[$0] }.map { proxy[$0] }, size: proxy.size)
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.tourStep == nil)
        .onChange(of: model.tourStep, initial: true) { _, step in
            if let step, TourStep.all.indices.contains(step) { page = TourStep.all[step].page }
        }
        .sheet(isPresented: $model.showPaywall) { PaywallView().environmentObject(model) }
        .sheet(isPresented: $model.showScenePicker) { ScenePickerSheet().environmentObject(model) }
        .alert("Keep your spatial desktop after a restart?", isPresented: $model.showLoginPrompt) {
            Button("Open at Login") { model.launchAtLogin = true }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("VANTA Spatial can open automatically when you log in, so your wallpaper is always there. You can change this any time in General.")
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            model.previewVisible = true
            model.openMainWindow = { [openWindow] in openWindow(id: "main") }
            if (model.settings.showIntro || model.isFirstLaunch) && !model.introPlayed && SplashView.videoURL != nil {
                model.introPlayed = true
                model.markIntroSeen()
                showSplash = true
            } else if !model.tourSeen && model.tourStep == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if model.tourStep == nil && !model.tourSeen { model.startTour() } }
            }
        }
        .onDisappear { model.previewVisible = false }
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            VantaLogo(height: 21)
                .padding(.leading, 12)
                .padding(.top, 40)
                .padding(.bottom, 20)

            row(.home)
            header("Photos")
            row(.library, badge: model.library.pending.isEmpty ? nil : "\(model.library.pending.count)")
            row(.displays)
            header("Customise")
            row(.motion)
            row(.clock)
            header("System")
            row(.power)
            row(.general)
            Spacer()
            TrialBadge()
            status
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .background(Color.black.opacity(0.35))
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.cardStroke).frame(width: 1) }
    }

    private func header(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .kerning(1.3)
            .foregroundStyle(Theme.tertiary)
            .padding(.leading, 12)
            .padding(.top, 18)
            .padding(.bottom, 5)
    }

    private func row(_ p: Page, badge: String? = nil) -> some View {
        Button { page = p } label: {
            HStack(spacing: 11) {
                Image(systemName: p.symbol)
                    .font(.system(size: 14, weight: page == p ? .semibold : .regular))
                    .foregroundStyle(page == p ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Theme.secondary))
                    .frame(width: 20)
                Text(p == .home ? "Wallpaper" : p.title)
                    .font(.system(size: 13.5, weight: page == p ? .semibold : .regular))
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.brand))
                }
            }
            .foregroundStyle(page == p ? Theme.text : Theme.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                if page == p {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.selection)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.cardStroke))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tourAnchor("page.\(p.rawValue)")
    }

    private var status: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(model.isActive ? Color(red: 0.204, green: 0.78, blue: 0.349) : Theme.tertiary)
                .frame(width: 7, height: 7)
                .shadow(color: model.isActive ? Color.green.opacity(0.8) : .clear, radius: 4)
            Text(model.isActive ? (model.animationPaused ? "On · paused to save power" : "On your desktop") : "Off")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
        }
        .padding(.leading, 12)
    }
}

// MARK: - Home

struct HomePage: View {
    @EnvironmentObject var model: AppModel
    @Binding var page: Page

    private var selectedPending: Bool { model.selectedID.map { model.library.pending.contains($0) } ?? false }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            hero
                .frame(maxWidth: 640)
                .padding(.horizontal, 40)
            Spacer(minLength: 20)
            VStack(spacing: 8) {
                Text(title).font(Theme.heroFont).displayTracking(40)
                    .foregroundStyle(model.isActive || model.showsScene ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Theme.text))
                Text(subtitle)
                    .font(.system(size: 14.5))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                if model.library.items.isEmpty && !model.showsScene { howItWorks.padding(.top, 14) }
                if (model.showsScene || !model.library.readyItems.isEmpty) && model.settings.motionSource != .head {
                    Button { model.settings.motionSource = .head } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "person.fill.viewfinder")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Capsule().fill(Theme.brand))
                            Text("Try head tracking")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.secondary)
                        }
                        .padding(.leading, 4).padding(.trailing, 12)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.04)))
                        .overlay(Capsule().strokeBorder(Theme.strongStroke))
                    }
                    .buttonStyle(.plain)
                    .help("Use your camera to follow your head, so the scene moves as you lean and look around.")
                    .tourAnchor("headtracking")
                    .padding(.top, 8)
                }
                if let error = model.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.pink)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 40)
            Spacer(minLength: 20)
            mainButton.tourAnchor("start")
            Spacer(minLength: 16)
            if model.showsScene { sceneStrip.padding(.bottom, 18) }
            else if model.library.items.count > 1 { miniStrip.padding(.bottom, 18) }
        }
    }

    @ViewBuilder
    private var hero: some View {
        if model.showsScene {
            TunnelPreview()
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.strongStroke))
                .shadow(color: Theme.violet.opacity(0.3), radius: 50, y: 14)
                .shadow(color: .black.opacity(0.6), radius: 20, y: 14)
        } else if let layers = model.selectedLayers {
            SpatialPreview(layers: layers)
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.strongStroke))
                .shadow(color: Theme.magenta.opacity(0.28), radius: 50, y: 14)
                .shadow(color: .black.opacity(0.6), radius: 20, y: 14)
        } else if let id = model.selectedID, let thumb = model.library.thumbnails[id] {
            Image(nsImage: thumb)
                .resizable()
                .aspectRatio(16 / 10, contentMode: .fill)
                .blur(radius: 6)
                .opacity(0.55)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    if selectedPending { ProgressView().controlSize(.large).softControl() }
                }
        } else {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 260, height: 260)
                .shadow(color: Theme.glow.opacity(0.45), radius: 50)
        }
    }

    /// Three quick steps shown before the first photo is added.
    private var howItWorks: some View {
        HStack(spacing: 22) {
            step(1, "photo.badge.plus", "Add a photo")
            step(2, "square.3.layers.3d", "We find the depth")
            step(3, "play.circle", "Press Start")
        }
    }

    private func step(_ n: Int, _ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Text("\(n)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.brand))
            Image(systemName: symbol).foregroundStyle(Theme.cyan)
            Text(text).foregroundStyle(Theme.secondary)
        }
        .font(.system(size: 12, weight: .medium))
    }

    private var title: String {
        if model.showsScene { return model.isActive ? "Your desktop is spatial" : "Step inside" }
        if model.library.items.isEmpty { return "Let's get started!" }
        if selectedPending { return "Measuring depth…" }
        if model.isActive { return "Your desktop is spatial" }
        return "Ready when you are"
    }

    private var subtitle: String {
        if model.showsScene {
            if model.isActive && model.animationPaused { return "Motion is paused to save power." }
            return model.settings.motionSource == .head
                ? "Lean and move your head to look into the scene, like a window into another room."
                : "Made for head tracking: turn it on, then lean and look around."
        }
        if model.library.items.isEmpty { return "Drop a photo here, or add some to bring them to life in 3D." }
        if selectedPending { return "Working out how far away every part of the photo is." }
        if model.isActive {
            if model.animationPaused { return "Motion is paused to save power." }
            return model.settings.motionSource == .head ? "Lean and move your head to look around the scene." : "Move your pointer to look around the scene."
        }
        if model.settings.motionSource == .head { return "Move your head to look around the preview, then start it on your desktop." }
        return "Move your pointer over the preview, then start it on your desktop."
    }

    @ViewBuilder
    private var mainButton: some View {
        if model.showsScene {
            Button { model.setActive(!model.isActive) } label: { startLabel }
                .buttonStyle(GlowButtonStyle(active: model.isActive))
        } else if model.library.items.isEmpty {
            Button { model.choosePhotos() } label: { Label("Add Photos", systemImage: "plus") }
                .buttonStyle(GlowButtonStyle())
        } else {
            Button { model.setActive(!model.isActive) } label: { startLabel }
                .buttonStyle(GlowButtonStyle(active: model.isActive))
                .disabled(model.library.readyItems.isEmpty)
                .opacity(model.library.readyItems.isEmpty ? 0.5 : 1)
        }
    }

    private var startLabel: some View {
        Label(model.isActive ? "Stop" : "Start on Desktop", systemImage: model.isActive ? "stop.fill" : "play.fill")
    }

    /// The current scene (click to choose another) and a way to switch to your own photos.
    private var sceneStrip: some View {
        HStack(spacing: 12) {
            SceneButton().tourAnchor("scene")
            if model.library.readyItems.isEmpty {
                Button { model.choosePhotos() } label: { Label("Your photos", systemImage: "plus") }
                    .buttonStyle(SoftButtonStyle())
            } else if let id = model.currentID ?? model.library.readyItems.first?.id {
                Thumbnail(item: model.library.items.first { $0.id == id } ?? model.library.readyItems[0], width: 64, height: 40)
                    .onTapGesture { model.select(id) }
                    .help("Back to your photo")
            }
        }
        .frame(height: 56)
    }

    private var miniStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.library.items) { item in
                    Thumbnail(item: item, width: 64, height: 40)
                        .onTapGesture { model.select(item.id) }
                }
            }
            .padding(.horizontal, 40)
        }
        .frame(height: 48)
        .frame(maxWidth: 560)
    }
}

// MARK: - Library

struct Thumbnail: View {
    @EnvironmentObject var model: AppModel
    let item: PhotoItem
    var width: CGFloat? = nil
    var height: CGFloat? = nil

    private var onWallpaper: Bool {
        model.isActive && NSScreen.screens.contains { model.itemID(for: $0) == item.id }
    }

    var body: some View {
        let selected = model.selectedID == item.id
        let radius: CGFloat = width.map { $0 < 100 ? 7 : 12 } ?? 12
        ZStack {
            if let image = model.library.thumbnails[item.id] {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(Theme.card)
            }
            if model.library.pending.contains(item.id) {
                Rectangle().fill(.black.opacity(0.4))
                ProgressView().controlSize(.small).softControl()
            } else if model.library.failures[item.id] != nil {
                Rectangle().fill(.black.opacity(0.4))
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.pink)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(selected ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Theme.cardStroke), lineWidth: selected ? 2 : 1)
        )
        .shadow(color: selected ? Theme.magenta.opacity(0.45) : .clear, radius: 10)
        .overlay(alignment: .topTrailing) {
            if onWallpaper && (width ?? 200) > 100 {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Theme.glow)
                    .font(.system(size: 16))
                    .padding(7)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Built-in head-tracked scenes: pick a shape, colours and an effect.
struct ScenesSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 5) {
                    Eyebrow(text: "Spatial scenes", symbol: "sparkles")
                    Text("Step into another room.").font(.system(size: 22, weight: .bold)).displayTracking(22).foregroundStyle(Theme.text)
                    Text("Made for head tracking. Lean and look around, like a window.")
                        .font(.system(size: 12.5)).foregroundStyle(Theme.secondary)
                }
                Spacer()
                PillPicker(selection: Binding(get: { model.settings.sceneEffect },
                                              set: { model.settings.sceneEffect = $0; model.selectScene() }),
                           options: SceneEffect.allCases.map { ($0, $0.label) })
            }
            label("Shape")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: SceneShape.allCases.count), spacing: 12) {
                ForEach(SceneShape.allCases) { shape in
                    VStack(alignment: .leading, spacing: 6) {
                        SceneThumbnail(shape: shape, selected: model.showsScene && s.sceneShape == shape)
                        Text(shape.label).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { model.selectScene(shape: shape) }
                }
            }
            label("Colour")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: ScenePalette.allCases.count), spacing: 10) {
                ForEach(ScenePalette.allCases) { palette in
                    VStack(alignment: .leading, spacing: 5) {
                        SceneThumbnail(palette: palette, selected: model.showsScene && s.scenePalette == palette)
                        Text(palette.label).font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { model.selectScene(palette) }
                }
            }
            if s.scenePalette == .custom { CustomColorsCard() }
            if s.scenePalette == .timeOfDay {
                Label("Night blues, a warm sunrise, bright days and a sunset glow, changing gently through the day.",
                      systemImage: "sun.horizon")
                    .font(.system(size: 12)).foregroundStyle(Theme.secondary)
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased()).font(.system(size: 10, weight: .semibold)).kerning(1.3).foregroundStyle(Theme.tertiary)
    }
}

/// Shows the current scene; click to open the scene picker.
struct SceneButton: View {
    @EnvironmentObject var model: AppModel
    var large = false

    private var summary: String {
        let s = model.settings
        var parts = [s.sceneShape.label, s.scenePalette.label]
        if s.sceneEffect != .still { parts.append(s.sceneEffect.label) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button { model.showScenePicker = true } label: {
            HStack(spacing: 12) {
                SceneThumbnail(selected: false).frame(width: large ? 112 : 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text(large ? "Spatial scene" : "Scene")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.tertiary)
                    Text(summary).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                    if large {
                        Text("Change scene, colours and effect")
                            .font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
                    .padding(.leading, 4)
            }
            .padding(6)
            .padding(.trailing, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cardRaised))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(model.showsScene ? AnyShapeStyle(Theme.brand.opacity(0.8)) : AnyShapeStyle(Theme.strongStroke), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Choose a spatial scene")
    }
}

/// The full scene picker: shapes, colours (including your own) and effects.
struct ScenePickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            SoftBackground()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) { ScenesSection().padding(28) }
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(GlowButtonStyle(large: false))
                        .keyboardShortcut(.defaultAction)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 16)
            }
        }
        .frame(width: 780, height: model.settings.scenePalette == .custom ? 660 : 440)
        .animation(.easeInOut(duration: 0.2), value: model.settings.scenePalette == .custom)
    }
}

/// Pick your own colours for the scenes.
struct CustomColorsCard: View {
    @EnvironmentObject var model: AppModel

    private func color(_ path: WritableKeyPath<CustomSceneColors, SceneRGB>) -> Binding<Color> {
        Binding(get: { model.settings.customColors[keyPath: path].color },
                set: { model.settings.customColors[keyPath: path] = SceneRGB($0) })
    }

    var body: some View {
        SoftCard {
            SoftRow(title: "Walls", detail: "The main colour of the scene.") {
                ColorPicker("", selection: color(\.walls), supportsOpacity: false).labelsHidden()
            }
            SoftRow(title: "Depth", detail: "The colour things fade into far away.") {
                ColorPicker("", selection: color(\.depth), supportsOpacity: false).labelsHidden()
            }
            SoftRow(title: "Glow", detail: "Light along the edges.") {
                ColorPicker("", selection: color(\.glow), supportsOpacity: false).labelsHidden()
            }
            SoftRow(title: "Glow strength", showDivider: false) {
                Slider(value: $model.settings.customColors.glowStrength, in: 0...1).frame(width: 180)
            }
        }
        .softControl()
    }
}

struct LibraryPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .bottom) {
                    PageHeader(title: "Library",
                               subtitle: "\(model.library.items.count) photo\(model.library.items.count == 1 ? "" : "s"). Click one to use it, right-click for more.")
                    Button { model.chooseFolder() } label: { Label("Add Folder", systemImage: "folder.badge.plus") }
                        .buttonStyle(SoftButtonStyle())
                    Button { model.choosePhotos() } label: { Label("Add Photos", systemImage: "plus") }
                        .buttonStyle(SoftButtonStyle())
                }
                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow(text: "Scene", symbol: "sparkles")
                    HStack(spacing: 12) {
                        SceneButton(large: true)
                        if !model.showsScene {
                            Button("Use Scene") { model.selectScene() }.buttonStyle(SoftButtonStyle())
                        }
                    }
                }
                Eyebrow(text: "Your photos", symbol: "photo.on.rectangle")
                if model.library.items.isEmpty {
                    SoftCard {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.stack").font(.system(size: 36, weight: .light)).foregroundStyle(Theme.secondary)
                            Text("Drop photos or a folder anywhere in this window").foregroundStyle(Theme.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 50)
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 16)], spacing: 18) {
                        ForEach(model.library.items) { item in
                            VStack(alignment: .leading, spacing: 7) {
                                Thumbnail(item: item)
                                    .aspectRatio(16 / 10, contentMode: .fit)
                                Text(item.name)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(1)
                            }
                            .onTapGesture { model.select(item.id) }
                            .contextMenu { menu(for: item) }
                        }
                    }
                }
            }
            .padding(36)
        }
    }

    @ViewBuilder
    private func menu(for item: PhotoItem) -> some View {
        if model.library.isReady(item.id) {
            if model.settings.displayMode == .different {
                ForEach(NSScreen.screens, id: \.displayKey) { screen in
                    Button("Show on \(screen.localizedName)") { model.assign(item.id, to: screen) }
                }
            } else {
                Button("Use as Wallpaper") { model.select(item.id) }
            }
        }
        if model.library.failures[item.id] != nil {
            Button("Try Again") { model.library.retry(item.id) }
        }
        Divider()
        Button("Remove from Library", role: .destructive) { model.remove(item.id) }
    }
}

// MARK: - Settings pages

/// Shared scrolling layout for settings pages, optionally with a live preview on top.
struct SettingsPage<Content: View>: View {
    @EnvironmentObject var model: AppModel
    let title: String
    let subtitle: String
    var showPreview = false
    /// Show the built-in scene as the preview when it's the wallpaper (the clock only applies to photos).
    var scenePreview = false
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: title, subtitle: subtitle)
                if scenePreview && model.showsScene {
                    TunnelPreview()
                        .aspectRatio(16 / 10, contentMode: .fit)
                        .frame(maxWidth: 420)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.strongStroke))
                        .shadow(color: Theme.violet.opacity(0.25), radius: 30, y: 10)
                        .frame(maxWidth: .infinity)
                } else if showPreview, let layers = model.selectedLayers {
                    SpatialPreview(layers: layers)
                        .aspectRatio(16 / 10, contentMode: .fit)
                        .frame(maxWidth: 420)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.strongStroke))
                        .shadow(color: Theme.magenta.opacity(0.22), radius: 30, y: 10)
                        .frame(maxWidth: .infinity)
                }
                content
            }
            .padding(36)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .softControl()
    }
}

struct DisplaysPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        SettingsPage(title: "Displays & Rotation", subtitle: "Choose what each screen shows and how often it changes.") {
            SoftCard {
                SoftRow(title: "Photos", detail: "Show one photo everywhere, or a different photo on each display.",
                        showDivider: model.settings.displayMode == .different) {
                    PillPicker(selection: $model.settings.displayMode,
                               options: [(.same, "Same on all"), (.different, "Different on each")])
                }
                if model.settings.displayMode == .different {
                    let screens = NSScreen.screens
                    ForEach(Array(screens.enumerated()), id: \.element.displayKey) { index, screen in
                        SoftRow(title: screen.localizedName, showDivider: index < screens.count - 1) {
                            Picker("", selection: Binding(
                                get: { model.itemID(for: screen) },
                                set: { if let id = $0 { model.assign(id, to: screen) } }
                            )) {
                                ForEach(model.library.readyItems) { Text($0.name).tag(Optional($0.id)) }
                            }
                            .labelsHidden().frame(width: 200)
                        }
                    }
                }
            }
            SoftCard {
                SoftRow(title: "Change photo", detail: "Rotates through the photos in your library.") {
                    Picker("", selection: $model.settings.rotation) {
                        ForEach(RotationInterval.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().frame(width: 180)
                }
                SoftRow(title: "Shuffle", detail: "Pick the next photo at random.") {
                    Toggle("", isOn: $model.settings.shuffle).toggleStyle(.switch).labelsHidden()
                }
                SoftRow(title: "Next photo", detail: "Skip to the next photo now.", showDivider: false) {
                    Button("Next Photo") { model.advance() }
                        .buttonStyle(SoftButtonStyle())
                        .disabled(model.library.readyItems.count < 2)
                        .opacity(model.library.readyItems.count < 2 ? 0.5 : 1)
                }
            }
        }
    }
}

struct MotionPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        SettingsPage(title: "Motion", subtitle: "How the scene moves and how deep it feels.", showPreview: true, scenePreview: true) {
            SoftCard {
                SoftRow(title: "Follow", detail: followDetail) {
                    PillPicker(selection: $model.settings.motionSource,
                               options: MotionSource.allCases.map { ($0, $0.label) })
                }
                if model.settings.motionSource == .head {
                    SoftRow(title: "Sensitivity", detail: "How far the scene moves when you move your head.") {
                        HStack(spacing: 8) {
                            Text("Subtle").font(.caption).foregroundStyle(Theme.tertiary)
                            Slider(value: $model.settings.headSensitivity, in: 0.4...2).frame(width: 150)
                            Text("Strong").font(.caption).foregroundStyle(Theme.tertiary)
                        }
                    }
                    SoftRow(title: "Centre", detail: model.settings.headCenter == .zero
                            ? "Sit how you normally do, facing the screen, then press Recentre."
                            : "Set to where you sat. Recentre again if you move your chair or screen.") {
                        HStack(spacing: 8) {
                            if model.settings.headCenter != .zero {
                                Button("Reset") { model.settings.headCenter = .zero }.buttonStyle(SoftButtonStyle())
                            }
                            Button { model.recenterHead() } label: { Label("Recentre", systemImage: "scope") }
                                .buttonStyle(SoftButtonStyle())
                        }
                    }
                }
                SoftRow(title: "Depth", detail: model.showsScene ? "How far the view can move as you look around." : "How far near and far things move apart.",
                        showDivider: !(model.showsScene && model.settings.motionSource != .pointer)) {
                    Slider(value: $model.settings.intensity, in: 0.1...1).frame(width: 200)
                }
                if !model.showsScene {
                    SoftRow(title: "Focus", detail: "Which distance stays still: far scenery or nearby people.") {
                        HStack(spacing: 8) {
                            Text("Far").font(.caption).foregroundStyle(Theme.tertiary)
                            Slider(value: $model.settings.focus, in: 0...1).frame(width: 150)
                            Text("Near").font(.caption).foregroundStyle(Theme.tertiary)
                        }
                    }
                    SoftRow(title: "Zoom & tilt", detail: "Push in and turn slightly as the view moves.") {
                        Toggle("", isOn: $model.settings.zoomTilt).toggleStyle(.switch).labelsHidden()
                    }
                    SoftRow(title: "Breathing zoom", detail: "A slow, gentle zoom in and out.",
                            showDivider: model.settings.motionSource == .pointer) {
                        Toggle("", isOn: $model.settings.breathing).toggleStyle(.switch).labelsHidden()
                    }
                }
                if model.settings.motionSource == .pointer {
                    SoftRow(title: "Drift when idle", detail: "Keep moving softly when the pointer rests.", showDivider: false) {
                        Toggle("", isOn: $model.settings.idleMotion).toggleStyle(.switch).labelsHidden()
                    }
                }
            }
        }
    }

    private var followDetail: String {
        switch model.settings.motionSource {
        case .pointer: return "The scene shifts as you move the pointer."
        case .head: return "Uses your camera to follow your head, like looking through a window. The camera light stays on while it runs."
        case .drift: return "A slow, continuous drift. No input needed."
        }
    }
}

struct ClockPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        SettingsPage(title: "Clock", subtitle: "A Lock Screen-style clock that sits inside the scene.", showPreview: true) {
            SoftCard {
                SoftRow(title: "Show clock", detail: "Placed behind the main subject, in front of the background.",
                        showDivider: model.settings.showClock) {
                    Toggle("", isOn: $model.settings.showClock).toggleStyle(.switch).labelsHidden()
                }
                if model.settings.showClock {
                    SoftRow(title: "Size") {
                        Slider(value: $model.settings.clockScale, in: 0.5...1.6).frame(width: 200)
                    }
                    SoftRow(title: "Position", detail: "Move it down from the top.") {
                        Slider(value: $model.settings.clockPosition, in: 0...1).frame(width: 200)
                    }
                    SoftRow(title: "Depth", detail: "Push it behind more of the scene, or bring it forward.", showDivider: false) {
                        HStack(spacing: 8) {
                            Text("Back").font(.caption).foregroundStyle(Theme.tertiary)
                            Slider(value: $model.settings.clockDepthBias, in: -0.3...0.3).frame(width: 150)
                            Text("Front").font(.caption).foregroundStyle(Theme.tertiary)
                        }
                    }
                }
            }
        }
    }
}

struct PowerPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        SettingsPage(title: "Power", subtitle: "Keep it smooth without draining your battery.") {
            if model.animationPaused {
                HStack(spacing: 10) {
                    Image(systemName: "leaf.fill").foregroundStyle(Theme.cyan)
                    Text("Motion is paused right now to save power.").foregroundStyle(Theme.text)
                }
                .font(.system(size: 13))
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.cyan.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cyan.opacity(0.2)))
            }
            SoftCard {
                SoftRow(title: "Pause on battery", detail: model.power.onBattery ? "Running on battery now." : "Plugged in now.") {
                    Toggle("", isOn: $model.settings.pauseOnBattery).toggleStyle(.switch).labelsHidden()
                }
                SoftRow(title: "Pause in Low Power Mode", detail: model.power.lowPower ? "Low Power Mode is on." : "Low Power Mode is off.") {
                    Toggle("", isOn: $model.settings.pauseInLowPower).toggleStyle(.switch).labelsHidden()
                }
                SoftRow(title: "Frame rate", detail: "Lower uses less energy. The wallpaper also stops drawing whenever it's covered.",
                        showDivider: false) {
                    PillPicker(selection: $model.settings.frameRate, options: [(30, "30"), (60, "60"), (120, "120")])
                }
            }
        }
    }
}

struct GeneralPage: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmReset = false

    var body: some View {
        SettingsPage(title: "General", subtitle: "Startup and details.") {
            SoftCard {
                SoftRow(title: "Launch at login", detail: "Start VANTA Spatial when you log in.") {
                    Toggle("", isOn: Binding(get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
                        .toggleStyle(.switch).labelsHidden()
                }
                SoftRow(title: "Play intro every time", detail: "Show the VANTA Spatial animation whenever the window opens.",
                        showDivider: model.selectedLayers != nil) {
                    Toggle("", isOn: $model.settings.showIntro).toggleStyle(.switch).labelsHidden()
                }
                if let layers = model.selectedLayers {
                    SoftRow(title: "Depth source", detail: "For the selected photo.", showDivider: false) {
                        Text(layers.depthSource.label).foregroundStyle(Theme.secondary)
                    }
                }
            }
            SoftCard {
                SoftRow(title: "Show in Dock", detail: Store.shared.isDirectBuild ? "Turn off to run quietly without a Dock icon." : "Turn off to run quietly without a Dock icon. If you chose Keep in Dock, right-click the icon and untick Options > Keep in Dock.") {
                    Toggle("", isOn: $model.settings.showDockIcon).toggleStyle(.switch).labelsHidden()
                }
                SoftRow(title: "Show in menu bar", detail: "Quick controls for turning the wallpaper on and off, and changing photo.",
                        showDivider: false) {
                    Toggle("", isOn: $model.settings.showMenuBarIcon).toggleStyle(.switch).labelsHidden()
                }
            }
            if !model.settings.showDockIcon && !model.settings.showMenuBarIcon {
                Label("With both icons off, open VANTA Spatial from Applications or Spotlight to get back to this window.",
                      systemImage: "info.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.pink)
            }
            SoftCard {
                SoftRow(title: "Tour", detail: "A quick look at what each section does.") {
                    Button("Show Tour Again") { model.startTour() }.buttonStyle(SoftButtonStyle())
                }
                SoftRow(title: "Reset VANTA Spatial", detail: "Start again as if it were newly installed.", showDivider: false) {
                    Button("Reset…") { confirmReset = true }.buttonStyle(SoftButtonStyle())
                }
            }
            .alert("Reset VANTA Spatial?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) { model.resetEverything() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes your photos from VANTA Spatial and puts every setting back to how it was when you first installed it, then reopens the app. The original photos on your Mac aren't touched, and your purchase or free trial isn't affected. This can't be undone.")
            }
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    VantaLogo(height: 16).padding(.bottom, 3)
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                        .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
            }
            .padding(.top, 8)
        }
    }
}

// MARK: - Menu bar

struct MenuContent: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    /// Checkmarks only show while the built-in scene is on the desktop.
    private var shape: Binding<SceneShape?> {
        Binding(get: { model.showsScene ? model.settings.sceneShape : nil },
                set: { if let v = $0 { model.selectScene(shape: v) } })
    }
    private var palette: Binding<ScenePalette?> {
        Binding(get: { model.showsScene ? model.settings.scenePalette : nil },
                set: { if let v = $0 { model.selectScene(v) } })
    }
    private var effect: Binding<SceneEffect> {
        Binding(get: { model.settings.sceneEffect }, set: { model.settings.sceneEffect = $0; model.selectScene() })
    }

    var body: some View {
        Button(model.isActive ? "Turn Off VANTA Spatial" : "Turn On VANTA Spatial") {
            model.setActive(!model.isActive)
        }
        Divider()
        Picker("Scene", selection: shape) {
            ForEach(SceneShape.allCases) { Text($0.label).tag(Optional($0)) }
        }
        Picker("Colour", selection: palette) {
            ForEach(ScenePalette.allCases) { Text($0.label).tag(Optional($0)) }
        }
        Picker("Effect", selection: effect) {
            ForEach(SceneEffect.allCases) { Text($0.label).tag($0) }
        }
        if !model.library.readyItems.isEmpty {
            if model.showsScene {
                Button("Show My Photos") {
                    if let id = model.currentID ?? model.library.readyItems.first?.id { model.select(id) }
                }
            } else {
                Button("Next Photo") { model.advance() }
                    .disabled(model.library.readyItems.count < 2)
                Toggle("Clock", isOn: $model.settings.showClock)
            }
        }
        Divider()
        Picker("Follow", selection: $model.settings.motionSource) {
            ForEach(MotionSource.allCases) { Text($0.label).tag($0) }
        }
        if model.settings.motionSource == .head {
            Button("Recentre Head Tracking") { model.recenterHead() }
        }
        Divider()
        Button("Open VANTA Spatial…") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
