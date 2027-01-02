import Combine
import Darwin
import Foundation
import IOKit.ps

@MainActor
final class SystemStatus: ObservableObject {
    struct CPUTicks {
        let user: UInt32
        let system: UInt32
        let idle: UInt32
        let nice: UInt32

        func usage(since previous: Self) -> Double? {
            let busy = UInt64(user &- previous.user) + UInt64(system &- previous.system) +
                UInt64(nice &- previous.nice)
            let total = busy + UInt64(idle &- previous.idle)
            return total > 0 ? Double(busy) / Double(total) : nil
        }
    }

    struct Memory: Equatable {
        let used: UInt64
        let total: UInt64

        var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
    }

    struct Battery: Equatable {
        let fraction: Double
        let isCharging: Bool
        /// On AC power. A full battery on AC is not charging, yet the Mac is not running on it.
        var isPluggedIn = false

        var isOnBattery: Bool { !isCharging && !isPluggedIn }
    }

    struct Disk: Equatable, Sendable {
        let free: UInt64
        let total: UInt64

        /// What every disk bar fills with, like the battery: a nearly full disk is a short bar.
        var freeFraction: Double { Double(free) / Double(total) }
    }

    struct NetworkRate: Equatable {
        let download: Double
        let upload: Double
    }

    struct NetworkSample {
        struct Counters {
            let received: UInt32
            let sent: UInt32
        }

        let time: TimeInterval
        let counters: [String: Counters]

        func rate(since previous: Self) -> NetworkRate? {
            let elapsed = time - previous.time
            guard elapsed > 0 else { return nil }

            var received: UInt64 = 0
            var sent: UInt64 = 0
            for (name, current) in counters {
                guard let old = previous.counters[name] else { continue }
                // The 32-bit counters wrap, so a reading far below the last one is real traffic past
                // the wrap. A smaller drop is an interface restarting, so skip it for this sample.
                func restarted(_ current: UInt32, _ old: UInt32) -> Bool {
                    current < old && old - current < UInt32.max / 2
                }
                guard !restarted(current.received, old.received), !restarted(current.sent, old.sent) else { continue }
                let receivedDelta = current.received &- old.received
                let sentDelta = current.sent &- old.sent
                received += UInt64(receivedDelta)
                sent += UInt64(sentDelta)
            }
            return NetworkRate(download: Double(received) / elapsed, upload: Double(sent) / elapsed)
        }
    }

    struct Snapshot: Equatable {
        let cpu: Double?
        let memory: Memory?
        let battery: Battery?
        let thermal: ProcessInfo.ThermalState
        var disk: Disk?
        let network: NetworkRate?
        /// Empty on a Mac without fans, and while nothing on screen shows them.
        var fans: [Fan] = []
        /// The processor's, in whole degrees Celsius; nil where it cannot be read or is not shown.
        var temperature: Double? = nil
    }

    /// What the System Management Controller reads. Asking it takes 10 to 40 ms, long enough to hold
    /// up a click or drop frames, so samples ask it off the main thread.
    private struct SensorReading {
        var fans: [Fan] = []
        var temperature: Double?
    }

    private actor Sensors {
        private lazy var smc = SMC()

        func read(fans: Bool, temperature: Bool) -> SensorReading {
            SensorReading(fans: fans ? smc?.fans() ?? [] : [],
                          temperature: temperature ? smc?.processorTemperature()?.rounded() : nil)
        }
    }

    @Published private(set) var snapshot: Snapshot?
    /// Recent samples, oldest first, for the trend charts on larger home cards.
    private(set) var history: [Snapshot] = []
    static let historyLimit = 40
    private var sampling: Task<Void, Never>?
    private var previousCPU: CPUTicks?
    private var lastCPUUsage: Double?
    private var previousNetwork: NetworkSample?
    /// Reading the free space takes tens of milliseconds and it is shown in whole gigabytes, so
    /// one reading serves many samples.
    private static let diskLifetime: Duration = .seconds(30)
    private var lastDisk: (reading: Disk?, readAt: ContinuousClock.Instant)?
    private var diskTask: Task<Void, Never>?
    private var includesStorageAndNetwork = false
    private var showsTrends = false
    private var includesFans = false
    private var includesTemperature = false
    private let sensors = Sensors()
    private var sensorTask: Task<Void, Never>?
    private var lastSensors = SensorReading()

