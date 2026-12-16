//
//  iTermMcpSignInModel.swift
//  2041
//
//  MCP sign-in as a setting (Settings › Plugins & MCP): what Twin-Sparrow's
//  `twin-sparrow mcp status|login|logout --json` says, read into states a row
//  can show. Twin-Sparrow stays the only reader and writer of its tokens; 2041
//  sees names and states, never a token.
//
//  Foundation only: tested on its own (tests/aurelian_mcp_sign_in_native.swift).
//

import Foundation

enum iTermMcpSignInState: Equatable {
    /// Not known yet: the first status has not come back.
    case checking
    /// A stdio server: it runs on this Mac and has no sign-in.
    case local
    /// A server configured with a header key.
    case key
    case signedIn
    /// Not signed in, and not probed.
    case signedOut
    case needsSignIn
    /// Lets Twin-Sparrow in without a sign-in.
    case open
    case unreachable(String)
    /// `login` is running: the browser has the link.
    case signingIn
    case failed(String)

    /// Whether the row offers Sign In….
    var offersSignIn: Bool {
        switch self {
        case .signedOut, .needsSignIn, .failed: return true
        default: return false
        }
    }

    /// What the row shows beside its button, in a few words.
    var meta: String {
        switch self {
        case .checking: return "checking…"
        case .local, .key, .open: return "listed"
        case .signedIn: return "signed in"
        case .signedOut: return "not signed in"
        case .needsSignIn: return "needs sign-in"
        case .unreachable: return "unreachable"
        case .signingIn: return "waiting for the browser…"
        case .failed: return "sign-in failed"
        }
    }
}

extension iTermMcpSignInState {
    /// A server an agent can use now: signed in, or one that needs no sign-in.
    var isConnected: Bool {
        switch self {
        case .signedIn, .local, .key, .open:
            return true
        default:
            return false
        }
    }
}

/// Whether an empty chat offers Connect your tools (plan 2026-12-15 §1): only
/// while no MCP server can be used. Nil until that is known (no status yet, or
/// a server still being checked), so the line never shows and then vanishes.
func iTermMcpShowsConnectYourTools(_ states: [String: iTermMcpSignInState], statusKnown: Bool) -> Bool? {
    guard statusKnown else {
        return nil
    }
    if states.values.contains(where: { $0.isConnected }) {
        return false
    }
    if states.values.contains(.checking) {
        return nil
    }
    return true
}

/// One line of `login --json`.
enum iTermMcpSignInEvent: Equatable {
    case authorize(URL)
    case signedIn(tools: Int)
    case ready
    case signedOut
    case timedOut
    case failed(String)
}

enum iTermMcpSignInModel {
    static let maxMessageLength = 300

    /// `status --json`: `{"servers": [{name, type, auth, detail?}]}`. Nil when
    /// the output is not that.
    static func states(fromStatus data: Data) -> [String: iTermMcpSignInState]? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let servers = object["servers"] as? [[String: Any]] else {
            return nil
        }
        var states: [String: iTermMcpSignInState] = [:]
        for server in servers {
            guard let name = server["name"] as? String, !name.isEmpty,
                  let auth = server["auth"] as? String else {
                continue
            }
            let detail = clipped(server["detail"] as? String ?? "")
            switch auth {
            case "local": states[name] = .local
            case "key": states[name] = .key
            case "signed-in": states[name] = .signedIn
            case "signed-out": states[name] = .signedOut
            case "needs-sign-in": states[name] = .needsSignIn
            case "open": states[name] = .open
            case "unreachable": states[name] = .unreachable(detail)
            default: continue
            }
        }
        return states
    }

    /// One line of `login --json` or `logout --json`; nil for anything else.
    static func event(fromLine line: Substring) -> iTermMcpSignInEvent? {
        guard let data = line.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let name = object["event"] as? String else {
            return nil
        }
        switch name {
        case "authorize":
            return (object["url"] as? String).flatMap(authorizationURL).map { .authorize($0) }
        case "signed-in":
            return .signedIn(tools: object["tools"] as? Int ?? 0)
        case "ready":
            return .ready
        case "signed-out":
            return .signedOut
        case "timed-out":
            return .timedOut
        case "failed":
            return .failed(clipped(object["message"] as? String ?? "Twin-Sparrow could not sign in."))
        default:
            return nil
        }
    }

    /// The sign-in link, only if it is one to open in a browser: https, or
    /// http to this Mac. Anything else (file:, a script, a custom scheme) is
    /// refused rather than opened.
    static func authorizationURL(_ text: String) -> URL? {
        guard text.count <= 8192, let url = URL(string: text), let host = url.host, !host.isEmpty,
              let scheme = url.scheme?.lowercased() else {
            return nil
        }
        if scheme == "https" {
            return url
        }
        if scheme == "http", ["127.0.0.1", "localhost", "::1", "[::1]"].contains(host.lowercased()) {
            return url
        }
        return nil
    }

    /// A server name `login`/`logout` may be given: what `.mcp.json` keys look
    /// like, and never an option.
    static func isServerName(_ name: String) -> Bool {
        guard (1...64).contains(name.count), !name.hasPrefix("-") else {
            return false
        }
        return name.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.contains($0) || "-_.".unicodeScalars.contains($0)
        }
    }

    static func clipped(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.count > maxMessageLength ? String(line.prefix(maxMessageLength)) + "…" : line
    }
}
