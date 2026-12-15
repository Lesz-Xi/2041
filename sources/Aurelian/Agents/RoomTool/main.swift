//
//  main.swift
//  2041-room
//
//  Phase 4, agent control: the tool an agent in a 2041 tab runs to ask 2041
//  for a room, list its project's rooms, read a finding, or mark a room
//  finished. It reads the tab's socket and token from its environment
//  (iTermRoomAgentWire), sends one request, and prints the reply.
//
//  Exit status: 0 done, 2 usage, 3 not in a 2041 tab, 4 refused by 2041,
//  5 2041 could not be reached.
//

import Foundation

enum RoomTool {
    static let usage = """
    usage: 2041-room new --title TITLE [--template NAME] [--folder PATH]
                         [--brief TEXT | --brief-file PATH] [--request-id UUID] [--json]
           2041-room list [--json]
           2041-room read ROOM_ID FILE [--json]
           2041-room finish ROOM_ID [--json]

    Makes rooms in this tab's project only. --request-id makes a retry safe:
    the same id returns the same room. Archive and delete stay with Chief.
    """

    enum Exit: Int32 {
        case done = 0, usage = 2, notInTab = 3, refused = 4, unreachable = 5
    }

    static func fail(_ message: String, _ code: Exit) -> Never {
        FileHandle.standardError.write(Data("2041-room: \(message)\n".utf8))
        exit(code.rawValue)
    }

    static func run(_ arguments: [String], environment: [String: String]) -> Never {
        var words = arguments
        let json = words.contains("--json")
        words.removeAll { $0 == "--json" }
        guard let verb = words.first else {
            fail("\n" + usage, .usage)
        }
        words.removeFirst()
        if verb == "help" || verb == "--help" || verb == "-h" {
            print(usage)
            exit(Exit.done.rawValue)
        }

        let op: iTermRoomAgentWire.Op
        var args: [String: Any] = [:]
        switch verb {
        case "new":
            op = .createRoom
            var options = [String: String]()
            while let flag = words.first {
                words.removeFirst()
                guard ["--title", "--template", "--folder", "--brief", "--brief-file", "--request-id"].contains(flag),
                      let value = words.first else {
                    fail("unknown or incomplete option \(flag)\n" + usage, .usage)
                }
                words.removeFirst()
                options[flag] = value
            }
            guard let title = options["--title"] else {
                fail("new needs --title\n" + usage, .usage)
            }
            args["title"] = title
            args["requestId"] = options["--request-id"] ?? UUID().uuidString
            args["template"] = options["--template"]
            if let folder = options["--folder"] {
                args["folder"] = URL(fileURLWithPath: folder).standardizedFileURL.path
            }
            if let path = options["--brief-file"] {
                guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
                    fail("could not read \(path) as UTF-8 text", .usage)
                }
                args["brief"] = text
            } else if let text = options["--brief"] {
                args["brief"] = text
            }
        case "list":
            guard words.isEmpty else { fail("list takes no arguments\n" + usage, .usage) }
            op = .listRooms
        case "read":
            guard words.count == 2 else { fail("read takes ROOM_ID FILE\n" + usage, .usage) }
            op = .readRoomContext
            args = ["id": words[0], "file": words[1]]
        case "finish":
            guard words.count == 1 else { fail("finish takes ROOM_ID\n" + usage, .usage) }
            op = .finishRoom
            args = ["id": words[0]]
        default:
            fail("unknown command \(verb)\n" + usage, .usage)
        }

        guard let token = environment[iTermRoomAgentWire.tokenVariable], !token.isEmpty,
              let socket = environment[iTermRoomAgentWire.socketVariable], !socket.isEmpty else {
            fail("this is not a 2041 tab that may make rooms (no \(iTermRoomAgentWire.tokenVariable)). "
                 + "Turn on Settings › Agents › “Let agents make rooms”, then open a new tab in a project.", .notInTab)
        }
        let reply: [String: Any]
        do {
            reply = try iTermRoomAgentWire.send(iTermRoomAgentWire.request(id: UUID().uuidString, token: token, op: op, arguments: args),
                                                socketPath: socket)
        } catch let failure as iTermRoomAgentWire.Failure {
            fail(failure.message, .unreachable)
        } catch {
            fail(error.localizedDescription, .unreachable)
        }
        guard reply["ok"] as? Bool == true, let result = reply["result"] as? [String: Any] else {
            let error = reply["error"] as? [String: Any]
            fail("\(error?["code"] as? String ?? "failed"): \(error?["message"] as? String ?? "2041 refused the request.")", .refused)
        }
        if json {
            let data = (try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])) ?? Data()
            FileHandle.standardOutput.write(data)
            print()
            exit(Exit.done.rawValue)
        }
        switch op {
        case .createRoom:
            print("Made “\(result["title"] as? String ?? "")” (\(result["id"] as? String ?? ""))")
            print("  work in:  \(result["workPath"] as? String ?? "")")
            print("  findings: \(result["contextPath"] as? String ?? "")")
            if let branch = result["branch"] as? String {
                print("  branch:   \(branch)")
            }
        case .listRooms:
            let rooms = result["rooms"] as? [[String: Any]] ?? []
            if rooms.isEmpty {
                print("No rooms in this project.")
            }
            for room in rooms {
                let state = (room["finished"] as? Bool == true) ? "finished" : ((room["hasFinding"] as? Bool == true) ? "finding" : "open")
                print("\(room["id"] as? String ?? "")  \(state)  \(room["title"] as? String ?? "")  \(room["workPath"] as? String ?? "")")
            }
        case .readRoomContext:
            FileHandle.standardOutput.write(Data((result["text"] as? String ?? "").utf8))
        case .finishRoom:
            print("Finished \(result["id"] as? String ?? "")")
        }
        exit(Exit.done.rawValue)
    }
}

RoomTool.run(Array(CommandLine.arguments.dropFirst()), environment: ProcessInfo.processInfo.environment)
