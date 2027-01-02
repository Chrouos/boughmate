import Darwin
import Foundation

/// Finds the servers that listen from a project folder by asking the kernel, which answers for this
/// user's own processes without a permission. Runs off the main thread.
enum DevServerScan {
    static func servers(home: String = NSHomeDirectory()) -> [DevServer] {
        // The kernel names folders by their real path.
        let home = URL(fileURLWithPath: home).resolvingSymlinksInPath().path
        let found = allPIDs().compactMap { pid -> ListeningProcess? in
            guard let folder = workingFolder(of: pid), DevServer.isProjectFolder(folder, home: home) else { return nil }
            let ports = listeningPorts(of: pid)
            guard !ports.isEmpty, let process = RunningProcess(pid: pid) else { return nil }
            let arguments = arguments(of: pid)
            return ListeningProcess(process: process, folder: folder,
                                    tool: DevServerTool.name(program: process.name, processArguments: arguments), ports: ports,
                                    marks: AgentMarks(processArguments: arguments), ancestors: ancestors(of: process))
        }
        return DevServer.servers(among: found, process: RunningProcess.init(pid:))
    }

    /// Asks the server to end with SIGTERM, which it may take its time over or ignore. Does nothing once
    /// it has ended, even if another process has its pid by now.
    static func requestStop(_ id: DevServer.ID) {
        guard RunningProcess(pid: id.pid)?.id == id else { return }
        kill(id.pid, SIGTERM)
    }

    private static func allPIDs() -> [pid_t] {
        // Room for processes that start between the two calls.
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return Array(pids.prefix(Int(max(0, count))))
    }

    private static func workingFolder(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    private static func listeningPorts(of pid: pid_t) -> Set<UInt16> {
        let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var files = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride)
        let read = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &files, size)
        return Set(files.prefix(Int(max(0, read)) / stride).compactMap { file in
            guard file.proc_fdtype == PROX_FDTYPE_SOCKET else { return nil }
            var socket = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, file.proc_fd, PROC_PIDFDSOCKETINFO, &socket, size) == size,
                  socket.psi.soi_kind == SOCKINFO_TCP else { return nil }
            let connection = socket.psi.soi_proto.pri_tcp
            guard connection.tcpsi_state == TSI_S_LISTEN else { return nil }
            return UInt16(bigEndian: UInt16(truncatingIfNeeded: connection.tcpsi_ini.insi_lport))
        })
    }

    /// Its arguments and environment as the kernel hands them over, or nothing if it does not.
    private static func arguments(of pid: pid_t) -> [UInt8] {
        var request = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&request, 3, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&request, 3, &bytes, &size, nil, 0) == 0 else { return [] }
        return Array(bytes.prefix(size))
    }

    private static func ancestors(of process: RunningProcess) -> [RunningProcess] {
        var ancestors: [RunningProcess] = []
        var parent = process.parent
        while parent > 1, ancestors.count < 32, let next = RunningProcess(pid: parent) {
            ancestors.append(next)
            parent = next.parent
        }
        return ancestors
    }
}

extension RunningProcess {
    /// Nil once the process has ended, even while its parent has yet to take note.
    init?(pid: pid_t) {
        guard var info = AgentApp.process(pid), info.kp_proc.p_stat != SZOMB else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        id = DevServer.ID(pid: pid, started: Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000))
        parent = info.kp_eproc.e_ppid
        var path = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &path, UInt32(path.count))
        name = length > 0
            ? (String(decoding: path.prefix(Int(length)), as: UTF8.self) as NSString).lastPathComponent
            : withUnsafeBytes(of: &info.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}
