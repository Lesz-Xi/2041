//
//  ContextWorkCoordinator.swift
//  iTerm2SharedARC
//
//  Owns the store and builds snapshots. PseudoTerminal supplies host context
//  and must not parse reports.
//

import Foundation

@objc(iTermContextWorkCoordinator)
final class iTermContextWorkCoordinator: NSObject {
    private let store: ContextWorkStore
    private let workQueue = DispatchQueue(label: "com.iterm2.context-workflow-coordinator", qos: .userInitiated)

    private var selectedWorkID: ContextWorkID?
    private var pinnedWorkID: ContextWorkID?
    private var lastDirectory: String = ""
    private var lastWorkspaceName: String = ""
    private var lastFollowingFolder = true
    private var lastArtifacts: [ContextSourceArtifactDTO] = []
    private var lastSessionActivity: String?
    private var lastSessionGUID: String = ""

    private var onChange: ((iTermContextSnapshot) -> Void)?

    @objc func setOnChange(_ block: @escaping (iTermContextSnapshot) -> Void) {
        onChange = block
    }

    init(store: ContextWorkStore) {
        self.store = store
        super.init()
        observeStore()
    }

    @objc init(storeRoot: URL) {
        self.store = ContextWorkStore(rootURL: storeRoot)
        super.init()
        observeStore()
    }

