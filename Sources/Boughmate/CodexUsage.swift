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
        let windows: [AIUsageWindow]
    }

    struct Account: Decodable {
        let type: String
        let email: String?
        let planType: String?
    }

    private struct Response: Decodable {
        let id: Int
        let result: Result?

        struct Result: Decodable {
            let rateLimits: Limits?
            let account: Account?
        }

        struct Limits: Decodable {
            let primary: AIUsageWindow?
            let secondary: AIUsageWindow?
        }
    }

    enum Failure: Error {
        case executableNotFound
        case unavailable
    }

    /// Codex's own folder; CODEX_HOME moves it, as it does for the CLI.
    static func codexHome(environment: [String: String], home: URL) -> URL {
        environment["CODEX_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? home.appendingPathComponent(".codex", isDirectory: true)
    }

    @concurrent
    static func read() async throws -> Snapshot {
        let environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        let codexHome = codexHome(environment: environment, home: home)
        let candidates = [environment["CODEX_CLI_PATH"]].compactMap { $0 }
            + searchPath(environment: environment, home: home).map { "\($0)/codex" }
            + [codexHome.appendingPathComponent("packages/standalone/current/bin/codex").path,
               "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
               "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"]
        guard let executable = candidates.first(where: {
            $0.hasPrefix("/") && FileManager.default.isExecutableFile(atPath: $0)
        }) else {
            throw Failure.executableNotFound
        }
        return try read(executable: executable, environment: environment, home: home)
    }

    /// Folders where an npm, Homebrew, nvm or Volta install keeps `codex` and the `node` it runs on.
    /// An app opened from Finder inherits only `/usr/bin:/bin:/usr/sbin:/sbin`, so a launcher script
    /// starting `#!/usr/bin/env node` would otherwise exit at once.
    static func searchPath(environment: [String: String], home: URL,
                           fileManager: FileManager = .default) -> [String] {
        let nvmVersions = home.appendingPathComponent(".nvm/versions/node", isDirectory: true)
        let nvmBins = ((try? fileManager.contentsOfDirectory(atPath: nvmVersions.path)) ?? [])
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            .map { nvmVersions.appendingPathComponent("\($0)/bin").path }
        let folders = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
            + [home.appendingPathComponent(".local/bin").path, "/opt/homebrew/bin", "/usr/local/bin"]
            + [".npm-global/bin", ".volta/bin", ".bun/bin"].map { home.appendingPathComponent($0).path }
            + nvmBins
        var seen: Set<String> = []
        // A relative entry could resolve to a different executable in the app's working directory.
        return folders.filter { $0.hasPrefix("/") && seen.insert($0).inserted }
    }

    static func read(executable: String,
                     environment: [String: String] = ProcessInfo.processInfo.environment,
                     home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> Snapshot {
        try Task.checkCancellation()
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        // Put the CLI's own folder first so its `node` is found, then the usual install folders.
        var childEnvironment = environment
        let ownFolder = URL(fileURLWithPath: executable).resolvingSymlinksInPath().deletingLastPathComponent().path
        childEnvironment["PATH"] = ([ownFolder, URL(fileURLWithPath: executable).deletingLastPathComponent().path]
            + searchPath(environment: environment, home: home)).joined(separator: ":")
        process.environment = childEnvironment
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
        var receivedLimits = false
        var windows: [AIUsageWindow]?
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
                    receivedLimits = true
                    windows = response.result.map { result in
                        [result.rateLimits?.primary, result.rateLimits?.secondary].compactMap { $0 }
                            .filter { (0...100).contains($0.usedPercent) }
                    }
                default: continue
                }
                if receivedAccount, receivedLimits { break responseLoop }
            }
        }
        guard accountResult != nil || windows?.isEmpty == false else { throw Failure.unavailable }
        // A ChatGPT account has limits, so a failed reading must not pass for one without any. Signed
        // out or on an API key there are none to read.
        if windows == nil, accountResult?.account?.type == "chatgpt" { throw Failure.unavailable }
        return Snapshot(account: accountResult?.account, accountAvailable: accountResult != nil, windows: windows ?? [])
    }
}

extension StatusTone {
    static func codex(_ usedPercent: Double?) -> Self {
        guard let usedPercent else { return .unavailable }
        if usedPercent >= 90 { return .critical }
        return usedPercent >= 80 ? .warning : .ample
    }
}

/// Which service the Home AI card leads with when it has room for only one reading.
enum AIUsageFocus: String, CaseIterable, Identifiable {
    case recent, tightest, claude, codex

    var id: Self { self }

    var title: String {
        switch self {
        case .recent: "最近使用的服務"
        case .tightest: "剩最少的額度"
        case .claude: "Claude Code"
        case .codex: "Codex"
        }
    }

    /// The reading to lead with. A limit close to running out always leads, so a warning is never
    /// hidden behind the chosen service; without a reading from the chosen service, or before either
    /// has been used, the tightest limit leads.
    func lead<Reading>(_ readings: [Reading], lastUsed: [NotchNotice.Source: Date],
                       source: (Reading) -> NotchNotice.Source, usedPercent: (Reading) -> Double) -> Reading? {
        func tightest(_ candidates: [Reading]) -> Reading? { candidates.max { usedPercent($0) < usedPercent($1) } }
        let alerts = readings.filter { StatusTone.codex(usedPercent($0)).isAlert }
        if !alerts.isEmpty { return tightest(alerts) }
        let chosen: NotchNotice.Source? = switch self {
        case .tightest: nil
        case .claude: .claude
        case .codex: .codex
        case .recent:
            Set(readings.map(source)).compactMap { service in lastUsed[service].map { (service, $0) } }
                .max { $0.1 < $1.1 }?.0
        }
        let preferred = readings.filter { source($0) == chosen }
        return tightest(preferred.isEmpty ? readings : preferred)
    }
}
