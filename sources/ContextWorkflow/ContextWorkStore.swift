//
//  ContextWorkStore.swift
//  iTerm2SharedARC
//
//  Per-work append-only JSONL + atomic manifest. Single writer.
//  App-owned Application Support; never the project tree.
//

import Foundation

struct ContextWorkManifest: Codable, Equatable {
    var schemaVersion: Int
    var works: [Entry]

    struct Entry: Codable, Equatable {
        var workID: String
        var title: String
        var origin: ContextWorkOrigin
        var projectLocator: String?
        var sourceID: String
        var sessionID: String?
        var createdAt: Date
        var lastObservedAt: Date
        var fileName: String
    }

    static let empty = ContextWorkManifest(schemaVersion: 1, works: [])
}

final class ContextWorkStore {
    let rootURL: URL
    private let queue: DispatchQueue
    private var manifest: ContextWorkManifest
    private var eventsByWork: [ContextWorkID: [ContextWorkflowEvent]] = [:]

#if CONTEXT_LEGACY_STORAGE_PROBE
    // Disposable owned-fixture executable only; absent from ordinary app builds.
    enum ProbeBoundary: String { case beforeJSONL, afterJSONL, afterManifest }
    private var probeFault: ((ProbeBoundary) throws -> Void)?
    convenience init(rootURL: URL, probeFault: @escaping (ProbeBoundary) throws -> Void) {
        self.init(rootURL: rootURL)
        self.probeFault = probeFault // Set before this instance is handed to the probe.
    }
#endif

    init(rootURL: URL) {
        self.rootURL = rootURL
        self.queue = DispatchQueue(label: "com.iterm2.context-workflow-store")
        self.manifest = .empty
        try? FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        queue.sync {
            self.manifest = self.loadManifest()
        }
    }

    func loadAllEvents(workID: ContextWorkID) -> [ContextWorkflowEvent] {
        queue.sync {
            if let cached = eventsByWork[workID] {
                return cached
            }
            let loaded = loadJSONL(workID: workID)
            eventsByWork[workID] = loaded
            return loaded
        }
    }

    static let didAppendNotification = Notification.Name("iTermContextWorkStoreDidAppend")
    static let workIDUserInfoKey = "workID"

    static let appStore: ContextWorkStore = {
        let root: URL
        if let support = FileManager.default.applicationSupportDirectory() {
            root = URL(fileURLWithPath: support).appendingPathComponent("ContextWorkflow")
        } else {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("ContextWorkflow")
        }
        return ContextWorkStore(rootURL: root)
    }()

    @discardableResult
    func append(events: [ContextWorkflowEvent],
                title: String,
                origin: ContextWorkOrigin,
                projectLocator: String?,
                sourceID: ContextSourceID,
                sessionID: String? = nil) throws -> Int {
        let appended: Int = try queue.sync {
            guard let workID = events.first?.workID else { return 0 }
            var existing = eventsByWork[workID] ?? loadJSONL(workID: workID)
            let known = Set(existing.map { $0.eventID.rawValue })
            let newEvents = events.filter { !known.contains($0.eventID.rawValue) }
            existing.append(contentsOf: newEvents)
            eventsByWork[workID] = existing
#if CONTEXT_LEGACY_STORAGE_PROBE
            try probeFault?(.beforeJSONL)
#endif
            try writeJSONL(workID: workID, events: existing)
#if CONTEXT_LEGACY_STORAGE_PROBE
            try probeFault?(.afterJSONL)
#endif
            upsertManifest(workID: workID,
                           title: title,
                           origin: origin,
                           projectLocator: projectLocator,
                           sourceID: sourceID,
                           sessionID: sessionID,
                           lastObservedAt: existing.last?.receivedAt ?? Date())
            try writeManifest()
#if CONTEXT_LEGACY_STORAGE_PROBE
            try probeFault?(.afterManifest)
#endif
            return newEvents.count
        }
        if appended > 0, let workID = events.first?.workID {
            NotificationCenter.default.post(
                name: Self.didAppendNotification,
                object: self,
                userInfo: [Self.workIDUserInfoKey: workID.rawValue])
        }
        return appended
    }

    func forget(workID: ContextWorkID) throws {
        try queue.sync {
            eventsByWork[workID] = nil
            manifest.works.removeAll { $0.workID == workID.rawValue }
            let url = jsonlURL(workID: workID)
            try? FileManager.default.removeItem(at: url)
            try writeManifest()
        }
    }