    deinit {
        sampling?.cancel()
        sensorTask?.cancel()
        diskTask?.cancel()
    }

    func setActive(_ active: Bool, includesStorageAndNetwork: Bool = false, showsTrends: Bool = false,
                   includesFans: Bool = false, includesTemperature: Bool = false) {
        guard fixedReading == nil else { return }
        self.showsTrends = showsTrends
        let sensorsAppeared = (includesFans && !self.includesFans) || (includesTemperature && !self.includesTemperature)
        self.includesFans = includesFans
        self.includesTemperature = includesTemperature
        let includesDetails = active && includesStorageAndNetwork
        let detailsChanged = includesDetails != self.includesStorageAndNetwork
        self.includesStorageAndNetwork = includesDetails
        if detailsChanged { previousNetwork = nil }
        guard active != (sampling != nil) else {
            if active && (detailsChanged || sensorsAppeared) { sample() }
            return
        }
        if active {
            sample()
            sampling = Task { [weak self] in
                // CPU and network need two samples, so the second comes soon. macOS may answer with the same CPU
                // counts for up to a second, so a few more follow until they have changed.
                var wait = Duration.milliseconds(300), soon = 5
                while !Task.isCancelled {
                    do { try await Task.sleep(for: wait) } catch { return }
                    guard !Task.isCancelled, let self else { return }
                    self.sample()
                    soon -= 1
                    if self.lastCPUUsage != nil || soon == 0 { wait = .seconds(2) }
                }
            }
        } else {
            sampling?.cancel()
            sampling = nil
            sensorTask?.cancel()
            lastSensors = SensorReading()
            previousCPU = nil
            // Left in place, the old usage would pass for the first reading after resuming.
            lastCPUUsage = nil
            previousNetwork = nil
            snapshot = nil
            history = []
        }
    }

    /// A reading shown in place of live samples, for the documentation screenshots and previews.
    /// Earlier samples, oldest first, fill the trend charts.
    private var fixedReading: Snapshot?

    func display(_ fixed: Snapshot, after earlier: [Snapshot] = []) {
        setActive(false)
        fixedReading = fixed
        history = Array((earlier + [fixed]).suffix(Self.historyLimit))
        snapshot = fixed
    }

    private func sample() {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ticks = Self.readCPU(from: host)
        if let ticks, let previousCPU, let usage = ticks.usage(since: previousCPU) {
            lastCPUUsage = usage
        }
        previousCPU = ticks
        let networkSample = includesStorageAndNetwork ? Self.readNetwork() : nil
        let network = previousNetwork.flatMap { previous in networkSample?.rate(since: previous) }
        previousNetwork = networkSample
        let next = Snapshot(cpu: lastCPUUsage, memory: Self.readMemory(from: host),
                            battery: Self.readBattery(), thermal: ProcessInfo.processInfo.thermalState,
                            disk: includesStorageAndNetwork ? currentDisk() : nil, network: network,
                            fans: includesFans ? lastSensors.fans : [],
                            temperature: includesTemperature ? lastSensors.temperature : nil)
        if history.count == Self.historyLimit { history.removeFirst() }
        history.append(next)
        if snapshot != next || showsTrends { snapshot = next }
        readSensors()
    }

    /// Adds the sensors to the sample just taken once they answer. The sample shows the previous
    /// answer until then, so a reading on screen never blinks.
    private func readSensors() {
        sensorTask?.cancel()
        guard includesFans || includesTemperature else {
            lastSensors = SensorReading()
            return
        }
        sensorTask = Task { [weak self, sensors, includesFans, includesTemperature] in
            let reading = await sensors.read(fans: includesFans, temperature: includesTemperature)
            guard !Task.isCancelled, let self, var next = self.snapshot else { return }
            self.lastSensors = reading
            next.fans = reading.fans
            next.temperature = reading.temperature
            guard next != self.snapshot else { return }
            self.history[self.history.count - 1] = next
            self.snapshot = next
        }
    }

    private static func readCPU(from host: host_t) -> CPUTicks? {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        return CPUTicks(user: user, system: system, idle: idle, nice: nice)
    }

