// Phase 0 of the Electron decision (docs/plans/2026-12-16-sumi-electron.md):
// what an app costs, measured from outside it, read-only.
//
//   xcrun swiftc -O tools/sumi-measure.swift -o /tmp/sumi-measure
//
//   sumi-measure launch <app> <marker> [args…]
//       Opens <app> in the background (`open -g -n <app> --args args…`) and
//       prints, as JSON, the new process's id, when `open` was run, when the
//       process started, and when its first window was on screen (wall-clock
//       milliseconds). <marker> is an argument only the new instance has.
//
//   sumi-measure family <pid> [cpu-seconds]
//       Every process <pid> answers for: the ones macOS holds it responsible
//       for (WebKit's and Electron's helpers) and its descendants (the agent
//       host and its agents). Memory is the footprint Activity Monitor shows.
//       With cpu-seconds, CPU is sampled over that long. Prints JSON.

import AppKit
import Darwin

// MARK: - Processes

typealias ResponsibleFn = @convention(c) (pid_t) -> pid_t
let responsible: ResponsibleFn? = {
    guard let symbol = dlsym(dlopen(nil, RTLD_NOW), "responsibility_get_pid_responsible_for_pid") else {
        return nil
    }
    return unsafeBitCast(symbol, to: ResponsibleFn.self)
}()

func allPIDs() -> [pid_t] {
    var count = proc_listallpids(nil, 0)
    var pids = [pid_t](repeating: 0, count: Int(count) + 256)
    count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
    return pids.prefix(Int(max(count, 0))).filter { $0 > 0 }
}

func kinfo(_ pid: pid_t) -> kinfo_proc? {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else {
        return nil
    }
    return info
}

func parent(_ pid: pid_t) -> pid_t? {
    kinfo(pid)?.kp_eproc.e_ppid
}

/// When the process started, in wall-clock milliseconds.
func startMS(_ pid: pid_t) -> Double? {
    guard let tv = kinfo(pid)?.kp_proc.p_un.__p_starttime else {
        return nil
    }
    return Double(tv.tv_sec) * 1000 + Double(tv.tv_usec) / 1000
}

func path(_ pid: pid_t) -> String {
    var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else {
        return ""
    }
    return String(cString: buffer)
}

func arguments(_ pid: pid_t) -> [String] {
    var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
    var size = 0
    guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else {
        return []
    }
    var buffer = [UInt8](repeating: 0, count: size)
    guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else {
        return []
    }
    let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
    var i = 4
    while i < size && buffer[i] != 0 { i += 1 }  // the executable's path
    while i < size && buffer[i] == 0 { i += 1 }
    var result: [String] = []
    while i < size && result.count < argc {
        let start = i
        while i < size && buffer[i] != 0 { i += 1 }
        result.append(String(decoding: buffer[start..<i], as: UTF8.self))
        i += 1
    }
    return result
}

struct Usage {
    var footprint: UInt64
    var cpuNanoseconds: UInt64
}

let timebase: mach_timebase_info_data_t = {
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    return info
}()

func usage(_ pid: pid_t) -> Usage? {
    var info = rusage_info_v4()
    let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
            proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
        }
    }
    guard status == 0 else {
        return nil
    }
    // On Apple silicon these are in Mach time units.
    let ticks = info.ri_user_time + info.ri_system_time
    return Usage(footprint: info.ri_phys_footprint,
                 cpuNanoseconds: ticks * UInt64(timebase.numer) / UInt64(timebase.denom))
}

/// What a process is, by its executable.
func kind(_ pid: pid_t, root: pid_t) -> String {
    if pid == root {
        return "app"
    }
    let p = path(pid)
    let name = (p as NSString).lastPathComponent
    if name.hasPrefix("com.apple.WebKit.") {
        return "webkit." + name.dropFirst("com.apple.WebKit.".count).lowercased()
    }
    if name.contains(" Helper") {
        // Electron's helpers say what they are in their --type argument.
        let args = arguments(pid)
        let type = args.first { $0.hasPrefix("--type=") }.map { String($0.dropFirst("--type=".count)) } ?? "main-helper"
        let sub = args.first { $0.hasPrefix("--utility-sub-type=") }.map { String($0.dropFirst("--utility-sub-type=".count)) }
        return "electron." + type + (sub.map { "." + $0 } ?? "")
    }
    if name == "node" || name.hasPrefix("node") {
        // A Node process is named by what it runs: the agent host, or the
        // script (a renamed argv[0] such as Twin-Sparrow's `pi`, else argv[1]).
        let args = arguments(pid)
        if args.joined(separator: " ").contains("agent-host") {
            return "agent-host"
        }
        let first = ((args.first ?? "") as NSString).lastPathComponent
        if !first.isEmpty && !first.hasPrefix("node") {
            return "node:" + first
        }
        let script = args.dropFirst().first { !$0.hasPrefix("-") }.map { ($0 as NSString).lastPathComponent } ?? ""
        return script.isEmpty ? "node" : "node:" + script
    }
    return name.isEmpty ? "unknown" : name
}

