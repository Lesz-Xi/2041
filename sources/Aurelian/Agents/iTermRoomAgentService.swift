//
//  iTermRoomAgentService.swift
//  2041
//
//  Phase 4, agent control: the rules. Tokens are issued per tab and scoped to
//  that tab's project; a request is checked whole (version, keys, types,
//  sizes) before its token is looked at, and its token before anything is
//  done. Four verbs: make a room, list the project's rooms, read a file from a
//  room's .context, mark a room finished. Nothing archives, deletes or reaches
//  another project.
//
//  Tokens live in memory only, keyed by their SHA-256. On macOS any process of
//  Chief's user can read another's environment, so a token is no defence
//  against malware running as Chief: the line it draws is between agents.
//
//  No AppKit: rooms are reached through iTermRoomAgentBackend, so this is
//  tested on its own (tests/aurelian_room_agent_native.swift).
//

import CryptoKit
import Foundation

/// What the service needs from 2041's rooms. The app's backend runs each on
/// the main thread; it is called from the service's work queue only.
protocol iTermRoomAgentBackend: AnyObject {
    func templateNames() -> [String]
    func rooms() -> [iTermRoom]
    func makeRoom(folder: String, projectTitle: String, title: String, template: String,
                  brief: String?, madeBy: String) throws -> iTermRoom
    func finish(roomID: String)
}

final class iTermRoomAgentService {
    static let roomsPerTab = 10
    static let openAgentRoomsPerProject = 30
    static let idempotencyWindow: TimeInterval = 24 * 60 * 60
    static let maxTitleLength = 120
    static let maxBriefLength = 32_000
    static let defaultTemplate = "Blank"

    struct Grant {
        let projectPath: String
        let projectTitle: String
        /// Who the rooms it makes are "made by": the agent, in the project.
        let label: String
        var sessionGUID: String?
        var roomsMade = 0
    }

    private let backend: iTermRoomAgentBackend
    /// Grants and the idempotency record. Held only for moments, never while
    /// calling out, so issuing a token on the main thread never waits on a
    /// request that is waiting on the main thread.
    private let lock = NSLock()
    private var grants: [String: Grant] = [:]
    private var made: [String: (roomID: String, at: Date)] = [:]
    /// One request at a time: making rooms is serialized.
    private let work = DispatchQueue(label: "com.aurelian.rooms.agent.work")

    var now: () -> Date = Date.init
    var log: (String) -> Void = { _ in }

    init(backend: iTermRoomAgentBackend) {
        self.backend = backend
    }

    // MARK: - Tokens

