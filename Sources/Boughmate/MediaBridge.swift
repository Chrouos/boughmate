import Foundation

enum PlaybackCommand {
    case previous, toggle, next
    case seek(Double)

    func send(to input: FileHandle) throws {
        let word = switch self {
        case .previous: "previous"
        case .toggle: "toggle"
        case .next: "next"
        case .seek(let seconds): "seek \(seconds)"
        }
        try input.write(contentsOf: Data("\(word)\n".utf8))
    }
}

/// The helper process that reads Now Playing. macOS answers its own perl but not Boughmate, so perl
/// loads SystemMedia's library and runs it.
struct MediaBridge {
    private static let loader = """
        my ($path) = @ARGV;
        my $media = DynaLoader::dl_load_file($path, 0) or die DynaLoader::dl_error();
        my $run = DynaLoader::dl_find_symbol($media, 'boughmate_media_run') or die DynaLoader::dl_error();
        DynaLoader::dl_install_xsub('main::run', $run)->();
        """

    /// What the helper writes, as it arrives. Ends when the helper does.
    let output: AsyncStream<Data>
    private let helper = Process()
    private let commands: FileHandle
    private let reports: FileHandle

    /// Starts the helper, or returns nil when it cannot run.
    init?() {
        guard let folder = Bundle.main.executableURL?.deletingLastPathComponent() else { return nil }
        let library = folder.appendingPathComponent("libBoughmateMedia.dylib").path
        guard FileManager.default.isReadableFile(atPath: library) else { return nil }

        let toHelper = Pipe(), fromHelper = Pipe()
        commands = toHelper.fileHandleForWriting
        reports = fromHelper.fileHandleForReading
        // Writing to a helper that has just quit must fail, not end the app with SIGPIPE.
        guard fcntl(commands.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else { return nil }

        helper.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        helper.arguments = ["-MDynaLoader", "-e", Self.loader, library]
        helper.standardInput = toHelper
        helper.standardOutput = fromHelper
        helper.standardError = FileHandle.nullDevice
        guard (try? helper.run()) != nil else { return nil }

        let (stream, continuation) = AsyncStream<Data>.makeStream()
        output = stream
        reports.readabilityHandler = { reports in
            let bytes = reports.availableData
            guard !bytes.isEmpty else { return continuation.finish() }
            continuation.yield(bytes)
        }
    }

    func send(_ command: PlaybackCommand) {
        guard helper.isRunning else { return }
        try? command.send(to: commands)
    }

    func close() {
        reports.readabilityHandler = nil
        try? commands.close()
        if helper.isRunning { helper.terminate() }
    }
}

/// Puts lines back together from the pieces a pipe delivers them in.
struct LineBuffer {
    /// An unfinished line longer than this is dropped. The helper's largest cover is 4 MB before base64.
    static let limit = 6 * 1_048_576
    private var unfinished = Data()

    /// The lines that `bytes` completes. Only the new bytes are searched: a cover comes in many
    /// pieces, and searching the whole buffer for each one grows quadratically.
    mutating func append(_ bytes: Data) -> [Data] {
        var pieces = bytes.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        let rest = pieces.removeLast()
        let lines = pieces.map { piece in
            defer { unfinished = Data() }
            return unfinished + piece
        }
        unfinished.append(rest)
        if unfinished.count > Self.limit { unfinished = Data() }
        return lines
    }
}
