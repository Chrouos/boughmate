import AppKit
import ImageIO

struct PlayingTrack: Decodable, Equatable {
    private static let browserPlaceholderTitles: Set<String> = ["chrome", "google chrome", "safari", "dia", "chromium"]
    struct Song: Equatable {
        let title: String
        let artist: String
        let duration: Double
    }

    let title: String?
    let artist: String?
    let duration: Double?
    let elapsed: Double?
    let timestamp: Double?
    let rate: Double?
    let playing: Bool?

    var song: Song? {
        guard let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
              let artist = artist?.trimmingCharacters(in: .whitespacesAndNewlines), !artist.isEmpty,
              let duration, duration.isFinite, duration > 0,
              let elapsed, elapsed.isFinite, elapsed >= 0 else { return nil }
        return Song(title: title, artist: artist, duration: duration)
    }

    var hasPlaybackPosition: Bool {
        guard let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
              let duration, duration.isFinite, duration > 0,
              let elapsed, elapsed.isFinite, elapsed >= 0 else { return false }
        let hasArtist = artist?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        return hasArtist || !Self.browserPlaceholderTitles.contains(title.lowercased())
    }

    func position(at date: Date, fallbackTimestamp: Double? = nil) -> Double {
        let advance: Double
        if playing == true, let timestamp = timestamp ?? fallbackTimestamp {
            advance = max(0, date.timeIntervalSince1970 - timestamp) * max(0, rate ?? 1)
        } else {
            advance = 0
        }
        return max(0, min(duration ?? .infinity, (elapsed ?? 0) + advance))
    }
}

struct TimedLyrics {
    private let lines: [(time: Double, text: String)]
    // Credit labels matched in downloaded lyrics, not interface text.
    private static let creditLabels: Set<String> = [
        "曲", "詞", "词", "作曲", "作詞", "作词", "作詞作曲", "編曲", "编曲", // i18n-ignore
        "填詞", "填词", "製作人", "制作人", "演唱", "歌手", "原唱", "翻唱" // i18n-ignore
    ]

    init?(_ lrc: String) {
        let rows: [Substring] = lrc.split(whereSeparator: \.isNewline)
        lines = rows.flatMap { row -> [(time: Double, text: String)] in
            var remaining = row
            var times: [Double] = []
            while remaining.first == "[", let end = remaining.firstIndex(of: "]") {
                let fields = remaining[remaining.index(after: remaining.startIndex)..<end].split(separator: ":")
                guard fields.count == 2, let minutes = Double(fields[0]), let seconds = Double(fields[1]),
                      minutes.isFinite, seconds.isFinite, minutes >= 0, (0..<60).contains(seconds) else { break }
                times.append(minutes * 60 + seconds)
                remaining = remaining[remaining.index(after: end)...]
            }
            let text = remaining.trimmingCharacters(in: .whitespaces)
            let label = text.prefix { $0 != ":" && $0 != "：" }.trimmingCharacters(in: .whitespaces)
            let isCredit = label.count < text.count && Self.creditLabels.contains(label)
            return times.map { (time: $0, text: isCredit ? "" : text) }
        }.sorted { $0.time < $1.time }
        guard lines.contains(where: { !$0.text.isEmpty }) else { return nil }
    }

    func line(at position: Double) -> String? {
        guard let line = lines.last(where: { $0.time <= position }), !line.text.isEmpty else { return nil }
        return line.text
    }
}

enum LyricsLookup {
    private struct Record: Decodable {
        let trackName: String
        let artistName: String
        let duration: Double
        let syncedLyrics: String?
    }

    static func fetch(for song: PlayingTrack.Song) async throws -> TimedLyrics? {
        var url = URLComponents()
        url.scheme = "https"
        url.host = "lrclib.net"
        url.path = "/api/search"
        url.queryItems = [
            URLQueryItem(name: "track_name", value: song.title),
            URLQueryItem(name: "artist_name", value: song.artist)
        ]
        guard let endpoint = url.url else { return nil }
        var request = URLRequest(url: endpoint, timeoutInterval: 10)
        request.setValue("Boughmate (https://github.com/Chrouos/boughmate)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let records = try JSONDecoder().decode([Record].self, from: data)
        return records.filter {
            $0.trackName.caseInsensitiveCompare(song.title) == .orderedSame &&
            $0.artistName.caseInsensitiveCompare(song.artist) == .orderedSame &&
            abs($0.duration - song.duration) <= 5
        }.sorted {
            abs($0.duration - song.duration) < abs($1.duration - song.duration)
        }.lazy.compactMap { $0.syncedLyrics.flatMap(TimedLyrics.init) }.first
    }
}

enum PlaybackCommand {
    case previous, toggle, next
    case seek(Double)

    func send(to input: FileHandle) throws {
        let instruction = switch self {
        case .previous: "previous"
        case .toggle: "toggle"
        case .next: "next"
        case .seek(let position): "seek \(position)"
        }
        try input.write(contentsOf: Data((instruction + "\n").utf8))
    }
}

enum MediaConnection: String, Decodable {
    case off, detecting, connected, waitingForPlayback, timedOut, helperUnavailable