func family(of root: pid_t) -> [pid_t] {
    let pids = allPIDs()
    var parents: [pid_t: pid_t] = [:]
    for pid in pids {
        parents[pid] = parent(pid)
    }
    func descends(_ pid: pid_t) -> Bool {
        var current = pid
        var hops = 0
        while let up = parents[current], up > 1, hops < 64 {
            if up == root {
                return true
            }
            current = up
            hops += 1
        }
        return false
    }
    return pids.filter { pid in
        pid == root || responsible?(pid) == root || descends(pid)
    }.sorted()
}

// MARK: - Windows

/// Whether <pid> has a document-sized window: on screen, or anywhere (another
/// Space, or behind a full-screen app).
func hasWindow(_ pid: pid_t, onScreen: Bool) -> Bool {
    guard let list = CGWindowListCopyWindowInfo(onScreen ? [.optionOnScreenOnly] : [.optionAll], kCGNullWindowID) as? [[String: Any]] else {
        return false
    }
    return list.contains { window in
        guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
              (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
              let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else {
            return false
        }
        return (bounds["Width"] ?? 0) > 200 && (bounds["Height"] ?? 0) > 200
    }
}

func nowMS() -> Double {
    Date().timeIntervalSince1970 * 1000
}

func printJSON(_ object: Any) {
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: data, as: UTF8.self))
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

// MARK: - Commands

let argv = CommandLine.arguments
guard argv.count >= 2 else {
    fail("usage: sumi-measure launch <app> <marker> [args…] | family <pid> [cpu-seconds]")
}

switch argv[1] {
case "launch":
    guard argv.count >= 4 else {
        fail("usage: sumi-measure launch <app> <marker> [args…]")
    }
    let app = argv[2]
    let marker = argv[3]
    let executable = (app as NSString).appendingPathComponent("Contents/MacOS/")
    let before = Set(allPIDs())
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", "-n", app, "--args"] + Array(argv[4...])
    let openedAt = nowMS()
    try! open.run()
    var found: pid_t?
    let deadline = openedAt + 60_000
    while found == nil && nowMS() < deadline {
        found = allPIDs().first { pid in
            !before.contains(pid) && path(pid).hasPrefix(executable) && arguments(pid).contains(marker)
        }
        if found == nil {
            usleep(2_000)
        }
    }
    guard let pid = found else {
        fail("no new process with \(marker) within a minute")
    }
    var windowAt: Double?
    var onScreenAt: Double?
    let windowDeadline = nowMS() + 30_000
    while onScreenAt == nil && nowMS() < windowDeadline {
        if windowAt == nil && hasWindow(pid, onScreen: false) {
            windowAt = nowMS()
        }
        if hasWindow(pid, onScreen: true) {
            onScreenAt = nowMS()
            windowAt = windowAt ?? onScreenAt
        } else {
            usleep(2_000)
        }
    }
    printJSON(["pid": pid,
               "opened_ms": openedAt,
               "started_ms": startMS(pid).map { $0 as Any } ?? NSNull(),
               "window_ms": windowAt.map { $0 as Any } ?? NSNull(),
               "on_screen_ms": onScreenAt.map { $0 as Any } ?? NSNull()])

case "family":
    guard argv.count >= 3, let root = pid_t(argv[2]) else {
        fail("usage: sumi-measure family <pid> [cpu-seconds]")
    }
    guard responsible != nil else {
        fail("this macOS doesn't say which app a process belongs to")
    }
    let seconds = argv.count >= 4 ? Double(argv[3]) ?? 0 : 0
    let members = family(of: root)
    let first = Dictionary(uniqueKeysWithValues: members.compactMap { pid in usage(pid).map { (pid, $0) } })
    if seconds > 0 {
        usleep(useconds_t(seconds * 1_000_000))
    }
    var rows: [[String: Any]] = []
    var totals: [String: [String: Double]] = [:]
    for pid in members {
        guard let now = usage(pid) else {
            continue
        }
        let k = kind(pid, root: root)
        let megabytes = Double(now.footprint) / 1_048_576
        var row: [String: Any] = ["pid": pid, "kind": k, "name": (path(pid) as NSString).lastPathComponent, "footprint_mb": (megabytes * 10).rounded() / 10]
        var total = totals[k] ?? ["count": 0, "footprint_mb": 0]
        total["count"]! += 1
        total["footprint_mb"]! += megabytes
        if seconds > 0, let then = first[pid] {
            let percent = Double(now.cpuNanoseconds &- then.cpuNanoseconds) / (seconds * 1e9) * 100
            row["cpu_percent"] = (percent * 10).rounded() / 10
            total["cpu_percent", default: 0] += percent
        }
        rows.append(row)
        totals[k] = total
    }
    let rounded = totals.mapValues { $0.mapValues { ($0 * 10).rounded() / 10 } }
    let sum = rows.reduce(0) { $0 + ($1["footprint_mb"] as! Double) }
    printJSON(["pid": root,
               "measured_ms": nowMS(),
               "cpu_seconds": seconds,
               "processes": rows,
               "by_kind": rounded,
               "total_footprint_mb": (sum * 10).rounded() / 10,
               "total_processes": rows.count])

default:
    fail("unknown command \(argv[1])")
}
