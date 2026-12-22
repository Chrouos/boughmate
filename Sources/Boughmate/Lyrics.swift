import Foundation

/// Lyrics in the LRC format, where each line starts with the times it is sung at.
struct TimedLyrics: Equatable {
    private struct Line: Equatable {
        let start: Double
        /// Nil while nothing is sung, or where the line only credits someone.
        let text: String?
    }

    // Credit labels matched in downloaded lyrics, not interface text.
    private static let creditLabels: Set<String> = [
        "曲", "詞", "词", "作曲", "作詞", "作词", "作詞作曲", "編曲", "编曲", // i18n-ignore
        "填詞", "填词", "製作人", "制作人", "演唱", "歌手", "原唱", "翻唱" // i18n-ignore
    ]

    private let lines: [Line]

    /// Nil when no line has both a time and words.
    init?(_ lrc: String) {
        let stamp = #/\[(\d+):(\d+(?:\.\d*)?)\]/#
        var lines: [Line] = []
        for row in lrc.split(whereSeparator: \.isNewline) {
            var words = row
            var starts: [Double] = []
            while let match = words.prefixMatch(of: stamp),
                  let minutes = Double(match.1), let seconds = Double(match.2), seconds < 60 {
                starts.append(minutes * 60 + seconds)
                words = words[match.range.upperBound...]
            }
            let text = Self.sungText(words)
            lines += starts.map { Line(start: $0, text: text) }
        }
        guard lines.contains(where: { $0.text != nil }) else { return nil }
        self.lines = lines.sorted { $0.start < $1.start }
    }

    func line(at position: Double) -> String? {
        lines.last { $0.start <= position }?.text
    }

    private static func sungText(_ words: Substring) -> String? {
        let text = words.trimmingCharacters(in: .whitespaces)
        if let colon = text.firstIndex(where: { $0 == ":" || $0 == "：" }),
           creditLabels.contains(text[..<colon].trimmingCharacters(in: .whitespaces)) { return nil }
        return text.isEmpty ? nil : text
    }
}

/// Finds a song's synced lyrics on LRCLIB.
enum LyricsLookup {
    private struct Entry: Decodable {
        let trackName: String
        let artistName: String
        let duration: Double
        let syncedLyrics: String?
    }

    /// Live and remixed versions share a title but not a length, and their lyrics would run out of step.
    private static let durationTolerance = 5.0

    static func fetch(for song: PlayingTrack.Song) async throws -> TimedLyrics? {
        let search = URL(string: "https://lrclib.net/api/search")!
            .appending(queryItems: [.init(name: "track_name", value: song.title), .init(name: "artist_name", value: song.artist)])
        var request = URLRequest(url: search, timeoutInterval: 10)
        request.setValue("Boughmate (https://github.com/Chrouos/boughmate)", forHTTPHeaderField: "User-Agent")
        let (body, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return closest(to: song, in: try JSONDecoder().decode([Entry].self, from: body))
    }

    private static func closest(to song: PlayingTrack.Song, in entries: [Entry]) -> TimedLyrics? {
        var best: (gap: Double, lyrics: TimedLyrics)?
        for entry in entries {
            let gap = abs(entry.duration - song.duration)
            guard gap <= durationTolerance, gap < best?.gap ?? .infinity,
                  entry.trackName.caseInsensitiveCompare(song.title) == .orderedSame,
                  entry.artistName.caseInsensitiveCompare(song.artist) == .orderedSame,
                  let lyrics = entry.syncedLyrics.flatMap(TimedLyrics.init) else { continue }
            best = (gap, lyrics)
        }
        return best?.lyrics
    }
}
