import AppKit
import Darwin

/// Who decides how fast the fans run.
enum FanSetting: Equatable {
    case automatic
    /// Held between the slowest (0) and the fastest (1) each fan runs.
    case manual(Double)

    /// One line on the socket.
    var line: String {
        switch self {
        case .automatic: "auto"
        case .manual(let level): String(format: "%.3f", locale: nil, level)
        }
    }

    init?(line: String) {
        if line == "auto" {
            self = .automatic
        } else if let level = Double(line), (0...1).contains(level) {
            self = .manual(level)
        } else {
            return nil
        }
    }
}

/// The part that runs as root, since macOS lets no one else set a fan. The app starts it after the
/// person enters their password, and it lives only as long as the app's end of the socket: quitting
/// or crashing closes that, and the fans go back to macOS. Nothing is installed, and all it accepts
/// is a level within what the fans are built for.
enum FanHelper {
    static let flag = "--fan-helper"
    /// Signals close this, so being stopped ends the same way as the app quitting.
    private static var socket: Int32 = -1

    static func run(socketPath: String) {
        guard let hardware = SMC(), let fd = LocalSocket.connect(to: socketPath) else { return }
        socket = fd
        for number in [SIGTERM, SIGINT, SIGHUP] { signal(number) { _ in shutdown(FanHelper.socket, SHUT_RDWR) } }
        serve(fd, hardware: hardware)
        close(fd)
    }

    /// Applies each line until the other end goes, then gives the fans back.
    static func serve(_ fd: Int32, hardware: some FanHardware) {
        // Read once: the range never changes, and giving the fans back must not wait on a read.
        let fans = hardware.fans()
        defer { _ = apply(.automatic, to: fans, of: hardware) }
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 256)
        while true {
            let count = read(fd, &chunk, chunk.count)
            if count < 0, errno == EINTR { continue }
            guard count > 0, buffer.count + count <= 4096 else { return }
            buffer.append(contentsOf: chunk[0..<count])
            while let end = buffer.firstIndex(of: 0x0A) {
                let line = String(decoding: buffer[buffer.startIndex..<end], as: UTF8.self)
                buffer.removeSubrange(buffer.startIndex...end)
                let applied = FanSetting(line: line).map { apply($0, to: fans, of: hardware) } ?? false
                // One fan may have taken the speed before another refused it.
                if !applied { _ = apply(.automatic, to: fans, of: hardware) }
                guard write(fd, applied ? "1" : "0", 1) == 1 else { return }
            }
        }
    }

    private static func apply(_ setting: FanSetting, to fans: [Fan], of hardware: some FanHardware) -> Bool {
        guard !fans.isEmpty else { return false }
        // Every fan is tried even after one refuses, above all when giving them back.
        return fans.enumerated().map { index, fan in
            switch setting {
            case .automatic: release(index, of: hardware)
            case .manual(let level): hardware.hold(index, at: fan.speed(at: level))
            }
        }.allSatisfy { $0 }
    }

    /// Tries for a second, since once the helper ends nothing else can give the fan back.
    private static func release(_ index: Int, of hardware: some FanHardware) -> Bool {
        for _ in 0..<10 {
            if hardware.release(index) { return true }
            usleep(100_000)
        }
        return false
    }
}

/// Sets the fans from the Status page. Like Keep Awake it is not saved: the fans go back to macOS
/// when the app ends, and also when the Mac gets too hot for a speed chosen earlier.
@MainActor
final class FanControl: ObservableObject {
    enum Note: Equatable {
        case authorizing
        /// The password step ended without a helper, so nothing was changed.
        case notAuthorized
        /// The Mac refused the speed.
        case failed
        /// The helper was killed before it could give the fans back, so they may still be held.
        case interrupted
        case overheated
    }

    /// Starts the helper as root, told where to connect. Returns once it is running.
    typealias Launch = @Sendable (_ socketPath: String, _ prompt: String) async -> LaunchResult
    enum LaunchResult { case started, cancelled, failed }

    @Published private(set) var setting: FanSetting = .automatic
    @Published private(set) var note: Note?
    /// Some Macs, such as the MacBook Air, have none.
    let hasFans: Bool

    private let socketPath: String
    private let helperUser: uid_t
    private let launch: Launch
    private let thermalState: () -> ProcessInfo.ThermalState
    private var listener: DispatchSourceRead?
    private var helper: (fd: Int32, source: DispatchSourceRead)?
    private var launching: Task<Void, Never>?
    /// Set when a helper is killed while holding a speed, until another takes over.
    private var mayStillBeHeld = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    /// How long a started helper may take to connect. macOS checks a newly built app before its
    /// first run as root, which took 4 seconds on an M1 Pro.
    private static let connectLimit: Duration = .seconds(30)

    init(hasFans: Bool = SMC()?.fans().isEmpty == false, socketPath: String = LocalSocket.path("fans.sock"),
         helperUser: uid_t = 0, thermalState: @escaping () -> ProcessInfo.ThermalState = { ProcessInfo.processInfo.thermalState },
         launch: @escaping Launch = FanControl.launchAsAdministrator) {
        self.hasFans = hasFans
        self.socketPath = socketPath
        self.helperUser = helperUser
        self.thermalState = thermalState
        self.launch = launch
    }

