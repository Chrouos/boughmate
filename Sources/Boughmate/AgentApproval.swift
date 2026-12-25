import CryptoKit
import Darwin
import Foundation

/// Answering an agent's approval request from the notch.
///
/// The agent runs Boughmate as its `PermissionRequest` hook. The hook hands the request to the
/// running app over a socket only this user can reach, waits for Allow or Deny, and prints the
/// agent's answer. Whenever there is no answer (the app is closed, the person is in a meeting,
/// time ran out) it prints `{}`, so the agent asks in its own window as it always did. Nothing is
/// ever allowed without a click. Claude Code's questions and plans go the same way; `ApprovalForm`
/// says what they hold and what goes back.
///
/// Claude Code asks in its terminal while the hook waits and does not stop the hook when someone
/// answers there, so the hook follows the session's transcript and leaves once the call has a
/// result. Codex shows its own prompt only after the hook returns, so the hook hands over after a
/// minute.
enum AgentApproval {
    enum Decision: Equatable {
        case allow, deny
        /// The options chosen for each question, by position.
        case answer([[Int]])
        /// No answer from the notch: the agent asks in its own window.
        case pass

        /// The line sent to the hook.
        var message: [String: Any] {
            switch self {
            case .allow: ["decision": "allow"]
            case .deny: ["decision": "deny"]
            case .answer(let choices): ["decision": "answer", "choices": choices]
            case .pass: ["decision": "pass"]
            }
        }

        init(message: [String: Any]?) {
            switch message?["decision"] as? String {
            case "allow": self = .allow
            case "deny": self = .deny
            case "answer": self = (message?["choices"] as? [[Int]]).map(Decision.answer) ?? .pass
            default: self = .pass
            }
        }
    }

    /// What the notch shows of a request.
    struct Request: Equatable {
        /// The tool, as people know it: "Bash", "apply_patch", "github › create_issue".
        let tool: String
        /// What it will do: the command, the files or the address.
        let summary: String
        /// The agent's own reason, when it gave one.
        var detail: String?
        /// What would change in the files, as `RequestDiff` writes it.
        var diff: String?
        /// Questions or a plan, which take more than Allow or Deny.
        var form: ApprovalForm?
    }

    /// The hook's limit in the agent's settings, a little past the wait so the hook always answers.
    static func hookTimeout(for source: NotchNotice.Source) -> Int { source == .codex ? 75 : 600 }

    /// How long the notch keeps the buttons.
    static func waitLimit(for source: NotchNotice.Source) -> TimeInterval { source == .codex ? 60 : 590 }

    /// These need more than yes or no. One the notch cannot show as a form stays in the agent.
    static let toolsWithForm: Set<String> = [ApprovalForm.questionTool, ApprovalForm.planTool]

    static let claudeAppID = "com.anthropic.claudefordesktop"

    static let denialMessage = "The user denied this request from Boughmate."
    /// The notch has no place to type, so Claude asks what is wrong with the plan.
    static let planReturnMessage = "The user sent this plan back from Boughmate without saying why. Stay in plan mode, ask what they want to change, then revise the plan."
    /// A longer request goes back to the agent's window, so nobody allows one that was cut short.
    static let summaryLimit = 12_000
    static let detailLimit = 300

