import Foundation
import IOKit

/// One fan as the Mac reports it, in revolutions per minute.
struct Fan: Equatable {
    let speed: Double
    let minimum: Double
    let maximum: Double

    /// Where `speed` sits between the slowest and the fastest the fan runs. A stopped fan is 0.
    var level: Double { min(1, max(0, (speed - minimum) / (maximum - minimum))) }

    /// The speed for a level, never outside what the fan is built for.
    func speed(at level: Double) -> Double { minimum + (maximum - minimum) * min(1, max(0, level)) }
}

/// What can read and drive the fans: the SMC, or a stand-in in the checks.
protocol FanHardware {
    func fans() -> [Fan]
    /// Holds a fan at a speed. False when the Mac did not take it.
    func hold(_ index: Int, at speed: Double) -> Bool
    /// Gives a fan back to macOS.
    func release(_ index: Int) -> Bool
}

/// The System Management Controller, which owns the fans and the temperature sensors. Anyone can read it; only root can write.
/// The interface is private, so every answer is checked and a Mac that answers differently simply
/// has no fans or temperature to show.
final class SMC: FanHardware {
    private let connection: io_connect_t
    /// A key's size and type never change, so each is asked for once.
    private var knownInfo: [UInt32: (size: UInt32, type: UInt32)] = [:]
    private lazy var processorSensors = keys(startingWith: "Tp")

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else { return nil }
        self.connection = connection
    }

    deinit { IOServiceClose(connection) }

    /// None unless every fan reads, so an index always names the same fan.
    func fans() -> [Fan] {
        guard let count = read("FNum")?.first else { return [] }
        let fans = (0..<Int(count)).compactMap { index -> Fan? in
            guard let speed = readFloat("F\(index)Ac"), let minimum = readFloat("F\(index)Mn"),
                  let maximum = readFloat("F\(index)Mx"), minimum > 0, maximum > minimum else { return nil }
            return Fan(speed: Double(speed), minimum: Double(minimum), maximum: Double(maximum))
        }
        return fans.count == Int(count) ? fans : []
    }

    func hold(_ index: Int, at speed: Double) -> Bool {
        // The mode first: while macOS owns the fan it keeps writing its own target.
        let target = withUnsafeBytes(of: Float(speed).bitPattern.littleEndian) { Array($0) }
        return write("F\(index)Md", [1]) && write("F\(index)Tg", target) && settles(index) { $0 == 1 }
    }

    /// macOS may take over with a mode of its own, so anything but held counts as given back.
    func release(_ index: Int) -> Bool { write("F\(index)Md", [0]) && settles(index) { $0 != 1 } }

    /// The mode reads its old value for a while after a write: 130 to 200 ms on an M1 Pro.
    private func settles(_ index: Int, _ isDone: (UInt8) -> Bool) -> Bool {
        for _ in 0..<50 {
            if let mode = read("F\(index)Md")?.first, isDone(mode) { return true }
            usleep(20_000)
        }
        return false
    }

    /// The average of the sensors on the processor's cores, in degrees Celsius; nil on a Mac that
    /// names them differently.
    func processorTemperature() -> Double? {
        // A core that is switched off reads far outside what a running Mac can be.
        let readings = processorSensors.compactMap(readFloat).filter { (10...130).contains($0) }
        return readings.isEmpty ? nil : Double(readings.reduce(0, +)) / Double(readings.count)
    }

    // MARK: The interface

    /// Offsets into the 80-byte structure the driver exchanges, laid out as C would.
    private enum Field {
        static let size = 80, key = 0, dataSize = 28, dataType = 32, result = 40, command = 42, index = 44,
                   bytes = 48
    }

    private enum Command: UInt8 {
        case read = 5, write = 6, keyAtIndex = 8, info = 9
    }

    /// The keys are in order, so the first is found by halving rather than by reading all 2,000.
    private func keys(startingWith prefix: String) -> [UInt32] {
        guard let count = read("#KEY")?.reduce(0, { $0 << 8 | UInt32($1) }) else { return [] }
        func key(at index: UInt32) -> UInt32? {
            call(.keyAtIndex, 0, index: index)?.withUnsafeBytes { $0.load(fromByteOffset: Field.key, as: UInt32.self) }
        }
        let first = Self.code(prefix) << 16
        var low: UInt32 = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            guard let found = key(at: middle) else { return [] }
            if found < first { low = middle + 1 } else { high = middle }
        }
        return (low..<min(count, low + 64)).lazy.map(key).prefix { $0.map { $0 >> 16 == first >> 16 } == true }
            .compactMap { $0 }
    }

    private func readFloat(_ key: String) -> Float? { readFloat(Self.code(key)) }

    private func readFloat(_ key: UInt32) -> Float? {
        guard let bytes = read(key, type: Self.code("flt ")), bytes.count == 4 else { return nil }
        let value = Float(bitPattern: bytes.reversed().reduce(0) { $0 << 8 | UInt32($1) })
        return value.isFinite ? value : nil
    }

    private func read(_ key: String) -> [UInt8]? { read(Self.code(key)) }

    private func read(_ key: UInt32, type: UInt32? = nil) -> [UInt8]? {
        guard let info = info(key), type == nil || info.type == type,
              let answer = call(.read, key, size: info.size) else { return nil }
        return Array(answer[Field.bytes..<Field.bytes + Int(info.size)])
    }

    private func write(_ name: String, _ bytes: [UInt8]) -> Bool {
        let key = Self.code(name)
        guard let info = info(key), Int(info.size) == bytes.count else { return false }
        return call(.write, key, size: info.size, bytes: bytes) != nil
    }

    private func info(_ key: UInt32) -> (size: UInt32, type: UInt32)? {
        if let known = knownInfo[key] { return known }
        guard let answer = call(.info, key) else { return nil }
        let (size, type) = answer.withUnsafeBytes {
            ($0.load(fromByteOffset: Field.dataSize, as: UInt32.self), $0.load(fromByteOffset: Field.dataType, as: UInt32.self))
        }
        guard (1...32).contains(size) else { return nil }
        knownInfo[key] = (size, type)
        return (size, type)
    }

    private func call(_ command: Command, _ key: UInt32, size: UInt32 = 0, index: UInt32 = 0,
                      bytes: [UInt8] = []) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: Field.size)
        input.withUnsafeMutableBytes {
            $0.storeBytes(of: key, toByteOffset: Field.key, as: UInt32.self)
            $0.storeBytes(of: index, toByteOffset: Field.index, as: UInt32.self)
            $0.storeBytes(of: size, toByteOffset: Field.dataSize, as: UInt32.self)
        }
        input[Field.command] = command.rawValue
        input.replaceSubrange(Field.bytes..<Field.bytes + bytes.count, with: bytes)
        var output = [UInt8](repeating: 0, count: Field.size)
        var outputSize = Field.size
        // Selector 2 is the driver's only method for keys.
        guard IOConnectCallStructMethod(connection, 2, input, input.count, &output, &outputSize) == kIOReturnSuccess,
              outputSize == Field.size, output[Field.result] == 0 else { return nil }
        return output
    }

    /// A key's four characters as the driver takes them.
    private static func code(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
}