    private static func readMemory(from host: host_t) -> Memory? {
        var info = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        let total = ProcessInfo.processInfo.physicalMemory
        guard result == KERN_SUCCESS, total > 0 else { return nil }
        let appPages = max(0, Int64(info.internal_page_count) - Int64(info.purgeable_count))
        let usedPages = UInt64(appPages) + UInt64(info.wire_count) + UInt64(info.compressor_page_count)
        return Memory(used: min(total, usedPages * UInt64(vm_kernel_page_size)), total: total)
    }

    /// The latest reading, which an old one starts a new reading of. Like the sensors, the disk
    /// answers off the main thread and is added to the sample then.
    private func currentDisk() -> Disk? {
        if let lastDisk, lastDisk.readAt + Self.diskLifetime > .now { return lastDisk.reading }
        if diskTask == nil {
            diskTask = Task { [weak self] in
                let reading = await Task.detached { Self.readDisk() }.value
                guard let self else { return }
                self.diskTask = nil
                self.lastDisk = (reading, .now)
                guard self.includesStorageAndNetwork, var next = self.snapshot, next.disk != reading else { return }
                next.disk = reading
                self.history[self.history.count - 1] = next
                self.snapshot = next
            }
        }
        return lastDisk?.reading
    }

    private nonisolated static func readDisk() -> Disk? {
        // "Available for important usage" counts purgeable space, matching what Finder reports;
        // the raw free size leaves it out and can raise a low-space warning on a roomy disk.
        let home = FileManager.default.homeDirectoryForCurrentUser
        guard let values = try? home.resourceValues(forKeys: [.volumeTotalCapacityKey,
                                                              .volumeAvailableCapacityForImportantUsageKey]),
              let total = values.volumeTotalCapacity.map(UInt64.init), total > 0,
              let free = values.volumeAvailableCapacityForImportantUsage.map({ UInt64(max(0, $0)) })
        else { return nil }
        return Disk(free: min(free, total), total: total)
    }

    private static func readNetwork() -> NetworkSample? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return nil }
        defer { freeifaddrs(head) }

        var counters: [String: NetworkSample.Counters] = [:]
        for entry in sequence(first: head, next: { $0.pointee.ifa_next }) {
            let address = entry.pointee
            let activeFlags = UInt32(IFF_UP | IFF_RUNNING)
            guard address.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
                  address.ifa_flags & activeFlags == activeFlags,
                  let data = address.ifa_data?.assumingMemoryBound(to: if_data.self).pointee else { continue }
            // Count traffic at the link so VPN and loopback traffic isn't counted twice.
            guard data.ifi_type == IFT_ETHER else { continue }
            counters[String(cString: address.ifa_name)] = .init(received: data.ifi_ibytes, sent: data.ifi_obytes)
        }
        return NetworkSample(time: ProcessInfo.processInfo.systemUptime, counters: counters)
    }

    private static func readBattery() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = details[kIOPSMaxCapacityKey] as? Int, maximum > 0, current >= 0 else { continue }
            let isCharging = details[kIOPSIsChargingKey] as? Bool == true
            return Battery(fraction: min(1, Double(current) / Double(maximum)), isCharging: isCharging,
                           isPluggedIn: isCharging || details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}

/// How a reading is doing. A healthy reading takes its page's colour: `normal` is the status
/// page's blue and `ample`, a quota with room left, is AI Usage's mint. Warnings and critical
/// readings are yellow and red wherever they appear.
enum StatusTone {
    case unavailable, normal, ample, warning, critical

    var isAlert: Bool { self == .warning || self == .critical }

    static func battery(_ battery: SystemStatus.Battery?) -> Self {
        guard let battery else { return .unavailable }
        guard battery.isOnBattery else { return .normal }
        if battery.fraction <= 0.10 { return .critical }
        return battery.fraction <= 0.20 ? .warning : .normal
    }

    static func disk(_ disk: SystemStatus.Disk?) -> Self {
        guard let disk else { return .unavailable }
        if disk.freeFraction <= 0.05 { return .critical }
        return disk.freeFraction <= 0.10 ? .warning : .normal
    }

    static func thermal(_ state: ProcessInfo.ThermalState?) -> Self {
        switch state {
        case .nominal: .normal
        case .fair, .serious: .warning
        case .critical: .critical
        default: .unavailable
        }
    }
}