    /// The answer printed for the agent. Both agents read the same shape; Codex fails closed on
    /// any field it does not know, so only Claude Code's questions and plans carry more.
    /// `input` is the tool's own input, which Claude Code wants back with the answer.
    static func output(_ decision: Decision, to form: ApprovalForm? = nil, input: [String: Any] = [:]) -> Data {
        var verdict: [String: Any]
        switch (form, decision) {
        case (nil, .allow):
            verdict = ["behavior": "allow"]
        case (nil, .deny):
            verdict = ["behavior": "deny", "message": denialMessage]
        case (.questions(let questions), .answer(let choices)):
            guard let answers = ApprovalForm.answers(choices, to: questions) else { return Data("{}".utf8) }
            verdict = ["behavior": "allow", "updatedInput": input.merging(["answers": answers]) { $1 }]
        case (.plan, .allow):
            // Left alone, Claude Code returns to the mode it planned from, which can be one that edits
            // files or runs anything without asking. This is its own "Yes, manually approve edits".
            verdict = ["behavior": "allow", "updatedInput": input,
                       "updatedPermissions": [["type": "setMode", "mode": "default", "destination": "session"]]]
        case (.plan, .deny):
            verdict = ["behavior": "deny", "message": planReturnMessage]
        default:
            return Data("{}".utf8)
        }
        let object: [String: Any] = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": verdict]]
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    static func isApprovalRequest(_ input: Data) -> Bool {
        let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any]
        return object?["hook_event_name"] as? String == "PermissionRequest"
    }

