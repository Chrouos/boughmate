import AVFoundation
import AppKit
import SwiftUI

/// The camera as a mirror, to check how you look before a call. It runs only while the Mirror page
/// is on screen: the controller turns it on and off from what is visible, and nothing is recorded.
@MainActor
final class CameraMirror: NSObject, ObservableObject {
    enum State {
        case off, starting, live, denied, noCamera
    }

    @Published private(set) var state: State = .off
    /// The Mirror page is on screen, so the camera should be running.
    private var wantsVideo = false
    /// Counts each turn on and off, so an answer that arrives after the page was left is ignored.
    private var activation = 0
    /// Made the first time the camera is wanted, so a Mac that never opens the page never loads it.
    private lazy var capture = CaptureSession()
    /// The camera last handed to the session, to tell whether the one unplugged was in use.
    private var cameraID: String?

    /// One preview for the life of the app: each new preview layer adds a connection to the session
    /// that stays after its view is gone, and the next start fails on the stale connections.
    private(set) lazy var preview: AVCaptureVideoPreviewLayer = {
        let preview = AVCaptureVideoPreviewLayer(session: capture.session)
        preview.videoGravity = .resizeAspectFill
        return preview
    }()

    /// macOS ends a process that opens the camera without saying why it needs it. Builds without an
    /// Info.plist, such as the checks, never touch the camera and read as having none.
    private static var canAskForCamera: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil
    }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(cameraDisconnected(_:)),
                                               name: AVCaptureDevice.wasDisconnectedNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(cameraConnected(_:)),
                                               name: AVCaptureDevice.wasConnectedNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(sessionFailed(_:)),
                                               name: AVCaptureSession.runtimeErrorNotification, object: nil)
    }

    func setActive(_ active: Bool) {
        guard active != wantsVideo else { return }
        wantsVideo = active
        activation += 1
        if active {
            start()
        } else {
            state = .off
            stopSession()
        }
    }

    private func start() {
        guard Self.canAskForCamera else {
            state = .noCamera
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startSession()
        case .notDetermined:
            state = .starting
            let activation = activation
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor in
                    guard let self, self.activation == activation else { return }
                    if granted { self.startSession() } else { self.state = .denied }
                }
            }
        default:
            state = .denied
        }
    }

    /// Runs the preferred camera, swapping it in if the preferred camera has changed.
    private func startSession() {
        guard let camera = AVCaptureDevice.systemPreferredCamera ?? AVCaptureDevice.default(for: .video) else {
            state = .noCamera
            return
        }
        state = .starting
        cameraID = camera.uniqueID
        let activation = activation
        capture.run(cameraID: camera.uniqueID) { [weak self] isRunning in
            Task { @MainActor in
                guard let self, self.activation == activation else { return }
                self.state = isRunning ? .live : .noCamera
            }
        }
    }

    private func stopSession() {
        guard cameraID != nil else { return }
        capture.stop()
    }

    /// Unplugging the camera in use hands over to the next one, or the page says there is none.
    @objc private nonisolated func cameraDisconnected(_ notification: Notification) {
        let leaving = (notification.object as? AVCaptureDevice)?.uniqueID
        Task { @MainActor [weak self] in
            guard let self, self.wantsVideo, leaving == self.cameraID else { return }
            self.activation += 1
            self.startSession()
        }
    }

    /// Plugging in a camera while the page says there is none starts it.
    @objc private nonisolated func cameraConnected(_ notification: Notification) {
        Task { @MainActor [weak self] in
            guard let self, self.wantsVideo, self.state == .noCamera, Self.canAskForCamera else { return }
            self.activation += 1
            self.start()
        }
    }

    /// A camera that fails while running stops; leaving the page and coming back tries again.
    /// Unplugging the camera in use also reports an error, which is left to `cameraDisconnected`
    /// so it does not stop the camera that took over.
    @objc private nonisolated func sessionFailed(_ notification: Notification) {
        let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError
        guard error?.code != .deviceWasDisconnected else { return }
        Task { @MainActor [weak self] in
            guard let self, self.wantsVideo else { return }
            self.activation += 1
            self.state = .noCamera
            self.stopSession()
        }
    }
}

