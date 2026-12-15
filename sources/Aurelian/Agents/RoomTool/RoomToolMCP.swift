//
//  RoomToolMCP.swift
//  2041-room
//
//  Phase 4, step 2 (docs/plans/2026-12-15-phase4-agent-control.md §6.3):
//  `2041-room mcp` serves the same four verbs as MCP tools over stdio, one
//  JSON-RPC message per line. An agent's CLI starts it inside the tab, and
//  each call goes to 2041 through RoomToolCore, exactly as the command line's
//  does: same request, same token, same refusals.
//
//  The token reaches this process only if the agent passes its environment
//  on. Claude Code does; Codex passes only the variables its config names
//  (env_vars); a client that passes neither gets a tool error saying so, not
//  a broken server.
//
//  Foundation only, no top-level code: compiled into the tool and into the
//  native test.
//

import Foundation

final class RoomToolMCP {
    /// Newest first. A client asking for one of these gets it; any other
    /// gets the newest, and decides.
    static let protocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    static let serverName = "2041-rooms"
    /// structuredContent arrived with this version.
    private static let structuredContentSince = "2025-06-18"

    private let environment: [String: String]
    private let directory: String
    private(set) var protocolVersion: String?

    init(environment: [String: String], directory: String = FileManager.default.currentDirectoryPath) {
        self.environment = environment
        self.directory = directory
    }

    // MARK: - The tools

    static let tools: [[String: Any]] = [
        [
            "name": iTermRoomAgentWire.Op.createRoom.rawValue,
            "description": "Make a room: a copy of this tab's project to work in apart (a git worktree on its own room/ branch, or an instant copy of a plain folder). Its finding goes in the room's .context folder. Only in this tab's project, at most 10 rooms a tab. Send the same requestId to retry safely. It starts no agent.",
            "inputSchema": object([
                "title": ["type": "string", "maxLength": 120, "description": "One line, at most 120 characters."],
                "template": ["type": "string", "description": "A room template: Cold review, Audit, Research, Blank (the default), or one of Chief's own."],
                "folder": ["type": "string", "description": "A folder inside this tab's project, absolute or relative to where the agent runs. The project itself by default."],
                "brief": ["type": "string", "maxLength": 32000, "description": "Written to the room's .context/brief.md, after the template's instruction."],
                "requestId": ["type": "string", "description": "A UUID. Sent again, it returns the same room instead of making a second."],
            ], required: ["title"]),
            "annotations": ["title": "Make a room", "readOnlyHint": false, "destructiveHint": false,
                            "idempotentHint": false, "openWorldHint": false],
        ],
        [
            "name": iTermRoomAgentWire.Op.listRooms.rawValue,
            "description": "List this tab's project's rooms: id, title, whether finished, whether its finding is in, and its folders.",
            "inputSchema": object([:], required: []),
            "annotations": ["title": "List rooms", "readOnlyHint": true, "openWorldHint": false],
        ],
        [
            "name": iTermRoomAgentWire.Op.readRoomContext.rawValue,
            "description": "Read one UTF-8 file, at most 1 MiB, from a room's .context folder: its finding, or its brief.",
            "inputSchema": object([
                "id": ["type": "string", "description": "The room's id, from list_rooms or create_room."],
                "file": ["type": "string", "description": "A path inside the room's .context, such as brief.md."],
            ], required: ["id", "file"]),
            "annotations": ["title": "Read a room's file", "readOnlyHint": true, "openWorldHint": false],
        ],
        [
            "name": iTermRoomAgentWire.Op.finishRoom.rawValue,
            "description": "Mark one of this project's rooms finished. Chief can undo it; archiving stays with Chief.",
            "inputSchema": object([
                "id": ["type": "string", "description": "The room's id."],
            ], required: ["id"]),
            "annotations": ["title": "Finish a room", "readOnlyHint": false, "destructiveHint": false,
                            "idempotentHint": true, "openWorldHint": false],
        ],
    ]

