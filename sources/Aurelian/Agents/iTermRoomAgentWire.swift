//
//  iTermRoomAgentWire.swift
//  2041
//
//  Phase 4, agent control (docs/plans/2026-12-15-phase4-agent-control.md):
//  what an agent and 2041 say to each other about rooms, compiled into both
//  the app and the 2041-room tool so the two cannot drift apart.
//
//  One request per connection, on a Unix socket only Chief's user can open:
//  one JSON object on one line, then one reply, then the connection closes.
//
//  Foundation and Darwin only: tested on its own (tests/aurelian_room_agent_native.swift).
//

import Darwin
import Foundation

enum iTermRoomAgentWire {
    static let version = 1

    /// A tab's token, its socket and the tool, in the tab's environment.
    static let tokenVariable = "AURELIAN_ROOM_TOKEN"
    static let socketVariable = "AURELIAN_ROOM_SOCKET"
    static let toolVariable = "AURELIAN_ROOM_TOOL"

    static let maxRequestBytes = 64 * 1024
    /// A context file is at most 1 MiB, and JSON can write each of its bytes
    /// as six (a control character becomes \u0001): room for the worst case.
    static let maxReplyBytes = 7 * 1024 * 1024
    static let maxContextFileBytes = 1024 * 1024
    /// A request must arrive whole within this.
    static let requestTimeout: TimeInterval = 5
    /// Making a room runs git, which can take a while on a large repository.
    static let replyTimeout: TimeInterval = 360

    enum Op: String, CaseIterable {
        case createRoom = "create_room"
        case listRooms = "list_rooms"
        case readRoomContext = "read_room_context"
        case finishRoom = "finish_room"

        /// The arguments each verb takes; any other is refused.
        var allowedArguments: Set<String> {
            switch self {
            case .createRoom: return ["requestId", "title", "template", "folder", "brief"]
            case .listRooms: return []
            case .readRoomContext: return ["id", "file"]
            case .finishRoom: return ["id"]
            }
        }
    }

    enum ErrorCode: String {
        case unauthorized
        case outOfScope = "out_of_scope"
        case invalid
        case rateLimited = "rate_limited"
        case unavailable
        case failed
    }

    struct Failure: Error, Equatable {
        let code: ErrorCode
        let message: String

        init(_ code: ErrorCode, _ message: String) {
            self.code = code
            self.message = message
        }
    }

    // MARK: - Encoding

    static func request(id: String, token: String, op: Op, arguments: [String: Any]) -> Data {
        let object: [String: Any] = ["v": version, "id": id, "token": token, "op": op.rawValue, "args": arguments]
        return line(object)
    }

    static func success(id: String, result: [String: Any]) -> Data {
        return line(["v": version, "id": id, "ok": true, "result": result])
    }

    static func failure(id: String, _ failure: Failure) -> Data {
        return line(["v": version, "id": id, "ok": false,
                     "error": ["code": failure.code.rawValue, "message": failure.message]])
    }

    /// A JSON object on one line: JSONSerialization never writes a raw line
    /// break inside a value.
    static func line(_ object: [String: Any]) -> Data {
        var data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
        data.append(0x0A)
        return data
    }

    // MARK: - The client (the tool, and the tests)

    /// Sends one request and returns the reply's object. Throws when the
    /// socket can't be reached or the reply is not a JSON object.
    static func send(_ request: Data, socketPath: String, timeout: TimeInterval = replyTimeout) throws -> [String: Any] {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw Failure(.failed, "Could not open a socket: \(String(cString: strerror(errno))).")
        }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        try withSocketAddress(socketPath) { address, length in
            guard connect(fd, address, length) == 0 else {
                throw Failure(.unavailable, "Sumi is not listening at \(socketPath): \(String(cString: strerror(errno))). Is “Let agents make rooms” on?")
            }
        }
        setTimeout(fd, timeout)
        guard writeAll(fd, request) else {
            throw Failure(.failed, "Could not send the request.")
        }
        shutdown(fd, SHUT_WR)
        guard let reply = readAll(fd, limit: maxReplyBytes),
              let object = (try? JSONSerialization.jsonObject(with: reply)) as? [String: Any] else {
            throw Failure(.failed, "Sumi sent no readable reply.")
        }
        return object
    }

    // MARK: - Sockets (shared with the server)

    /// Calls `body` with a sockaddr_un for `path`, or throws if it is too long.
    static func withSocketAddress<T>(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) throws -> T) throws -> T {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard !bytes.isEmpty, bytes.count < capacity else {
            throw Failure(.unavailable, "The socket's path is too long for a Unix socket (\(bytes.count) of \(capacity - 1) bytes).")
        }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            for (i, byte) in bytes.enumerated() {
                raw[i] = byte
            }
            raw[bytes.count] = 0
        }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        return try withUnsafePointer(to: &address) { pointer in
            try pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                try body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    /// Sets both directions' timeout. Never zero: a zero timeval means "wait forever".
    static func setTimeout(_ fd: Int32, _ seconds: TimeInterval) {
        let seconds = max(seconds, 0.001)
        var value = timeval(tv_sec: Int(seconds), tv_usec: Int32((seconds - floor(seconds)) * 1_000_000))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &value, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &value, socklen_t(MemoryLayout<timeval>.size))
    }

    static func writeAll(_ fd: Int32, _ data: Data) -> Bool {
        return data.withUnsafeBytes { raw -> Bool in
            guard var pointer = raw.baseAddress else { return true }
            var left = raw.count
            while left > 0 {
                let written = write(fd, pointer, left)
                if written < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                left -= written
                pointer = pointer.advanced(by: written)
            }
            return true
        }
    }

    /// Reads until the peer closes or a line ends (when `untilNewline`). Nil
    /// when more than `limit` bytes come, a read times out, or `deadline`
    /// passes: a peer sending a byte at a time can't hold the connection open
    /// for longer than the deadline.
    static func readAll(_ fd: Int32, limit: Int, untilNewline: Bool = false, deadline: Date? = nil) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16 * 1024)
        while true {
            if let deadline {
                let left = deadline.timeIntervalSinceNow
                guard left > 0 else { return nil }
                setTimeout(fd, left)
            }
            let count = read(fd, &buffer, buffer.count)
            if count < 0 {
                if errno == EINTR { continue }
                return nil
            }
            if count == 0 {
                return data.count > limit ? nil : data
            }
            data.append(buffer, count: count)
            if untilNewline, let newline = data.firstIndex(of: 0x0A) {
                return newline > limit ? nil : Data(data.prefix(upTo: newline))
            }
            if data.count > limit {
                return nil
            }
        }
    }
}
