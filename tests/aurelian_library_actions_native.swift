// Run from the repo root:
// xcrun swiftc -swift-version 5 -parse-as-library \
//   sources/Browser/Library/iTermSessionLibraryActions.swift \
//   tests/aurelian_library_actions_native.swift -o /tmp/aurelian-library-actions-test \
//   && /tmp/aurelian-library-actions-test
//
// The Library's trust boundary (plan P5 slice 3): which paths the page may
// name, what its text becomes, and how Twin-Sparrow's CLI is called and read.
// Everything happens in a temporary folder with a stand-in CLI; nothing reads
// or writes ~/.twin-sparrow.
import Foundation

// Stand-ins for the app: its defaults (iTermUserDefaults, which honours -suite;
// standard here), the index's folder, read as the real source reads it, and logging.
final class iTermUserDefaults {
    static func userDefaults() -> UserDefaults {
        return UserDefaults.standard
    }
}

final class iTermSessionLibraryIndexSource {
    static func defaultIndexURL() -> URL {
        let folder = iTermUserDefaults.userDefaults().string(forKey: "NoSyncAurelianTwinSparrowAgentDir") ?? ""
        return URL(fileURLWithPath: folder).appendingPathComponent("session-library.json")
    }
}

func DLog(_ messageBlock: @autoclosure () -> String, file: String = #file, line: Int = #line, function: String = #function) {}
func XLog(_ messageBlock: @autoclosure () -> String, file: String = #file, line: Int = #line, function: String = #function) {}

@main
struct LibraryActionsTest {
    typealias A = iTermSessionLibraryActions
    static var failures = 0

    static func check(_ ok: Bool, _ what: String) {
        print("\(ok ? "ok" : "FAIL") - \(what)")
        if !ok { failures += 1 }
    }

    static func waitMain(_ body: (@escaping () -> Void) -> Void) {
        var done = false
        body { done = true }
        while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    }

    static func write(_ text: String, _ path: String) {
        try! text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    static func main() {
        let fm = FileManager.default
        // The temporary folder's real path, /private/var/…, on purpose: a path must come back spelled as sent.
        guard let real = realpath(NSTemporaryDirectory(), nil) else { fatalError("no temporary folder") }
        let root = (String(cString: real) as NSString).appendingPathComponent("aurelian-library-actions-\(getpid())")
        free(real)
        let agent = "\(root)/agent"
        for folder in ["agent/sessions/--p--/sub", "agent/sessions/--p--/dir.jsonl", "agent/sessions-removed/--p--", "work", "outside"] {
            try! fm.createDirectory(atPath: "\(root)/\(folder)", withIntermediateDirectories: true)
        }
        let live = "\(agent)/sessions/--p--/a.jsonl"
        let held = "\(agent)/sessions-removed/--p--/b.jsonl"
        write("{\"type\":\"session\",\"id\":\"a\",\"cwd\":\"\(root)/work\"}\n{\"type\":\"message\"}\n", live)
        write("{\"type\":\"session\",\"id\":\"b\",\"cwd\":\"/\"}\n", held)
        write("{\"type\":\"session\",\"id\":\"g\",\"cwd\":\"\(root)/nowhere\"}\n", "\(agent)/sessions/--p--/gone.jsonl")
        write("{\"type\":\"message\"}\n", "\(agent)/sessions/--p--/noheader.jsonl")
        for stray in ["sessions/--p--/sub/c.jsonl", "sessions/a.jsonl", "sessions/--p--/a.txt"] {
            write("x\n", "\(agent)/\(stray)")
        }
        write("x\n", "\(root)/outside/x.jsonl")
        try! fm.createSymbolicLink(atPath: "\(agent)/sessions/evil", withDestinationPath: "\(root)/outside")
        try! fm.createSymbolicLink(atPath: "\(agent)/sessions/--p--/link.jsonl", withDestinationPath: "/etc/hosts")
        // The stand-in CLI records how it was called, then answers as the mode file says.
        let cli = "\(root)/fake-cli"
        write("""
        #!/bin/bash
        { printf 'argv='; printf '%s|' "$@"; printf '\\n'; printf 'agentdir='; env | sed -n 's/^TWIN-SPARROW_CODING_AGENT_DIR=//p'; echo "home=$HOME"; echo "path=$PATH"; } > '\(root)/calls'
        case "$(cat '\(root)/mode')" in
          remove-ok) echo '{"ok":[{"ref":"r","id":"a","from":"f","to":"/held/a.jsonl"}],"failed":[],"indexWritten":true}' ;;
          remove-batch) echo '{"ok":[{"ref":"r","id":"a","from":"f","to":"/held/a.jsonl"},{"ref":"s","id":"b","from":"g","to":"/held/b.jsonl"}],"failed":[],"indexWritten":true}' ;;
          remove-partial) echo '{"ok":[{"ref":"r","id":"a","from":"f","to":"/held/a.jsonl"}],"failed":[{"ref":"s","reason":"open in a running TUI (pid 42)"}],"indexWritten":true}'; exit 1 ;;
          refused-many) echo '{"ok":[],"failed":[{"ref":"r","reason":"no such file"},{"ref":"s","reason":"no such file"}],"indexWritten":true}'; exit 1 ;;
          purge-empty) echo '{"ok":[],"failed":[],"indexWritten":true}' ;;
          no-lists) echo '{"done":true}' ;;
          rename-ok) echo '{"ok":[{"ref":"r","id":"a","path":"p"}],"failed":[],"indexWritten":true}' ;;
          refused) echo '{"ok":[],"failed":[{"ref":"r","reason":"open in a running TUI (pid 42)"}],"indexWritten":true}'; exit 1 ;;
          usage) echo 'library note needs an id and text' >&2; echo 'Usage: ...' >&2; exit 2 ;;
          garbled) echo 'not json' ;;
          silent-fail) exit 3 ;;
        esac
        """, cli)
        try! fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cli)
        // In memory only: nothing lands in a preferences file.
        iTermUserDefaults.userDefaults().register(defaults: ["NoSyncAurelianTwinSparrowAgentDir": agent, "NoSyncAurelianTwinSparrowCLI": cli])

        // Paths: only <sessions>/<folder>/<file>.jsonl regular files (or the holding folder's, for a restore).
        check(live.hasPrefix("/private/") && A.validatedArcPath(live, held: false) == live, "a session file comes back exactly as sent, /private and all")
        check(A.validatedArcPath(held, held: true) == held, "a held one is accepted for a restore")
        check(A.validatedArcPath(held, held: false) == nil, "a held one is not a live one")
        check(A.validatedArcPath(live, held: true) == nil, "a live one is not a held one")
        check(A.validatedArcPath("\(agent)/sessions/--p--/../--p--/a.jsonl", held: false) == nil, "dot segments are refused, even harmless ones")
        check(A.validatedArcPath("\(agent)/sessions/--p--/./a.jsonl", held: false) == nil, "a dot is refused")
        check(A.validatedArcPath("\(agent)/sessions//--p--/a.jsonl", held: false) == nil, "a doubled slash is refused")
        check(A.validatedArcPath("\(agent)/sessions/--p--/../../../outside/x.jsonl", held: false) == nil, "climbing out is refused")
        check(A.validatedArcPath("\(agent)/sessions/evil/x.jsonl", held: false) == nil, "a folder linked outside is refused")
        check(A.validatedArcPath("\(agent)/sessions/--p--/link.jsonl", held: false) == nil, "a linked file is refused")
        check(A.validatedArcPath("\(agent)/sessions/--p--/sub/c.jsonl", held: false) == nil, "a file one folder too deep is refused")
        check(A.validatedArcPath("\(agent)/sessions/a.jsonl", held: false) == nil, "a file directly in sessions is refused")
        check(A.validatedArcPath("\(agent)/sessions/--p--/missing.jsonl", held: false) == nil, "a missing file is refused")
        check(A.validatedArcPath("\(agent)/sessions/--p--/dir.jsonl", held: false) == nil, "a folder named .jsonl is refused")
        check(A.validatedArcPath("\(agent)/sessions/--p--/a.txt", held: false) == nil, "only .jsonl")
        check(A.validatedArcPath("sessions/--p--/a.jsonl", held: false) == nil, "only absolute paths")
        check(A.validatedArcPath("\(agent)/sessions/--p--/a\u{0}.jsonl", held: false) == nil, "no NUL")
        check(A.validatedArcPath(42, held: false) == nil, "only strings")

        // Text: one line, trimmed, within the limit; emoji joins survive.
        check(A.cleanedText("  a\nb\tc\u{2028}d\u{1B}[31m  ", limit: 200) == "a b c d [31m", "controls and breaks become spaces, then trimmed")
        check(A.cleanedText("👩‍💻 fix", limit: 200) == "👩‍💻 fix", "a joined emoji keeps its joiner")
        check(A.cleanedText(String(repeating: "é", count: 250), limit: 200)?.count == 200, "at most the limit, in characters")
        check(A.cleanedText("   ", limit: 200) == "", "blank is empty: it clears")
        check(A.cleanedText(nil, limit: 200) == nil && A.cleanedText(7, limit: 200) == nil, "only strings")

        // The header's folder, when it still exists.
        waitMain { done in A.shared.readFolder(ofSessionAtPath: live) { check($0 == "\(root)/work", "the header's cwd"); done() } }
        waitMain { done in A.shared.readFolder(ofSessionAtPath: "\(agent)/sessions/--p--/gone.jsonl") { check($0 == nil, "a folder that is gone is nil"); done() } }
        waitMain { done in A.shared.readFolder(ofSessionAtPath: "\(agent)/sessions/--p--/noheader.jsonl") { check($0 == nil, "no session header, no folder"); done() } }

        // The CLI: argv, never a shell; its report read back plainly.
        func run(_ mode: String, _ verb: String, _ arguments: [String]) -> (ok: Bool, message: String, held: [String]) {
            write(mode, "\(root)/mode")
            var result = (ok: false, message: "", held: [String]())
            waitMain { done in A.shared.perform(verb: verb, arguments: arguments) { result = ($0, $1, $2); done() } }
            return result
        }
        func calls() -> String { (try? String(contentsOfFile: "\(root)/calls", encoding: .utf8)) ?? "" }
        let removed = run("remove-ok", "remove", [live])
        check(removed.ok && removed.held == ["/held/a.jsonl"] && removed.message == "", "a removal reports where it is held")
        check(calls().contains("argv=library|remove|--json|--|\(live)|\n"), "argv is library remove --json -- <path>")
        check(calls().contains("agentdir=\(agent)\n"), "the CLI is told the Library's agent folder")
        check(calls().contains("home=\(NSHomeDirectory())\n"), "and HOME")
        check(!calls().contains("path=\n"), "and a PATH")
        let hostile = "it's $(touch \(root)/pwned); `id` \"x\""
        let named = run("rename-ok", "rename", [live, hostile])
        check(named.ok && named.held.isEmpty, "a rename reports no held path")
        check(!fm.fileExists(atPath: "\(root)/pwned"), "a name is an argument, never shell text")
        check(calls().contains("|\(hostile)|"), "and arrives exactly as given")
        let cleared = run("rename-ok", "rename", [live, ""])
        check(cleared.ok && calls().contains("argv=library|rename|--json|--|\(live)||"), "an empty name is passed, so it clears")
        let refused = run("refused", "remove", [live])
        check(!refused.ok && refused.message == "Could not remove it: open in a running TUI (pid 42).", "a refusal is said in the CLI's words")
        let usage = run("usage", "note", [live, "x"])
        check(!usage.ok && usage.message == "library note needs an id and text", "a usage error says its first line")
        let garbled = run("garbled", "restore", [held])
        check(!garbled.ok && garbled.message == "twin-sparrow library restore exited with status 0.", "output that is not a report is not a success")
        let silent = run("silent-fail", "remove", [live])
        check(!silent.ok && silent.message == "twin-sparrow library remove exited with status 3.", "a silent failure names its status")

        // Tidy's batch: every path in one argv, every held path back.
        let batch = run("remove-batch", "remove", [live, "\(agent)/sessions/--p--/gone.jsonl"])
        check(batch.ok && batch.held == ["/held/a.jsonl", "/held/b.jsonl"], "a batch reports every held path")
        check(calls().contains("argv=library|remove|--json|--|\(live)|\(agent)/sessions/--p--/gone.jsonl|\n"), "one argv for the whole batch")
        let partial = run("remove-partial", "remove", [live, held])
        check(!partial.ok && partial.held == ["/held/a.jsonl"] && partial.message == "Removed 1; 1 could not be: open in a running TUI (pid 42).",
              "part of a batch: what moved can come back, and what did not is said")
        let none = run("refused-many", "remove", [live, held])
        check(!none.ok && none.held.isEmpty && none.message == "Could not remove 2 arcs: no such file.", "a batch that moved nothing says so")
        let empty = run("no-lists", "remove", [live])
        check(!empty.ok && empty.message == "twin-sparrow library remove exited with status 0.", "a report without its lists is not one")

        // The purge: nothing to move is done, and it runs at most once a day.
        let purged = run("purge-empty", "purge", [])
        check(purged.ok && purged.message == "", "a purge with nothing to move succeeds")
        check(calls().contains("argv=library|purge|--json|--|\n"), "argv is library purge --json --")
        let now = Date()
        check(A.purgeIsDue(last: nil, now: now), "due when it never ran")
        check(!A.purgeIsDue(last: now.addingTimeInterval(-3600), now: now), "not again within the day")
        check(A.purgeIsDue(last: now.addingTimeInterval(-25 * 3600), now: now), "due a day later")
        check(A.purgeIsDue(last: now.addingTimeInterval(3600), now: now), "due when the clock went back")

        try? fm.removeItem(atPath: root)
        print(failures == 0 ? "all passed" : "\(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