    /// The request the notch can answer, or nil when it must stay in the agent.
    static func request(from input: Data, source: NotchNotice.Source = .claude, app: String? = nil) -> Request? {
        guard let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
              let tool = object["tool_name"] as? String, !tool.isEmpty, tool.utf8.count <= 256 else { return nil }
        let toolInput = object["tool_input"] as? [String: Any] ?? [:]
        if toolsWithForm.contains(tool) {
            guard source == .claude, let form = ApprovalForm(tool: tool, input: toolInput) else { return nil }
            // Sessions of the Claude app ignore the mode sent with an accepted plan, so the card could not
            // keep its word that Claude still asks before editing files.
            if case .plan = form, app == claudeAppID { return nil }
            let request = Request(tool: tool, summary: form.summary, form: form)
            return fits(request) ? request : nil
        }
        let summary = summary(tool: tool, input: toolInput, cwd: object["cwd"] as? String)
        let diff = RequestDiff.text(tool: tool, input: toolInput) { shortPath($0, cwd: object["cwd"] as? String) }
        guard fits(Request(tool: tool, summary: summary, diff: diff)) else { return nil }
        var detail = (toolInput["description"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if detail?.isEmpty == true || detail == summary { detail = nil }
        return Request(tool: displayName(tool), summary: summary, detail: detail.map { clipped($0, to: detailLimit) }, diff: diff)
    }

    static func fits(_ request: Request) -> Bool {
        var size = request.summary.utf8.count + (request.diff?.utf8.count ?? 0)
        if case .questions(let questions) = request.form {
            size += questions.flatMap(\.options).map { $0.label.utf8.count + $0.detail.utf8.count }.reduce(0, +)
        }
        return size <= summaryLimit && (request.diff.map { RequestDiff.split($0).count } ?? 0) <= RequestDiff.lineLimit
    }

    /// A path inside the project, relative to it.
    private static func shortPath(_ path: String, cwd: String?) -> String {
        guard let cwd, cwd.hasPrefix("/") else { return path }
        let folder = cwd.hasSuffix("/") ? cwd : cwd + "/"
        return path.hasPrefix(folder) ? String(path.dropFirst(folder.count)) : path
    }

    /// "server › tool" for an MCP tool, the name as given otherwise.
    static func displayName(_ tool: String) -> String {
        let parts = tool.components(separatedBy: "__")
        guard parts.count >= 3, parts[0] == "mcp" else { return tool }
        return parts[1] + " › " + parts[2...].joined(separator: "__")
    }

    /// Names one call without repeating it, so its result can be matched to its request. The reason
    /// is left out, since only the request carries it.
    static func callID(tool: String, input: [String: Any]) -> String {
        let call: Any = input["command"] as? String ?? input.filter { $0.key != "description" }
        let data = try? JSONSerialization.data(withJSONObject: [tool, call], options: [.sortedKeys])
        return SHA256.hash(data: data ?? Data(tool.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// What the call will do, in the fewest words that let someone decide.
    static func summary(tool: String, input: [String: Any], cwd: String?) -> String {
        func text(_ key: String) -> String? {
            (input[key] as? String).flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        }
        func shortPath(_ path: String) -> String { Self.shortPath(path, cwd: cwd) }
        switch tool {
        case "Bash":
            let command = text("command") ?? ""
            return input["dangerouslyDisableSandbox"] as? Bool == true ? command + "\ndangerouslyDisableSandbox: true" : command
        case "apply_patch":
            // Codex passes the whole patch; the files it touches say more than its first lines.
            let patch = text("command") ?? text("patch") ?? ""
            let files = patchedFiles(patch).map(shortPath)
            return files.isEmpty ? patch : files.joined(separator: ", ")
        case "Edit", "MultiEdit", "Write", "Read", "NotebookEdit":
            let file = (text("file_path") ?? text("notebook_path")).map(shortPath) ?? ""
            return input["replace_all"] as? Bool == true ? file + "\nreplace_all: true" : file
        case "WebFetch":
            return text("url") ?? ""
        case "WebSearch":
            return text("query") ?? ""
        default:
            // A tool Boughmate does not know: one plain argument speaks for itself, more are all named.
            if input.count == 1, let key = input.keys.first, let value = text(key),
               ["command", "file_path", "path", "url", "query", "pattern", "description"].contains(key) {
                return key.hasSuffix("path") ? shortPath(value) : value
            }
            return input.keys.sorted().map { key in
                let value = input[key] as? String ?? (try? JSONSerialization.data(
                    withJSONObject: input[key] ?? "", options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes]))
                    .map { String(decoding: $0, as: UTF8.self) } ?? ""
                return key + ": " + value
            }.joined(separator: "\n")
        }
    }

    /// The files a Codex patch touches, as it names them.
    static func patchedFiles(_ patch: String) -> [String] {
        let markers = ["*** Add File: ", "*** Update File: ", "*** Delete File: ", "*** Move to: "]
        var files: [String] = []
        for line in patch.split(separator: "\n") {
            guard let marker = markers.first(where: { line.hasPrefix($0) }) else { continue }
            let file = String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
            if !file.isEmpty, !files.contains(file) { files.append(file) }
        }
        return files
    }

    private static func clipped(_ text: String, to limit: Int) -> String {
        text.count > limit ? String(text.prefix(limit - 1)) + "…" : text
    }

    // MARK: The socket

    static var socketPath: String { LocalSocket.path("approval.sock") }

    static let messageLimit = 65_536

    /// The other end runs as this user. A process that could pose as the app could already change
    /// the agents' settings, so the user is the boundary that matters.
    static func isSameUser(_ fd: Int32) -> Bool { LocalSocket.isPeer(fd, user: getuid()) }

    static func encodeLine(_ object: [String: Any]) -> Data? {
        guard var data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        data.append(0x0A)
        return data
    }

    // MARK: The hook

    /// Runs inside the hook process: hands the request to the app and returns what to print.
    /// When the app cannot take it, the event still reaches it as news, as before.
    static func runHook(source: NotchNotice.Source, input: Data, socketPath: String = socketPath,
                        parent: pid_t = getppid(), wait: TimeInterval? = nil,
                        post: ([String: String]) -> Void = NotchNotice.post) -> Data {
        guard let info = NotchNotice.eventInfo(from: source, input: input, app: AgentApp.launching(), tty: AgentApp.tty()) else {
            return output(.pass)
        }
        let limit = wait ?? waitLimit(for: source)
        let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any]
        let toolInput = object?["tool_input"] as? [String: Any] ?? [:]
        var event = info
        event["call"] = callID(tool: object?["tool_name"] as? String ?? "", input: toolInput)
        guard let request = request(from: input, source: source, app: info["app"]) else {
            post(event)
            return output(.pass)
        }
        guard var socket = HookSocket(path: socketPath) else {
            post(info)
            return output(.pass)
        }
        defer { socket.close() }
        // Watching before asking: an answer given the moment the request arrives still counts.
        var transcript = source == .claude
            ? TranscriptWatch(path: object?["transcript_path"] as? String, tool: object?["tool_name"] as? String,
                              input: object?["tool_input"])
            : nil
        var message: [String: Any] = ["event": event, "tool": request.tool, "summary": request.summary, "wait": limit]
        if let detail = request.detail { message["detail"] = detail }
        if let diff = request.diff { message["diff"] = diff }
        if let form = request.form { message["form"] = form.message }
        guard socket.send(message) else {
            post(info)
            return output(.pass)
        }
        let deadline = Date().addingTimeInterval(limit)
        // Short steps, so the hook notices the agent going away or the call being answered elsewhere.
        while Date() < deadline, getppid() == parent {
            let read = socket.readLine(timeout: 0.5)
            // The card no longer shows what an accept would accept, so it leaves and the terminal asks.
            if case .plan = request.form, !ApprovalForm.isPlanUnchanged(toolInput) { return output(.pass) }
            switch read {
            case .line(let data):
                let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                return output(Decision(message: reply), to: request.form, input: toolInput)
            case .closed:
                return output(.pass)
            case .waiting:
                break
            }
            if transcript?.isAnswered() == true {
                _ = socket.send(["answered": true])
                return output(.pass)
            }
        }
        return output(.pass)
    }
}

/// A request the notch can still answer.
struct PendingApproval: Equatable {
    let connection: Int
    let request: AgentApproval.Request
    /// Who asked, as in `AgentSession.askers`.
    let asker: String
    /// The call it asked about, since one asker can wait on several.
    let call: String
    /// When the hook stops waiting.
    let deadline: Date
    /// The agent asks in its own window only after the hook returns (Codex), so the card says when.
    let handsOver: Bool
    /// What is chosen so far, when it asks questions.
    var draft: QuestionDraft?

    var questions: [ApprovalForm.Question]? {
        if case .questions(let questions) = request.form { return questions }
        return nil
    }

    /// The question on the card.
    var question: ApprovalForm.Question? {
        guard let questions, let step = draft?.step, questions.indices.contains(step) else { return nil }
        return questions[step]
    }

    /// One question that takes one answer goes out with the click that chooses it.
    var answersAtOnce: Bool { questions?.count == 1 && question?.allowsMany == false }

    /// What the card shows, so a click can be told from one meant for what was there before.
    struct Face: Hashable {
        let connection: Int
        let step: Int
    }
    var face: Face { Face(connection: connection, step: draft?.step ?? 0) }
}

/// The hook's end of the socket: blocking, one JSON object per line.
struct HookSocket {
    enum ReadResult { case line(Data), closed, waiting }

    private var fd: Int32
    private var buffer = Data()

    init?(path: String) {
        guard let fd = LocalSocket.connect(to: path) else { return nil }
        guard AgentApproval.isSameUser(fd) else {
            Darwin.close(fd)
            return nil
        }
        self.fd = fd
    }

    func send(_ object: [String: Any]) -> Bool {
        guard let data = AgentApproval.encodeLine(object) else { return false }
        return data.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let written = write(fd, buffer.baseAddress!.advanced(by: offset), buffer.count - offset)
                if written <= 0 { return false }
                offset += written
            }
            return true
        }
    }

    mutating func readLine(timeout: TimeInterval) -> ReadResult {
        if let line = takeLine() { return .line(line) }
        var waiting = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ready = poll(&waiting, 1, Int32(timeout * 1000))
        if ready == 0 || (ready < 0 && errno == EINTR) { return .waiting }
        guard ready > 0 else { return .closed }
        var chunk = [UInt8](repeating: 0, count: 4096)
        let count = read(fd, &chunk, chunk.count)
        guard count > 0 else { return .closed }
        buffer.append(contentsOf: chunk[0..<count])
        if buffer.count > AgentApproval.messageLimit { return .closed }
        return takeLine().map(ReadResult.line) ?? .waiting
    }

    private mutating func takeLine() -> Data? {
        guard let end = buffer.firstIndex(of: 0x0A) else { return nil }
        let line = buffer[buffer.startIndex..<end]
        buffer.removeSubrange(buffer.startIndex...end)
        return Data(line)
    }

    mutating func close() {
        guard fd >= 0 else { return }
        Darwin.close(fd)
        fd = -1
    }
}

/// Follows a Claude Code transcript to tell when a call waiting for approval was answered in the
/// terminal: its tool call gets a result. Reads only what the session appends while it waits.
struct TranscriptWatch {
    private let file: URL
    private let tool: String
    private let input: NSDictionary
    private var offset: UInt64
    private var partial = Data()
    /// The call being asked about, once it is in the transcript.
    private(set) var callID: String?
    static let tailLimit: UInt64 = 1 << 20
    static let readLimit: UInt64 = 4 << 20

