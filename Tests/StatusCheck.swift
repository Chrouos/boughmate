import AppKit
import SwiftUI

@main
enum StatusCheck {
    @MainActor static func main() async throws {
        let first = SystemStatus.CPUTicks(user: 10, system: 20, idle: 30, nice: 0)
        let second = SystemStatus.CPUTicks(user: 20, system: 30, idle: 60, nice: 10)
        precondition(second.usage(since: first) == 0.5)
        precondition(first.usage(since: first) == nil)
        let wrapping = SystemStatus.CPUTicks(user: .max, system: 30, idle: 59, nice: 10)
        let wrapped = SystemStatus.CPUTicks(user: 0, system: 30, idle: 60, nice: 10)
        precondition(wrapped.usage(since: wrapping) == 0.5)

        let firstNetwork = SystemStatus.NetworkSample(time: 1, counters: [
            "en0": .init(received: UInt32.max - 99, sent: 100),
            "en1": .init(received: 100, sent: 100)
        ])
        let nextNetwork = SystemStatus.NetworkSample(time: 3, counters: [
            "en0": .init(received: 100, sent: 400),
            "en2": .init(received: 10_000, sent: 20_000)
        ])
        precondition(nextNetwork.rate(since: firstNetwork) == .init(download: 100, upload: 150))
        precondition(firstNetwork.rate(since: firstNetwork) == nil)
        let restarted = SystemStatus.NetworkSample(time: 5, counters: ["en0": .init(received: 10, sent: 10)])
        precondition(restarted.rate(since: nextNetwork) == .init(download: 0, upload: 0))
        let heavy = SystemStatus.NetworkSample(time: 7, counters: ["en0": .init(received: 10 + 2_500_000_000, sent: 10)])
        precondition(heavy.rate(since: restarted) == .init(download: 1_250_000_000, upload: 0),
                     "a saturated 10GbE link is not mistaken for a restart")

        let now = Date(timeIntervalSince1970: 1_000)
        // A view redrawn between ticks still holds the last tick's time, from before the countdown began.
        let begun = Date(timeIntervalSince1970: 1_800_000_000)
        let skipped = CountdownTimer(duration: 300, state: .running(end: begun + 300))
        precondition(skipped.remaining(at: begun - 0.8) == 300, "a new countdown never shows more than its length")
        var countdown = CountdownTimer(duration: 300)
        precondition(!countdown.isActive && countdown.remaining(at: now) == 300)
        countdown.start(at: now)
        precondition(countdown.remaining(at: now + 60) == 240 && countdown.fractionLeft(at: now + 60) == 0.8)
        countdown.pause(at: now + 60)
        precondition(countdown.remaining(at: now + 600) == 240, "a paused countdown holds its time")
        countdown.start(at: now + 600)
        precondition(countdown.state == .running(end: now + 840), "resuming continues from the time left")
        countdown.add(60)
        precondition(countdown.state == .running(end: now + 900) && countdown.duration == 360,
                     "added time lengthens the ring so it stays in range")
        precondition(countdown.remaining(at: now + 2_000) == 0)
        var idle = CountdownTimer(duration: 60)
        idle.add(-60)
        precondition(idle.duration == 60, "the countdown keeps at least a minute")
        precondition(CountdownTimer.clock(65) == "1:05" && CountdownTimer.clock(3_723) == "1:02:03")
        precondition(CountdownTimer.clock(59.2) == "1:00", "the clock rounds up so it never shows 0:00 early")
        precondition(CountdownTimer.badge(125) == "3" && CountdownTimer.badge(45) == "45",
                     "the badge shows minutes left, then seconds in the last minute")

        let quotas = CompactAIReadings(
            codex: [.init(usedPercent: 30, windowDurationMins: 300, resetsAt: 900),
                    .init(usedPercent: 55, windowDurationMins: 10_080, resetsAt: nil)],
            claude: [.init(usedPercent: 90, windowDurationMins: 300, resetsAt: 900),
                     .init(usedPercent: 20, windowDurationMins: 10_080, resetsAt: 2_000)])
        precondition(quotas.tightest(.codex, at: now)?.usedPercent == 55, "the summary shows the tightest Codex window")
        precondition(quotas.tightest(.claude, at: now)?.usedPercent == 20,
                     "a Claude Code reading past its reset is not shown as current")
        precondition(CompactAIReadings().tightest(.claude, at: now) == nil)

        precondition(StatusTone.battery(.init(fraction: 0.19, isCharging: false)) == .warning)
        precondition(StatusTone.battery(.init(fraction: 0.10, isCharging: false)) == .critical)
        precondition(StatusTone.battery(.init(fraction: 0.10, isCharging: true)) == .normal)
        let fullOnAC = SystemStatus.Battery(fraction: 1, isCharging: false, isPluggedIn: true)
        precondition(!fullOnAC.isOnBattery && NotchStatusView.powerLabel(fullOnAC, language: .english) == "Plugged in",
                     "a charged battery on AC power is not reported as running on battery")
        precondition(StatusTone.battery(.init(fraction: 0.10, isCharging: false, isPluggedIn: true)) == .normal)
        precondition(StatusTone.disk(.init(free: 10, total: 100)) == .warning)
        precondition(StatusTone.disk(.init(free: 5, total: 100)) == .critical)
        precondition(SystemStatus.Disk(free: 5, total: 100).freeFraction == 0.05,
                     "the disk bar fills with free space, so a nearly full disk is a short red bar")
        for destination in SystemDestination.allCases {
            // Every Status card opens something on this Mac: the app, or a System Settings pane.
            precondition(destination.url.map { $0.isFileURL || NSWorkspace.shared.urlForApplication(toOpen: $0) != nil } == true,
                         "\(destination) has a way to open")
        }
        precondition(StatusTone.thermal(.nominal) == .normal)
        precondition(StatusTone.thermal(.critical) == .critical)
        precondition(StatusTone.thermal(nil) == .unavailable)
        func thermalValue(_ temperature: Double?) -> String {
            NotchStatusView.thermalValue(.init(cpu: nil, memory: nil, battery: nil, thermal: .fair, disk: nil, network: nil,
                                               temperature: temperature), language: .english)
        }
        precondition(thermalValue(72) == "72°C" && thermalValue(nil) == "Warm",
                     "a Mac whose sensors cannot be read still says how hot it is")
        precondition(NotchStatusView.thermalValue(nil, language: .english) == "—")
        precondition(CompactStatusDetail(width: 24, height: 52) == .icon)
        precondition(CompactStatusDetail(width: 80, height: 12) == .icon)
        precondition(CompactStatusDetail(width: 80, height: 20) == .inline)
        precondition(CompactStatusDetail(width: 54, height: 52) == .value)
        precondition(CompactStatusDetail(width: 80, height: 52) == .labeled)
        precondition(CompactStatusDetail(width: 80, height: 72) == .progress)
        precondition(CompactStatusRowPlacement.centerY(panelHeight: 120, rowHeight: 42, cameraInset: 32) == 60)
        precondition(CompactStatusRowPlacement.centerY(panelHeight: 44, rowHeight: 10, cameraInset: 32) == 37)
        precondition(CompactStatusRowPlacement.centerY(panelHeight: 12, rowHeight: 9, cameraInset: 0) == 6)

        let builtIn = CompactStatusLayout(metrics: [.cpu, .memory, .battery, .thermal, .disk, .network],
                                          cameraWidth: 185)
        precondition(builtIn.leading == .cpu && builtIn.trailing == .memory)
        precondition(builtIn.supplemental == [.battery, .thermal, .disk, .network])
        precondition(builtIn.minimumWidth >= 185 + 2 * (22 + 16))
        precondition(builtIn.automaticWidth >= 4 * 80)

        let single = CompactStatusLayout(metrics: [.disk], cameraWidth: 185)
        precondition(single.leading == .disk && single.trailing == nil && single.supplemental.isEmpty)

        // Beside the camera, every long reading fits at the automatic width. A side has 4 points of padding.
        func measured(_ view: some View) -> CGFloat { NSHostingView(rootView: view.fixedSize()).fittingSize.width }
        let sidePadding: CGFloat = 8
        // The rate's font size on a bar as high as a camera.
        let rateFont: CGFloat = 11 * 0.85
        for rate in [999, 999_900, 99_900_000, 999_900_000] as [Double] {
            let width = measured(NetworkRateLabel(bytesPerSecond: rate, direction: .download, fontSize: rateFont))
            print("rate \(Int(rate)) B/s is \(width) points wide")
            precondition(width + sidePadding <= CompactStatusLayout.sideWidth(for: .network))
        }
        let readings: [CompactStatusMetric: [String]] = [
            .disk: [999_000_000_000, 99_000_000_000, 9_900_000_000_000, 999_900_000].map(NotchStatusView.diskSpace),
            .thermal: ["108°C"]
        ]
        for metric in CompactStatusMetric.allCases where metric != .network {
            for reading in readings[metric] ?? ["100%"] {
                let width = measured(Text(reading).font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit()))
                precondition(width + sidePadding <= CompactStatusLayout.sideWidth(for: metric), "\(metric) \(reading): \(width)")
            }
        }
        let network = CompactStatusLayout.sideWidth(for: .network)
        for metrics in [[.network, .cpu], [.cpu, .network], [.network]] as [[CompactStatusMetric]] {
            precondition(CompactStatusLayout(metrics: metrics, cameraWidth: 185).automaticWidth == 185 + 2 * network,
                         "both sides are as wide as the network's, which keeps the camera centred")
        }
        precondition(CompactStatusLayout(metrics: [.cpu, .disk, .network], cameraWidth: 185).automaticWidth == 185 + 2 * 64,
                     "a rate in the row below does not widen the sides")

