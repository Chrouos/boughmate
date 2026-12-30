import AppKit

/// The current track, its cover and its lyrics, kept in step with the player.
@MainActor
final class LyricsPlayback {
    enum Status: Equatable {
        case waiting, missingMetadata, searching, noMatch, offline
        case ready(TimedLyrics)
    }

    /// Everything known about the current track, so clearing it leaves nothing behind.
    private struct Current {
        var track: PlayingTrack
        var receivedAt: Date
        var coverKey: String?
        var cover: NSImage?
        var backdrop: CGImage?
    }

    private static let stoppedClearDelay: Duration = .milliseconds(900)
    private static let timedOutClearDelay: Duration = .seconds(12)

    private(set) var status: Status = .waiting
    private(set) var connection: MediaConnection = .off
    var didChange: (() -> Void)?

    private let fetchLyrics: (PlayingTrack.Song) async throws -> TimedLyrics?
    private var lyricsEnabled = false
    private var current: Current?
    private var bridge: MediaBridge?
    private var reader: Task<Void, Never>?
    private var lookup: Task<Void, Never>?
    /// Where the user just moved to, shown until the player reports back, which takes a moment.
    private var pendingSeek: (position: Double, at: Date)?
    private var seekExpiry: Task<Void, Never>?
    private static let seekReplyLimit: TimeInterval = 1.5
    private var pendingClear: (deadline: ContinuousClock.Instant, task: Task<Void, Never>)?

    init(fetchLyrics: @escaping (PlayingTrack.Song) async throws -> TimedLyrics? = LyricsLookup.fetch) {
        self.fetchLyrics = fetchLyrics
    }

    var track: PlayingTrack? { current?.track }
    var artwork: NSImage? { current?.cover }
    /// The cover blurred and darkened, for behind the Home card.
    var backdrop: CGImage? { current?.backdrop }

    var lyrics: TimedLyrics? {
        if case .ready(let lyrics) = status { lyrics } else { nil }
    }

    var lyricsMessage: String? {
        guard lyricsEnabled else { return nil }
        return switch status {
        case .waiting: connection.title
        case .missingMetadata: "曲目資訊不足，無法查詢歌詞"
        case .searching: "正在查詢同步歌詞"
        case .noMatch: "找不到這首歌的同步歌詞"
        case .offline: "暫時無法連線至歌詞服務"
        case .ready: "同步歌詞已載入"
        }
    }

    func position(at date: Date) -> Double {
        guard let current else { return 0 }
        if let pendingSeek, let duration = current.track.duration {
            let passed = current.track.playing == true ? max(0, date.timeIntervalSince(pendingSeek.at)) * max(0, current.track.rate ?? 1) : 0
            return min(duration, pendingSeek.position + passed)
        }
        return current.track.position(at: date, fallbackTimestamp: current.receivedAt.timeIntervalSince1970)
    }

    // MARK: Player

    func start() {
        guard bridge == nil else { return }
        guard let bridge = MediaBridge() else { return updateConnection(.helperUnavailable) }
        self.bridge = bridge
        updateConnection(.detecting)
        reader = Task { [weak self, output = bridge.output] in
            var buffer = LineBuffer()
            for await bytes in output {
                for line in buffer.append(bytes) {
                    let receivedAt = Date()
                    let packet = await MediaPacket.parseInBackground(line)
                    guard !Task.isCancelled, let self else { return }
                    if let packet { self.apply(packet, receivedAt: receivedAt) }
                }
            }
            guard !Task.isCancelled, let self else { return }
            self.stop()
            self.updateConnection(.helperUnavailable)
        }
    }

    func stop() {
        reader?.cancel()
        reader = nil
        bridge?.close()
        bridge = nil
        clearTrack()
        updateConnection(.off)
    }

    func send(_ command: PlaybackCommand) {
        bridge?.send(command)
    }