    /// A new token for a tab in the project at `projectPath`.
    func issue(projectPath: String, projectTitle: String, label: String) -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        let token = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let grant = Grant(projectPath: Self.resolved(projectPath), projectTitle: projectTitle, label: label)
        lock.lock()
        grants[Self.hash(token)] = grant
        lock.unlock()
        return token
    }

    /// Ties a token to the tab it was issued for, once the tab exists.
    func bind(token: String, sessionGUID: String) {
        lock.lock()
        grants[Self.hash(token)]?.sessionGUID = sessionGUID
        lock.unlock()
    }

    func revoke(token: String) {
        lock.lock()
        grants[Self.hash(token)] = nil
        lock.unlock()
    }

    func revoke(sessionGUID: String) {
        lock.lock()
        grants = grants.filter { $0.value.sessionGUID != sessionGUID }
        lock.unlock()
    }

    func revokeAll() {
        lock.lock()
        grants.removeAll()
        made.removeAll()
        lock.unlock()
    }

    var liveTokens: Int {
        lock.lock()
        defer { lock.unlock() }
        return grants.count
    }

    // MARK: - Requests

    /// One request's line in, one reply's line out.
    func handle(_ data: Data) -> Data {
        return work.sync {
            let parsed = Self.parse(data)
            switch parsed {
            case .failure(let failure):
                return iTermRoomAgentWire.failure(id: "", failure)
            case .success(let request):
                let tokenHash = Self.hash(request.token)
                lock.lock()
                let grant = grants[tokenHash]
                lock.unlock()
                guard let grant else {
                    log("Rooms agent: refused \(request.op.rawValue): no such token")
                    return iTermRoomAgentWire.failure(id: request.id, .init(.unauthorized, "This token is not Sumi's, or its tab has closed."))
                }
                let outcome: Result<[String: Any], iTermRoomAgentWire.Failure>
                switch request.op {
                case .createRoom: outcome = createRoom(request.arguments, grant: grant, tokenHash: tokenHash)
                case .listRooms: outcome = .success(["rooms": roomsInScope(grant).map(Self.describe)])
                case .readRoomContext: outcome = readContext(request.arguments, grant: grant)
                case .finishRoom: outcome = finish(request.arguments, grant: grant)
                }
                switch outcome {
                case .success(let result):
                    log("Rooms agent: \(request.op.rawValue) in \(grant.projectTitle) for \(grant.sessionGUID ?? "a starting tab"): done")
                    return iTermRoomAgentWire.success(id: request.id, result: result)
                case .failure(let failure):
                    log("Rooms agent: \(request.op.rawValue) in \(grant.projectTitle): \(failure.code.rawValue)")
                    return iTermRoomAgentWire.failure(id: request.id, failure)
                }
            }
        }
    }

    struct Request {
        let id: String
        let token: String
        let op: iTermRoomAgentWire.Op
        let arguments: [String: Any]
    }

    /// The request's shape, checked whole before anything else.
    static func parse(_ data: Data) -> Result<Request, iTermRoomAgentWire.Failure> {
        let invalid = { (message: String) in Result<Request, iTermRoomAgentWire.Failure>.failure(.init(.invalid, message)) }
        guard data.count <= iTermRoomAgentWire.maxRequestBytes else {
            return invalid("The request is over \(iTermRoomAgentWire.maxRequestBytes) bytes.")
        }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return invalid("The request is not a JSON object.")
        }
        guard Set(object.keys) == ["v", "id", "token", "op", "args"] else {
            return invalid("A request has exactly v, id, token, op and args.")
        }
        guard let version = object["v"] as? Int, !isBoolean(object["v"]), version == iTermRoomAgentWire.version else {
            return invalid("Only version \(iTermRoomAgentWire.version) is spoken.")
        }
        guard let id = object["id"] as? String, (1...64).contains(id.count), isPlainLine(id) else {
            return invalid("The id is one line of 1 to 64 characters.")
        }
        guard let token = object["token"] as? String, (1...128).contains(token.count) else {
            return invalid("The token is missing.")
        }
        guard let name = object["op"] as? String, let op = iTermRoomAgentWire.Op(rawValue: name) else {
            return invalid("Unknown op. Known: \(iTermRoomAgentWire.Op.allCases.map(\.rawValue).joined(separator: ", ")).")
        }
        guard let arguments = object["args"] as? [String: Any] else {
            return invalid("args is an object.")
        }
        let unknown = Set(arguments.keys).subtracting(op.allowedArguments)
        guard unknown.isEmpty else {
            return invalid("\(op.rawValue) does not take \(unknown.sorted().joined(separator: ", ")).")
        }
        return .success(Request(id: id, token: token, op: op, arguments: arguments))
    }

    // MARK: - Verbs

    private func createRoom(_ arguments: [String: Any], grant: Grant, tokenHash: String) -> Result<[String: Any], iTermRoomAgentWire.Failure> {
        guard let requestID = arguments["requestId"] as? String, let uuid = UUID(uuidString: requestID) else {
            return .failure(.init(.invalid, "requestId is a UUID; send the same one to retry."))
        }
        let key = tokenHash + ":" + uuid.uuidString
        let now = self.now()
        lock.lock()
        made = made.filter { now.timeIntervalSince($0.value.at) < Self.idempotencyWindow }
        let earlier = made[key]
        lock.unlock()
        if let earlier {
            guard let room = backend.rooms().first(where: { $0.id == earlier.roomID }) else {
                return .failure(.init(.invalid, "That request's room has since been archived."))
            }
            return .success(Self.describe(room))
        }
        guard let rawTitle = arguments["title"] as? String else {
            return .failure(.init(.invalid, "A room needs a title."))
        }
        let title = rawTitle.trimmingCharacters(in: .whitespaces)
        guard (1...Self.maxTitleLength).contains(title.count), Self.isPlainLine(title) else {
            return .failure(.init(.invalid, "A title is one line of 1 to \(Self.maxTitleLength) characters."))
        }
        let templates = backend.templateNames()
        let template = (arguments["template"] as? String) ?? Self.defaultTemplate
        guard arguments["template"] == nil || arguments["template"] is String, templates.contains(template) else {
            return .failure(.init(.invalid, "Unknown template. Known: \(templates.joined(separator: ", "))."))
        }
        var brief: String?
        if let value = arguments["brief"] {
            guard let text = value as? String, text.count <= Self.maxBriefLength else {
                return .failure(.init(.invalid, "A brief is text of at most \(Self.maxBriefLength) characters."))
            }
            brief = text
        }
        var folder = grant.projectPath
        if let value = arguments["folder"] {
            guard let path = value as? String, path.hasPrefix("/"), path.count <= 1024 else {
                return .failure(.init(.invalid, "folder is an absolute path."))
            }
            folder = Self.resolved(path)
        }
        guard Self.isInside(folder, grant.projectPath) else {
            return .failure(.init(.outOfScope, "That folder is not in this tab's project."))
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
            return .failure(.init(.invalid, "That folder does not exist."))
        }
        lock.lock()
        let madeByThisTab = grants[tokenHash]?.roomsMade ?? Self.roomsPerTab
        lock.unlock()
        guard madeByThisTab < Self.roomsPerTab else {
            return .failure(.init(.rateLimited, "This tab has made \(Self.roomsPerTab) rooms, the most one tab may make."))
        }
        let open = roomsInScope(grant).filter { $0.madeBy != nil }.count
        guard open < Self.openAgentRoomsPerProject else {
            return .failure(.init(.rateLimited, "This project has \(Self.openAgentRoomsPerProject) open rooms made by agents. Archive some first."))
        }
        let room: iTermRoom
        do {
            room = try backend.makeRoom(folder: folder, projectTitle: grant.projectTitle, title: title,
                                        template: template, brief: brief, madeBy: grant.label)
        } catch let failure as iTermRoomFailure {
            if case .unavailable = failure {
                return .failure(.init(.unavailable, failure.message))
            }
            return .failure(.init(.failed, failure.message))
        } catch {
            return .failure(.init(.failed, error.localizedDescription))
        }
        lock.lock()
        grants[tokenHash]?.roomsMade += 1
        made[key] = (room.id, now)
        lock.unlock()
        return .success(Self.describe(room))
    }

    private func readContext(_ arguments: [String: Any], grant: Grant) -> Result<[String: Any], iTermRoomAgentWire.Failure> {
        guard let room = roomInScope(arguments["id"], grant: grant) else {
            return .failure(.init(.outOfScope, "No room with that id in this tab's project."))
        }
        guard let file = arguments["file"] as? String, (1...255).contains(file.count), !file.hasPrefix("/"),
              !file.contains("\0"), !file.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }) else {
            return .failure(.init(.invalid, "file is a path inside the room's .context, without .. or a leading /."))
        }
        let context = Self.resolved(room.contextPath)
        let target = Self.resolved((room.contextPath as NSString).appendingPathComponent(file))
        guard Self.isInside(target, context), target != context else {
            return .failure(.init(.outOfScope, "That file is not inside the room's .context."))
        }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: target),
              attributes[.type] as? FileAttributeType == .typeRegular else {
            return .failure(.init(.invalid, "No such file in the room's .context."))
        }
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard size <= iTermRoomAgentWire.maxContextFileBytes else {
            return .failure(.init(.invalid, "That file is over \(iTermRoomAgentWire.maxContextFileBytes) bytes."))
        }
        guard let data = FileManager.default.contents(atPath: target), let text = String(data: data, encoding: .utf8) else {
            return .failure(.init(.invalid, "That file is not UTF-8 text."))
        }
        return .success(["id": room.id, "file": file, "text": text])
    }

    private func finish(_ arguments: [String: Any], grant: Grant) -> Result<[String: Any], iTermRoomAgentWire.Failure> {
        guard let room = roomInScope(arguments["id"], grant: grant) else {
            return .failure(.init(.outOfScope, "No room with that id in this tab's project."))
        }
        backend.finish(roomID: room.id)
        return .success(["id": room.id, "finished": true])
    }

    // MARK: - Scope

    private func roomsInScope(_ grant: Grant) -> [iTermRoom] {
        return backend.rooms().filter { Self.isInside(Self.resolved($0.sourcePath), grant.projectPath) }
    }

    private func roomInScope(_ raw: Any?, grant: Grant) -> iTermRoom? {
        guard let id = raw as? String, (1...64).contains(id.count) else { return nil }
        return roomsInScope(grant).first { $0.id == id }
    }

    // MARK: - Helpers

    static func describe(_ room: iTermRoom) -> [String: Any] {
        var out: [String: Any] = [
            "id": room.id,
            "title": room.title,
            "template": room.template,
            "kind": room.kind.rawValue,
            "path": room.path,
            "workPath": room.workPath,
            "contextPath": room.contextPath,
            "finished": room.finishedAt != nil,
            "hasFinding": room.hasFinding(),
        ]
        out["branch"] = room.branch
        out["resultFile"] = room.resultFile
        out["madeBy"] = room.madeBy
        return out
    }

    static func hash(_ token: String) -> String {
        return SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func resolved(_ path: String) -> String {
        return URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }

    static func isInside(_ path: String, _ folder: String) -> Bool {
        return path == folder || path.hasPrefix(folder + "/")
    }

    static func isPlainLine(_ text: String) -> Bool {
        return text.rangeOfCharacter(from: .controlCharacters) == nil && text.rangeOfCharacter(from: .newlines) == nil
    }

    static func isBoolean(_ value: Any?) -> Bool {
        guard let value else { return false }
        return CFGetTypeID(value as AnyObject) == CFBooleanGetTypeID()
    }
}