    var canReconnect: Bool { self == .helperUnavailable || self == .timedOut }

    var title: String {
        switch self {
        case .off: "音樂"
        case .detecting: "偵測播放器中"
        case .connected: "已取得曲目"
        case .waitingForPlayback: "播放音樂後會顯示曲目"
        case .timedOut: "macOS 播放資訊暫時沒有回應"
        case .helperUnavailable: "播放器連接工具無法啟動"
        }
    }
}

@MainActor
final class LyricsPlayback {
    enum Status: Equatable {
        case waiting, missingMetadata, searching, noMatch, offline, ready
    }

    private(set) var track: PlayingTrack?
    private(set) var artwork: NSImage?
    private(set) var lyrics: TimedLyrics?
    private(set) var status: Status = .waiting
    private(set) var connection: MediaConnection = .off
    var didChange: (() -> Void)?

    var lyricsMessage: String? {
        guard lyricsEnabled else { return nil }
        switch status {
        case .waiting: return connection.title
        case .missingMetadata: return "曲目資訊不足，無法查詢歌詞"
        case .searching: return "正在查詢同步歌詞"
        case .noMatch: return "找不到這首歌的同步歌詞"
        case .offline: return "暫時無法連線至歌詞服務"
        case .ready: return "同步歌詞已載入"
        }
    }

    private let fetchLyrics: (PlayingTrack.Song) async throws -> TimedLyrics?
    private var lyricsEnabled = false
    private var process: Process?
    private var input: Pipe?
    private var output: FileHandle?
    private var reader: Task<Void, Never>?
    private var lookup: Task<Void, Never>?
    private var clearPlayback: Task<Void, Never>?
    private var artworkKey: String?
    private var trackReceivedAt: Date?

    init(fetchLyrics: @escaping (PlayingTrack.Song) async throws -> TimedLyrics? = LyricsLookup.fetch) {
        self.fetchLyrics = fetchLyrics
    }

    func retryLyrics() {
        guard status == .offline else { return }
        updateLyrics()
        didChange?()
    }

    func setLyricsEnabled(_ enabled: Bool) {
        guard lyricsEnabled != enabled else { return }
        lyricsEnabled = enabled
        updateLyrics()
        didChange?()
    }

