// Run from the repo root (the first command builds the 2041-room tool the
// last part runs):
// xcrun swiftc -swift-version 5 -O -o /tmp/aurelian-room-tool \
//   sources/Aurelian/Agents/RoomTool/main.swift \
//   sources/Aurelian/Agents/RoomTool/RoomToolCore.swift \
//   sources/Aurelian/Agents/RoomTool/RoomToolMCP.swift \
//   sources/Aurelian/Agents/iTermRoomAgentWire.swift && \
// xcrun swiftc -swift-version 5 -parse-as-library \
//   tests/aurelian_rooms_native_stubs.swift \
//   sources/Browser/Create/iTermCreateBriefStore.swift \
//   sources/Aurelian/Rooms/iTermRoomTemplates.swift \
//   sources/Aurelian/Rooms/iTermRoomsStore.swift \
//   sources/Aurelian/Rooms/iTermRoomFactory.swift \
//   sources/Aurelian/Agents/iTermRoomAgentWire.swift \
//   sources/Aurelian/Agents/iTermRoomAgentService.swift \
//   sources/Aurelian/Agents/iTermRoomAgentSocket.swift \
//   sources/Aurelian/Agents/iTermRoomAgentRoomsBackend.swift \
//   sources/Aurelian/Agents/RoomTool/RoomToolCore.swift \
//   sources/Aurelian/Agents/RoomTool/RoomToolMCP.swift \
//   tests/aurelian_room_agent_native.swift -o /tmp/aurelian-room-agent-test && \
// /tmp/aurelian-room-agent-test /tmp/aurelian-room-tool
//
// Agent control (plan 2026-12-15, Phase 4, step 1): what an agent may ask of
// 2041 about rooms, and what it can't. The rules on their own (a stand-in for
// the rooms), then real rooms in real git repositories, then the socket, then
// the 2041-room tool against a live socket. Everything is written in two
// temporary folders, removed at the end.
import Darwin
import Foundation

typealias Wire = iTermRoomAgentWire

/// The rooms, without git: what the service asked for, and what it got.
final class FakeBackend: iTermRoomAgentBackend {
    let roomsRoot: URL
    var stored: [iTermRoom] = []
    var finished: [String] = []
    var failure: Error?
    var calls = 0

    init(roomsRoot: URL) {
        self.roomsRoot = roomsRoot
    }

    func templateNames() -> [String] {
        return ["Cold review", "Audit", "Research", "Blank"]
    }

    func rooms() -> [iTermRoom] {
        return stored
    }

    func makeRoom(folder: String, projectTitle: String, title: String, template: String,
                  brief: String?, madeBy: String) throws -> iTermRoom {
        calls += 1
        if let failure {
            throw failure
        }
        let path = roomsRoot.appendingPathComponent(UUID().uuidString).path
        try FileManager.default.createDirectory(atPath: path + "/.context", withIntermediateDirectories: true)
        if let brief {
            try Data(brief.utf8).write(to: URL(fileURLWithPath: path + "/.context/brief.md"))
        }
        var room = AgentTest.room(title: title, template: template, path: path, source: folder, project: projectTitle)
        room.madeBy = madeBy
        stored.insert(room, at: 0)
        return room
    }

    func finish(roomID: String) {
        finished.append(roomID)
        if let index = stored.firstIndex(where: { $0.id == roomID }) {
            stored[index].finishedAt = Date()
        }
    }
}

final class Locked<T> {
    private var stored: T
    private let lock = NSLock()

    init(_ value: T) {
        stored = value
    }

    var value: T {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func update(_ change: (inout T) -> Void) {
        lock.lock()
        change(&stored)
        lock.unlock()
    }
}

@main
struct AgentTest {
    static var passes = 0
    static var failures = 0

    /// A condition that throws counts as a failure, with the error.
    static func check(_ condition: @autoclosure () throws -> Bool, _ label: String, line: Int = #line) {
        do {
            if try condition() {
                passes += 1
                return
            }
            print("FAIL \(label) (line \(line))")
        } catch {
            print("FAIL \(label) (line \(line)): \(error)")
        }
        failures += 1
    }