    func seek(to position: Double) {
        guard position.isFinite, let duration = track?.duration, duration.isFinite, duration > 0 else { return }
        let position = min(duration, max(0, position))
        send(.seek(position))
        pendingSeek = (position, .now)
        seekExpiry?.cancel()
        // A player that ignores the move never answers; go back to what it last said.
        seekExpiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.seekReplyLimit))
            guard !Task.isCancelled, let self else { return }
            self.pendingSeek = nil
            self.didChange?()
        }
        didChange?()
    }

    func consume(_ line: Data, receivedAt: Date = Date()) {
        guard let packet = MediaPacket.parse(line) else { return }
        apply(packet, receivedAt: receivedAt)
    }

    private func apply(_ packet: MediaPacket, receivedAt: Date) {
        switch packet {
        case .connection(.connected):
            break // The track that follows confirms it.
        case .connection(let state):
            switch state {
            case .waitingForPlayback: clearTrack(after: Self.stoppedClearDelay)
            // A slow MediaRemote reply is not the end of the song: keep the track and its lyrics
            // for a while so they neither flicker away nor get downloaded again on recovery.
            case .timedOut: clearTrack(after: Self.timedOutClearDelay)
            default: clearTrack()
            }
            updateConnection(state)
        case .nowPlaying(let track, _) where !track.hasPlaybackPosition:
            clearTrack(after: Self.stoppedClearDelay)
            if connection != .waitingForPlayback { updateConnection(.waitingForPlayback) }
        case .nowPlaying(let track, let cover):
            show(track, cover, receivedAt: receivedAt)
        }
    }

    private func show(_ track: PlayingTrack, _ cover: MediaPacket.Cover, receivedAt: Date) {
        cancelPendingClear()
        let previous = current
        let trackChanged = track != previous?.track
        let coverChanged = cover.carriesImage || cover.key != previous?.coverKey
        guard trackChanged || coverChanged || connection != .connected else { return }

        var next = previous ?? Current(track: track, receivedAt: receivedAt)
        if trackChanged {
            endPendingSeek()
            next.track = track
            next.receivedAt = receivedAt
        }
        if coverChanged {
            next.coverKey = cover.key
            next.backdrop = cover.backdrop
            next.cover = cover.image.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        }
        current = next
        connection = .connected
        if track.song != previous?.track.song || (lyricsEnabled && status == .waiting) { lookUpLyrics() }
        didChange?()
    }

    private func updateConnection(_ state: MediaConnection) {
        connection = state
        didChange?()
    }

    private func clearTrack() {
        cancelPendingClear()
        lookup?.cancel()
        lookup = nil
        endPendingSeek()
        current = nil
        status = .waiting
    }

    private func endPendingSeek() {
        seekExpiry?.cancel()
        seekExpiry = nil
        pendingSeek = nil
    }

    /// Clears the track after `delay`, or sooner if a clear is already due earlier.
    private func clearTrack(after delay: Duration) {
        let deadline = ContinuousClock.now + delay
        guard current != nil, pendingClear.map({ $0.deadline > deadline }) ?? true else { return }
        cancelPendingClear()
        pendingClear = (deadline, Task { [weak self] in
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard !Task.isCancelled, let self else { return }
            self.clearTrack()
            self.didChange?()
        })
    }

    private func cancelPendingClear() {
        pendingClear?.task.cancel()
        pendingClear = nil
    }

    // MARK: Lyrics

    func setLyricsEnabled(_ enabled: Bool) {
        guard lyricsEnabled != enabled else { return }
        lyricsEnabled = enabled
        lookUpLyrics()
        didChange?()
    }

    func retryLyrics() {
        guard status == .offline else { return }
        lookUpLyrics()
        didChange?()
    }

    private func lookUpLyrics() {
        lookup?.cancel()
        lookup = nil
        status = .waiting
        guard lyricsEnabled, let track else { return }
        guard let song = track.song else {
            status = .missingMetadata
            return
        }
        status = .searching
        lookup = Task { [weak self, fetchLyrics] in
            let result: Status
            do {
                // Skipping through songs should not query each one.
                try await Task.sleep(for: .milliseconds(500))
                result = try await fetchLyrics(song).map(Status.ready) ?? .noMatch
            } catch {
                result = .offline
            }
            guard !Task.isCancelled, let self else { return }
            self.status = result
            self.didChange?()
        }
    }
}
