import CoreImage
import Foundation
import ImageIO

/// What a player reports about the current track. Players leave out whatever they do not know.
struct PlayingTrack: Decodable, Equatable {
    /// A track known well enough to look up its lyrics.
    struct Song: Equatable {
        let title: String
        let artist: String
        let duration: Double
    }

    /// Browsers report their own name while a page has no title to give.
    private static let browserNames: Set<String> = ["chrome", "google chrome", "safari", "dia", "chromium"]

    let title: String?
    let artist: String?
    let duration: Double?
    let elapsed: Double?
    let timestamp: Double?
    let rate: Double?
    let playing: Bool?

    var song: Song? {
        guard hasClock, let duration, let title = Self.visible(title), let artist = Self.visible(artist) else { return nil }
        return Song(title: title, artist: artist, duration: duration)
    }

    var hasPlaybackPosition: Bool {
        guard hasClock, let title = Self.visible(title) else { return false }
        return Self.visible(artist) != nil || !Self.browserNames.contains(title.lowercased())
    }

    /// Where the track is at `date`. A player that sends no timestamp is timed from `fallbackTimestamp`.
    func position(at date: Date, fallbackTimestamp: Double? = nil) -> Double {
        var position = elapsed ?? 0
        if playing == true, let start = timestamp ?? fallbackTimestamp {
            position += max(0, date.timeIntervalSince1970 - start) * max(0, rate ?? 1)
        }
        return max(0, min(position, duration ?? .infinity))
    }

    private var hasClock: Bool {
        guard let duration, let elapsed else { return false }
        return duration > 0 && duration.isFinite && elapsed >= 0 && elapsed.isFinite
    }

    private static func visible(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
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

/// One line from the media helper.
enum MediaPacket: Decodable, @unchecked Sendable {
    /// The helper sends a cover's image once and only its key after that.
    struct Cover {
        let key: String?
        let carriesImage: Bool
        let image: CGImage?
        /// The cover blurred and darkened, to lie behind text.
        let backdrop: CGImage?
    }

    case connection(MediaConnection)
    case nowPlaying(PlayingTrack, Cover)

    /// Covers are shown at most 44 points wide, so they are decoded straight to a small bitmap.
    static let coverPixelSize = 256

    private enum CodingKeys: CodingKey {
        case type, state, artworkKey, artwork
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        switch try fields.decode(String.self, forKey: .type) {
        case "connection":
            self = .connection(try fields.decode(MediaConnection.self, forKey: .state))
        case "nowPlaying":
            let bytes = try fields.decodeIfPresent(Data.self, forKey: .artwork)
            let image = bytes.flatMap(Self.smallImage)
            let cover = Cover(key: try fields.decodeIfPresent(String.self, forKey: .artworkKey),
                              carriesImage: bytes != nil, image: image, backdrop: image.flatMap(Self.backdrop))
            self = .nowPlaying(try PlayingTrack(from: decoder), cover)
        case let type:
            throw DecodingError.dataCorruptedError(forKey: .type, in: fields, debugDescription: "Unknown packet \(type)")
        }
    }

    static func parse(_ line: Data) -> MediaPacket? {
        try? JSONDecoder().decode(MediaPacket.self, from: line)
    }

    /// A line can hold megabytes of base64 artwork, so it is decoded away from the main thread.
    @concurrent static func parseInBackground(_ line: Data) async -> MediaPacket? {
        parse(line)
    }

    private static func smallImage(from bytes: Data) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: coverPixelSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        return CGImageSourceCreateWithData(bytes as CFData, nil)
            .flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options as CFDictionary) }
    }

    private static let backdropContext = CIContext(options: [.cacheIntermediates: false])

    /// Made once per cover, so the card draws a small still picture instead of blurring live. The
    /// factor is in linear light, where a white cover ends dark enough for white text.
    static func backdrop(of cover: CGImage) -> CGImage? {
        let side: CGFloat = 96
        let small = CIImage(cgImage: cover)
            .transformed(by: CGAffineTransform(scaleX: side / CGFloat(cover.width), y: side / CGFloat(cover.height)))
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let blurred = small.clampedToExtent()
            .applyingGaussianBlur(sigma: 9)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.3])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.13, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0.13, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0.13, w: 0)
            ])
        return backdropContext.createCGImage(blurred, from: bounds)
    }
}
