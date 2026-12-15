//
//  RoomToolCore.swift
//  2041-room
//
//  What the tool's two faces share: the command line (main.swift) and MCP
//  (RoomToolMCP.swift) build a request the same way and send it the same
//  way, so a room made through either is made by the same request.
//
//  Foundation only, no top-level code: compiled into the tool and into the
//  native test (tests/aurelian_room_agent_native.swift).
//

import Foundation

enum RoomToolCore {
    enum CallError: Error, Equatable {
        /// No token or socket in this process's environment.
        case notInTab
        /// 2041 could not be reached, or sent no readable reply.
        case unreachable(String)
    }

    static let notInTabMessage =
        "This is not a Sumi tab that may make rooms (no \(iTermRoomAgentWire.tokenVariable)). "
        + "Turn on Settings › Agents › “Let agents make rooms”, then open a new tab in a project."

    /// create_room's arguments. A relative folder is read from `directory`
    /// (where the tool runs); a missing request id gets a new one.
    static func createArguments(title: String, template: String?, folder: String?, brief: String?,
                                requestID: String?, directory: String) -> [String: Any] {
        var arguments: [String: Any] = ["title": title, "requestId": requestID ?? UUID().uuidString]
        arguments["template"] = template
        arguments["brief"] = brief
        if let folder {
            let base = URL(fileURLWithPath: directory, isDirectory: true)
            arguments["folder"] = URL(fileURLWithPath: folder, relativeTo: base).standardizedFileURL.path
        }
        return arguments
    }

    /// Sends one request with this process's token; returns 2041's reply
    /// ({ok, result} or {ok: false, error}).
    static func call(_ op: iTermRoomAgentWire.Op, _ arguments: [String: Any],
                     environment: [String: String]) throws -> [String: Any] {
        guard let token = environment[iTermRoomAgentWire.tokenVariable], !token.isEmpty,
              let socket = environment[iTermRoomAgentWire.socketVariable], !socket.isEmpty else {
            throw CallError.notInTab
        }
        let request = iTermRoomAgentWire.request(id: UUID().uuidString, token: token, op: op, arguments: arguments)
        do {
            return try iTermRoomAgentWire.send(request, socketPath: socket)
        } catch let failure as iTermRoomAgentWire.Failure {
            throw CallError.unreachable(failure.message)
        } catch {
            throw CallError.unreachable(error.localizedDescription)
        }
    }

    /// "code: message" from a refusal.
    static func refusal(_ reply: [String: Any]) -> String {
        let error = reply["error"] as? [String: Any]
        return "\(error?["code"] as? String ?? "failed"): \(error?["message"] as? String ?? "Sumi refused the request.")"
    }
}
