//
//  iTermSessionLibraryIndexSource.swift
//  2041
//
//  Reads Twin-Sparrow's session index (~/.twin-sparrow/agent/session-library.json)
//  for the Library, off the main thread. The file is Twin-Sparrow's: 2041 only
//  reads it. A Library being shown observes it; while anyone observes, a watch
//  on its folder re-reads it after each atomic replace (Twin-Sparrow writes a
//  temporary file and renames it over the index).
//

import Foundation

/// The index as one read found it. Only what native can know is decided here
/// (present, readable, within bounds); the page validates the content.
@objc(iTermSessionLibrarySnapshot)
final class iTermSessionLibrarySnapshot: NSObject {
    /// "ready", "missing" or "unreadable".
    @objc let state: String
    /// The index text, when ready.
    @objc let indexText: String?
    /// Why it could not be read, when unreadable.
    @objc let reason: String?

    init(state: String, indexText: String? = nil, reason: String? = nil) {
        self.state = state
        self.indexText = indexText
        self.reason = reason
    }
}

@objc(iTermSessionLibraryIndexSource)
final class iTermSessionLibraryIndexSource: NSObject {
    @objc static let shared = iTermSessionLibraryIndexSource(indexURL: defaultIndexURL())

    /// Twin-Sparrow's agent folder unless the NoSyncAurelianTwinSparrowAgentDir
    /// default names another (as Twin-Sparrow's own TWIN-SPARROW_CODING_AGENT_DIR does).
    @objc static func defaultIndexURL() -> URL {
        let override = iTermUserDefaults.userDefaults().string(forKey: "NoSyncAurelianTwinSparrowAgentDir") ?? ""
        let agentDir = override.isEmpty
            ? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".twin-sparrow/agent")
            : URL(fileURLWithPath: (override as NSString).expandingTildeInPath)
        return agentDir.appendingPathComponent("session-library.json")
    }

    /// The real index is about 2 MB for 1,700 arcs; past this something is wrong.
    static let maximumBytes = 64 * 1024 * 1024
    /// One write is a temporary file, a rename and a lock file: settle first.
    private static let settleDelay: DispatchTimeInterval = .milliseconds(250)

    private struct Stamp: Equatable {
        let inode: UInt64
        let size: Int64
        let modifiedSeconds: Int
        let modifiedNanoseconds: Int
    }

    let indexURL: URL
    private let queue = DispatchQueue(label: "com.aurelian.session-library-index", qos: .utility)

    // Main thread only.
    private var observers: [UUID: (iTermSessionLibrarySnapshot) -> Void] = [:]

    // `queue` only.
    private var watcher: DispatchSourceFileSystemObject?
    private var pendingRead: DispatchWorkItem?
    private var lastStamp: Stamp?

    init(indexURL: URL) {
        self.indexURL = indexURL
    }

    /// Calls `onChange` on the main thread with the index as it is now, and
    /// again after each change, until the returned token is removed.
    @objc func addObserver(_ onChange: @escaping (iTermSessionLibrarySnapshot) -> Void) -> NSUUID {
        dispatchPrecondition(condition: .onQueue(.main))
        let token = UUID()
        let firstObserver = observers.isEmpty
        observers[token] = onChange
        queue.async { [weak self] in
            guard let self else { return }
            if firstObserver {
                self.startWatching()
            }
            // A Library just shown always gets a fresh read, changed or not.
            self.lastStamp = nil
            self.readNow()
        }
        return token as NSUUID
    }

    @objc func removeObserver(_ token: NSUUID) {
        dispatchPrecondition(condition: .onQueue(.main))
        observers[token as UUID] = nil
        if observers.isEmpty {
            queue.async { [weak self] in
                self?.stopWatching()
            }
        }
    }

    // MARK: - Reading (on `queue`)

    private func readNow() {
        dispatchPrecondition(condition: .onQueue(queue))
        var info = stat()
        guard stat(indexURL.path, &info) == 0 else {
            let error = errno
            lastStamp = nil
            deliver(error == ENOENT
                    ? iTermSessionLibrarySnapshot(state: "missing")
                    : iTermSessionLibrarySnapshot(state: "unreadable", reason: String(cString: strerror(error))))
            return
        }
        let stamp = Stamp(inode: UInt64(info.st_ino),
                          size: Int64(info.st_size),
                          modifiedSeconds: Int(info.st_mtimespec.tv_sec),
                          modifiedNanoseconds: Int(info.st_mtimespec.tv_nsec))
        if stamp == lastStamp {
            return
        }
        // A replace between the stat and the read leaves an older stamp here;
        // the replace's own event then sees a different stamp and reads again.
        lastStamp = stamp
        guard stamp.size <= Int64(Self.maximumBytes) else {
            deliver(iTermSessionLibrarySnapshot(state: "unreadable", reason: "it is larger than 64 MB"))
            return
        }
        do {
            let data = try Data(contentsOf: indexURL)
            guard let text = String(data: data, encoding: .utf8) else {
                deliver(iTermSessionLibrarySnapshot(state: "unreadable", reason: "it is not UTF-8 text"))
                return
            }
            deliver(iTermSessionLibrarySnapshot(state: "ready", indexText: text))
        } catch {
            lastStamp = nil
            deliver(iTermSessionLibrarySnapshot(state: "unreadable", reason: error.localizedDescription))
        }
    }

    private func deliver(_ snapshot: iTermSessionLibrarySnapshot) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            for onChange in self.observers.values {
                onChange(snapshot)
            }
        }
    }

    // MARK: - Watching (on `queue`)

    /// Watches the index's folder, not the file: the file is replaced, so a
    /// watch on it would follow the old one. Without the folder there is
    /// nothing to watch; the next time the Library is shown reads again.
    private func startWatching() {
        dispatchPrecondition(condition: .onQueue(queue))
        guard watcher == nil else { return }
        let folder = indexURL.deletingLastPathComponent().path
        let descriptor = open(folder, O_EVTONLY)
        guard descriptor >= 0 else {
            DLog("Library: cannot watch \(folder): \(String(cString: strerror(errno)))")
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
                                                               eventMask: [.write, .rename, .delete, .link],
                                                               queue: queue)
        source.setEventHandler { [weak self] in
            self?.scheduleRead()
        }
        source.setCancelHandler {
            close(descriptor)
        }
        source.resume()
        watcher = source
    }

    private func stopWatching() {
        dispatchPrecondition(condition: .onQueue(queue))
        pendingRead?.cancel()
        pendingRead = nil
        watcher?.cancel()
        watcher = nil
        lastStamp = nil
    }

    private func scheduleRead() {
        dispatchPrecondition(condition: .onQueue(queue))
        pendingRead?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.pendingRead = nil
            self?.readNow()
        }
        pendingRead = work
        queue.asyncAfter(deadline: .now() + Self.settleDelay, execute: work)
    }
}