    init?(path: String?, tool: String?, input: Any?) {
        guard let path, path.hasPrefix("/"), path.hasSuffix(".jsonl"), let tool, !tool.isEmpty,
              let input = input as? [String: Any],
              let size = Self.size(of: path) else { return nil }
        file = URL(fileURLWithPath: path)
        self.tool = tool
        self.input = input as NSDictionary
        // The call is usually written before the hook starts. An earlier identical call that already
        // has its result is not this one.
        let start = size > Self.tailLimit ? size - Self.tailLimit : 0
        offset = start
        partial = Data()
        if start > 0, let data = read(upTo: size), let newline = data.firstIndex(of: 0x0A) {
            scan(Data(data[data.index(after: newline)...]))
        } else if let data = read(upTo: size) {
            scan(data)
        }
        offset = size
    }

    /// Whether the call now has a result.
    mutating func isAnswered() -> Bool {
        guard let size = Self.size(of: file.path), size > offset else { return false }
        guard let data = read(upTo: min(size, offset + Self.readLimit)) else { return false }
        offset += UInt64(data.count)
        return scan(partial + data)
    }

    /// Reads whole lines, keeping a trailing partial line for next time. Returns whether a result
    /// for the call was among them.
    @discardableResult
    private mutating func scan(_ data: Data) -> Bool {
        var lines = data.split(separator: 0x0A, omittingEmptySubsequences: false)
        partial = Data(lines.removeLast())
        var answered = false
        for line in lines {
            guard line.count < 4 << 20,
                  let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let content = (object["message"] as? [String: Any])?["content"] as? [[String: Any]] else { continue }
            for item in content {
                switch item["type"] as? String {
                case "tool_use":
                    if item["name"] as? String == tool, let id = item["id"] as? String,
                       (item["input"] as? [String: Any]).map({ ($0 as NSDictionary) == input }) == true {
                        callID = id
                        answered = false
                    }
                case "tool_result":
                    if let callID, item["tool_use_id"] as? String == callID {
                        self.callID = nil
                        answered = true
                    }
                default: break
                }
            }
        }
        return answered
    }

