import AppKit
import SwiftUI

/// The dev servers for their page and for the circle left of the collapsed bar, and how far stopping each
/// has come. They are scanned only while one of the two is on screen.
@MainActor
final class DevServers: ObservableObject {
    /// Who shows the servers now, which decides how often they are scanned.
    enum Viewer { case page, circle }

    /// A server without one is left alone.
    enum StopPhase: Equatable {
        case confirming
        case stopping(since: SuspendingClock.Instant)
        /// It was asked to end and still runs.
        case refused
    }

    /// Nil until the first scan has answered.
    @Published private(set) var servers: [DevServer]?
    /// Those of them that `reminder` counts, as of the last scan or the last news of a session.
    @Published private(set) var forgotten: [DevServer] = []
    /// What the last scan found, without what was heard of the sessions.
    private var found: [DevServer]?
    private(set) var turns = AgentTurns()
    var reminder = DevServerReminder.standard {
        didSet { update() }
    }
    @Published private(set) var stopPhases: [DevServer.ID: StopPhase] = [:]
    /// Called when the list changes, so the panel can follow its height.
    var onChange: (() -> Void)?
    /// Called when the first server is forgotten, and when none is any more.
    var onForgottenChange: (() -> Void)?
    /// The checks and previews hand over lists of their own.
    var scan: @Sendable () -> [DevServer] = { DevServerScan.servers() }

    static var scanInterval: Duration = .seconds(3)
    /// The circle counts in minutes.
    static var circleScanInterval: Duration = .seconds(60)
    /// After news of a session: an agent that says goodbye takes a moment to end.
    static var newsDelay: Duration = .seconds(3)
    /// A server that was asked to end usually does within a second.
    static var stoppingScanInterval: Duration = .milliseconds(400)
    /// How long a server may take to end before the page says that it did not.
    static var patience: Duration = .seconds(5)

    private var viewer: Viewer?
    private var scanning: Task<Void, Never>?
    private var lastScan: ContinuousClock.Instant?
    private var nextScan: ContinuousClock.Instant?

    func show(to viewer: Viewer?) {
        guard viewer != self.viewer else { return }
        self.viewer = viewer
        if viewer != .page {
            // A question left open would be one click from stopping a server when the page comes back.
            stopPhases = stopPhases.filter { if case .stopping = $0.value { true } else { false } }
        }
        switch viewer {
        case .page: startScanning()
        // The bar slides in and out often, which is no reason to scan more often.
        case .circle: startScanning(after: lastScan.map { scanPause - $0.duration(to: .now) } ?? .zero)
        case nil:
            scanning?.cancel()
            nextScan = nil
        }
    }

    /// Scans then and from then on. It waits for a scan still under way, so two never overlap.
    private func startScanning(after delay: Duration = .zero) {
        let previous = scanning
        previous?.cancel()
        nextScan = .now + delay
        scanning = Task { [weak self] in
            await previous?.value
            while let next = self?.nextScan {
                try? await Task.sleep(until: next, clock: .continuous)
                guard !Task.isCancelled else { return }
                await self?.refresh()
                guard !Task.isCancelled else { return }
            }
        }
    }

    private func refresh() async {
        let found = await Task.detached(priority: viewer == .page ? .userInitiated : .utility) { [scan] in scan() }.value
        guard !Task.isCancelled else { return }
        var phases = stopPhases.filter { phase in found.contains { $0.id == phase.key } }
        for case (let id, .stopping(let since)) in phases where since.duration(to: .now) >= Self.patience {
            phases[id] = .refused
        }
        if phases != stopPhases { stopPhases = phases }
        self.found = found
        update()
        lastScan = .now
        nextScan = .now + scanPause
    }

    private var scanPause: Duration {
        let isStopping = stopPhases.values.contains { if case .stopping = $0 { true } else { false } }
        return isStopping ? Self.stoppingScanInterval : viewer == .page ? Self.scanInterval : Self.circleScanInterval
    }