    func start() {
        guard process == nil else { return }
        guard let library = Bundle.main.executableURL?.deletingLastPathComponent()
            .appendingPathComponent("libBoughmateMedia.dylib"),
              FileManager.default.isReadableFile(atPath: library.path) else {
            updateConnection(.helperUnavailable)
            return
        }

        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        helper.arguments = ["-MDynaLoader", "-e", """
            my $library = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
            my $entry = DynaLoader::dl_find_symbol($library, 'boughmate_media_run') or die DynaLoader::dl_error();
            DynaLoader::dl_install_xsub('main::media', $entry)->();
            """, library.path]
        let stdin = Pipe()
        let stdout = Pipe()
        guard fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else {
            updateConnection(.helperUnavailable)
            return
        }
        helper.standardInput = stdin
        helper.standardOutput = stdout
        helper.standardError = FileHandle.nullDevice
        do {
            try helper.run()
        } catch {
            updateConnection(.helperUnavailable)
            return
        }

        process = helper
        updateConnection(.detecting)
        input = stdin
        let handle = stdout.fileHandleForReading
        output = handle
        let (stream, continuation) = AsyncStream<Data>.makeStream()
        handle.readabilityHandler = { handle in
            let bytes = handle.availableData
            if bytes.isEmpty {
                continuation.finish()
            } else {
                continuation.yield(bytes)
            }
        }
        reader = Task { [weak self] in
            var pending = Data()
            for await bytes in stream {
                guard !Task.isCancelled else { return }
                // Search only the bytes that just arrived: a multi-megabyte artwork line comes in
                // many chunks, and rescanning the whole buffer each time grows quadratically.
                var searchStart = pending.count
                pending.append(bytes)
                var lines: [Data] = []
                while let newline = pending[pending.startIndex + searchStart..<pending.endIndex].firstIndex(of: 10) {
                    lines.append(Data(pending[..<newline]))
                    pending.removeSubrange(...newline)
                    searchStart = 0
                }
                if pending.count > 6 * 1_048_576 { pending.removeAll() }
                for line in lines {
                    let receivedAt = Date()
                    // Decoding JSON with base64 artwork and the image itself stays off the main thread.
                    let packet = await Task.detached(priority: .userInitiated) { Self.parse(line) }.value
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
        output?.readabilityHandler = nil
        output = nil
        try? input?.fileHandleForWriting.close()
        input = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
        clearCurrentPlayback()
        updateConnection(.off)
    }

    func send(_ command: PlaybackCommand) {
        guard let process, process.isRunning, let input else { return }
        try? command.send(to: input.fileHandleForWriting)
    }

    func seek(to position: Double) {
        guard position.isFinite, let duration = track?.duration, duration.isFinite, duration > 0 else { return }
        send(.seek(min(duration, max(0, position))))
    }

    func position(at date: Date) -> Double {
        track?.position(at: date, fallbackTimestamp: trackReceivedAt?.timeIntervalSince1970) ?? 0
    }

    /// One line from the media helper, decoded without touching the main actor.
    struct Packet: @unchecked Sendable {
        let type: String
        let state: MediaConnection?
        let artworkKey: String?
        let carriesArtwork: Bool
        let artwork: CGImage?
        let track: PlayingTrack?
    }

    /// Artwork is shown at most 44 points wide, so it is decoded straight to a small bitmap.
    nonisolated static let artworkPixelSize = 256

    nonisolated static func parse(_ data: Data) -> Packet? {
        struct Header: Decodable {
            let type: String
            let artworkKey: String?
            let artwork: Data?
            let state: MediaConnection?
        }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { return nil }
        let track = header.type == "nowPlaying" ? try? JSONDecoder().decode(PlayingTrack.self, from: data) : nil
        let artwork = header.artwork.flatMap { bytes -> CGImage? in
            guard let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: artworkPixelSize
            ] as CFDictionary)
        }
        return Packet(type: header.type, state: header.state, artworkKey: header.artworkKey,
                      carriesArtwork: header.artwork != nil, artwork: artwork, track: track)
    }

    func consume(_ data: Data, receivedAt: Date = Date()) {
        guard let packet = Self.parse(data) else { return }
        apply(packet, receivedAt: receivedAt)
    }

    private func apply(_ packet: Packet, receivedAt: Date) {
        if packet.type == "connection", let state = packet.state {
            switch state {
            case .connected: return // Wait for a valid now-playing packet.
            case .waitingForPlayback: schedulePlaybackClear(after: Self.stoppedClearDelay)
            // A slow MediaRemote reply is not the end of the song: keep the track and its lyrics
            // for a while so they neither flicker away nor get downloaded again on recovery.
            case .timedOut: schedulePlaybackClear(after: Self.timedOutClearDelay)
            default: clearCurrentPlayback()
            }
            updateConnection(state)
            return
        }
        guard packet.type == "nowPlaying", let current = packet.track else { return }
        guard current.hasPlaybackPosition else {
            schedulePlaybackClear(after: Self.stoppedClearDelay)
            if connection != .waitingForPlayback { updateConnection(.waitingForPlayback) }
            return
        }
        clearPlayback?.cancel()
        clearPlayback = nil
        clearDeadline = nil
        let previousSong = track?.song
        let artworkChanged = packet.artworkKey != artworkKey || packet.carriesArtwork
        let trackChanged = current != track
        guard trackChanged || artworkChanged || connection != .connected else { return }
        if artworkChanged {
            artworkKey = packet.artworkKey
            artwork = packet.artwork.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        }
        if trackChanged {
            track = current
            trackReceivedAt = receivedAt
        }
        connection = .connected
        if current.song != previousSong || (status == .waiting && lyricsEnabled) {
            updateLyrics()
        }
        didChange?()
    }

    private func updateLyrics() {
        lookup?.cancel()
        lookup = nil
        lyrics = nil
        status = .waiting
        guard lyricsEnabled, let track else { return }
        guard let song = track.song else {
            status = .missingMetadata
            return
        }
        status = .searching
        lookup = Task { [weak self, fetchLyrics] in
            do {
                try await Task.sleep(for: .milliseconds(500))
                let result = try await fetchLyrics(song)
                guard !Task.isCancelled, let self else { return }
                self.lyrics = result
                self.status = result == nil ? .noMatch : .ready
                self.didChange?()
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.status = .offline
                self.didChange?()
            }
        }
    }

    private func updateConnection(_ state: MediaConnection) {
        connection = state
        didChange?()
    }

    static let stoppedClearDelay: Duration = .milliseconds(900)
    static let timedOutClearDelay: Duration = .seconds(12)
    private var clearDeadline: ContinuousClock.Instant?

    /// Clears the track after `delay`, or sooner if a clear is already due earlier.
    private func schedulePlaybackClear(after delay: Duration) {
        guard track != nil else { return }
        let deadline = ContinuousClock.now + delay
        if clearPlayback != nil, let clearDeadline, clearDeadline <= deadline { return }
        clearPlayback?.cancel()
        clearDeadline = deadline
        clearPlayback = Task { [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.clearCurrentPlayback()
            self.didChange?()
        }
    }

    private func clearCurrentPlayback() {
        clearPlayback?.cancel()
        clearPlayback = nil
        clearDeadline = nil
        lookup?.cancel()
        lookup = nil
        track = nil
        trackReceivedAt = nil
        artwork = nil
        artworkKey = nil
        lyrics = nil
        status = .waiting
    }
}
