import Foundation

/// Two fans that remember what they were told, in place of the Mac's own.
final class FakeFans: FanHardware, @unchecked Sendable {
    private let lock = NSLock()
    private var held: [Double?] = [nil, nil]
    private var refusesSecond = false
    private var isReadable = true
    private var refusalsLeft = 0
    private var failedReleasesLeft = 0

    var targets: [Double?] { lock.withLock { held } }
    func refuseSecond(_ refuses: Bool) { lock.withLock { refusesSecond = refuses } }

    func setReadable(_ readable: Bool) { lock.withLock { isReadable = readable } }
    func refuseNext(_ count: Int) { lock.withLock { refusalsLeft = count } }
    func failNextReleases(_ count: Int) { lock.withLock { failedReleasesLeft = count } }

    func fans() -> [Fan] {
        guard lock.withLock({ isReadable }) else { return [] }
        return [Fan(speed: 2400, minimum: 1200, maximum: 6000), Fan(speed: 1000, minimum: 1200, maximum: 7200)]
    }
    func hold(_ index: Int, at speed: Double) -> Bool {
        lock.withLock {
            guard !(refusesSecond && index == 1) else { return false }
            guard refusalsLeft == 0 else {
                refusalsLeft -= 1
                return false
            }
            held[index] = speed
            return true
        }
    }
    func release(_ index: Int) -> Bool {
        lock.withLock {
            guard failedReleasesLeft == 0 else {
                failedReleasesLeft -= 1
                return false
            }
            held[index] = nil
            return true
        }
    }
}

/// Counts launches and sets the heat, shared with the closures the control takes.
final class Surroundings: @unchecked Sendable {
    private let lock = NSLock()
    private var launches = 0
    var thermal = ProcessInfo.ThermalState.nominal
    var launchCount: Int { lock.withLock { launches } }
    private var tookFirst = false
    func takeFirst() -> Bool { lock.withLock { defer { tookFirst = true }; return !tookFirst } }
    func countLaunch() { lock.withLock { launches += 1 } }
}