    private func update() {
        let listed = found.map { DevServer.list($0, turns: turns) }
        let counted = (listed ?? []).filter { reminder.counts($0) }, hadNone = forgotten.isEmpty
        if counted != forgotten { forgotten = counted }
        if listed != servers {
            servers = listed
            onChange?()
        }
        if counted.isEmpty != hadNone { onForgottenChange?() }
    }

    // MARK: Sessions

    /// These sessions have a turn under way, by the keys of `agentSessions`, and no others.
    func setWorking(_ sessions: Set<String>) {
        turns.setWorking(sessions)
        update()
    }

    /// A turn of the session ended, or the session closed.
    func endTurn(of session: String, closes: Bool = false, at date: Date = .now) {
        turns.end(session, closes: closes, at: date, keeping: Set((found ?? []).compactMap(\.session)))
        update()
        if viewer == .circle, let nextScan, nextScan > .now + Self.newsDelay { startScanning(after: Self.newsDelay) }
    }

    // MARK: Stopping

    /// One question at a time: asking about another server takes back the last one.
    func askToStop(_ id: DevServer.ID) {
        stopPhases = stopPhases.filter { $0.value != .confirming }
        stopPhases[id] = .confirming
    }

    func keepRunning(_ id: DevServer.ID) {
        if stopPhases[id] == .confirming { stopPhases[id] = nil }
    }

    /// Only a server someone was asked about is stopped.
    func stop(_ id: DevServer.ID) {
        guard viewer == .page, stopPhases[id] == .confirming else { return }
        stopPhases[id] = .stopping(since: .now)
        DevServerScan.requestStop(id)
        startScanning()
    }
}

/// Where a row's ports go and how high that makes it: beside the text while there is room, else on
/// lines of their own, each port whole.
struct DevServerRowLayout: Equatable {
    let isBeside: Bool
    let columns: Int
    let height: CGFloat

    static let lineHeight: CGFloat = 22
    static let lineSpacing: CGFloat = 4
    static let verticalPadding: CGFloat = 8
    static let horizontalPadding: CGFloat = 10
    /// The icon and the gap after it.
    static let textInset: CGFloat = 36
    static let portWidth: CGFloat = 64
    static let portSpacing: CGFloat = 6
    /// What "Claude Code · vite · 23 小時 59 分" needs.
    private static let textWidth: CGFloat = 200

    init(ports: Int, pageWidth: CGFloat) {
        let width = pageWidth - 2 * (NotchDevServersView.padding + Self.horizontalPadding) - Self.textInset
        func fitting(_ width: CGFloat) -> Int { max(0, Int((width + Self.portSpacing) / (Self.portWidth + Self.portSpacing))) }
        isBeside = ports <= fitting(width - Self.textWidth)
        columns = max(1, fitting(width))
        let lines = 2 + (isBeside ? 0 : (ports + columns - 1) / columns)
        height = 2 * Self.verticalPadding + CGFloat(lines) * Self.lineHeight + CGFloat(lines - 1) * Self.lineSpacing
    }
}

/// The page in App Manager: what agents started, then what the person did, each to open or stop.
struct NotchDevServersView: View {
    @ObservedObject var devServers: DevServers
    let language: SettingsLanguage

    static let tint = Color(red: 0.45, green: 0.86, blue: 0.93)
    static let width: CGFloat = 488
    static let padding: CGFloat = 16
    private static let emptyHeight: CGFloat = 118
    /// About four servers; the rest scroll.
    private static let heightLimit: CGFloat = 340
    private static let headingHeight: CGFloat = 16
    private static let rowSpacing: CGFloat = 6
    private static let groupSpacing: CGFloat = 12
    private static let bottomPadding: CGFloat = 14

    /// The page is as high as its rows, up to a limit, so the panel can follow servers that come and go.
    static func contentHeight(_ servers: [DevServer]?, width: CGFloat) -> CGFloat {
        let groups = DevServer.grouped(servers ?? [])
        guard !groups.isEmpty else { return emptyHeight }
        let rows = groups.flatMap(\.servers).map { DevServerRowLayout(ports: $0.ports.count, pageWidth: width).height + rowSpacing }
        return min(heightLimit, rows.reduce(0, +) + CGFloat(groups.count) * headingHeight
            + CGFloat(groups.count - 1) * groupSpacing + bottomPadding)
    }

