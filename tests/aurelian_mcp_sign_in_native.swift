// Run from the repo root:
// xcrun swiftc -swift-version 5 -parse-as-library \
//   sources/Aurelian/Settings/iTermMcpSignInModel.swift \
//   tests/aurelian_mcp_sign_in_native.swift -o /tmp/aurelian-mcp-sign-in-test \
//   && /tmp/aurelian-mcp-sign-in-test
//
// MCP sign-in in Settings: what `twin-sparrow mcp status|login --json` says,
// read into the states a Plugins & MCP row shows, and the one link 2041 opens.
import Foundation

@main
struct McpSignInTest {
    static var passes = 0
    static var failures = 0

    static func check(_ condition: Bool, _ label: String, line: Int = #line) {
        if condition {
            passes += 1
        } else {
            failures += 1
            print("FAIL \(label) (line \(line))")
        }
    }

    typealias M = iTermMcpSignInModel

    static func main() {
        connectYourTools()
        status()
        events()
        links()
        names()
        rows()
        print("\(passes) passed, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    static func status() {
        let json = #"""
        {"servers":[
          {"name":"paper","type":"stdio","auth":"local"},
          {"name":"exa","type":"http","auth":"key"},
          {"name":"details","type":"http","auth":"signed-in"},
          {"name":"fresh","type":"http","auth":"signed-out"},
          {"name":"annnimate","type":"http","auth":"needs-sign-in"},
          {"name":"vgpu","type":"http","auth":"open"},
          {"name":"xi-lab","type":"http","auth":"unreachable","detail":"fetch failed\nsecond line"},
          {"name":"future","type":"http","auth":"something-new"},
          {"type":"http","auth":"open"}
        ]}
        """#
        let states = M.states(fromStatus: Data(json.utf8))
        check(states?["paper"] == .local && states?["exa"] == .key && states?["details"] == .signedIn,
              "local, key, signed in")
        check(states?["fresh"] == .signedOut && states?["annnimate"] == .needsSignIn && states?["vgpu"] == .open,
              "signed out, needs sign-in, open")
        check(states?["xi-lab"] == .unreachable("fetch failed"), "unreachable, with its reason's first line")
        check(states?["future"] == nil && states?.count == 7, "an unknown state or a nameless server is left out")
        check(M.states(fromStatus: Data("not json".utf8)) == nil, "output that isn't status is nil")
        check(M.states(fromStatus: Data(#"{"servers":"x"}"#.utf8)) == nil, "nor a status of the wrong shape")
    }

    static func events() {
        check(M.event(fromLine: #"{"event":"authorize","server":"a","url":"https://a.example/oauth/authorize?x=1"}"#)
              == .authorize(URL(string: "https://a.example/oauth/authorize?x=1")!), "authorize carries its link")
        check(M.event(fromLine: #"{"event":"authorize","url":"file:///etc/passwd"}"#) == nil,
              "an authorize line with a link not to open is no event")
        check(M.event(fromLine: #"{"event":"signed-in","server":"a","tools":12}"#) == .signedIn(tools: 12), "signed in")
        check(M.event(fromLine: #"{"event":"ready","server":"a","tools":3}"#) == .ready, "ready")
        check(M.event(fromLine: #"{"event":"signed-out","server":"a","had":true}"#) == .signedOut, "signed out")
        check(M.event(fromLine: #"{"event":"timed-out","server":"a"}"#) == .timedOut, "timed out")
        check(M.event(fromLine: #"{"event":"failed","server":"a","message":"denied\nstack trace"}"#) == .failed("denied"),
              "failed, with its message's first line")
        check(M.event(fromLine: "Open this link to sign in") == nil && M.event(fromLine: #"{"event":"other"}"#) == nil,
              "plain text and unknown events are ignored")
        let long = String(repeating: "x", count: 1000)
        if case .failed(let message)? = M.event(fromLine: Substring(#"{"event":"failed","message":""# + long + #""}"#)) {
            check(message.count == M.maxMessageLength + 1, "a long message is clipped")
        } else {
            check(false, "a long failure is still an event")
        }
    }

    static func links() {
        check(M.authorizationURL("https://xi-dsgn-lab-efmu.vercel.app/oauth/authorize?response_type=code") != nil, "https opens")
        check(M.authorizationURL("http://127.0.0.1:8790/oauth/authorize") != nil, "http to this Mac opens")
        check(M.authorizationURL("http://localhost:3000/authorize") != nil, "localhost too")
        check(M.authorizationURL("http://example.com/authorize") == nil, "plain http elsewhere does not")
        check(M.authorizationURL("file:///Applications/Calculator.app") == nil, "file: does not")
        check(M.authorizationURL("javascript:alert(1)") == nil, "javascript: does not")
        check(M.authorizationURL("x-apple-helpviewer://open") == nil, "a custom scheme does not")
        check(M.authorizationURL("https:///nohost") == nil, "a link without a host does not")
        check(M.authorizationURL("https://a.example/" + String(repeating: "a", count: 9000)) == nil, "nor an absurdly long one")
    }

    static func names() {
        for good in ["xi-lab-cloud", "rindler", "a.b_c-1"] {
            check(M.isServerName(good), "\(good) is a server name")
        }
        for bad in ["", "-x", "--json", "a b", "a;rm", "../x", "a/b", String(repeating: "n", count: 65)] {
            check(!M.isServerName(bad), "\(bad.debugDescription) is not a server name")
        }
    }

    static func rows() {
        check(iTermMcpSignInState.needsSignIn.offersSignIn && iTermMcpSignInState.signedOut.offersSignIn
              && iTermMcpSignInState.failed("x").offersSignIn, "sign in is offered when not signed in, or after a failure")
        check(!iTermMcpSignInState.signedIn.offersSignIn && !iTermMcpSignInState.signingIn.offersSignIn
              && !iTermMcpSignInState.local.offersSignIn && !iTermMcpSignInState.key.offersSignIn,
              "and not otherwise")
        check(iTermMcpSignInState.signedIn.meta == "signed in" && iTermMcpSignInState.needsSignIn.meta == "needs sign-in"
              && iTermMcpSignInState.signingIn.meta == "waiting for the browser…" && iTermMcpSignInState.key.meta == "listed",
              "each state's words")
    }

    // MARK: - Connect your tools (plan 2026-12-15 §1, Phase 7c)

    static func connectYourTools() {
        check(iTermMcpShowsConnectYourTools([:], statusKnown: false) == nil, "nothing known yet: not shown, so it never flashes")
        check(iTermMcpShowsConnectYourTools([:], statusKnown: true) == true, "no servers at all: shown")
        check(iTermMcpShowsConnectYourTools(["a": .signedOut, "b": .needsSignIn, "c": .failed("x"), "d": .unreachable("y")], statusKnown: true) == true,
              "none usable: shown")
        for usable: iTermMcpSignInState in [.signedIn, .local, .key, .open] {
            check(iTermMcpShowsConnectYourTools(["a": .signedOut, "b": usable], statusKnown: true) == false, "one usable (\(usable)): hidden")
        }
        check(iTermMcpShowsConnectYourTools(["a": .signedOut, "b": .checking], statusKnown: true) == nil, "one still checking: not yet known")
        check(iTermMcpShowsConnectYourTools(["a": .signingIn], statusKnown: true) == true, "a sign-in under way isn't yet usable")
    }
}
