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
        status.setActive(true)
        precondition(status.snapshot?.cpu == nil)
        status.setActive(false)
        print("PASS system status CPU deltas, live sampling, and lifecycle")
    }
}