    var body: some View {
        Group {
            switch devServers.servers {
            case nil: Color.clear
            case []?: emptyPage
            case let servers?: list(servers)
            }
        }
        .foregroundStyle(.white)
    }

    private func list(_ servers: [DevServer]) -> some View {
        GeometryReader { geometry in
            ScrollView {
                TimelineView(.everyMinute) { context in
                    VStack(alignment: .leading, spacing: Self.groupSpacing) {
                        ForEach(DevServer.grouped(servers), id: \.group) { group, servers in
                            VStack(alignment: .leading, spacing: Self.rowSpacing) {
                                Text(language.text(group.title))
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.6))
                                    .lineLimit(1)
                                    .padding(.leading, 2)
                                    .frame(height: Self.headingHeight)
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(servers) { server in
                                    DevServerRow(server: server, phase: devServers.stopPhases[server.id],
                                                 isForgotten: devServers.forgotten.contains { $0.id == server.id },
                                                 devServers: devServers, language: language, now: max(context.date, .now),
                                                 layout: DevServerRowLayout(ports: server.ports.count, pageWidth: geometry.size.width))
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Self.padding)
                .padding(.bottom, Self.bottomPadding)
            }
        }
    }

    private var emptyPage: some View {
        VStack(spacing: 6) {
            Image(systemName: NotchTab.devServers.icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Self.tint)
                .accessibilityHidden(true)
            Text(language.text("沒有開發伺服器在執行"))
                .font(.system(size: 13, weight: .semibold))
            Text(language.text("你或 Agent 在專案資料夾啟動的伺服器會列在這裡。"))
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 18).fill(Self.tint.opacity(0.06)))
        .padding(.horizontal, Self.padding)
        .frame(height: Self.emptyHeight - Self.bottomPadding)
        .padding(.bottom, Self.bottomPadding)
    }
}

private extension DevServer.Group {
    var title: String {
        switch self {
        case .agent: "Agent 啟動的"
        case .person: "你啟動的"
        case .unknown: "看不出是誰啟動的"
        }
    }
}

/// One server: its project, its tool and how long it has run, its ports to open, and Stop, which
/// asks in the same row.
private struct DevServerRow: View {
    let server: DevServer
    let phase: DevServers.StopPhase?
    /// The circle counts it.
    let isForgotten: Bool
    let devServers: DevServers
    let language: SettingsLanguage
    let now: Date
    let layout: DevServerRowLayout