    @objc convenience override init() {
        self.init(store: .appStore)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func observeStore() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(storeDidAppend(_:)),
            name: ContextWorkStore.didAppendNotification,
            object: store)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(activityLogDidChange(_:)),
            name: ContextSessionActivityLog.didChangeNotification,
            object: nil)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(tabStatusDidChange(_:)),
            name: iTermSessionTabStatus.didChangeNotificationName,
            object: nil)
    }

    @objc private func storeDidAppend(_ notification: Notification) {
        publish()
    }

    @objc private func activityLogDidChange(_ notification: Notification) {
        guard let sessionID = notification.userInfo?["sessionID"] as? String,
              sessionID == lastSessionGUID else { return }
        publish()
    }

    @objc private func tabStatusDidChange(_ notification: Notification) {
        guard let status = notification.object as? iTermSessionTabStatus,
              status.sessionID == lastSessionGUID else { return }
        lastSessionActivity = status.statusText
        publish()
    }

    private func publish() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onChange?(iTermContextSnapshot(self.currentSnapshot()))
        }
    }

    @objc static var featureEnabled: Bool {
        iTermUserDefaults.contextWorkRecordsEnabled
    }

    @objc func selectWorkID(_ raw: String?) {
        if let raw, !raw.isEmpty {
            selectedWorkID = ContextWorkID(rawValue: raw)
        } else {
            selectedWorkID = nil
        }
    }

    @objc func pinSelectedWork(_ pin: Bool) {
        if pin {
            pinnedWorkID = selectedWorkID
        } else {
            pinnedWorkID = nil
        }
    }

    @objc func resetToSource() {
        selectedWorkID = nil
        pinnedWorkID = nil
        publish()
    }

    @objc func updateSourceDirectory(_ directory: String,
                                     workspaceName: String,
                                     followingFolder: Bool,
                                     sessionGUID: String,
                                     artifacts: [[String: Any]],
                                     sessionActivity: String?,
                                     completion: @escaping (iTermContextSnapshot) -> Void) {
        lastDirectory = directory
        lastWorkspaceName = workspaceName
        lastFollowingFolder = followingFolder
        lastSessionGUID = sessionGUID
        lastArtifacts = SourceObservationAdapter.artifacts(from: artifacts)
        lastSessionActivity = sessionActivity
        completion(iTermContextSnapshot(currentSnapshot()))
    }

    @objc func importFiles(_ urls: [URL],
                           title: String,
                           projectLocator: String?,
                           completion: @escaping (NSError?, iTermContextSnapshot?) -> Void) {
        workQueue.async { [weak self] in
            guard let self else { return }
            do {
                let grantedRoots = urls.map { $0.deletingLastPathComponent().path } + urls.map { $0.path }
                for url in urls {
                    _ = try ContextWorkPathScope.validateAccess(path: url.path, allowedRoots: grantedRoots)
                }
                let classified = try HOEGSTrialReportAdapter.classifyURLs(urls)
                let files = classified.files
                let events: [ContextWorkflowEvent]
                let resolvedTitle: String
                if files["attack-report.json"] != nil && files["benign-report.json"] != nil {
                    let result = try HOEGSTrialReportAdapter.ingest(
                        files: files,
                        title: title,
                        projectLocator: projectLocator)
                    events = Self.rebindingLocators(result.events, paths: classified.paths)
                    resolvedTitle = result.title
                } else if let firstJSON = files.values.first(where: { data in
                    if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       (obj["schema"] as? String) == ContextWorkBundle.schema {
                        return true
                    }
                    return false
                }) {
                    let ingested = try CanonicalBundleAdapter.ingest(
                        data: firstJSON,
                        defaultTitle: title,
                        projectLocator: projectLocator)
                    events = Self.rebindingLocators(ingested.events, paths: classified.paths)
                    resolvedTitle = ingested.title
                } else {
                    throw ContextIngestError(code: .unsupportedSchema, message: "No supported report or work bundle in the selection")
                }
                guard let workID = events.first?.workID else {
                    throw ContextIngestError(code: .empty, message: "Import produced no events")
                }
                try self.store.append(
                    events: events,
                    title: resolvedTitle,
                    origin: .importedReport,
                    projectLocator: projectLocator,
                    sourceID: ContextSourceID(rawValue: "import"))
                DispatchQueue.main.async {
                    self.selectedWorkID = workID
                    completion(nil, iTermContextSnapshot(self.currentSnapshot()))
                }
            } catch let ingest as ContextIngestError {
                DispatchQueue.main.async {
                    var failed = self.currentSnapshot()
                    failed.errorText = ingest.message
                    completion(ingest as NSError, iTermContextSnapshot(failed))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(error as NSError, nil)
                }
            }
        }
    }

    func currentSnapshot() -> ContextSnapshot {
        let imported = importedWorkItems(selected: selectedWorkID)
        let source = SourceObservationAdapter.snapshot(
            directory: lastDirectory,
            workspaceName: lastWorkspaceName,
            followingFolder: lastFollowingFolder,
            artifacts: lastArtifacts,
            sessionActivity: lastSessionActivity,
            importedWorks: imported)

        let targetID = pinnedWorkID ?? selectedWorkID ?? liveWorkID()
        guard let targetID,
              targetID.rawValue.hasPrefix("sourceobs:") == false else {
            return decorate(source)
        }
        let events = store.loadAllEvents(workID: targetID)
        guard let reduced = ContextWorkReducer.reduce(events: events) else {
            return decorate(source)
        }
        let originLabel: String
        if pinnedWorkID == targetID {
            originLabel = "Pinned work"
        } else if reduced.record.origin == .liveProducer {
            originLabel = lastFollowingFolder ? "Following session" : "Pinned folder"
        } else {
            originLabel = "Imported record"
        }
        return decorate(ContextSnapshotFactory.fromReduced(
            reduced,
            originLabel: originLabel,
            sessionActivity: lastSessionActivity,
            relatedArtifacts: lastArtifacts,
            importedWorks: importedWorkItems(selected: targetID),
            pinnedWork: pinnedWorkID == targetID,
            followingFolder: lastFollowingFolder))
    }

    private func decorate(_ snapshot: ContextSnapshot) -> ContextSnapshot {
        var snap = snapshot
        if !lastDirectory.isEmpty {
            snap.workspaceLocator = (lastDirectory as NSString).standardizingPath
        }
        snap.activityLines = ContextSessionActivityLog.shared.lines(sessionID: lastSessionGUID)
        snap.canReset = selectedWorkID != nil || pinnedWorkID != nil
        let scripts = ContextWorkspaceScripts.load(directory: lastDirectory)
        snap.setupScript = scripts.setup
        snap.runScript = scripts.run
        return snap
    }

    @objc func workspaceScript(kind: String) -> String? {
        let scripts = ContextWorkspaceScripts.load(directory: lastDirectory)
        switch kind {
        case "setup": return scripts.setup
        case "run": return scripts.run
        default: return nil
        }
    }

    @objc func companionPrompt(kind: String) -> String {
        ContextWorkspaceScripts.companionPrompt(kind: kind)
    }

    @objc func saveWorkspaceScript(_ kind: String, body: String) -> NSError? {
        do {
            try ContextWorkspaceScripts.save(directory: lastDirectory, updating: kind, body: body)
            publish()
            return nil
        } catch let ingest as ContextIngestError {
            return ingest as NSError
        } catch {
            return error as NSError
        }
    }

    private func liveWorkID() -> ContextWorkID? {
        guard !lastSessionGUID.isEmpty else { return nil }
        return store.liveWorks(sessionID: lastSessionGUID).last.map { ContextWorkID(rawValue: $0.workID) }
    }

    private static func rebindingLocators(_ events: [ContextWorkflowEvent],
                                          paths: [String: String]) -> [ContextWorkflowEvent] {
        var events = events
        for i in events.indices {
            guard var evidence = events[i].payload.evidence else { continue }
            if let mapped = paths[evidence.locator] {
                evidence.locator = mapped
                events[i].payload.evidence = evidence
            }
        }
        return events
    }

    private func importedWorkItems(selected: ContextWorkID?) -> [ContextSnapshotImportedWork] {
        store.works(matchingProjectLocator: lastDirectory.isEmpty ? nil : lastDirectory).map { entry in
            let id = ContextWorkID(rawValue: entry.workID)
            return ContextSnapshotImportedWork(
                workID: id,
                title: entry.title,
                selected: selected == id)
        }
    }
}
