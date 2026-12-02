import AppKit
import Darwin

struct ChromeSingleton {
    let executable: URL
    let dataDirectory: URL

    // Chromium's internal ProcessSingleton protocol is also used by its command-line launcher.
    // A nil result means no request was accepted and the caller may use that launcher.
    func open(_ arguments: [String]) throws -> NSRunningApplication? {
        let files = FileManager.default
        guard let path = try? files.destinationOfSymbolicLink(atPath: dataDirectory.appendingPathComponent("SingletonSocket").path),
              path.hasPrefix("/") else { return nil }

        let localCookie = dataDirectory.appendingPathComponent("SingletonCookie").path
        let remoteCookie = URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("SingletonCookie").path
        guard let cookie = try? files.destinationOfSymbolicLink(atPath: localCookie),
              !cookie.isEmpty, (try? files.destinationOfSymbolicLink(atPath: remoteCookie)) == cookie else { return nil }

        // Chromium reads at most 32 KiB. Leave space and use the normal launcher for longer URLs.
        let message = (["START", dataDirectory.path, executable.path] + arguments).joined(separator: "\0")
        let bytes = Array(message.utf8)
        guard bytes.count < 32 * 1024 else { return nil }

        let socket = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard socket >= 0 else { return nil }
        defer { close(socket) }

        var enabled: Int32 = 1
        var bufferSize: Int32 = 64 * 1024
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        guard fcntl(socket, F_SETFD, FD_CLOEXEC) == 0,
              setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled))) == 0,
              setsockopt(socket, SOL_SOCKET, SO_SNDBUF, &bufferSize, socklen_t(MemoryLayout.size(ofValue: bufferSize))) == 0,
              setsockopt(socket, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout))) == 0,
              fcntl(socket, F_SETFL, O_NONBLOCK) == 0,
              Self.connect(socket, to: path),
              (try? files.destinationOfSymbolicLink(atPath: remoteCookie)) == cookie,
              let running = runningChrome(on: socket),
              fcntl(socket, F_SETFL, 0) == 0 else { return nil }

        let sent = bytes.withUnsafeBytes { send(socket, $0.baseAddress, $0.count, MSG_DONTWAIT) }
        guard sent > 0 else { return nil }
        // After bytes have been sent, an absent reply does not establish that delivery failed.
        guard sent == bytes.count, shutdown(socket, SHUT_WR) == 0 else { throw ChromeError.deliveryUnconfirmed }

        var reply = [UInt8](repeating: 0, count: 9)
        let count = reply.withUnsafeMutableBytes { recv(socket, $0.baseAddress, $0.count, MSG_WAITALL) }
        guard count > 0 else { throw ChromeError.deliveryUnconfirmed }
        switch String(decoding: reply.prefix(count), as: UTF8.self) {
        case "ACK": return running
        case "SHUTDOWN": return nil
        default: throw ChromeError.deliveryUnconfirmed
        }
    }

    private static func connect(_ socket: Int32, to path: String) -> Bool {
        var address = sockaddr_un()
        let bytes = path.utf8CString
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { return false }
        address.sun_family = sa_family_t(AF_UNIX)
        let length = MemoryLayout.size(ofValue: address)
        address.sun_len = UInt8(length)
        withUnsafeMutableBytes(of: &address.sun_path) { destination in
            bytes.withUnsafeBytes { destination.copyBytes(from: $0) }
        }
        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(socket, $0, socklen_t(length)) == 0
            }
        }
    }

    private func runningChrome(on socket: Int32) -> NSRunningApplication? {
        var user: uid_t = 0
        var group: gid_t = 0
        var pid: pid_t = 0
        var size = socklen_t(MemoryLayout.size(ofValue: pid))
        guard getpeereid(socket, &user, &group) == 0, user == geteuid(),
              getsockopt(socket, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0,
              let running = NSRunningApplication(processIdentifier: pid),
              running.bundleIdentifier == Chrome.bundleIdentifier,
              running.executableURL?.resolvingSymlinksInPath().path == executable.resolvingSymlinksInPath().path else {
            return nil
        }
        return running
    }
}