    private typealias Layout = DevServerRowLayout
    private static let stopTint = StatusTone.critical.tint

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.lineSpacing) {
            HStack(spacing: 0) {
                icon.frame(width: Layout.textInset, alignment: .leading)
                VStack(spacing: Layout.lineSpacing) {
                    HStack(spacing: 6) {
                        ViewThatFits(in: .horizontal) {
                            ForEach(marks, id: \.self, content: title)
                        }
                        Spacer(minLength: 6)
                        controls
                    }
                    .frame(height: Layout.lineHeight)
                    HStack(spacing: Layout.portSpacing) {
                        Text(verbatim: detail)
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(phase == .refused ? StatusTone.warning.tint : .white.opacity(0.68))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .minimumScaleFactor(0.9)
                        Spacer(minLength: 0)
                        if layout.isBeside { ForEach(server.ports, id: \.self, content: port) }
                    }
                    .frame(height: Layout.lineHeight)
                }
            }
            if !layout.isBeside {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(Layout.portWidth), spacing: Layout.portSpacing), count: layout.columns),
                          alignment: .leading, spacing: Layout.lineSpacing) {
                    ForEach(server.ports, id: \.self, content: port)
                }
                .padding(.leading, Layout.textInset)
            }
        }
        .padding(.horizontal, Layout.horizontalPadding)
        .frame(height: layout.height)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
        .help(server.folder)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(server.project)
    }

    @ViewBuilder
    private var icon: some View {
        switch server.owner {
        case .agent(let source, _): CardIcon(name: source.icon, tint: source.tint)
        case .person: CardIcon(name: "person.fill", tint: NotchDevServersView.tint)
        case .unknown: CardIcon(name: "questionmark", tint: .white.opacity(0.7))
        }
    }

    private func title(_ mark: String?) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: server.project)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .truncationMode(.middle)
            if let mark {
                let tint = isForgotten || activity == .ended ? StatusTone.warning.tint : .white.opacity(0.72)
                Text(mark)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(tint)
                    .padding(.horizontal, 7)
                    .frame(height: 17)
                    .background(tint.opacity(0.16), in: Capsule())
                    .fixedSize()
                    .accessibilityLabel(marks[0] ?? mark)
            }
        }
    }

    /// What is beside the project when its agent is not at work, from the longest to what always fits.
    private var marks: [String?] {
        // While it asks, the room goes to the name of what would be stopped.
        guard phase != .confirming else { return [nil] }
        switch activity {
        case .ended: return [language.text("Agent 已結束")]
        case .idle(let since):
            let short = language.text("Agent 閒置")
            guard now.timeIntervalSince(since) >= 60 else { return [short] }
            return [language.format("Agent 閒置 %@", AgentSession.elapsed(since: since, now: now, language: language)), short]
        case .working, .unknown, nil: return [nil]
        }
    }

    /// Nil for a server no agent started.
    private var activity: DevServer.Activity? {
        if case .agent(_, let activity) = server.owner { activity } else { nil }
    }

    /// The second line: what runs, or how stopping it goes.
    private var detail: String {
        switch phase {
        case .confirming: return language.text(activity == .working ? "Agent 還在工作，確定停止？" : "確定要停止嗎？")
        case .stopping: return language.text("正在停止…")
        case .refused: return language.text("已要求停止，但它還在執行")
        case nil:
            // The icon already tells the agents apart.
            let agent: String? = if activity == .working { language.text("Agent 工作中") }
                else if case .agent(let source, _) = server.owner { source.fullName } else { nil }
            return [agent, server.tool, AgentSession.elapsed(since: server.id.started, now: now, language: language)]
                .compactMap { $0 }.joined(separator: " · ")
        }
    }

    // MARK: Controls

    /// "arg-game，連接埠 4199、24678", to say which server a button is for.
    private var spokenName: String {
        language.format("%@，連接埠 %@", server.project, server.ports.map(String.init).formatted(.list(type: .and, width: .narrow).locale(language.locale)))
    }

    private func port(_ port: UInt16) -> some View {
        let url = DevServer.url(port: port)
        return Button { NSWorkspace.shared.open(url) } label: {
            HStack(spacing: 3) {
                Text(verbatim: "\(port)").font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(NotchDevServersView.tint)
            .frame(width: Layout.portWidth, height: Layout.lineHeight)
            .hoverHighlight(Capsule(), tint: NotchDevServersView.tint, resting: 0.14, hover: 0.12)
        }
        .buttonStyle(.press)
        .help(language.format("在瀏覽器打開 %@", url.absoluteString))
        .accessibilityLabel(language.format("在瀏覽器打開 %@，連接埠 %@", server.project, "\(port)"))
    }

    @ViewBuilder
    private var controls: some View {
        switch phase {
        case nil, .refused:
            button("停止", label: language.format("停止 %@", spokenName)) { devServers.askToStop(server.id) }
        case .confirming:
            // Cancel takes the place of the button that asked, so a double-click stops nothing.
            button("停止", tint: Self.stopTint, label: language.format(activity == .working ? "Agent 還在工作，確定停止 %@" : "確定停止 %@", spokenName)) { devServers.stop(server.id) }
            button("取消", label: language.format("讓 %@ 繼續執行", spokenName)) { devServers.keepRunning(server.id) }
        case .stopping:
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.8)
                .frame(height: Layout.lineHeight)
                .accessibilityHidden(true)
        }
    }

    private func button(_ title: String, tint: Color = .white, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(language.text(title))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint.opacity(tint == .white ? 0.82 : 1))
                .fixedSize()
                .padding(.horizontal, 11)
                .frame(height: Layout.lineHeight)
                .hoverHighlight(Capsule(), tint: tint, resting: tint == .white ? 0.08 : 0.2, hover: 0.12)
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
    }
}
