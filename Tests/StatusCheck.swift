import Foundation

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

        precondition(StatusTone.battery(.init(fraction: 0.19, isCharging: false)) == .warning)
        precondition(StatusTone.battery(.init(fraction: 0.10, isCharging: false)) == .critical)
        precondition(StatusTone.battery(.init(fraction: 0.10, isCharging: true)) == .normal)
        let fullOnAC = SystemStatus.Battery(fraction: 1, isCharging: false, isPluggedIn: true)
        precondition(!fullOnAC.isOnBattery && NotchStatusView.powerLabel(fullOnAC, language: .english) == "Plugged in",
                     "a charged battery on AC power is not reported as running on battery")
        precondition(StatusTone.battery(.init(fraction: 0.10, isCharging: false, isPluggedIn: true)) == .normal)
        precondition(StatusTone.disk(.init(free: 10, total: 100)) == .warning)
        precondition(StatusTone.disk(.init(free: 5, total: 100)) == .critical)
        precondition(StatusTone.thermal(.nominal) == .normal)
        precondition(StatusTone.thermal(.critical) == .critical)
        precondition(StatusTone.thermal(nil) == .unavailable)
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
        precondition(status.snapshot?.cpu == cpu && status.snapshot?.network == nil,
                     "Reopening should immediately display the last CPU reading")
        guard let disk = status.snapshot?.disk else { fatalError("Missing disk capacity") }
        precondition(disk.total > 0 && disk.free <= disk.total)
        try await Task.sleep(for: .milliseconds(2300))
        precondition(status.snapshot?.network != nil)
        status.setActive(true)
        precondition(status.snapshot?.disk == nil && status.snapshot?.network == nil)
        status.setActive(false)
        print("PASS system status CPU and network deltas, disk capacity, live sampling, and lifecycle")
    }
}