    /// The first manual speed asks for the password; the helper then stays until the app ends.
    func set(_ setting: FanSetting, language: SettingsLanguage) {
        if isTooHot(for: setting) {
            yieldToHeat()
            return
        }
        self.setting = setting
        if helper != nil {
            note = nil
            send()
        } else if launching != nil {
            // The helper gets whatever is set once it connects.
            note = setting == .automatic && !mayStillBeHeld ? nil : .authorizing
        } else if setting != .automatic || mayStillBeHeld {
            start(prompt: language.text("Boughmate 需要管理員權限才能調整風扇轉速。結束 App 後，風扇會交回系統控制。"))
        } else {
            note = nil
        }
    }

    /// The helper sees its connection close and gives the fans back.
    func stop() {
        launching?.cancel()
        launching = nil
        closeListener()
        closeHelper()
        setting = .automatic
        note = nil
    }

    // MARK: Heat and sleep

    /// Full speed cools as much as the Mac can, so it never has to give way.
    private func isTooHot(for setting: FanSetting) -> Bool {
        guard case .manual(let level) = setting, level < 1 else { return false }
        let state = thermalState()
        return state == .serious || state == .critical
    }

    func thermalStateChanged() {
        if isTooHot(for: setting) { yieldToHeat() }
    }

    private func yieldToHeat() {
        setting = .automatic
        note = .overheated
        send()
    }

    /// Watches only while there is a helper, and only for notifications, so nothing is polled.
    private func observe() {
        func add(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor () -> Void) {
            observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated(action)
            }))
        }
        add(.default, ProcessInfo.thermalStateDidChangeNotification) { [weak self] in self?.thermalStateChanged() }
        // Sleep can reset the fans to automatic.
        add(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification) { [weak self] in
            guard let self, self.setting != .automatic else { return }
            self.send()
        }
    }

    // MARK: The helper

    private func start(prompt: String) {
        guard let fd = LocalSocket.listen(at: socketPath) else {
            endWithoutHelper(.notAuthorized)
            return
        }
        note = .authorizing
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.acceptHelper(from: fd) }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        listener = source
        launching = Task { [weak self, launch, socketPath] in
            let result = await launch(socketPath, prompt)
            if result == .started { try? await Task.sleep(for: Self.connectLimit) }
            // Cancelled once the helper connects, or when the app stops.
            guard !Task.isCancelled, let self else { return }
            self.launching = nil
            self.closeListener()
            self.endWithoutHelper(result == .cancelled ? nil : .notAuthorized)
        }
    }

    private func acceptHelper(from listener: Int32) {
        guard let fd = LocalSocket.accept(from: listener, user: helperUser) else { return }
        launching?.cancel()
        launching = nil
        closeListener()
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.readAnswer(from: fd) }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        helper = (fd, source)
        mayStillBeHeld = false
        observe()
        if isTooHot(for: setting) {
            yieldToHeat()
        } else {
            if note == .authorizing { note = nil }
            send()
        }
    }

    private func send() {
        guard let helper else { return }
        let line = setting.line + "\n"
        // A helper that is gone also closes its end, which `readAnswer` reports.
        _ = write(helper.fd, line, line.utf8.count)
    }

    private func readAnswer(from fd: Int32) {
        var answers = [UInt8](repeating: 0, count: 64)
        let count = read(fd, &answers, answers.count)
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0 else {
            closeHelper()
            if setting != .automatic {
                mayStillBeHeld = true
                endWithoutHelper(nil)
            }
            return
        }
        guard answers[0..<count].contains(UInt8(ascii: "0")) else { return }
        note = .failed
        // A newer speed may already be on its way, so the helper is told what the page now shows.
        if setting != .automatic {
            setting = .automatic
            send()
        }
    }

    private func endWithoutHelper(_ reason: Note?) {
        setting = .automatic
        note = mayStillBeHeld ? .interrupted : reason
    }

    private func closeListener() {
        guard let listener else { return }
        listener.cancel()
        self.listener = nil
        unlink(socketPath)
    }

    private func closeHelper() {
        observers.forEach { $0.removeObserver($1) }
        observers = []
        helper?.source.cancel()
        helper = nil
    }

    /// Asks with the system's own password dialog. Arguments go to the script as they are, so a
    /// path never becomes part of its text.
    nonisolated static let launchAsAdministrator: Launch = { socketPath, prompt in
        guard let executable = Bundle.main.executableURL?.path else { return .failed }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", """
            on run {executable, socketPath, reason}
                do shell script quoted form of executable & " \(FanHelper.flag) " & quoted form of socketPath & ¬
                    " >/dev/null 2>&1 </dev/null &" with prompt reason with administrator privileges
            end run
            """, executable, socketPath, prompt]
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                process.terminationHandler = { process in
                    let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    // -128 is the dialog's Cancel.
                    continuation.resume(returning: process.terminationStatus == 0 ? .started
                        : message.contains("-128") ? .cancelled : .failed)
                }
                do { try process.run() } catch {
                    process.terminationHandler = nil
                    continuation.resume(returning: .failed)
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }
}
