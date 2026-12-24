import Darwin

/// Who listens on a port of this Mac. The port of a model server is chosen free and then given to llama-server;
/// in between, another program can take it and answer in the server's place. The key and the question go only
/// to the process we started.
enum Listener {
    /// Whether the process listens for TCP connections on the port. False when the process cannot be read.
    static func isListening(_ process: pid_t, on port: Int) -> Bool {
        let size = proc_pidinfo(process, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0, let port = UInt16(exactly: port) else { return false }
        var files = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / MemoryLayout<proc_fdinfo>.stride)
        let filled = Int(proc_pidinfo(process, PROC_PIDLISTFDS, 0, &files, size)) / MemoryLayout<proc_fdinfo>.stride
        return files.prefix(max(filled, 0)).contains { $0.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) && isListening(process, $0.proc_fd, on: port) }
    }

    private static func isListening(_ process: pid_t, _ file: Int32, on port: UInt16) -> Bool {
        var socket = socket_fdinfo()
        let size = Int32(MemoryLayout<socket_fdinfo>.size)
        guard proc_pidfdinfo(process, file, PROC_PIDFDSOCKETINFO, &socket, size) == size, socket.psi.soi_kind == SOCKINFO_TCP else { return false }
        let tcp = socket.psi.soi_proto.pri_tcp
        // The port is kept as it goes on the wire.
        return tcp.tcpsi_state == TSI_S_LISTEN && UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport) == port.bigEndian
    }
}