    private func read(upTo end: UInt64) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        try? handle.seek(toOffset: offset)
        return try? handle.read(upToCount: Int(end - offset))
    }

    private static func size(of path: String) -> UInt64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular else { return nil }
        return (attributes[.size] as? NSNumber)?.uint64Value
    }
}

/// The app's end of the socket. It listens only while the app runs, on the main queue: a
/// request is one short line, so there is nothing to do between them.
@MainActor
final class ApprovalServer {
    struct Incoming {
        let connection: Int
        /// The same fields a hook event brings as news.
        let info: [String: String]
        let request: AgentApproval.Request
        let wait: TimeInterval
    }

    /// A request arrived.
    var onRequest: (Incoming) -> Void = { _ in }
    /// A step inside a turn arrived. Its hook does not wait.
    var onReport: (AgentReport) -> Void = { _ in }
    /// The hook left without an answer from the notch; `answered` when the call was answered in the agent.
    var onClose: (_ connection: Int, _ answered: Bool) -> Void = { _, _ in }

    private final class Connection {
        let fd: Int32
        let source: DispatchSourceRead
        var buffer = Data()
        var hasRequest = false
        var answered = false

        init(fd: Int32, source: DispatchSourceRead) {
            self.fd = fd
            self.source = source
        }
    }