    static func main() throws {
        let fm = FileManager.default
        let temp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("aurelian-agent-\(UUID().uuidString)", isDirectory: true)
            .resolvingSymlinksInPath()
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        // A socket's path holds at most 103 bytes; the temporary folder's is long.
        let short = URL(fileURLWithPath: "/private/tmp/ara-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try fm.createDirectory(at: short, withIntermediateDirectories: true)

        wire()
        parsing()
        try tokens(temp)
        try scope(temp)
        try create(temp)
        try limits(temp)
        try reading(temp)
        try realRooms(temp)
        try sockets(short)
        try commandLine(short, tool: CommandLine.arguments.dropFirst().first)
        try mcp(short, tool: CommandLine.arguments.dropFirst().first)

        // exit() skips defer: the folders are removed here, before it.
        try? fm.removeItem(at: temp)
        try? fm.removeItem(at: short)
        print("\(passes) passed, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: - Helpers

    static func room(id: String = UUID().uuidString, title: String, template: String = "Blank", path: String,
                     source: String, project: String, madeBy: String? = nil) -> iTermRoom {
        var room = iTermRoom(id: id, title: title, template: template, resultFile: nil, kind: .clone,
                             path: path, workPath: path, sourcePath: source, repositoryPath: nil, branch: nil,
                             base: nil, projectTitle: project, createdAt: Date())
        room.madeBy = madeBy
        return room
    }

    static func service(_ temp: URL) -> (iTermRoomAgentService, FakeBackend) {
        let backend = FakeBackend(roomsRoot: temp.appendingPathComponent("rooms-\(UUID().uuidString)"))
        return (iTermRoomAgentService(backend: backend), backend)
    }

    static func project(_ temp: URL, _ name: String) throws -> String {
        let url = temp.appendingPathComponent("projects/\(name)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }

    static func call(_ service: iTermRoomAgentService, _ token: String, _ op: Wire.Op,
                     _ arguments: [String: Any] = [:], id: String = "t1") -> [String: Any] {
        return object(service.handle(Wire.request(id: id, token: token, op: op, arguments: arguments)))
    }

    static func make(_ service: iTermRoomAgentService, _ token: String, _ title: String = "Look",
                     _ extra: [String: Any] = [:]) -> [String: Any] {
        var arguments: [String: Any] = ["requestId": UUID().uuidString, "title": title]
        arguments.merge(extra) { $1 }
        return call(service, token, .createRoom, arguments)
    }

    static func object(_ data: Data) -> [String: Any] {
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
    }

    static func ok(_ reply: [String: Any]) -> Bool {
        return reply["ok"] as? Bool == true
    }

    static func code(_ reply: [String: Any]) -> String? {
        return (reply["error"] as? [String: Any])?["code"] as? String
    }

    static func result(_ reply: [String: Any]) -> [String: Any] {
        return reply["result"] as? [String: Any] ?? [:]
    }

    static func listed(_ service: iTermRoomAgentService, _ token: String) -> [[String: Any]] {
        return result(call(service, token, .listRooms))["rooms"] as? [[String: Any]] ?? []
    }

    static func mode(_ path: String) -> mode_t {
        var info = stat()
        guard lstat(path, &info) == 0 else { return 0 }
        return info.st_mode & 0o777
    }

    static func isSocket(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFSOCK
    }

    static func connectRaw(_ path: String) throws -> Int32 {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        try Wire.withSocketAddress(path) { address, length in
            guard Darwin.connect(fd, address, length) == 0 else {
                close(fd)
                throw Wire.Failure(.unavailable, "connect: \(String(cString: strerror(errno)))")
            }
        }
        return fd
    }

    // MARK: - The wire

    static func wire() {
        let request = Wire.request(id: "a", token: "t", op: .createRoom, arguments: ["title": "two\nlines", "brief": "x\r\ny"])
        check(request.last == 0x0A && request.filter { $0 == 0x0A }.count == 1, "a request is one line, whatever its text holds")
        check(Wire.Op.allCases.map(\.rawValue) == ["create_room", "list_rooms", "read_room_context", "finish_room"],
              "four verbs: nothing archives or deletes")
        var threw = false
        do {
            try Wire.withSocketAddress("/" + String(repeating: "p", count: 200)) { _, _ in }
        } catch {
            threw = true
        }
        check(threw, "a socket path too long for sun_path is refused, not cut short")
    }

    // MARK: - The request's shape

    static func parsing() {
        func refused(_ data: Data) -> Bool {
            if case .failure(let failure) = iTermRoomAgentService.parse(data) {
                return failure.code == .invalid
            }
            return false
        }
        func json(_ object: [String: Any]) -> Data {
            return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
        }
        let good: [String: Any] = ["v": 1, "id": "a", "token": "t", "op": "list_rooms", "args": [String: Any]()]
        check(!refused(json(good)), "a good request parses")
        check(refused(Data("hello".utf8)), "refused: not JSON")
        check(refused(Data("[1]".utf8)), "refused: not an object")
        var changed = good
        changed["extra"] = 1
        check(refused(json(changed)), "refused: an extra key")
        changed = good
        changed["args"] = nil
        check(refused(json(changed)), "refused: a missing key")
        for (key, value) in [("v", true as Any), ("v", 2), ("v", "1"), ("v", 1.5),
                             ("id", "a\nb"), ("id", String(repeating: "i", count: 65)), ("id", ""), ("id", 7),
                             ("token", ""), ("token", String(repeating: "t", count: 129)),
                             ("op", "archive_room"), ("op", "delete_room"), ("op", "run_shell"),
                             ("args", [1]), ("args", "x")] {
            changed = good
            changed[key] = value
            check(refused(json(changed)), "refused: \(key) = \(value)")
        }
        changed = good
        changed["op"] = "create_room"
        changed["args"] = ["title": "x", "requestId": UUID().uuidString, "command": "rm -rf ~"]
        check(refused(json(changed)), "refused: an argument the verb doesn't take")
        changed = good
        changed["args"] = ["id": "x"]
        check(refused(json(changed)), "refused: list takes none")
        changed = good
        changed["op"] = "create_room"
        changed["args"] = ["title": String(repeating: "x", count: 70_000)]
        check(refused(json(changed)), "refused: over 64 KiB")

        // The shape is checked before the token: a malformed request learns nothing about tokens.
        let (service, _) = Self.service(URL(fileURLWithPath: NSTemporaryDirectory()))
        let malformed = object(service.handle(json(["v": 1, "id": "a", "token": "nope", "op": "list_rooms", "args": ["x": 1]])))
        check(code(malformed) == "invalid", "a malformed request is invalid, not unauthorized")
    }

    // MARK: - Tokens

    static func tokens(_ temp: URL) throws {
        let alpha = try project(temp, "Tokens")
        let (service, _) = Self.service(temp)
        var lines: [String] = []
        service.log = { lines.append($0) }
        let a = service.issue(projectPath: alpha, projectTitle: "Tokens", label: "Agent in Tokens")
        let b = service.issue(projectPath: alpha, projectTitle: "Tokens", label: "Agent in Tokens")
        let urlSafe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        check(a != b && a.count == 43 && a.unicodeScalars.allSatisfy { urlSafe.contains($0) },
              "a token is 32 random bytes, base64url")
        check(service.liveTokens == 2, "two live tokens")
        check(code(call(service, "not-a-token", .listRooms)) == "unauthorized", "an unknown token is refused")
        let served = call(service, a, .listRooms, id: "req-7")
        check(ok(served) && served["id"] as? String == "req-7", "a live token is served; the reply carries the request's id")
        service.revoke(token: a)
        check(code(call(service, a, .listRooms)) == "unauthorized", "a revoked token is refused")
        check(ok(call(service, b, .listRooms)), "another token is untouched")
        service.bind(token: b, sessionGUID: "S1")
        let c = service.issue(projectPath: alpha, projectTitle: "Tokens", label: "Agent in Tokens")
        service.bind(token: c, sessionGUID: "S2")
        service.revoke(sessionGUID: "S1")
        check(code(call(service, b, .listRooms)) == "unauthorized" && ok(call(service, c, .listRooms)),
              "closing a tab revokes its token only")
        service.revokeAll()
        check(service.liveTokens == 0 && code(call(service, c, .listRooms)) == "unauthorized",
              "turning the switch off revokes every token")
        check(!lines.isEmpty && !lines.contains { $0.contains(a) || $0.contains(b) || $0.contains(c) },
              "the log never names a token")
    }

    // MARK: - Scope

    static func scope(_ temp: URL) throws {
        let fm = FileManager.default
        let alpha = try project(temp, "Alpha")
        let other = try project(temp, "Alpha-other")
        let beta = try project(temp, "Beta")
        try fm.createDirectory(atPath: alpha + "/sub", withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: alpha + "/to-beta", withDestinationPath: beta)
        let (service, backend) = Self.service(temp)
        let a = service.issue(projectPath: alpha, projectTitle: "Alpha", label: "Agent in Alpha")
        let b = service.issue(projectPath: beta, projectTitle: "Beta", label: "Agent in Beta")

        let made = make(service, a, "Look", ["brief": "Hello"])
        let room = result(made)
        check(ok(made) && room["madeBy"] as? String == "Agent in Alpha", "a room is made, and says who made it")
        check(backend.stored.first?.sourcePath == alpha && backend.stored.first?.projectTitle == "Alpha",
              "in the tab's project, by default")
        check(ok(make(service, a, "Sub", ["folder": alpha + "/sub"])), "or a folder inside it")
        check(code(make(service, a, "x", ["folder": beta])) == "out_of_scope", "not another project")
        check(code(make(service, a, "x", ["folder": other])) == "out_of_scope", "not a sibling sharing its name's start")
        check(code(make(service, a, "x", ["folder": alpha + "/../Beta"])) == "out_of_scope", "not by ..")
        check(code(make(service, a, "x", ["folder": alpha + "/to-beta"])) == "out_of_scope", "not through a link out")
        check(code(make(service, a, "x", ["folder": "/"])) == "out_of_scope", "never the disk")
        check(code(make(service, a, "x", ["folder": "sub"])) == "invalid", "a folder is an absolute path")
        check(code(make(service, a, "x", ["folder": alpha + "/missing"])) == "invalid", "that exists")
        check(backend.calls == 2, "nothing refused reached the rooms")

        check(listed(service, a).count == 2 && listed(service, b).isEmpty, "each tab lists its own project's rooms")
        let id = room["id"] as? String ?? ""
        check(code(call(service, b, .readRoomContext, ["id": id, "file": "brief.md"])) == "out_of_scope",
              "another project's room can't be read")
        check(code(call(service, b, .finishRoom, ["id": id])) == "out_of_scope" && backend.finished.isEmpty,
              "or finished")
        check(code(call(service, a, .finishRoom, ["id": "nope"])) == "out_of_scope", "an unknown room is not in scope")
        check(code(call(service, a, .finishRoom, ["id": 5])) == "out_of_scope", "nor is an id that isn't text")

        // A project named through a link is the folder it names.
        try fm.createSymbolicLink(atPath: temp.path + "/projects/alpha-link", withDestinationPath: alpha)
        let viaLink = service.issue(projectPath: temp.path + "/projects/alpha-link", projectTitle: "Alpha", label: "Agent")
        check(listed(service, viaLink).count == 2, "a project reached through a link is the same project")
    }

    // MARK: - Making a room

    static func create(_ temp: URL) throws {
        let gamma = try project(temp, "Gamma")
        let (service, backend) = Self.service(temp)
        let t = service.issue(projectPath: gamma, projectTitle: "Gamma", label: "Agent in Gamma")
        func make(_ arguments: [String: Any]) -> [String: Any] {
            return call(service, t, .createRoom, arguments)
        }
        let u = { UUID().uuidString }
        check(code(make(["title": "x"])) == "invalid", "a request id is required")
        check(code(make(["requestId": "1", "title": "x"])) == "invalid", "and is a UUID")
        check(code(make(["requestId": u()])) == "invalid", "a title is required")
        check(code(make(["requestId": u(), "title": "   "])) == "invalid", "and not blank")
        check(code(make(["requestId": u(), "title": "a\nb"])) == "invalid", "of one line")
        check(code(make(["requestId": u(), "title": "a\u{7}b"])) == "invalid", "without control characters")
        check(code(make(["requestId": u(), "title": String(repeating: "t", count: 121)])) == "invalid", "of at most 120")
        check(code(make(["requestId": u(), "title": 5])) == "invalid", "in text")
        check(code(make(["requestId": u(), "title": "x", "template": "Rogue"])) == "invalid", "a known template")
        check(code(make(["requestId": u(), "title": "x", "template": 3])) == "invalid", "named in text")
        check(code(make(["requestId": u(), "title": "x", "brief": String(repeating: "b", count: 32_001)])) == "invalid",
              "a brief of at most 32,000 characters")
        check(code(make(["requestId": u(), "title": "x", "brief": ["no"]])) == "invalid", "a brief is text")
        check(backend.calls == 0, "nothing refused reached the rooms")

        let made = result(make(["requestId": u(), "title": "  Spaced  ", "brief": "Do it."]))
        check(made["title"] as? String == "Spaced" && made["template"] as? String == "Blank", "trimmed; Blank by default")
        check(Set(made.keys).isSuperset(of: ["id", "title", "template", "kind", "path", "workPath", "contextPath",
                                             "finished", "hasFinding", "madeBy"]), "described whole")
        check(made["finished"] as? Bool == false, "not finished")
        check(ok(make(["requestId": u(), "title": "Audit", "template": "Audit"])), "a template by name")

        // The same request, twice, is one room.
        let request = u()
        let first = result(make(["requestId": request, "title": "Once"]))
        let again = result(make(["requestId": request, "title": "Once"]))
        check(first["id"] != nil && first["id"] as? String == again["id"] as? String && backend.calls == 3,
              "the same request id gives the same room, made once")
        let other = service.issue(projectPath: gamma, projectTitle: "Gamma", label: "Agent in Gamma")
        let theirs = result(call(service, other, .createRoom, ["requestId": request, "title": "Once"]))
        check(theirs["id"] != nil && theirs["id"] as? String != first["id"] as? String,
              "another tab's request with that id is its own")
        backend.stored.removeAll { $0.id == first["id"] as? String }
        let calls = backend.calls
        check(code(make(["requestId": request, "title": "Once"])) == "invalid" && backend.calls == calls,
              "retried after its room was archived: says so, makes nothing")
        var clock = Date()
        service.now = { clock }
        let later = u()
        let before = result(make(["requestId": later, "title": "Later"]))
        clock = clock.addingTimeInterval(25 * 60 * 60)
        let after = result(make(["requestId": later, "title": "Later"]))
        check(before["id"] as? String != after["id"] as? String, "a day later, the same id is a new request")

        backend.failure = iTermRoomFailure.unavailable("“Gamma” has no commits yet.")
        let unavailable = make(["requestId": u(), "title": "x"])
        check(code(unavailable) == "unavailable"
              && ((unavailable["error"] as? [String: Any])?["message"] as? String)?.contains("no commits") == true,
              "a folder that can't be a room: unavailable, with the reason")
        backend.failure = iTermRoomFailure.gitFailed("fatal: boom")
        check(code(make(["requestId": u(), "title": "x"])) == "failed", "git failing: failed")
        backend.failure = nil
    }

    // MARK: - Limits

    static func limits(_ temp: URL) throws {
        let delta = try project(temp, "Delta")
        let elsewhere = try project(temp, "Elsewhere")
        let (service, backend) = Self.service(temp)
        let t = service.issue(projectPath: delta, projectTitle: "Delta", label: "Agent in Delta")
        for index in 0..<iTermRoomAgentService.roomsPerTab {
            _ = make(service, t, "Room \(index)")
        }
        check(backend.calls == 10 && backend.stored.count == 10, "a tab makes ten rooms")
        check(code(make(service, t, "Eleventh")) == "rate_limited" && backend.calls == 10, "and no eleventh")
        backend.stored.removeAll()
        check(code(make(service, t, "After archiving")) == "rate_limited", "ten over the tab's life, archived or not")

        let u = service.issue(projectPath: delta, projectTitle: "Delta", label: "Agent in Delta")
        backend.failure = iTermRoomFailure.gitFailed("x")
        for _ in 0..<12 {
            _ = make(service, u)
        }
        backend.failure = nil
        check(ok(make(service, u, "Still")), "attempts that failed don't count")

        backend.stored = (0..<29).map { room(title: "Agent's \($0)", path: "/rooms/a\($0)", source: delta, project: "Delta", madeBy: "Agent") }
            + (0..<40).map { room(title: "Chief's \($0)", path: "/rooms/c\($0)", source: delta, project: "Delta") }
            + (0..<5).map { room(title: "Elsewhere \($0)", path: "/rooms/e\($0)", source: elsewhere, project: "Elsewhere", madeBy: "Agent") }
        let fresh = service.issue(projectPath: delta, projectTitle: "Delta", label: "Agent in Delta")
        check(ok(make(service, fresh, "Thirtieth")), "the thirtieth is made: Chief's rooms and other projects' don't count")
        check(code(make(service, fresh, "Thirty-first")) == "rate_limited", "a project holds at most 30 open rooms made by agents")
        if let index = backend.stored.firstIndex(where: { $0.madeBy != nil && $0.sourcePath == delta }) {
            backend.stored.remove(at: index)
        }
        check(ok(make(service, fresh, "After one is archived")), "archiving one makes room for another")
    }

    // MARK: - Reading a room's .context

    static func reading(_ temp: URL) throws {
        let fm = FileManager.default
        let epsilon = try project(temp, "Epsilon")
        let (service, _) = Self.service(temp)
        let t = service.issue(projectPath: epsilon, projectTitle: "Epsilon", label: "Agent in Epsilon")
        let room = result(make(service, t, "Read me", ["brief": "Hello"]))
        let id = room["id"] as? String ?? ""
        let context = room["contextPath"] as? String ?? ""
        func read(_ file: Any) -> [String: Any] {
            return call(service, t, .readRoomContext, ["id": id, "file": file])
        }
        check(result(read("brief.md"))["text"] as? String == "Hello", "a file in .context is read")
        try fm.createDirectory(atPath: context + "/notes", withIntermediateDirectories: true)
        try Data("deep".utf8).write(to: URL(fileURLWithPath: context + "/notes/a.md"))
        check(result(read("notes/a.md"))["text"] as? String == "deep", "and one in a folder inside it")
        for bad in ["../secret.txt", "/etc/passwd", "notes/../brief.md", "./brief.md", "", "a\0b",
                    String(repeating: "f", count: 256)] {
            check(code(read(bad)) == "invalid", "refused: \(bad.debugDescription.prefix(40))")
        }
        check(code(read(5)) == "invalid", "a file is named in text")
        try Data("secret".utf8).write(to: temp.appendingPathComponent("secret.txt"))
        try fm.createSymbolicLink(atPath: context + "/leak", withDestinationPath: temp.path + "/secret.txt")
        try fm.createSymbolicLink(atPath: context + "/out", withDestinationPath: temp.path)
        check(code(read("leak")) == "out_of_scope", "a link out of .context is not followed")
        check(code(read("out/secret.txt")) == "out_of_scope", "nor a folder link")
        check(code(read("notes")) == "invalid", "a folder is not a file")
        check(code(read("missing.md")) == "invalid", "a missing file")
        try Data(repeating: 0x61, count: Wire.maxContextFileBytes + 1).write(to: URL(fileURLWithPath: context + "/big.md"))
        check(code(read("big.md")) == "invalid", "over 1 MiB")
        try Data([0xFF, 0xFE, 0x00, 0x41]).write(to: URL(fileURLWithPath: context + "/binary.bin"))
        check(code(read("binary.bin")) == "invalid", "not UTF-8")
        try Data(repeating: 0x61, count: Wire.maxContextFileBytes).write(to: URL(fileURLWithPath: context + "/full.md"))
        check((result(read("full.md"))["text"] as? String)?.count == Wire.maxContextFileBytes, "exactly 1 MiB is read")
    }

    // MARK: - Real rooms

    @discardableResult
    static func git(_ arguments: [String], in directory: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "init.defaultBranch=main",
                             "-c", "core.hooksPath=/dev/null"] + arguments
        process.currentDirectoryURL = directory
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func realRooms(_ temp: URL) throws {
        let fm = FileManager.default
        let home = temp.appendingPathComponent("home", isDirectory: true)
        let repo = home.appendingPathComponent("Developer/Zeta", isDirectory: true)
        try fm.createDirectory(at: repo, withIntermediateDirectories: true)
        try Data("zeta\n".utf8).write(to: repo.appendingPathComponent("README.md"))
        try git(["init", "-q"], in: repo)
        try git(["add", "."], in: repo)
        try git(["commit", "-q", "-m", "first"], in: repo)
        let empty = home.appendingPathComponent("Developer/Empty", isDirectory: true)
        try fm.createDirectory(at: empty, withIntermediateDirectories: true)
        try git(["init", "-q"], in: empty)

        let registry = temp.appendingPathComponent("registry", isDirectory: true)
        let factory = iTermRoomFactory(roomsRoot: home.appendingPathComponent("2041/Rooms", isDirectory: true), homePath: home.path)
        factory.trashItem = { try FileManager.default.removeItem(at: $0) }
        let store = iTermRoomsStore(folder: registry)
        let backend = iTermRoomAgentRoomsBackend(factory: factory, store: store,
                                                 templatesFolder: temp.appendingPathComponent("RoomTemplates", isDirectory: true),
                                                 archiveRoot: temp.appendingPathComponent("archive", isDirectory: true),
                                                 onMain: { $0() })
        let service = iTermRoomAgentService(backend: backend)
        let t = service.issue(projectPath: repo.path, projectTitle: "Zeta", label: "Agent in Zeta")
        var changes = 0
        let observer = NotificationCenter.default.addObserver(forName: iTermRoomsStore.didChangeNotification, object: store,
                                                              queue: nil) { _ in changes += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }

        let reply = make(service, t, "Audit the parser", ["template": "Audit", "brief": "Look at parse()."])
        if !ok(reply) {
            print("  create_room replied: \(reply)")
        }
        let room = result(reply)
        let id = room["id"] as? String ?? ""
        check(ok(reply) && room["kind"] as? String == "worktree" && (room["branch"] as? String)?.hasPrefix("room/") == true,
              "a real room: a worktree on a room/ branch")
        let briefPath = (room["contextPath"] as? String ?? "") + "/" + iTermRoomAgentRoomsBackend.briefFileName
        let brief = (try? String(contentsOfFile: briefPath, encoding: .utf8)) ?? ""
        check(brief.hasPrefix("Audit what the brief names.") && brief.hasSuffix("\n\nLook at parse()."),
              "its brief.md: the template's instruction, then the brief")
        check(store.rooms.first?.id == id && store.rooms.first?.madeBy == "Agent in Zeta" && changes >= 1,
              "recorded with who made it, and the sidebar is told")
        check(iTermRoomsStore(folder: registry).rooms.first?.madeBy == "Agent in Zeta", "kept on disk")
        check((store.sidebarRows(sessionStates: [:]).first?["subtitle"] as? String)?.hasSuffix(" · by an agent") == true,
              "the sidebar says an agent made it")
        check(result(call(service, t, .readRoomContext, ["id": id, "file": "brief.md"]))["text"] as? String == brief,
              "read back through the service")
        check(ok(call(service, t, .finishRoom, ["id": id])) && store.rooms.first?.finishedAt != nil, "finished in the store")
        check(code(make(service, t, "x", ["template": "Nope"])) == "invalid", "templates are Chief's folder's")
        let e = service.issue(projectPath: empty.path, projectTitle: "Empty", label: "Agent in Empty")
        let refused = make(service, e)
        check(code(refused) == "unavailable"
              && ((refused["error"] as? [String: Any])?["message"] as? String)?.contains("no commits") == true,
              "a repository without commits: unavailable, with the factory's reason")

        let older = temp.appendingPathComponent("registry-older", isDirectory: true)
        try fm.createDirectory(at: older, withIntermediateDirectories: true)
        let json = """
        {"version":1,"rooms":[{"id":"old","title":"Old","template":"Blank","kind":"clone","path":"/x","workPath":"/x",\
        "sourcePath":"/src","projectTitle":"P","createdAt":"2026-12-01T10:00:00Z"}]}
        """
        try Data(json.utf8).write(to: older.appendingPathComponent("rooms.json"))
        let reopened = iTermRoomsStore(folder: older)
        check(reopened.rooms.count == 1 && reopened.rooms.first?.madeBy == nil, "a rooms.json from before agents still reads")
    }

    // MARK: - The socket

    static func sockets(_ short: URL) throws {
        let fm = FileManager.default
        let folder = short.appendingPathComponent("agent", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        let path = folder.appendingPathComponent("socket").path
        let seen = Locked(0)
        let blocking = Locked(false)
        let gate = DispatchSemaphore(value: 0)
        let handler: (Data) -> Data = { line in
            seen.update { $0 += 1 }
            if blocking.value {
                _ = gate.wait(timeout: .now() + 10)
            }
            return Wire.success(id: "echo", result: ["bytes": line.count])
        }
        let server = iTermRoomAgentSocketServer(path: path, handler: handler)
        server.requestTimeout = 0.5
        try server.start()
        check(mode(folder.path) == 0o700, "the folder is closed to others (0700), even though it was open")
        check(isSocket(path) && mode(path) == 0o600, "the socket is 0600")

        let request = Wire.request(id: "1", token: "t", op: .listRooms, arguments: [:])
        let echoed = try Wire.send(request, socketPath: path)
        check(result(echoed)["bytes"] as? Int == request.count - 1, "one line in (without its newline), one reply out")

        // Too long: refused before the handler sees it.
        let before = seen.value
        let long = try connectRaw(path)
        _ = Wire.writeAll(long, Data(repeating: 0x61, count: 70 * 1024))
        shutdown(long, SHUT_WR)
        Wire.setTimeout(long, 3)
        let longReply = object(Wire.readAll(long, limit: Wire.maxReplyBytes) ?? Data())
        close(long)
        check(code(longReply) == "invalid" && seen.value == before, "over 64 KiB: refused unread by the handler")

        // Unfinished, and dripped a byte at a time: the deadline ends both.
        let unfinished = try connectRaw(path)
        _ = Wire.writeAll(unfinished, Data("{\"v\":1".utf8))
        var started = Date()
        Wire.setTimeout(unfinished, 3)
        let unfinishedReply = object(Wire.readAll(unfinished, limit: Wire.maxReplyBytes) ?? Data())
        close(unfinished)
        check(code(unfinishedReply) == "invalid" && Date().timeIntervalSince(started) < 2, "an unfinished request is ended at the deadline")
        let drip = try connectRaw(path)
        let dripping = DispatchGroup()
        DispatchQueue.global().async(group: dripping) {
            for _ in 0..<30 {
                if !Wire.writeAll(drip, Data("{".utf8)) { break }
                usleep(100_000)
            }
        }
        started = Date()
        Wire.setTimeout(drip, 4)
        let dripReply = object(Wire.readAll(drip, limit: Wire.maxReplyBytes) ?? Data())
        let dripTime = Date().timeIntervalSince(started)
        dripping.wait()
        close(drip)
        check(code(dripReply) == "invalid" && dripTime < 2, "a request dripped a byte at a time can't hold the connection")
        check(seen.value == before, "and the handler saw neither")

        // A reply as large as a file can make it (1 MiB of control characters, six bytes each in JSON) arrives whole.
        let bulky = iTermRoomAgentSocketServer(path: folder.appendingPathComponent("bulky").path) { _ in
            Wire.success(id: "b", result: ["text": String(repeating: "\u{1}", count: Wire.maxContextFileBytes)])
        }
        try bulky.start()
        let bulkyReply = try? Wire.send(request, socketPath: bulky.path)
        check((result(bulkyReply ?? [:])["text"] as? String)?.count == Wire.maxContextFileBytes, "the largest reply is read whole")
        bulky.stop()

        // Another user's connection is closed before a byte is read.
        server.stop()
        server.allowedUser = getuid() &+ 1
        try server.start()
        let seenBefore = seen.value
        var closedOnIt = false
        do {
            _ = try Wire.send(request, socketPath: path)
        } catch {
            closedOnIt = true
        }
        check(closedOnIt && seen.value == seenBefore, "a peer of another user is closed unread")
        server.stop()
        server.allowedUser = getuid()
        try server.start()

        // At most eight at once; the ninth is told, not queued.
        blocking.update { $0 = true }
        let waiting = DispatchGroup()
        let busyStart = seen.value
        for _ in 0..<iTermRoomAgentSocketServer.maxConnections {
            DispatchQueue.global().async(group: waiting) {
                _ = try? Wire.send(request, socketPath: path)
            }
        }
        let limit = Date(timeIntervalSinceNow: 5)
        while seen.value - busyStart < iTermRoomAgentSocketServer.maxConnections && Date() < limit {
            usleep(10_000)
        }
        let ninth = (try? Wire.send(request, socketPath: path, timeout: 3)) ?? [:]
        check(seen.value - busyStart == iTermRoomAgentSocketServer.maxConnections && code(ninth) == "rate_limited",
              "the ninth connection at once is told Sumi is busy")
        blocking.update { $0 = false }
        for _ in 0..<iTermRoomAgentSocketServer.maxConnections {
            gate.signal()
        }
        waiting.wait()
        check(ok(try Wire.send(request, socketPath: path)), "and served once the others are done")

        // Peers that connect and leave at once: nothing to answer, and no SIGPIPE.
        // (This test does not ignore SIGPIPE, as the app does: one would end it.)
        for _ in 0..<20 {
            close(try connectRaw(path))
        }
        usleep(200_000)
        check(ok(try Wire.send(request, socketPath: path)), "peers that leave at once are closed quietly; the next is served")

        // A second 2041 does not take over a socket that is answering.
        let second = iTermRoomAgentSocketServer(path: path) { _ in Data() }
        var refusedSecond = false
        do {
            try second.start()
        } catch {
            refusedSecond = true
        }
        check(try refusedSecond && !second.isListening && ok(Wire.send(request, socketPath: path)),
              "a socket another 2041 is answering on is left to it")

        // Stopping removes the socket; a socket left behind is replaced; anything else is not.
        server.stop()
        check(!fm.fileExists(atPath: path), "stopping removes the socket")
        let stale = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        try Wire.withSocketAddress(path) { address, length in
            _ = Darwin.bind(stale, address, length)
        }
        close(stale)
        check(isSocket(path), "(a socket left behind by a crash)")
        try server.start()
        check(ok(try Wire.send(request, socketPath: path)), "a socket left behind is replaced")
        server.stop()
        try Data("keep".utf8).write(to: URL(fileURLWithPath: path))
        var refusedFile = false
        do {
            try server.start()
        } catch {
            refusedFile = true
        }
        check(refusedFile && (try? String(contentsOfFile: path, encoding: .utf8)) == "keep", "a file in its place is refused and kept")
        try fm.removeItem(atPath: path)

        var unreachable: Wire.Failure?
        do {
            _ = try Wire.send(request, socketPath: path)
        } catch let failure as Wire.Failure {
            unreachable = failure
        }
        check(unreachable?.code == .unavailable, "no socket: unavailable")
        let tooLong = iTermRoomAgentSocketServer(path: short.path + "/" + String(repeating: "n", count: 120)) { $0 }
        var refusedLong = false
        do {
            try tooLong.start()
        } catch {
            refusedLong = true
        }
        check(refusedLong && !tooLong.isListening, "a path too long for a socket is refused")
    }

    // MARK: - The 2041-room tool

    /// Runs the tool to its end, with `input` on its stdin.
    static func runTool(_ tool: String, _ arguments: [String], _ environment: [String: String], in directory: URL,
                        input: Data? = nil) -> (status: Int32, out: String, err: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = directory
        let out = Pipe()
        let err = Pipe()
        let stdin = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = stdin
        do {
            try process.run()
        } catch {
            return (-1, "", "\(error)")
        }
        if let input {
            stdin.fileHandleForWriting.write(input)
        }
        try? stdin.fileHandleForWriting.close()
        let output = out.fileHandleForReading.readDataToEndOfFile()
        let errors = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: output, as: UTF8.self), String(decoding: errors, as: UTF8.self))
    }

    static func commandLine(_ short: URL, tool: String?) throws {
        guard let tool, FileManager.default.isExecutableFile(atPath: tool) else {
            check(false, "the 2041-room tool is given as the first argument (see the commands at the top)")
            return
        }
        let fm = FileManager.default
        let project = short.appendingPathComponent("proj", isDirectory: true)
        try fm.createDirectory(at: project.appendingPathComponent("sub"), withIntermediateDirectories: true)
        let backend = FakeBackend(roomsRoot: short.appendingPathComponent("rooms", isDirectory: true))
        let service = iTermRoomAgentService(backend: backend)
        let path = short.appendingPathComponent("cli/socket").path
        let server = iTermRoomAgentSocketServer(path: path, handler: service.handle)
        try server.start()
        defer { server.stop() }
        let token = service.issue(projectPath: project.path, projectTitle: "Proj", label: "Agent in Proj")
        let environment = [Wire.tokenVariable: token, Wire.socketVariable: path]

        func run(_ arguments: [String], _ environment: [String: String], in directory: URL? = nil) -> (status: Int32, out: String, err: String) {
            return runTool(tool, arguments, environment, in: directory ?? project)
        }

        check(run([], environment).status == 2, "no command: usage (2)")
        check(run(["archive", "x"], environment).status == 2, "there is no archive command")
        check(run(["new"], environment).status == 2, "new needs --title")
        check(run(["new", "--title"], environment).status == 2, "and its value")
        check(run(["read", "x"], environment).status == 2, "read takes a room and a file")
        let help = run(["help"], [:])
        check(help.status == 0 && help.out.contains("2041-room new --title"), "help, anywhere")
        let outside = run(["list"], [:])
        check(outside.status == 3 && outside.err.contains("Let agents make rooms"), "outside a 2041 tab (3): says how to turn it on")

        let made = run(["new", "--title", "From the tool", "--brief", "Find it.", "--folder", "sub", "--json"], environment)
        let room = object(Data(made.out.utf8))
        let id = room["id"] as? String ?? ""
        check(made.status == 0 && room["madeBy"] as? String == "Agent in Proj", "new makes a room (0)")
        check(backend.stored.first?.sourcePath == iTermRoomAgentService.resolved(project.path + "/sub"),
              "--folder is read from where the tool runs")
        let list = run(["list"], environment)
        check(list.status == 0 && list.out.contains("From the tool") && list.out.contains(id), "list shows it")
        let read = run(["read", id, "brief.md"], environment)
        check(read.status == 0 && read.out == "Find it.", "read prints the file as it is")
        let finish = run(["finish", id], environment)
        check(finish.status == 0 && backend.finished == [id], "finish")

        let briefFile = short.appendingPathComponent("brief.txt")
        try Data("From a file.".utf8).write(to: briefFile)
        let requestID = UUID().uuidString
        let once = object(Data(run(["new", "--title", "Twice", "--brief-file", briefFile.path, "--request-id", requestID, "--json"], environment).out.utf8))
        let twice = object(Data(run(["new", "--title", "Twice", "--brief-file", briefFile.path, "--request-id", requestID, "--json"], environment).out.utf8))
        check(once["id"] != nil && once["id"] as? String == twice["id"] as? String, "--request-id makes a retry safe")
        check(run(["new", "--title", "x", "--brief-file", short.path + "/missing.txt"], environment).status == 2, "an unreadable --brief-file is a usage error")

        let refused = run(["new", "--title", "x", "--folder", "/"], environment)
        check(refused.status == 4 && refused.err.contains("out_of_scope"), "refused (4), with the reason")
        service.revoke(token: token)
        check(run(["list"], environment).status == 4, "a revoked token is refused")
        server.stop()
        let down = run(["list"], environment)
        check(down.status == 5 && down.err.contains("not listening"), "2041 not listening (5)")
    }

    // MARK: - MCP (step 2)

    static func mcp(_ short: URL, tool: String?) throws {
        let fm = FileManager.default
        let project = short.appendingPathComponent("mcp-proj", isDirectory: true)
        try fm.createDirectory(at: project.appendingPathComponent("sub"), withIntermediateDirectories: true)
        let backend = FakeBackend(roomsRoot: short.appendingPathComponent("mcp-rooms", isDirectory: true))
        let service = iTermRoomAgentService(backend: backend)
        let path = short.appendingPathComponent("mcp/socket").path
        let server = iTermRoomAgentSocketServer(path: path, handler: service.handle)
        try server.start()
        defer { server.stop() }
        let token = service.issue(projectPath: project.path, projectTitle: "Proj", label: "Agent in Proj")
        let environment = [Wire.tokenVariable: token, Wire.socketVariable: path]
        let mcp = RoomToolMCP(environment: environment, directory: project.path)
        func request(_ id: Int, _ method: String, _ params: [String: Any] = [:], to server: RoomToolMCP? = nil) -> [String: Any] {
            return (server ?? mcp).handle(["jsonrpc": "2.0", "id": id, "method": method, "params": params]) as? [String: Any] ?? [:]
        }
        func callTool(_ id: Int, _ name: String, _ arguments: [String: Any], on server: RoomToolMCP? = nil) -> [String: Any] {
            return request(id, "tools/call", ["name": name, "arguments": arguments], to: server)["result"] as? [String: Any] ?? [:]
        }
        func text(_ result: [String: Any]) -> String {
            return ((result["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        }
        func errorCode(_ reply: [String: Any]) -> Int? {
            return (reply["error"] as? [String: Any])?["code"] as? Int
        }

        // The handshake.
        let hello = request(1, "initialize", ["protocolVersion": "2025-06-18", "capabilities": [String: Any](),
                                              "clientInfo": ["name": "test", "version": "1"]])
        let info = hello["result"] as? [String: Any] ?? [:]
        check(hello["jsonrpc"] as? String == "2.0" && hello["id"] as? Int == 1, "MCP: the reply carries the request's id")
        check(info["protocolVersion"] as? String == "2025-06-18" && (info["capabilities"] as? [String: Any])?["tools"] != nil
              && (info["serverInfo"] as? [String: Any])?["name"] as? String == "2041-rooms",
              "MCP initialize: the version asked for, tools, and its name")
        let stranger = RoomToolMCP(environment: environment)
        check(((request(1, "initialize", ["protocolVersion": "1999-01-01"], to: stranger)["result"] as? [String: Any])?["protocolVersion"] as? String)
              == RoomToolMCP.protocolVersions[0], "MCP: an unknown version is answered with the newest")
        check(mcp.handle(["jsonrpc": "2.0", "method": "notifications/initialized"]) == nil, "MCP: a notification gets no reply")
        check((request(2, "ping")["result"] as? [String: Any])?.isEmpty == true, "MCP: ping")

        // The tools: exactly the four, each taking its verb's arguments and no more.
        let tools = (request(3, "tools/list")["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []
        check(tools.map { $0["name"] as? String ?? "" } == ["create_room", "list_rooms", "read_room_context", "finish_room"],
              "MCP tools/list: exactly the four verbs")
        check(tools.count == 4 && tools.allSatisfy { tool in
            let schema = tool["inputSchema"] as? [String: Any] ?? [:]
            let properties = Set((schema["properties"] as? [String: Any] ?? [:]).keys)
            guard let op = Wire.Op(rawValue: tool["name"] as? String ?? "") else { return false }
            return schema["type"] as? String == "object" && schema["additionalProperties"] as? Bool == false
                && properties == op.allowedArguments
        }, "MCP: each tool's schema is its verb's arguments, and refuses others")

        // A create through MCP is the command line's create: one request id, one room.
        var fromTool: [String: Any] = [:]
        let requestID = UUID().uuidString
        if let tool {
            let made = runTool(tool, ["new", "--title", "Both ways", "--brief", "Same.", "--folder", "sub",
                                      "--request-id", requestID, "--json"], environment, in: project)
            fromTool = object(Data(made.out.utf8))
            check(made.status == 0 && fromTool["id"] != nil, "MCP: (the command line makes it first)")
        } else {
            check(false, "MCP: the 2041-room tool is given as the first argument")
        }
        let viaMCP = callTool(4, "create_room", ["title": "Both ways", "brief": "Same.", "folder": "sub", "requestId": requestID])
        let structured = viaMCP["structuredContent"] as? [String: Any] ?? [:]
        check(viaMCP["isError"] as? Bool == false && !structured.isEmpty && NSDictionary(dictionary: structured).isEqual(to: fromTool),
              "MCP create_room equals the command line's create: the same request gives the same room")
        check(backend.calls == 1, "MCP: and it was made once")
        check(object(Data(text(viaMCP).utf8)).count == structured.count, "MCP: its text is the same result, as JSON")

        let made = callTool(5, "create_room", ["title": "From MCP", "brief": "Hello."])
        let room = made["structuredContent"] as? [String: Any] ?? [:]
        let id = room["id"] as? String ?? ""
        check(made["isError"] as? Bool == false && room["madeBy"] as? String == "Agent in Proj" && backend.calls == 2,
              "MCP create_room makes a room, made by the tab's agent")
        let rooms = (callTool(6, "list_rooms", [:])["structuredContent"] as? [String: Any])?["rooms"] as? [[String: Any]] ?? []
        check(rooms.count == 2, "MCP list_rooms: the project's rooms")
        check(text(callTool(7, "read_room_context", ["id": id, "file": "brief.md"])) == "Hello.", "MCP read_room_context: the file as itself")
        check(callTool(8, "finish_room", ["id": id])["isError"] as? Bool == false && backend.finished == [id], "MCP finish_room")

        // Refusals are the tool's errors, with 2041's reason; the protocol's own errors are JSON-RPC errors.
        let outside = callTool(9, "create_room", ["title": "x", "folder": "/"])
        check(outside["isError"] as? Bool == true && text(outside).hasPrefix("out_of_scope:"), "MCP: a refusal is a tool error, with its reason")
        let extra = callTool(10, "list_rooms", ["command": "rm -rf ~"])
        check(extra["isError"] as? Bool == true && text(extra).hasPrefix("invalid:"), "MCP: an argument the verb doesn't take is refused")
        check(callTool(11, "create_room", [:])["isError"] as? Bool == true, "MCP: create_room without a title is refused")
        check(backend.calls == 2, "MCP: nothing refused reached the rooms")
        check(errorCode(request(12, "tools/call", ["name": "archive_room", "arguments": [String: Any]()])) == -32602,
              "MCP: there is no archive tool")
        check(errorCode(request(13, "resources/list")) == -32601, "MCP: an unknown method")
        check(errorCode(mcp.handle(["id": 14, "method": "ping"]) as? [String: Any] ?? [:]) == -32600, "MCP: not JSON-RPC 2.0")
        let batch = mcp.handle([["jsonrpc": "2.0", "id": 15, "method": "ping"], ["jsonrpc": "2.0", "method": "notifications/initialized"]]) as? [Any]
        check(batch?.count == 1, "MCP: a batch is answered message by message")

        // Without the tab's variables: tool errors that say what to do.
        let bare = RoomToolMCP(environment: [:], directory: project.path)
        let missing = callTool(16, "list_rooms", [:], on: bare)
        check(missing["isError"] as? Bool == true && text(missing).contains("Settings › Agents") && text(missing).contains("AURELIAN_ROOM_TOKEN"),
              "MCP without the token: a tool error that says how to get one")
        _ = request(17, "initialize", ["protocolVersion": "2024-11-05"], to: bare)
        let older = RoomToolMCP(environment: environment, directory: project.path)
        _ = request(18, "initialize", ["protocolVersion": "2024-11-05"], to: older)
        check(callTool(19, "list_rooms", [:], on: older)["structuredContent"] == nil, "MCP: no structuredContent for a client older than it")

        // Over stdio, as an agent runs it.
        guard let tool else { return }
        let lines = [
            #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}"#,
            #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#,
            #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"list_rooms","arguments":{}}}"#,
            "not json",
            "",
            #"{"jsonrpc":"2.0","id":"four","method":"ping"}"#,
        ]
        let served = runTool(tool, ["mcp"], environment, in: project, input: Data((lines.joined(separator: "\n") + "\n").utf8))
        let replies = served.out.split(separator: "\n").map { line -> [String: Any] in object(Data(line.utf8)) }
        check(served.status == 0 && served.err.isEmpty, "MCP over stdio: ends when stdin closes, and writes nothing to stderr")
        check(replies.count == 5 && replies.allSatisfy { $0["jsonrpc"] as? String == "2.0" },
              "MCP over stdio: one line per reply, and nothing else on stdout")
        check(replies.count == 5 && replies[0]["id"] as? Int == 1 && replies[1]["id"] as? Int == 2 && replies[2]["id"] as? Int == 3
              && replies[3]["id"] is NSNull && errorCode(replies[3]) == -32700 && replies[4]["id"] as? String == "four",
              "MCP over stdio: replies in order, a line that isn't JSON answered as a parse error")
        check(((replies.count > 1 ? replies[1]["result"] : nil) as? [String: Any])?["tools"].map { ($0 as? [Any])?.count } == 4,
              "MCP over stdio: the four tools")
        check(((replies.count > 2 ? replies[2]["result"] : nil) as? [String: Any])?["isError"] as? Bool == false,
              "MCP over stdio: a call reaches 2041 with the tab's token")
    }
}