        let external = CompactStatusLayout(metrics: [.cpu, .network], cameraWidth: 0)
        precondition(external.leading == nil && external.trailing == nil)
        precondition(external.supplemental == [.cpu, .network] && external.automaticWidth == 160)

        let status = SystemStatus()
        status.setActive(true)
        precondition(status.snapshot?.cpu == nil)
        guard let memory = status.snapshot?.memory else { fatalError("Missing memory sample") }
        precondition(memory.total > 0 && memory.used <= memory.total)
        try await Task.sleep(for: .milliseconds(2300))
        guard let cpu = status.snapshot?.cpu else { fatalError("Missing second CPU sample") }
        precondition((0...1).contains(cpu))
        status.setActive(false)
        precondition(status.snapshot == nil)
        status.setActive(true, includesStorageAndNetwork: true)
        precondition(status.snapshot?.cpu == nil && status.history.count == 1 && status.history[0].cpu == nil
                     && status.snapshot?.network == nil,
                     "the usage from before a pause is not shown, or added to the trend, after resuming")
        // The disk answers after the sample, off the main thread.
        let opened = ContinuousClock.now
        while status.snapshot?.disk == nil, opened.duration(to: .now) < .seconds(1) { try await Task.sleep(for: .milliseconds(20)) }
        guard let disk = status.snapshot?.disk else { fatalError("Missing disk capacity") }
        precondition(disk.total > 0 && disk.free <= disk.total)
        // macOS may repeat its CPU counts for up to a second. The reading still comes before the usual two.
        let resumed = ContinuousClock.now
        while status.snapshot?.cpu == nil, resumed.duration(to: .now) < .milliseconds(1800) { try await Task.sleep(for: .milliseconds(50)) }
        precondition(status.snapshot?.cpu != nil && status.snapshot?.network != nil,
                     "a fresh CPU and network reading comes soon after resuming")
        status.setActive(true)
        precondition(status.snapshot?.disk == nil && status.snapshot?.network == nil)
        precondition(status.snapshot?.temperature == nil, "the sensors are left alone until something shows them")
        status.setActive(true, includesTemperature: true)
        // The sensors answer after the sample, off the main thread.
        let asked = ContinuousClock.now
        while status.snapshot?.temperature == nil, asked.duration(to: .now) < .seconds(1) { try await Task.sleep(for: .milliseconds(20)) }
        // A Mac whose sensors have other names has no reading, which is fine; a wrong one is not.
        if let temperature = status.snapshot?.temperature {
            precondition((10...130).contains(temperature) && temperature == temperature.rounded())
            print("this Mac's processor: \(Int(temperature))°C")
        }
        status.setActive(false)
        print("PASS system status CPU and network deltas, disk capacity, live sampling, and lifecycle")