    let path: String
    private let listener: Int32
    /// The socket file this server made. A newer copy of the app replaces it with its own.
    private let socketFile: ino_t?
    private let acceptSource: DispatchSourceRead
    private var connections: [Int: Connection] = [:]
    private var nextID = 1

    init?(path: String = AgentApproval.socketPath) {
        guard let fd = LocalSocket.listen(at: path) else { return nil }
        self.path = path
        listener = fd
        socketFile = LocalSocket.fileID(at: path)
        acceptSource = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        acceptSource.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.acceptAll() }
        }
        acceptSource.setCancelHandler { close(fd) }
        acceptSource.resume()
    }

    func stop() {
        for id in Array(connections.keys) { drop(id) }
        acceptSource.cancel()
        if let socketFile, LocalSocket.fileID(at: path) == socketFile { unlink(path) }
    }

    /// Sends the answer and lets the hook go.
    func reply(_ connection: Int, _ decision: AgentApproval.Decision) {
        guard let open = connections[connection] else { return }
        if let line = AgentApproval.encodeLine(decision.message) {
            line.withUnsafeBytes { _ = write(open.fd, $0.baseAddress, $0.count) }
        }
        drop(connection)
    }

    private func acceptAll() {
        while let fd = LocalSocket.accept(from: listener, user: getuid()) {
            let id = nextID
            nextID += 1
            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.readFrom(id) }
            }
            source.setCancelHandler { close(fd) }
            connections[id] = Connection(fd: fd, source: source)
            source.resume()
        }
    }

    private func readFrom(_ id: Int) {
        guard let open = connections[id] else { return }
        var chunk = [UInt8](repeating: 0, count: 4096)
        let count = read(open.fd, &chunk, chunk.count)
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0, open.buffer.count + count <= AgentApproval.messageLimit else {
            let report = open.hasRequest
            let answered = open.answered
            drop(id)
            if report { onClose(id, answered) }
            return
        }
        open.buffer.append(contentsOf: chunk[0..<count])
        while let end = open.buffer.firstIndex(of: 0x0A) {
            let line = Data(open.buffer[open.buffer.startIndex..<end])
            open.buffer.removeSubrange(open.buffer.startIndex...end)
            let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any]
            if !open.hasRequest {
                if let report = object.flatMap(AgentReport.init(message:)) {
                    drop(id)
                    onReport(report)
                    return
                }
                guard let incoming = Self.incoming(object, connection: id) else {
                    drop(id)
                    return
                }
                open.hasRequest = true
                onRequest(incoming)
            } else if object?["answered"] as? Bool == true {
                open.answered = true
            }
        }
    }

    private static func incoming(_ object: [String: Any]?, connection: Int) -> Incoming? {
        guard let object, let info = object["event"] as? [String: String],
              let tool = object["tool"] as? String, !tool.isEmpty,
              let summary = object["summary"] as? String,
              let wait = object["wait"] as? Double, wait > 0 else { return nil }
        let form = (object["form"] as? [String: Any]).flatMap(ApprovalForm.init(message:))
        // One of these without its form would get Allow and Deny, which are no answer to it.
        guard form != nil || object["form"] == nil && !AgentApproval.toolsWithForm.contains(tool) else { return nil }
        let request = AgentApproval.Request(tool: String(tool.prefix(256)),
                                            summary: summary,
                                            detail: (object["detail"] as? String).map { String($0.prefix(AgentApproval.detailLimit)) },
                                            diff: object["diff"] as? String, form: form)
        guard AgentApproval.fits(request) else { return nil }
        return Incoming(connection: connection, info: info, request: request, wait: min(wait, 3600))
    }

    private func drop(_ id: Int) {
        guard let open = connections.removeValue(forKey: id) else { return }
        open.source.cancel()
    }
}
