//
//  iTermRoomAgentSocket.swift
//  2041
//
//  Phase 4, agent control: the socket. A Unix socket in a folder only Chief's
//  user can enter (0700), itself 0600, as iTermAPIServer makes its own. Each
//  connection's peer is checked (getpeereid) before a byte is read; a peer of
//  another user is closed unread. One request per connection: a line of at
//  most 64 KiB within 5 seconds, one reply, close. At most `maxConnections`
//  are served at once; another is told so and closed, so a flood of
//  connections can't take the app's threads.
//
//  Darwin only: tested on its own (tests/aurelian_room_agent_native.swift).
//

import Darwin
import Foundation

final class iTermRoomAgentSocketServer {
    let path: String
    /// Request line in, reply out. Called on a connection's own queue.
    private let handler: (Data) -> Data
    private var listener: Int32 = -1
    private var source: DispatchSourceRead?
    private let accepting = DispatchQueue(label: "com.aurelian.rooms.agent.accept")
    /// Peers are checked against this; the app's own user.
    var allowedUser: uid_t = getuid()
    /// A request must arrive whole within this (the tests shorten it).
    var requestTimeout = iTermRoomAgentWire.requestTimeout
    static let maxConnections = 8
    private let slots = DispatchSemaphore(value: iTermRoomAgentSocketServer.maxConnections)

    init(path: String, handler: @escaping (Data) -> Data) {
        self.path = path
        self.handler = handler
    }

    deinit {
        stop()
    }

    var isListening: Bool {
        return listener >= 0
    }

    /// Makes the folder (0700, Chief's), replaces a stale socket, binds,
    /// sets 0600 and listens. Throws with a sentence when it can't.
    func start() throws {
        guard !isListening else { return }
        let folder = (path as NSString).deletingLastPathComponent
        do {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
        } catch {
            throw iTermRoomAgentWire.Failure(.failed, "Could not make \(folder): \(error.localizedDescription)")
        }
        // The folder must be Chief's and closed to others, even if it was
        // there before: a socket is only as private as its folder.
        var info = stat()
        guard lstat(folder, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR, info.st_uid == getuid() else {
            throw iTermRoomAgentWire.Failure(.failed, "\(folder) is not a folder of this user's.")
        }
        chmod(folder, 0o700)
        // A socket left by an earlier run is replaced; one still answering
        // (another 2041) is not taken over; anything else is not touched.
        if lstat(path, &info) == 0 {
            guard (info.st_mode & S_IFMT) == S_IFSOCK else {
                throw iTermRoomAgentWire.Failure(.failed, "\(path) exists and is not a socket.")
            }
            guard !Self.isAnswering(path) else {
                throw iTermRoomAgentWire.Failure(.failed, "Another Sumi is already answering at \(path).")
            }
            unlink(path)
        }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw iTermRoomAgentWire.Failure(.failed, "Could not open a socket: \(String(cString: strerror(errno))).")
        }
        do {
            try iTermRoomAgentWire.withSocketAddress(path) { address, length in
                guard bind(fd, address, length) == 0 else {
                    throw iTermRoomAgentWire.Failure(.failed, "Could not bind \(path): \(String(cString: strerror(errno))).")
                }
            }
        } catch {
            close(fd)
            throw error
        }
        chmod(path, 0o600)
        guard listen(fd, 16) == 0 else {
            close(fd)
            unlink(path)
            throw iTermRoomAgentWire.Failure(.failed, "Could not listen on \(path): \(String(cString: strerror(errno))).")
        }
        listener = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: accepting)
        source.setEventHandler { [weak self] in
            self?.acceptOne()
        }
        source.setCancelHandler {
            close(fd)
        }
        self.source = source
        source.resume()
    }

    /// Whether something accepts connections at `path` now.
    private static func isAnswering(_ path: String) -> Bool {
        let probe = socket(AF_UNIX, SOCK_STREAM, 0)
        guard probe >= 0 else { return false }
        defer { close(probe) }
        let answered = try? iTermRoomAgentWire.withSocketAddress(path) { address, length in
            connect(probe, address, length) == 0
        }
        return answered == true
    }

    func stop() {
        guard isListening else { return }
        source?.cancel()
        source = nil
        listener = -1
        unlink(path)
    }

    private func acceptOne() {
        let connection = accept(listener, nil, nil)
        guard connection >= 0 else { return }
        // A peer that has already closed leaves a socket that refuses options;
        // writing to it then would raise SIGPIPE in the whole app. Nothing to
        // answer: close it.
        var on: Int32 = 1
        guard setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            close(connection)
            return
        }
        var uid: uid_t = 0
        var gid: gid_t = 0
        guard getpeereid(connection, &uid, &gid) == 0, uid == allowedUser else {
            close(connection)
            return
        }
        guard slots.wait(timeout: .now()) == .success else {
            iTermRoomAgentWire.setTimeout(connection, 1)
            _ = iTermRoomAgentWire.writeAll(connection, iTermRoomAgentWire.failure(id: "", .init(.rateLimited, "Sumi is busy with other requests. Try again in a moment.")))
            close(connection)
            return
        }
        let handler = self.handler
        let slots = self.slots
        let requestTimeout = self.requestTimeout
        DispatchQueue.global(qos: .userInitiated).async {
            defer {
                close(connection)
                slots.signal()
            }
            let deadline = Date(timeIntervalSinceNow: requestTimeout)
            let reply: Data
            if let line = iTermRoomAgentWire.readAll(connection, limit: iTermRoomAgentWire.maxRequestBytes,
                                                     untilNewline: true, deadline: deadline) {
                reply = handler(line)
            } else {
                reply = iTermRoomAgentWire.failure(id: "", .init(.invalid, "The request was too long, unfinished or too slow."))
            }
            // A room can take minutes to make; the reply may wait for it.
            iTermRoomAgentWire.setTimeout(connection, iTermRoomAgentWire.replyTimeout)
            _ = iTermRoomAgentWire.writeAll(connection, reply)
        }
    }
}
