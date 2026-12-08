import Darwin
import Foundation

enum CodexUsage {
    static let refreshIntervals = [1, 5, 10, 15, 30]
    static let defaultRefreshInterval = 5

    enum State {
        case idle, executableNotFound, unavailable
        case loaded(Snapshot)
    }

    struct Snapshot {
        let account: Account?
        let accountAvailable: Bool
        let windows: [Window]
    }

    struct Account: Decodable {
        let type: String
        let email: String?
        let planType: String?
    }

    struct Window: Decodable {
        let usedPercent: Double
        let windowDurationMins: Int?
        let resetsAt: Double?
    }

    private struct Response: Decodable {
        let id: Int
        let result: Result?

        struct Result: Decodable {
            let rateLimits: Limits?
            let account: Account?
        }

        struct Limits: Decodable {
            let primary: Window?
            let secondary: Window?
        }
    }

    enum Failure: Error {
        case executableNotFound
        case unavailable
    }

    @concurrent
    static func read() async throws -> Snapshot {
        let environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        let codexHome = environment["CODEX_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? home.appendingPathComponent(".codex", isDirectory: true)
        let candidates = [environment["CODEX_CLI_PATH"]].compactMap { $0 }
            + (environment["PATH"] ?? "").split(separator: ":").map { "\($0)/codex" }
            + [home.appendingPathComponent(".local/bin/codex").path,
               codexHome.appendingPathComponent("packages/standalone/current/bin/codex").path,
               "/opt/homebrew/bin/codex", "/usr/local/bin/codex",
               "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
               "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"]
        guard let executable = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw Failure.executableNotFound
        }
        return try read(executable: executable)
    }

    static func read(executable: String) throws -> Snapshot {
        try Task.checkCancellation()
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["app-server"]
        // Keep the read end open until the handshake is written, even if the child exits early.
        process.standardInput = input.fileHandleForReading
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer {
            try? input.fileHandleForWriting.close()
            if process.isRunning {
                process.terminate()
                let deadline = ContinuousClock.now + .seconds(1)
                while process.isRunning, ContinuousClock.now < deadline { usleep(20_000) }
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
            process.waitUntilExit()
        }

        let initialize = #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"boughmate","version":"1.0"}}}"# + "\n"
        let requests = """
        {"method":"initialized"}
        {"id":2,"method":"account/read","params":{"refreshToken":false}}
        {"id":3,"method":"account/rateLimits/read"}

        """
        try input.fileHandleForWriting.write(contentsOf: Data(initialize.utf8))

        let fd = output.fileHandleForReading.fileDescriptor
        let deadline = ContinuousClock.now + .seconds(10)
        var buffer = Data()
        var bytes = [UInt8](repeating: 0, count: 8192)
        let decoder = JSONDecoder()
        var accountResult: Response.Result?
        var receivedAccount = false
        var windows: [Window]?
        var initialized = false
        responseLoop: while ContinuousClock.now < deadline, buffer.count < 1_048_576 {
            try Task.checkCancellation()
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, 100)
            if ready == 0 || (ready < 0 && errno == EINTR) { continue }
            guard ready > 0 else { break }
            let count = Darwin.read(fd, &bytes, bytes.count)
            guard count > 0 else { break }
            buffer.append(contentsOf: bytes.prefix(count))
            while let newline = buffer.firstIndex(of: 10) {
                let line = Data(buffer[..<newline])
                buffer.removeSubrange(...newline)
                guard let response = try? decoder.decode(Response.self, from: line) else { continue }
                switch response.id {
                case 1 where !initialized:
                    guard response.result != nil else { throw Failure.unavailable }
                    try input.fileHandleForWriting.write(contentsOf: Data(requests.utf8))
                    try input.fileHandleForReading.close()
                    initialized = true
                case 2 where initialized:
                    receivedAccount = true
                    accountResult = response.result
                case 3 where initialized:
                    let limits = response.result?.rateLimits
                    windows = [limits?.primary, limits?.secondary].compactMap { $0 }
                        .filter { (0...100).contains($0.usedPercent) }
                default: continue
                }
                if receivedAccount, windows != nil { break responseLoop }
            }
        }
        guard accountResult != nil || windows?.isEmpty == false else { throw Failure.unavailable }
        return Snapshot(account: accountResult?.account, accountAvailable: accountResult != nil, windows: windows ?? [])
    }
}

extension CodexUsage.Snapshot {
    var mostUsed: CodexUsage.Window? { windows.max { $0.usedPercent < $1.usedPercent } }
}

extension StatusTone {
    static func codex(_ usedPercent: Double?) -> Self {
        guard let usedPercent else { return .unavailable }
        if usedPercent >= 90 { return .critical }
        return usedPercent >= 70 ? .warning : .normal
    }
}
