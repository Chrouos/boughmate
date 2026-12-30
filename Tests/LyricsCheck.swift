import AppKit

@main
enum LyricsCheck {
    @MainActor static func main() async throws {
        let lyrics = TimedLyrics("""
        [ar:Example]
        [00:01.00]曲：測試
        [00:03.50]First line
        [00:05.00]
        [00:07.25][00:12.00]Second line
        """)
        precondition(lyrics?.line(at: 3.49) == nil)
        precondition(lyrics?.line(at: 3.5) == "First line")
        precondition(lyrics?.line(at: 5) == nil)
        precondition(lyrics?.line(at: 7.25) == "Second line")
        precondition(lyrics?.line(at: 12) == "Second line")
        precondition(TimedLyrics("[ar:Example]") == nil)
        precondition(TimedLyrics("[00:03.00]作詞 : 測試") == nil)

        let timestamp = 1_000.0
        let track = PlayingTrack(title: "Example", artist: "Artist", duration: 60, elapsed: 3,
                                 timestamp: timestamp, rate: 1.5, playing: true)
        let paused = PlayingTrack(title: "Example", artist: "Artist", duration: 60, elapsed: 9,
                                  timestamp: timestamp, rate: 1, playing: false)
        precondition(track.position(at: Date(timeIntervalSince1970: timestamp + 1)) == 4.5)
        precondition(track.position(at: Date(timeIntervalSince1970: timestamp + 100)) == 60)
        precondition(paused.position(at: Date(timeIntervalSince1970: timestamp + 10)) == 9)
        let browser = PlayingTrack(title: "Chrome", artist: nil, duration: 120, elapsed: 0,
                                   timestamp: nil, rate: nil, playing: false)
        precondition(track.hasPlaybackPosition && !browser.hasPlaybackPosition)
        let bridgeInput = Pipe()
        for command in [PlaybackCommand.previous, .toggle, .next, .seek(12.5)] {
            try command.send(to: bridgeInput.fileHandleForWriting)
        }
        try bridgeInput.fileHandleForWriting.close()
        let commands = try bridgeInput.fileHandleForReading.readToEnd()
        precondition(commands == Data("previous\ntoggle\nnext\nseek 12.5\n".utf8))
        let playback = LyricsPlayback()
        playback.consume(Data(#"{"type":"connection","state":"connected"}"#.utf8))
        playback.consume(Data(#"{"type":"nowPlaying","title":"Safari","duration":60,"elapsed":0}"#.utf8))
        precondition(playback.track == nil && playback.connection == .waitingForPlayback,
                     "Browser placeholder must not report a connected track")
        playback.consume(Data(#"{"type":"nowPlaying","title":"Example","duration":60,"elapsed":3}"#.utf8))
        precondition(playback.connection == .connected && playback.track?.title == "Example")
        playback.consume(Data(#"{"type":"nowPlaying","title":"Example","artist":"Artist","duration":60,"elapsed":3}"#.utf8))
        precondition(playback.track?.artist == "Artist" && playback.status == .waiting)
        playback.setLyricsEnabled(true)
        precondition(playback.status == .searching)
        playback.setLyricsEnabled(false)
        precondition(playback.status == .waiting && playback.track?.title == "Example")
        playback.consume(Data(#"{"type":"connection","state":"waitingForPlayback"}"#.utf8))
        precondition(playback.connection == .waitingForPlayback && playback.track?.title == "Example")
        playback.consume(Data(#"{"type":"connection","state":"helperUnavailable"}"#.utf8))
        precondition(playback.connection == .helperUnavailable)
        precondition(playback.track == nil && playback.lyrics == nil)
        checkPlaybackClock()
        checkLinesFromPieces()
        try await checkSeekHoldsPosition()
        try await checkSlowMediaKeepsTrack()
        checkArtworkIsDownscaled()
        try await checkLookupLifecycle()
        print("PASS timed lyrics, playback commands, connection states, and stale playback cleanup")
    }

    @MainActor private static func checkPlaybackClock() {
        let playback = LyricsPlayback()
        let receivedAt = Date(timeIntervalSince1970: 1_000)
        let playing = Data(#"{"type":"nowPlaying","title":"Example","duration":60,"elapsed":4,"playing":true,"rate":1.5}"#.utf8)
        playback.consume(playing, receivedAt: receivedAt)
        let twoSecondsLater = receivedAt.addingTimeInterval(2)
        precondition(playback.position(at: twoSecondsLater) == 7, "Missing timestamp uses packet arrival time")
        playback.consume(playing, receivedAt: twoSecondsLater)
        precondition(playback.position(at: twoSecondsLater) == 7, "Duplicate packets do not reset the clock")

        playback.consume(Data(#"{"type":"nowPlaying","title":"Example","duration":60,"elapsed":4,"timestamp":999,"playing":true,"rate":1}"#.utf8),
                         receivedAt: receivedAt)
        precondition(playback.position(at: twoSecondsLater) == 7, "Player timestamp takes precedence")
        playback.consume(Data(#"{"type":"nowPlaying","title":"Example","duration":60,"elapsed":5,"playing":false}"#.utf8),
                         receivedAt: receivedAt)
        precondition(playback.position(at: twoSecondsLater) == 5, "Paused snapshots do not advance")
    }

    /// A pipe cuts lines anywhere, including between the bytes of one character.
    private static func checkLinesFromPieces() {
        let text = Data("第一行\n\nsecond\nunfinished".utf8)
        for size in 1...text.count {
            var buffer = LineBuffer()
            var lines: [Data] = []
            for start in stride(from: 0, to: text.count, by: size) {
                lines += buffer.append(text[start..<min(start + size, text.count)])
            }
            precondition(lines == ["第一行", "", "second"].map { Data($0.utf8) }, "Pieces of \(size) bytes")
            precondition(buffer.append(Data("\n".utf8)) == [Data("unfinished".utf8)])
        }
        var buffer = LineBuffer()
        precondition(buffer.append(Data(count: LineBuffer.limit + 1)).isEmpty)
        precondition(buffer.append(Data("next\n".utf8)) == [Data("next".utf8)], "An oversized line is dropped")
    }

    /// Large artwork is decoded once at a small size instead of keeping the full bitmap on the main thread.
    @MainActor private static func checkArtworkIsDownscaled() {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 800, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let png = bitmap.representation(using: .png, properties: [:])!
        let line = try! JSONSerialization.data(withJSONObject: [
            "type": "nowPlaying", "title": "Cover", "artist": "Artist", "duration": 60, "elapsed": 1,
            "artworkKey": "cover", "artwork": png.base64EncodedString()
        ])
        guard case .nowPlaying(_, let cover) = MediaPacket.parse(line), let image = cover.image else {
            preconditionFailure("The cover must decode")
        }
        precondition(max(image.width, image.height) == MediaPacket.coverPixelSize)
        let playback = LyricsPlayback()
        playback.consume(line)
        precondition(playback.track?.title == "Cover" && playback.artwork != nil)
    }

    /// After a seek the position stays where it was dropped until the player answers, or until it plainly will not.
    @MainActor private static func checkSeekHoldsPosition() async throws {
        let playback = LyricsPlayback()
        playback.consume(Data(#"{"type":"nowPlaying","title":"Example","artist":"Artist","duration":200,"elapsed":10,"playing":false}"#.utf8))
        playback.seek(to: 120)
        precondition(playback.position(at: .now) == 120, "The bar must not jump back while the player answers")
        playback.consume(Data(#"{"type":"nowPlaying","title":"Example","artist":"Artist","duration":200,"elapsed":121,"playing":false}"#.utf8))
        precondition(playback.position(at: .now) == 121, "The player's own answer wins")
        playback.seek(to: 50)
        try await Task.sleep(for: .milliseconds(1_800))
        precondition(playback.position(at: .now) == 121, "A player that ignores the seek keeps its position")
    }

    /// A slow MediaRemote reply keeps the song; stopping playback still clears it soon after.
    @MainActor private static func checkSlowMediaKeepsTrack() async throws {
        var lookups = 0
        let playback = LyricsPlayback { _ in
            lookups += 1
            return nil
        }
        let song = Data(#"{"type":"nowPlaying","title":"Example","artist":"Artist","duration":60,"elapsed":3}"#.utf8)
        playback.consume(song)
        playback.setLyricsEnabled(true)
        try await Task.sleep(for: .milliseconds(700))
        precondition(lookups == 1)
        playback.consume(Data(#"{"type":"connection","state":"timedOut"}"#.utf8))
        try await Task.sleep(for: .milliseconds(1_200))
        precondition(playback.connection == .timedOut && playback.track?.title == "Example")
        playback.consume(song)
        try await Task.sleep(for: .milliseconds(700))
        precondition(playback.connection == .connected && lookups == 1, "Recovering must not fetch lyrics again")
        playback.consume(Data(#"{"type":"connection","state":"timedOut"}"#.utf8))
        playback.consume(Data(#"{"type":"connection","state":"waitingForPlayback"}"#.utf8))
        try await Task.sleep(for: .milliseconds(1_200))
        precondition(playback.track == nil, "Stopped playback clears at the shorter delay")
    }

    @MainActor private static func checkLookupLifecycle() async throws {
        var requests: [String: CheckedContinuation<TimedLyrics?, Error>] = [:]
        let playback = LyricsPlayback { song in
            try await withCheckedThrowingContinuation { requests[song.title] = $0 }
        }
        func play(_ title: String) throws {
            playback.consume(try JSONSerialization.data(withJSONObject: [
                "type": "nowPlaying", "title": title, "artist": "Artist", "duration": 60, "elapsed": 3
            ]))
        }
        func waitUntil(_ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(3)
            while !condition(), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            precondition(condition(), "Timed out waiting for lyrics state")
        }

        try play("Old")
        precondition(requests.isEmpty && playback.lyricsMessage == nil)
        playback.setLyricsEnabled(true)
        try await waitUntil { requests["Old"] != nil }
        try play("New")
        try await waitUntil { requests["New"] != nil }
        requests.removeValue(forKey: "New")?.resume(returning: nil)
        try await waitUntil { playback.status == .noMatch }
        requests.removeValue(forKey: "Old")?.resume(returning: TimedLyrics("[00:01.00]Old line"))
        try await Task.sleep(for: .milliseconds(50))
        precondition(playback.status == .noMatch && playback.lyrics == nil)

        try play("Retry")
        try await waitUntil { requests["Retry"] != nil }
        requests.removeValue(forKey: "Retry")?.resume(throwing: URLError(.notConnectedToInternet))
        try await waitUntil { playback.status == .offline }
        precondition(playback.track?.title == "Retry" && playback.lyrics == nil)
        playback.retryLyrics()
        try await waitUntil { requests["Retry"] != nil }
        requests.removeValue(forKey: "Retry")?.resume(returning: TimedLyrics("[00:01.00]Current line"))
        try await waitUntil { playback.lyrics != nil }
        precondition(playback.lyrics?.line(at: 3) == "Current line")

        try play("Disabled")
        try await waitUntil { requests["Disabled"] != nil }
        playback.setLyricsEnabled(false)
        requests.removeValue(forKey: "Disabled")?.resume(returning: TimedLyrics("[00:01.00]Late line"))
        precondition(playback.track?.title == "Disabled" && playback.lyricsMessage == nil)
        try await Task.sleep(for: .milliseconds(50))
        precondition(playback.status == .waiting && playback.lyrics == nil)
        print("PASS lyrics no-match, offline retry, and cancellation after switching tracks or disabling sync")
    }

}
