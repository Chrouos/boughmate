import Combine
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
    }

    struct Battery: Equatable {
        let fraction: Double
        let isCharging: Bool
    }

    struct Snapshot: Equatable {
        let cpu: Double?
        let memory: Memory?
        let battery: Battery?
        let thermal: ProcessInfo.ThermalState
    }

    @Published private(set) var snapshot: Snapshot?
    private var sampling: Task<Void, Never>?
    private var previousCPU: CPUTicks?

    deinit { sampling?.cancel() }

    func setActive(_ active: Bool) {
        guard active != (sampling != nil) else { return }
        if active {
            sample()
            sampling = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                    guard !Task.isCancelled, let self else { return }
                    self.sample()
                }
            }
        } else {
            sampling?.cancel()
            sampling = nil
            previousCPU = nil
            snapshot = nil
        }
    }

    private func sample() {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ticks = Self.readCPU(from: host)
        let cpu = previousCPU.flatMap { previous in ticks?.usage(since: previous) }
        previousCPU = ticks
        let next = Snapshot(cpu: cpu, memory: Self.readMemory(from: host),
                            battery: Self.readBattery(), thermal: ProcessInfo.processInfo.thermalState)
        if snapshot != next { snapshot = next }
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

    private static func readBattery() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = details[kIOPSMaxCapacityKey] as? Int, maximum > 0, current >= 0 else { continue }
            return Battery(fraction: min(1, Double(current) / Double(maximum)),
                           isCharging: details[kIOPSIsChargingKey] as? Bool == true)
        }
        return nil
    }
}