/// The capture session, configured, started and stopped only on its own serial queue, because
/// `startRunning` and `stopRunning` block until the camera answers. The main actor only reads
/// `session` to attach the preview.
private final class CaptureSession: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "io.github.chrouos.boughmate.mirror")

    func run(cameraID: String, then report: @escaping @Sendable (_ isRunning: Bool) -> Void) {
        queue.async { [self] in
            // A camera unplugged and plugged back in comes back as a new device with the same ID,
            // and the old one never reconnects.
            let current = (session.inputs.first as? AVCaptureDeviceInput)?.device
            if current?.uniqueID != cameraID || current?.isConnected != true {
                session.beginConfiguration()
                session.inputs.forEach(session.removeInput)
                if let camera = AVCaptureDevice(uniqueID: cameraID),
                   let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) {
                    session.addInput(input)
                }
                // 720p is sharp enough for the small preview and costs less than the default.
                session.sessionPreset = session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high
                session.commitConfiguration()
            }
            if !session.inputs.isEmpty, !session.isRunning { session.startRunning() }
            report(session.isRunning)
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }
}

/// The Mirror page: the camera filling the page, or a short line when it cannot show.
struct NotchMirrorView: View {
    @ObservedObject var mirror: CameraMirror
    let language: SettingsLanguage

    static let tint = Color(red: 0.98, green: 0.62, blue: 0.84)
    static let width: CGFloat = 440
    private static let padding: CGFloat = 20
    /// The preview is 16:9 at the page's own width.
    private static let previewHeight = ((width - 2 * padding) * 9 / 16).rounded()
    static let contentHeight = previewHeight + 14
    private static let cornerRadius: CGFloat = 18

    var body: some View {
        Group {
            if mirror.state == .live {
                MirrorPreview(preview: mirror.preview, cornerRadius: Self.cornerRadius)
                    .accessibilityElement()
                    .accessibilityLabel(language.text("相機預覽"))
            } else {
                placeholder
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.previewHeight)
        .padding(.horizontal, Self.padding)
        .padding(.bottom, 14)
        .foregroundStyle(.white)
    }

    private var placeholder: some View {
        VStack(spacing: 10) {
            Image(systemName: mirror.state == .denied ? "video.slash" : NotchTab.mirror.icon)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Self.tint.opacity(isWaiting ? 0.5 : 1))
                .accessibilityLabel(language.text("正在打開相機"))
                .accessibilityHidden(!isWaiting)
            switch mirror.state {
            case .denied:
                Text(language.text("Boughmate 沒有使用相機的權限。請在系統設定的「隱私權與安全性 → 相機」允許。"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                TintedCapsuleButton(title: language.text("打開系統設定"), icon: "gear", tint: Self.tint) {
                    guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")
                    else { return }
                    NSWorkspace.shared.open(url)
                }
            case .noCamera:
                Text(language.text("找不到相機"))
                    .font(.system(size: 13, weight: .semibold))
            case .off, .starting, .live:
                EmptyView()
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: Self.cornerRadius).fill(.white.opacity(0.06)))
    }

    private var isWaiting: Bool { mirror.state != .denied && mirror.state != .noCamera }
}

/// The camera's picture, flipped like a mirror so moving left moves left on screen.
private struct MirrorPreview: NSViewRepresentable {
    let preview: AVCaptureVideoPreviewLayer
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSView { PreviewView(preview: preview, cornerRadius: cornerRadius) }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class PreviewView: NSView {
        private let preview: AVCaptureVideoPreviewLayer

        init(preview: AVCaptureVideoPreviewLayer, cornerRadius: CGFloat) {
            self.preview = preview
            super.init(frame: .zero)
            wantsLayer = true
            layer?.cornerRadius = cornerRadius
            layer?.masksToBounds = true
            layer?.cornerCurve = .continuous
            layer?.backgroundColor = NSColor.black.cgColor
            // The preview is shown once the camera runs, so its connection is already there.
            if let connection = preview.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
            layer?.addSublayer(preview)
        }

        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview.frame = bounds
            CATransaction.commit()
        }
    }
}