        // The pet's pose, checked against the table in docs/module/pet.md.
        typealias Badge = NotchPetBadge
        func reading(cpu: Double = 0.2, memory: Double = 0.5, battery: SystemStatus.Battery? = nil,
                     thermal: ProcessInfo.ThermalState = .nominal, diskFree: UInt64? = nil) -> SystemStatus.Snapshot {
            SystemStatus.Snapshot(cpu: cpu, memory: .init(used: UInt64(memory * 1000), total: 1000), battery: battery,
                                  thermal: thermal, disk: diskFree.map { .init(free: $0, total: 100) }, network: nil)
        }
        func pose(_ snapshot: SystemStatus.Snapshot?, mail: Bool = false, poked: Bool = false, cheering: Bool = false,
                  held: Bool = true, lowPower: Bool = false, working: Bool = false, awake: Bool = false,
                  from poses: [NotchPetPose] = NotchPetPose.allCases) -> NotchPetPose {
            Badge.pose(from: poses, hasMail: mail, isPoked: poked, isCheering: cheering, snapshot: snapshot,
                       hasLastedLongEnough: held, isLowPowerMode: lowPower, agentsAreWorking: working, isAwake: awake)
        }
        let plugged = SystemStatus.Battery(fraction: 0.05, isCharging: false, isPluggedIn: true)
        func onBattery(_ fraction: Double) -> SystemStatus.Battery { .init(fraction: fraction, isCharging: false) }

