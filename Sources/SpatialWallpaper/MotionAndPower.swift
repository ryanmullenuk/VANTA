import AppKit
import AVFoundation
import IOKit.ps
import Vision

/// Tracks the viewer's head with the webcam so the scene shifts as you move,
/// like looking through a window. Runs ~20 face detections a second on a low-res feed.
final class HeadTracker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    static let shared = HeadTracker()

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "SpatialWallpaper.HeadTracker")
    private let lock = NSLock()
    /// Raw head position before calibration: 0,0 is the middle of the camera's view.
    private var raw: CGPoint?
    private var stamp = Date.distantPast
    /// Where "looking straight ahead" is, and how strongly head movement moves the scene.
    private var center = CGPoint.zero
    private var sensitivity: CGFloat = 1
    private var configured = false
    private var lastProcessed = Date.distantPast

    /// Latest head position in -1...1 (x right, y up), or nil if no face was seen recently.
    func latest(maxAge: TimeInterval) -> CGPoint? {
        lock.lock(); defer { lock.unlock() }
        guard Date().timeIntervalSince(stamp) < maxAge, let raw else { return nil }
        let gain = 2.2 * sensitivity
        func c(_ v: CGFloat) -> CGFloat { max(-1, min(1, v)) }
        return CGPoint(x: c((raw.x - center.x) * gain), y: c((raw.y - center.y) * gain))
    }

    /// The uncalibrated position, used to set a new centre. Nil if no face was seen in the last second.
    func latestRaw() -> CGPoint? {
        lock.lock(); defer { lock.unlock() }
        return Date().timeIntervalSince(stamp) < 1 ? raw : nil
    }

    func calibrate(center: CGPoint, sensitivity: Double) {
        lock.lock(); self.center = center; self.sensitivity = CGFloat(sensitivity); lock.unlock()
    }

    func start(completion: @escaping @Sendable (String?) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                completion("Camera access is off. Turn it on in System Settings › Privacy & Security › Camera.")
                return
            }
            self.queue.async {
                if !self.configured && !self.configure() {
                    completion("No camera was found for head tracking.")
                    return
                }
                if !self.session.isRunning { self.session.startRunning() }
                completion(nil)
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
            self.lock.lock(); self.raw = nil; self.lock.unlock()
        }
    }

    private func configure() -> Bool {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        session.sessionPreset = session.canSetSessionPreset(.vga640x480) ? .vga640x480 : .low
        guard session.canAddInput(input) else { session.commitConfiguration(); return false }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { session.commitConfiguration(); return false }
        session.addOutput(output)
        session.commitConfiguration()
        configured = true
        return true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = Date()
        guard now.timeIntervalSince(lastProcessed) > 1.0 / 20, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastProcessed = now
        let request = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cvPixelBuffer: buffer, options: [:]).perform([request])
        guard let face = request.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }) else { return }
        let box = face.boundingBox
        // The camera image isn't mirrored: moving to your right moves your face left in frame.
        let p = CGPoint(x: -(box.midX - 0.5) * 2, y: (box.midY - 0.55) * 2)
        lock.lock(); raw = p; stamp = now; lock.unlock()
    }
}

/// Watches the power source and Low Power Mode so animation can pause to save battery.
@MainActor
final class PowerMonitor: ObservableObject {
    @Published private(set) var onBattery = false
    @Published private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    var onChange: (@MainActor () -> Void)?
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        var battery = false
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? {
            battery = type == kIOPMBatteryPowerKey
        }
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard battery != onBattery || low != lowPower else { return }
        onBattery = battery
        lowPower = low
        onChange?()
    }
}

extension NSScreen {
    /// Stable identifier for a display, used to remember per-display photos.
    var displayKey: String {
        let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return number.map { "\($0.uint32Value)" } ?? localizedName
    }
}