    private static func object(_ properties: [String: Any], required: [String]) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": properties, "additionalProperties": false]
        if !required.isEmpty {
            schema["required"] = required
        }
        return schema
    }

    // MARK: - Messages

    /// One parsed message (or batch) in; the reply to send, or nil.
    func handle(_ message: Any) -> Any? {
        if let batch = message as? [Any] {
            guard !batch.isEmpty else {
                return Self.error(id: NSNull(), code: -32600, "An empty batch.")
            }
            let replies = batch.compactMap { handleOne($0) }
            return replies.isEmpty ? nil : replies
        }
        return handleOne(message)
    }

    private func handleOne(_ message: Any) -> [String: Any]? {
        guard let object = message as? [String: Any], object["jsonrpc"] as? String == "2.0" else {
            return Self.error(id: NSNull(), code: -32600, "Not a JSON-RPC 2.0 message.")
        }
        guard let method = object["method"] as? String else {
            // A response to a request: this server sends none.
            return nil
        }
        // A notification has no id, and gets no reply.
        guard let id = object["id"] else {
            return nil
        }
        let params = object["params"] as? [String: Any] ?? [:]
        switch method {
        case "initialize":
            return Self.result(id: id, initialize(params))
        case "ping":
            return Self.result(id: id, [:])
        case "tools/list":
            return Self.result(id: id, ["tools": Self.tools])
        case "tools/call":
            guard let name = params["name"] as? String,
                  let op = iTermRoomAgentWire.Op(rawValue: name) else {
                return Self.error(id: id, code: -32602, "Unknown tool. Tools: \(iTermRoomAgentWire.Op.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            return Self.result(id: id, call(op, params["arguments"]))
        default:
            return Self.error(id: id, code: -32601, "No method \(method).")
        }
    }

    private func initialize(_ params: [String: Any]) -> [String: Any] {
        let asked = params["protocolVersion"] as? String
        let version = asked.flatMap { Self.protocolVersions.contains($0) ? $0 : nil } ?? Self.protocolVersions[0]
        protocolVersion = version
        return [
            "protocolVersion": version,
            "capabilities": ["tools": ["listChanged": false]],
            "serverInfo": ["name": Self.serverName, "version": String(iTermRoomAgentWire.version)],
            "instructions": "Sumi's rooms for this tab's project: make one to work in apart, list them, read a room's finding, mark one finished. Archiving and deleting stay with Chief.",
        ]
    }

    // MARK: - Calls

    /// A tool's outcome. 2041's refusals are tool errors (isError), so the
    /// agent reads why and can correct itself.
    private func call(_ op: iTermRoomAgentWire.Op, _ raw: Any?) -> [String: Any] {
        guard var arguments = (raw ?? [String: Any]()) as? [String: Any] else {
            return toolError("arguments is an object.")
        }
        if op == .createRoom {
            guard let title = arguments["title"] as? String else {
                return toolError("invalid: create_room needs a title.")
            }
            // As the command line builds it; other keys go on, for 2041 to refuse.
            let built = RoomToolCore.createArguments(title: title,
                                                     template: arguments["template"] as? String,
                                                     folder: arguments["folder"] as? String,
                                                     brief: arguments["brief"] as? String,
                                                     requestID: arguments["requestId"] as? String,
                                                     directory: directory)
            arguments.merge(built) { _, new in new }
        }
        let reply: [String: Any]
        do {
            reply = try RoomToolCore.call(op, arguments, environment: environment)
        } catch RoomToolCore.CallError.notInTab {
            return toolError(RoomToolCore.notInTabMessage
                + " If you are in such a tab, this agent did not pass AURELIAN_ROOM_TOKEN and AURELIAN_ROOM_SOCKET to its MCP servers: name them in its MCP settings (Settings › Agents shows how), or run $AURELIAN_ROOM_TOOL instead.")
        } catch RoomToolCore.CallError.unreachable(let message) {
            return toolError(message)
        } catch {
            return toolError(error.localizedDescription)
        }
        guard reply["ok"] as? Bool == true, let result = reply["result"] as? [String: Any] else {
            return toolError(RoomToolCore.refusal(reply))
        }
        // A file is given as itself; anything else as its JSON.
        let text: String
        if op == .readRoomContext, let file = result["text"] as? String {
            text = file
        } else {
            let data = (try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])) ?? Data()
            text = String(decoding: data, as: UTF8.self)
        }
        var out: [String: Any] = ["content": [["type": "text", "text": text]], "isError": false]
        if let protocolVersion, protocolVersion >= Self.structuredContentSince {
            out["structuredContent"] = result
        }
        return out
    }

    private func toolError(_ message: String) -> [String: Any] {
        return ["content": [["type": "text", "text": message]], "isError": true]
    }

    // MARK: - JSON-RPC

    static func result(id: Any, _ result: [String: Any]) -> [String: Any] {
        return ["jsonrpc": "2.0", "id": id, "result": result]
    }

    static func error(id: Any, code: Int, _ message: String) -> [String: Any] {
        return ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }

    // MARK: - stdio

    /// Reads a message per line from stdin until it closes; writes each reply
    /// as one line to stdout. Nothing else is written to stdout.
    static func serve(environment: [String: String]) -> Never {
        let server = RoomToolMCP(environment: environment)
        while let line = readLine(strippingNewline: true) {
            guard !line.allSatisfy({ $0 == " " || $0 == "\t" || $0 == "\r" }) else { continue }
            let reply: Any?
            if let message = try? JSONSerialization.jsonObject(with: Data(line.utf8), options: [.fragmentsAllowed]) {
                reply = server.handle(message)
            } else {
                reply = error(id: NSNull(), code: -32700, "Not JSON.")
            }
            if let reply, let data = try? JSONSerialization.data(withJSONObject: reply, options: [.withoutEscapingSlashes]) {
                FileHandle.standardOutput.write(data + Data("\n".utf8))
            }
        }
        exit(0)
    }
}