        // Strain: each limit alone, and just under each.
        precondition(Badge.isStrained(reading(cpu: 0.9)) && !Badge.isStrained(reading(cpu: 0.89)))
        precondition(Badge.isStrained(reading(memory: 0.81)) && !Badge.isStrained(reading(memory: 0.8)))
        precondition(Badge.isStrained(reading(thermal: .critical)) && !Badge.isStrained(reading(thermal: .serious)))
        precondition(Badge.isStrained(reading(diskFree: 5)) && !Badge.isStrained(reading(diskFree: 6)))
        precondition(!Badge.isStrained(reading(battery: onBattery(0.05))), "a low battery is not strain")
        precondition(!Badge.isStrained(nil), "no sample, no strain")

        // Order: mail, poke, cheer, low-battery sleep, run, walk, idle, sleep.
        let strained = reading(cpu: 0.96, memory: 0.84)
        precondition(pose(strained, mail: true, poked: true, cheering: true) == .mail)
        precondition(pose(strained, poked: true, cheering: true) == .poke)
        precondition(pose(reading(cpu: 0.96, battery: onBattery(0.10)), cheering: true, working: true) == .cheer)
        precondition(pose(reading(cpu: 0.96, battery: onBattery(0.10)), working: true, awake: true) == .sleep,
                     "a battery at 10% sleeps over running, working and sitting awake")
        precondition(pose(reading(battery: onBattery(0.11)), working: true) == .walk)
        precondition(pose(strained, working: true, awake: true) == .run, "strain runs over working")
        precondition(pose(strained, held: false, working: true) == .walk, "strain waits 4 seconds")
        precondition(pose(reading(), working: true, awake: true) == .walk && pose(reading(), awake: true) == .idle &&
                     pose(nil, awake: true) == .idle && pose(reading()) == .sleep && pose(nil) == .sleep)

        // A pet without an optional motion goes on to what it would do otherwise.
        let required = NotchPetPose.allCases.filter { !$0.isOptional }
        precondition(required == [.sleep, .walk, .run, .mail])
        precondition(pose(reading(), poked: true, cheering: true, working: true, from: required) == .walk)
        precondition(pose(reading(), cheering: true, awake: true, from: required) == .sleep)

        // Running waits for power.
        precondition(pose(reading(cpu: 0.96, battery: onBattery(0.19))) == .sleep, "below 20% on battery it does not run")
        precondition(pose(reading(cpu: 0.96, battery: onBattery(0.19)), working: true) == .walk)
        precondition(pose(reading(cpu: 0.96, battery: onBattery(0.20))) == .run)
        precondition(pose(reading(cpu: 0.96, battery: plugged)) == .run, "plugged in, any charge runs")
        precondition(pose(strained, lowPower: true) == .sleep, "Low Power Mode stops the run")
        print("PASS pet poses follow mail, poke, cheer, battery, strain, work, and time awake in order")

