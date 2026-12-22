import Darwin
import Foundation

/// The Unix sockets Boughmate's own processes talk over. Each end checks who is on the other.
enum LocalSocket {
    /// Beside the app's other files, one per Boughmate build, so a verification copy never answers
    /// for the installed one.
    static func path(_ name: String) -> String {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Boughmate", isDirectory: true)
        return folder?.appendingPathComponent(name).path ?? ""
    }

    /// A non-blocking listener in a folder only this user can open.
    static func listen(at path: String) -> Int32? {
        guard var address = address(path) else { return nil }
        let folder = URL(fileURLWithPath: path).deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
        } catch { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        // A socket left by an earlier run would refuse the bind.
        unlink(path)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, Darwin.listen(fd, 8) == 0 else {
            close(fd)
            return nil
        }
        makeNonBlocking(fd)
        return fd
    }

    /// Tells one socket file from another made later at the same path.
    static func fileID(at path: String) -> ino_t? {
        var attributes = stat()
        return stat(path, &attributes) == 0 ? attributes.st_ino : nil
    }

    static func connect(to path: String) -> Int32? {
        guard var address = address(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        ignoreBrokenPipe(fd)
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else {
            close(fd)
            return nil
        }
        return fd
    }

    /// The next waiting connection, ready for a read source; nil when none is left. Anyone but
    /// `user` is turned away.
    static func accept(from listener: Int32, user: uid_t) -> Int32? {
        while true {
            let fd = Darwin.accept(listener, nil, nil)
            guard fd >= 0 else { return nil }
            guard isPeer(fd, user: user) else {
                close(fd)
                continue
            }
            ignoreBrokenPipe(fd)
            makeNonBlocking(fd)
            return fd
        }
    }

    static func isPeer(_ fd: Int32, user: uid_t) -> Bool {
        var uid: uid_t = 0
        var gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 && uid == user
    }

    private static func address(_ path: String) -> sockaddr_un? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard !bytes.isEmpty, bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes + [0]) }
        return address
    }

    private static func ignoreBrokenPipe(_ fd: Int32) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    }

    private static func makeNonBlocking(_ fd: Int32) {
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
    }
}