@main
enum FanCheck {
    @MainActor static func main() async throws {
        let fan = Fan(speed: 2400, minimum: 1200, maximum: 6000)
        precondition(fan.level == 0.25 && fan.speed(at: 0.5) == 3600)
        precondition(fan.speed(at: -1) == 1200 && fan.speed(at: 9) == 6000, "a speed stays within the fan's range")
        precondition(Fan(speed: 0, minimum: 1200, maximum: 6000).level == 0, "a stopped fan is not below the bar")
        for setting in [FanSetting.automatic, .manual(0), .manual(0.35), .manual(1)] {
            precondition(FanSetting(line: setting.line) == setting)
        }
        for line in ["", "1.1", "-0.1", "nan", "inf", "auto "] { precondition(FanSetting(line: line) == nil, line) }
        precondition(FanBar.level(at: 198, width: 200) == 1 && FanBar.level(at: -5, width: 200) == 0)

        let folder = URL(fileURLWithPath: "/tmp/boughmate-fans-\(getpid())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("fans.sock").path
        func settle(_ what: String, _ done: () -> Bool) async {
            for _ in 0..<200 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
            precondition(done(), what)
        }

        // The helper, run here without root against the stand-in fans.
        let fans = FakeFans()
        let around = Surroundings()
        let launch: FanControl.Launch = { path, _ in
            around.countLaunch()
            Thread.detachNewThread {
                guard let fd = LocalSocket.connect(to: path) else { return }
                FanHelper.serve(fd, hardware: fans)
                close(fd)
            }
            return .started
        }
        func makeControl(user: uid_t = getuid(), launch: @escaping FanControl.Launch) -> FanControl {
            FanControl(hasFans: true, socketPath: path, helperUser: user, thermalState: { around.thermal }, launch: launch)
        }
        let language = SettingsLanguage.traditionalChinese
        let control = makeControl(launch: launch)
        control.set(.automatic, language: language)
        precondition(around.launchCount == 0 && control.note == nil, "leaving the fans alone asks for nothing")

        control.set(.manual(0.5), language: language)
        precondition(control.note == .authorizing)
        await settle("every fan takes the level within its own range") { fans.targets == [3600, 4200] }
        precondition(control.note == nil && control.setting == .manual(0.5))
        precondition(!FileManager.default.fileExists(atPath: path), "nothing else can connect once the helper has")
        control.set(.manual(0), language: language)
        await settle("the slowest is the fan's own minimum") { fans.targets == [1200, 1200] }
        control.set(.automatic, language: language)
        await settle("automatic gives the fans back") { fans.targets == [nil, nil] }
        control.set(.manual(1), language: language)
        await settle("full speed") { fans.targets == [6000, 7200] }
        precondition(around.launchCount == 1, "the password is asked for once")

        // Heat takes back a chosen speed, except the one that cools the most.
        around.thermal = .serious
        control.thermalStateChanged()
        precondition(control.setting == .manual(1) && control.note == nil)
        control.set(.manual(0.3), language: language)
        precondition(control.setting == .automatic && control.note == .overheated, "a hot Mac refuses a lower speed")
        await settle("the fans are given back when hot") { fans.targets == [nil, nil] }
        around.thermal = .nominal
        control.set(.manual(0.3), language: language)
        await settle("cool again") { fans.targets[0] != nil }
        around.thermal = .critical
        control.thermalStateChanged()
        await settle("heat later on also gives them back") { fans.targets == [nil, nil] }
        precondition(control.setting == .automatic && control.note == .overheated)
        around.thermal = .nominal

        // A fan that refuses leaves none held.
        fans.refuseSecond(true)
        control.set(.manual(0.5), language: language)
        await settle("a refusal is reported") { control.note == .failed }
        precondition(control.setting == .automatic && fans.targets == [nil, nil], "a refusal leaves no fan held")
        fans.refuseSecond(false)

        // The app ending, however it ends, closes the socket.
        control.set(.manual(0.5), language: language)
        await settle("held again") { fans.targets == [3600, 4200] }
        control.stop()
        await settle("quitting gives the fans back") { fans.targets == [nil, nil] }

        // Giving the fans back must not depend on a lucky read or write: no helper is left to retry.
        let unreadable = makeControl(launch: launch)
        unreadable.set(.manual(0.5), language: language)
        await settle("held before the read fails") { fans.targets == [3600, 4200] }
        fans.setReadable(false)
        unreadable.stop()
        await settle("fans that cannot be read are still given back") { fans.targets == [nil, nil] }
        fans.setReadable(true)
        let stubborn = makeControl(launch: launch)
        stubborn.set(.manual(0.5), language: language)
        await settle("held before the release fails") { fans.targets == [3600, 4200] }
        fans.failNextReleases(3)
        stubborn.stop()
        await settle("a release that fails is tried again") { fans.targets == [nil, nil] }

        // The answer to an earlier speed arrives after a newer one was sent.
        let hasty = makeControl(launch: launch)
        hasty.set(.manual(0.2), language: language)
        await settle("held before the refusal") { fans.targets[0] != nil }
        fans.refuseNext(2)
        hasty.set(.manual(0.3), language: language)
        hasty.set(.manual(0.8), language: language)
        await settle("the refusal shows") { hasty.note == .failed }
        await settle("fans shown as automatic are not held") { fans.targets == [nil, nil] }
        precondition(hasty.setting == .automatic)
        hasty.stop()

        // A helper that is killed cannot give the fans back, so the app says so and 自動 starts another.
        let killed = makeControl { path, _ in
            around.countLaunch()
            let isFirst = around.takeFirst()
            Thread.detachNewThread {
                guard let fd = LocalSocket.connect(to: path) else { return }
                if isFirst {
                    var line = [UInt8](repeating: 0, count: 16)
                    _ = read(fd, &line, line.count)
                    for index in 0..<2 { _ = fans.hold(index, at: 3000) }
                } else {
                    FanHelper.serve(fd, hardware: fans)
                }
                close(fd)
            }
            return .started
        }
        killed.set(.manual(0.5), language: language)
        await settle("a killed helper is reported") { killed.note == .interrupted }
        precondition(killed.setting == .automatic && fans.targets == [3000, 3000])
        killed.set(.automatic, language: language)
        await settle("自動 gives back what a killed helper left held") { fans.targets == [nil, nil] }
        await settle("and clears the message") { killed.note == nil }
        killed.stop()

        // The dialog stays open while the Mac heats up.
        let heated = makeControl { path, prompt in
            try? await Task.sleep(for: .milliseconds(150))
            return await launch(path, prompt)
        }
        heated.set(.manual(0.3), language: language)
        around.thermal = .serious
        heated.set(.manual(0.4), language: language)
        precondition(heated.note == .overheated)
        try await Task.sleep(for: .milliseconds(500))
        precondition(heated.note == .overheated && fans.targets == [nil, nil],
                     "the reason a speed was dropped stays once the helper connects")
        around.thermal = .nominal
        heated.stop()

        let cancelled = makeControl { _, _ in .cancelled }
        cancelled.set(.manual(0.5), language: language)
        await settle("Cancel in the dialog returns to automatic") { cancelled.setting == .automatic && cancelled.note == nil }
        let refused = makeControl { _, _ in .failed }
        refused.set(.manual(0.5), language: language)
        await settle("a helper that cannot start is not blamed on the Mac") { refused.note == .notAuthorized && refused.setting == .automatic }

        // Only root may pose as the helper: here it runs as this user and is turned away.
        let strict = makeControl(user: 0, launch: launch)
        strict.set(.manual(0.5), language: language)
        try await Task.sleep(for: .milliseconds(300))
        precondition(strict.note == .authorizing && fans.targets == [nil, nil], "a helper that is not root is turned away")
        strict.stop()

        // The card is offered only where there is something to show.
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func offersFans(_ hasFans: Bool) -> Bool {
            NotchController(defaults: defaults, fanControl: FanControl(hasFans: hasFans, launch: launch))
                .availableHomeKinds.contains(.fans)
        }
        precondition(offersFans(true) && !offersFans(false), "a Mac without fans is not offered their card")
        precondition(!HomeLayout.Card(kind: .fans, width: 1).fitsGrid, "the speed keeps room for its unit")

        // This Mac's own fans, read only. Without root a write must be refused rather than crash.
        if let smc = SMC(), let first = smc.fans().first {
            precondition(first.maximum > first.minimum && first.speed >= 0)
            precondition(getuid() == 0 || !smc.release(0), "only root can write")
            print("this Mac's fans: " + smc.fans().map { "\(Int($0.speed)) rpm" }.joined(separator: ", "))
        }
        print("PASS fan levels, the helper's socket, giving the fans back, heat and refusals")
    }
}