        checkPetGround()
        try await checkPetMood()
        try await checkQuotaLeavesOnReset()
    }

    /// A pet that starts to cheer, or is poked, stays on the ground it stood on, and jumps up from there.
    @MainActor
    private static func checkPetGround() {
        let pets = NotchPetCatalog.load(userDirectory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)).pets
        precondition(pets.count == 15)
        for pet in pets {
            for side in [24, 60, 96] as [CGFloat] {
                /// The top and the bottom of the pixels in a frame.
                func rows(_ pose: NotchPetPose, _ frame: Int) -> ClosedRange<CGFloat> {
                    let place = PetPlacement(pet, pose: pose, frame: frame, in: CGSize(width: side, height: side))!
                    let rows = pet.motion(pose)!.frames[frame].enumerated().filter { $0.element.contains("#") }.map(\.offset)
                    return place.top + CGFloat(rows.first!) * place.unit ... place.top + CGFloat(rows.last! + 1) * place.unit
                }
                let ground = rows(.idle, 0).upperBound, unit = PetPlacement(pet, pose: .idle, frame: 0, in: CGSize(width: side, height: side))!.unit
                for pose in [.cheer, .poke] as [NotchPetPose] {
                    let frames = pet.motion(pose)!.frames.indices.map { rows(pose, $0) }
                    // It may crouch a pixel lower, and nothing else is below the ground or outside the badge.
                    precondition(frames.allSatisfy { $0.upperBound <= ground + unit * 1.01 && $0.lowerBound >= -0.01 && $0.upperBound <= side },
                                 "\(pet.id) \(pose) at \(side)")
                    precondition(abs(frames.last!.upperBound - ground) < 0.01, "\(pet.id) lands where it stands after \(pose)")
                    precondition(abs(frames[0].upperBound - ground) < unit * 1.01, "\(pet.id) starts \(pose) from where it stands")
                    precondition(PetPlacement(pet, pose: pose, frame: 0, in: CGSize(width: side, height: side))!.unit == unit)
                    precondition(frames.allSatisfy { $0.lowerBound >= side * 0.06 - 0.01 || $0.upperBound >= ground - 0.01 },
                                 "\(pet.id) does not jump out of the circle in \(pose)")
                    if pose == .cheer { precondition(frames.contains { $0.upperBound < ground - unit }, "\(pet.id) does jump") }
                }
            }
        }
        print("PASS all fifteen pets cheer from the ground they stand on, inside the badge")
    }

    /// The pet sits awake for a while after the last thing that happened to it, then sleeps.
    @MainActor
    private static func checkPetMood() async throws {
        let mood = NotchPetMood(awakeDuration: 1)
        var changes = 0
        let watch = mood.$isAwake.dropFirst().sink { _ in changes += 1 }
        defer { watch.cancel() }
        func wait(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }
        precondition(!mood.isAwake, "asleep at launch")

        mood.isBusy = true
        mood.isBusy = false
        try await wait(0.6)
        mood.stir()
        try await wait(0.6)
        precondition(mood.isAwake, "a poke starts the time again, and the earlier wake-up is gone")
        mood.isBusy = true
        try await wait(1.2)
        precondition(mood.isAwake, "work calls the wake-up off, however long it takes")
        mood.isBusy = false
        try await wait(1.5)
        precondition(!mood.isAwake && changes == 2, "it woke once and dozed off once: \(changes)")

        // A cheer waits for mail, but not for long.
        precondition(!mood.wantsToCheer())
        let finished = Date.now
        mood.turnFinished(at: finished)
        precondition(mood.wantsToCheer(at: finished) &&
                     mood.wantsToCheer(at: finished.addingTimeInterval(NotchController.noticeLifetime + 5)),
                     "a reply nobody opened leaves in time for the cheer")
        precondition(!mood.wantsToCheer(at: finished.addingTimeInterval(NotchPetMood.cheerPatience)))
        mood.cheered()
        precondition(!mood.wantsToCheer(at: finished), "it cheers once")

        try await checkPetFollowsAgents()
        print("PASS the pet stays awake after work, mail and pokes, and cheers finished turns once")
    }

    /// What the agents' hook events make of the pet.
    @MainActor
    private static func checkPetFollowsAgents() async throws {
        let suite = "Boughmate.check.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = NotchController(defaults: defaults)
        controller.sounds.isEnabled = false
        let mood = controller.petMood
        func send(_ kind: String, id: String? = nil, helpers: String? = nil) {
            var info = ["kind": kind, "source": "claude", "session": "s", "project": "pets"]
            info["id"] = id
            info["helpers"] = helpers
            controller.handleAgentEvent(info)
        }
        precondition(!mood.isAwake && !mood.isBusy, "asleep at launch")
        for end in ["Interrupt", "StopFailure", "SessionEnd"] {
            send("UserPromptSubmit")
            precondition(mood.isBusy && mood.isAwake)
            send(end)
            precondition(!mood.isBusy && mood.isAwake && !mood.wantsToCheer(), "\(end) is nothing to cheer")
        }
        send("Stop")
        precondition(!mood.wantsToCheer(), "a stop without a turn finished nothing")
        send("UserPromptSubmit")
        send("Stop", helpers: "a1")
        precondition(mood.isBusy && !mood.wantsToCheer(), "subagents are still at work")
        send("Stop")
        precondition(!mood.isBusy && mood.wantsToCheer(), "a finished turn is worth a cheer")
        mood.cheered()

        // With notices on, the pet carries the reply first and still has its cheer once it is opened.
        controller.claudeNoticesEnabled = true
        send("UserPromptSubmit")
        send("Stop", id: "s:t1")
        precondition(controller.notices.mail?.kind == .reply && mood.isBusy && mood.wantsToCheer())

        // The badge itself, in a window that is never shown.
        let pet = controller.petCatalog.pets.first { $0.id == NotchController.defaultPetID }!
        let host = NSHostingView(rootView: NotchPetBadge(controller: controller, status: controller.systemStatus,
                                                         diameter: 40, theme: controller.backgroundTheme, pet: pet))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 40, height: 40), styleMask: [.borderless],
                              backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        let cheer = pet.motion(.cheer)!.duration(for: .cheer)
        func settle(_ seconds: Double) async throws {
            for _ in 0..<Int(seconds / 0.05) {
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .seconds(0.05))
            }
        }
        try await settle(cheer + 0.5)
        precondition(mood.wantsToCheer(), "the cheer waits while the pet carries the letter")
        controller.openNotice()
        precondition(controller.notices.mail == nil && !mood.isBusy && mood.isAwake, "an opened letter leaves it awake")
        try await settle(cheer / 2)
        precondition(mood.wantsToCheer(), "it is cheering")
        try await settle(cheer / 2 + 1)
        precondition(!mood.wantsToCheer(), "and it cheers once")
        controller.dismissNotice()
    }

    /// Claude Code reports its limits only while it is used, so the collapsed bar has to drop a reading by
    /// itself when its window resets. The bar in a window that is never shown looks like one opened then.
    @MainActor
    private static func checkQuotaLeavesOnReset() async throws {
        let suite = "Boughmate.check.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set([CompactStatusMetric.claude.rawValue], forKey: "notch.compactStatusMetrics")
        let controller = NotchController(defaults: defaults)
        controller.compactContent = .status
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let start = Date.now, resets = [2.0, 4.0].map { start.addingTimeInterval($0) }
        try ClaudeUsage.save(ClaudeUsage.Snapshot(updatedAt: start, windows: [
            AIUsageWindow(usedPercent: 88, windowDurationMins: 300, resetsAt: resets[0].timeIntervalSince1970),
            AIUsageWindow(usedPercent: 34, windowDurationMins: 10_080, resetsAt: resets[1].timeIntervalSince1970)
        ]), at: file)
        controller.claudeUsageFile = file
        controller.reloadClaudeUsage()
        precondition(controller.showsStatusSummary && controller.claudeUsage?.windows.count == 2)

        func open() -> NSWindow {
            let frame = NSRect(x: 0, y: 0, width: 300, height: 60)
            let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: NotchView(controller: controller))
            return window
        }
        func picture(_ window: NSWindow) async throws -> Data {
            let view = window.contentView!
            for _ in 0..<8 {
                view.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(50))
            }
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            return bitmap.tiffRepresentation!
        }
        let bar = open()
        defer { bar.close() }
        var pictures = [try await picture(bar)]
        for (index, reset) in resets.enumerated() {
            precondition(Date.now < reset, "the reading was drawn before its reset")
            try await Task.sleep(for: .seconds(reset.timeIntervalSinceNow + 0.3))
            // First, since a bar that opens reads the file again, and that draws every bar anew.
            let own = try await picture(bar)
            let later = open()
            defer { later.close() }
            let fresh = try await picture(later)
            pictures.append(own)
            precondition(own == fresh, "reset \(index + 1) of 2: the expired reading left the bar")
        }
        precondition(Set(pictures).count == 3, "88%, then 34%, then nothing")
        print("PASS an expired Claude Code reading leaves the collapsed bar when its window resets")
    }
}