    func works(matchingProjectLocator locator: String?) -> [ContextWorkManifest.Entry] {
        queue.sync {
            guard let locator, !locator.isEmpty else {
                return manifest.works
            }
            return manifest.works.filter { $0.projectLocator == locator }
        }
    }

    func allWorks() -> [ContextWorkManifest.Entry] {
        queue.sync { manifest.works }
    }

    private func jsonlURL(workID: ContextWorkID) -> URL {
        let safe = workID.rawValue.replacingOccurrences(of: "/", with: "_")
        return rootURL.appendingPathComponent("\(safe).jsonl")
    }

    private func manifestURL() -> URL {
        rootURL.appendingPathComponent("manifest.json")
    }

    private func loadManifest() -> ContextWorkManifest {
        let url = manifestURL()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url),
              let decoded = try? decoder.decode(ContextWorkManifest.self, from: data) else {
            return .empty
        }
        return decoded
    }

    private func writeManifest() throws {
        let data = try ContextWorkJSON.encode(manifest)
        let tmp = manifestURL().appendingPathExtension("tmp")
        try data.write(to: tmp, options: .atomic)
        let dest = manifestURL()
        if FileManager.default.fileExists(atPath: dest.path) {
            _ = try FileManager.default.replaceItemAt(dest, withItemAt: tmp)
        } else {
            try FileManager.default.moveItem(at: tmp, to: dest)
        }
    }

    private func loadJSONL(workID: ContextWorkID) -> [ContextWorkflowEvent] {
        let url = jsonlURL(workID: workID)
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var events: [ContextWorkflowEvent] = []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        for (index, line) in lines.enumerated() {
            if line.isEmpty { continue }
            if let event = try? decoder.decode(ContextWorkflowEvent.self, from: Data(line.utf8)) {
                events.append(event)
                continue
            }
            if index == lines.count - 1 && !text.hasSuffix("\n") {
                // Incomplete trailing write: ignore only this line.
                continue
            }
            let quarantine = rootURL.appendingPathComponent("\(workID.rawValue.replacingOccurrences(of: "/", with: "_")).corrupt.jsonl")
            if let handle = try? FileHandle(forWritingTo: quarantine) {
                handle.seekToEndOfFile()
                handle.write(Data((line + "\n").utf8))
                try? handle.close()
            } else {
                try? (line + "\n").write(to: quarantine, atomically: true, encoding: .utf8)
            }
        }
        return events
    }

    private func writeJSONL(workID: ContextWorkID, events: [ContextWorkflowEvent]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var body = Data()
        for event in events {
            let line = try encoder.encode(event)
            body.append(line)
            body.append(0x0a)
        }
        let url = jsonlURL(workID: workID)
        let tmp = url.appendingPathExtension("tmp")
        try body.write(to: tmp, options: .atomic)
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
        } else {
            try FileManager.default.moveItem(at: tmp, to: url)
        }
    }

    func liveWorks(sessionID: String) -> [ContextWorkManifest.Entry] {
        queue.sync {
            manifest.works.filter { $0.origin == .liveProducer && $0.sessionID == sessionID }
                .sorted { $0.lastObservedAt < $1.lastObservedAt }
        }
    }

    private func upsertManifest(workID: ContextWorkID,
                                title: String,
                                origin: ContextWorkOrigin,
                                projectLocator: String?,
                                sourceID: ContextSourceID,
                                sessionID: String?,
                                lastObservedAt: Date) {
        if let index = manifest.works.firstIndex(where: { $0.workID == workID.rawValue }) {
            manifest.works[index].title = title
            manifest.works[index].lastObservedAt = lastObservedAt
            manifest.works[index].projectLocator = projectLocator ?? manifest.works[index].projectLocator
            if origin == .liveProducer {
                manifest.works[index].origin = origin
            }
            if let sessionID, !sessionID.isEmpty {
                manifest.works[index].sessionID = sessionID
            }
        } else {
            manifest.works.append(ContextWorkManifest.Entry(
                workID: workID.rawValue,
                title: title,
                origin: origin,
                projectLocator: projectLocator,
                sourceID: sourceID.rawValue,
                sessionID: sessionID,
                createdAt: Date(),
                lastObservedAt: lastObservedAt,
                fileName: jsonlURL(workID: workID).lastPathComponent))
        }
    }
}
