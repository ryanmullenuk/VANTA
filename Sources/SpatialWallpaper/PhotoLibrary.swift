import AppKit
import ImageIO
import UniformTypeIdentifiers

struct PhotoItem: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var added: Date
    /// Where it was imported from, so a failed or interrupted import can be retried.
    var sourcePath: String?
}

/// The user's spatial photos. Each one is processed once (depth, background layer)
/// in the background, one at a time, and stored in its own folder.
@MainActor
final class PhotoLibrary: ObservableObject {
    @Published private(set) var items: [PhotoItem] = []
    @Published private(set) var pending: [UUID] = []
    @Published private(set) var failures: [UUID: String] = [:]
    @Published private(set) var thumbnails: [UUID: NSImage] = [:]
    var onItemReady: (@MainActor (UUID) -> Void)?

    private let root: URL
    private var queue: [(UUID, URL)] = []
    private var working = false
    private var cache: [UUID: SpatialLayers] = [:]
    private var cacheOrder: [UUID] = []
    private static let importLimit = 500

    init(root: URL) {
        self.root = root
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: indexURL), let saved = try? JSONDecoder().decode([PhotoItem].self, from: data) {
            items = saved
        }
        for item in items {
            if let image = NSImage(contentsOf: dir(item.id).appendingPathComponent("thumb.jpg")) {
                thumbnails[item.id] = image
            }
            // Finish imports that were interrupted when the app last quit.
            if !LayerStore.isComplete(dir(item.id)) {
                if let source = pendingSource(item.id) {
                    enqueue(item.id, source)
                } else {
                    failures[item.id] = "The original file is no longer available."
                }
            }
        }
    }

    private var indexURL: URL { root.appendingPathComponent("index.json") }
    func dir(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    func originalURL(_ id: UUID) -> URL { dir(id).appendingPathComponent("original.jpg") }

    /// Imports work from a private copy of the photo, made while the app still has permission to read it.
    /// The App Store sandbox only grants access to a dropped or chosen file until the app quits, so this
    /// lets interrupted imports resume and Try Again work later. The copy is deleted once processing succeeds.
    private func stagedCopy(_ id: UUID) -> URL? {
        (try? FileManager.default.contentsOfDirectory(at: dir(id), includingPropertiesForKeys: nil))?
            .first { $0.lastPathComponent.hasPrefix("source.") }
    }

    private func pendingSource(_ id: UUID) -> URL? {
        if let copy = stagedCopy(id) { return copy }
        if let path = item(id)?.sourcePath, FileManager.default.isReadableFile(atPath: path) { return URL(fileURLWithPath: path) }
        return nil
    }

    func isReady(_ id: UUID) -> Bool { !pending.contains(id) && LayerStore.isComplete(dir(id)) }
    var readyItems: [PhotoItem] { items.filter { isReady($0.id) } }
    func item(_ id: UUID?) -> PhotoItem? { items.first { $0.id == id } }

    /// Imports images and folders of images. Returns the new item IDs.
    @discardableResult
    func add(_ urls: [URL]) -> [UUID] {
        var ids: [UUID] = []
        for url in Self.expand(urls).prefix(Self.importLimit) {
            let id = UUID()
            try? FileManager.default.createDirectory(at: dir(id), withIntermediateDirectories: true)
            if let thumb = Self.thumbnail(url) {
                try? ImageIOHelper.write(thumb, to: dir(id).appendingPathComponent("thumb.jpg"), type: .jpeg, quality: 0.8)
                thumbnails[id] = NSImage(cgImage: thumb, size: .zero)
            }
            items.append(PhotoItem(id: id, name: url.deletingPathExtension().lastPathComponent, added: Date(), sourcePath: url.path))
            let ext = url.pathExtension.isEmpty ? "img" : url.pathExtension.lowercased()
            let copy = dir(id).appendingPathComponent("source.\(ext)")
            enqueue(id, (try? FileManager.default.copyItem(at: url, to: copy)) != nil ? copy : url)
            ids.append(id)
        }
        saveIndex()
        return ids
    }

    func retry(_ id: UUID) {
        guard let source = pendingSource(id) else { return }
        failures[id] = nil
        enqueue(id, source)
    }

    /// Removes the app's processed copy. The original photo file is never touched.
    func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        queue.removeAll { $0.0 == id }
        pending.removeAll { $0 == id }
        failures[id] = nil
        thumbnails[id] = nil
        cache[id] = nil
        try? FileManager.default.removeItem(at: dir(id))
        saveIndex()
    }

    func move(fromOffsets: IndexSet, toOffset: Int) {
        items.move(fromOffsets: fromOffsets, toOffset: toOffset)
        saveIndex()
    }

    /// Loads (and caches) a processed photo.
    func layers(for id: UUID) -> SpatialLayers? {
        if let cached = cache[id] { return cached }
        guard isReady(id), let loaded = LayerStore.load(from: dir(id)) else { return nil }
        remember(id, loaded)
        return loaded
    }

    private func remember(_ id: UUID, _ layers: SpatialLayers) {
        cache[id] = layers
        cacheOrder.removeAll { $0 == id }
        cacheOrder.append(id)
        while cacheOrder.count > 6 { cache[cacheOrder.removeFirst()] = nil }
    }

    private func enqueue(_ id: UUID, _ url: URL) {
        if !pending.contains(id) { pending.append(id) }
        queue.append((id, url))
        processNext()
    }

    private func processNext() {
        guard !working, !queue.isEmpty else { return }
        working = true
        let (id, url) = queue.removeFirst()
        let folder = dir(id)
        Task {
            do {
                let layers = try await Task.detached(priority: .utility) {
                    let l = try LayerExtractor.extract(from: url)
                    try LayerStore.save(l, to: folder)
                    return l
                }.value
                pending.removeAll { $0 == id }
                failures[id] = nil
                if let copy = stagedCopy(id) { try? FileManager.default.removeItem(at: copy) }
                if items.contains(where: { $0.id == id }) {
                    remember(id, layers)
                    onItemReady?(id)
                } else {
                    try? FileManager.default.removeItem(at: folder)
                }
            } catch {
                pending.removeAll { $0 == id }
                failures[id] = error.localizedDescription
            }
            working = false
            processNext()
        }
    }

    private func saveIndex() {
        if let data = try? JSONEncoder().encode(items) { try? data.write(to: indexURL) }
    }

    // MARK: - Helpers

    private static func expand(_ urls: [URL]) -> [URL] {
        var out: [URL] = []
        for url in urls {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.contentTypeKey],
                                                       options: [.skipsHiddenFiles, .skipsPackageDescendants])
                var found: [URL] = []
                while let f = e?.nextObject() as? URL { if isImage(f) { found.append(f) } }
                out += found.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            } else if isImage(url) {
                out.append(url)
            }
        }
        return out
    }

    private static func isImage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)?.conforms(to: .image) ?? false
    }

    private static func thumbnail(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(src, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 360,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ] as CFDictionary)
    }
}
