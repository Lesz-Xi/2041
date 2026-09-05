//
//  CanonicalBundleAdapter.swift
//  iTerm2SharedARC
//
//  Imports aurelian.work-bundle.v1 into canonical events.
//

import Foundation

enum CanonicalBundleAdapter {
    static func ingest(data: Data,
                       defaultTitle: String,
                       projectLocator: String?,
                       receivedAt: Date = Date()) throws -> (title: String, events: [ContextWorkflowEvent]) {
        let object = try ContextWorkJSON.parseObject(
            data: data,
            limit: ContextWorkLimits.maxReportBytes,
            label: "work bundle")
        guard let schema = object["schema"] as? String else {
            throw ContextIngestError(code: .unsupportedSchema, message: "Missing bundle schema")
        }
        guard schema == ContextWorkBundle.schema else {
            throw ContextIngestError(code: .unsupportedSchema, message: "Unsupported bundle schema \(schema)")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let bundle: ContextWorkBundle
        do {
            bundle = try decoder.decode(ContextWorkBundle.self, from: data)
        } catch {
            throw ContextIngestError(code: .malformed, message: "work bundle failed typed decode")
        }
        let workID = ContextWorkID(rawValue: bundle.work.workID ?? ContextWorkID.minted(prefix: "import").rawValue)
        let title = bundle.work.title.isEmpty ? defaultTitle : bundle.work.title
        if !bundle.events.isEmpty {
            var events = bundle.events
            for i in events.indices {
                events[i].workID = workID
                if events[i].payload.title == nil {
                    events[i].payload.title = title
                }
                if events[i].payload.projectLocator == nil {
                    events[i].payload.projectLocator = projectLocator ?? bundle.work.projectLocator
                }
                if events[i].payload.origin == nil {
                    events[i].payload.origin = .importedReport
                }
                if events[i].payload.limitations == nil {
                    events[i].payload.limitations = bundle.work.limitations
                }
            }
            return (title, events)
        }

        var events: [ContextWorkflowEvent] = []
        var seq = 0
        let epoch = "import"
        let producer = "canonical-bundle"
        seq += 1
        events.append(ContextWorkflowEvent.make(
            kind: .workDeclared,
            workID: workID,
            producerID: producer,
            producerEpoch: epoch,
            producerSeq: seq,
            receivedAt: receivedAt,
            payload: ContextEventPayload(
                title: title,
                limitations: bundle.work.limitations,
                origin: .importedReport,
                projectLocator: projectLocator ?? bundle.work.projectLocator)))

        for run in bundle.runs {
            let runID = ContextRunID(rawValue: run.runID)
            seq += 1
            events.append(ContextWorkflowEvent.make(
                kind: .runStarted,
                workID: workID,
                producerID: producer,
                producerEpoch: epoch,
                producerSeq: seq,
                receivedAt: receivedAt,
                eventTime: run.startedAt,
                runID: runID,
                payload: ContextEventPayload(
                    title: title,
                    label: run.label ?? title,
                    durationSeconds: run.durationSeconds,
                    environment: run.environment,
                    limitations: run.limitations,
                    comparisonGroupID: run.comparisonGroupID,
                    origin: .importedReport,
                    policy: run.policy)))
            seq += 1
            events.append(ContextWorkflowEvent.make(
                kind: .runFinished,
                workID: workID,
                producerID: producer,
                producerEpoch: epoch,
                producerSeq: seq,
                receivedAt: receivedAt,
                eventTime: run.endedAt,
                runID: runID,
                payload: ContextEventPayload(
                    label: run.label ?? title,
                    outcome: run.execution ?? .succeeded,
                    durationSeconds: run.durationSeconds,
                    environment: run.environment,
                    limitations: run.limitations,
                    comparisonGroupID: run.comparisonGroupID,
                    origin: .importedReport,
                    policy: run.policy)))
        }
        for item in bundle.evidence {
            seq += 1
            events.append(ContextWorkflowEvent.make(
                kind: .evidenceRegistered,
                workID: workID,
                producerID: producer,
                producerEpoch: epoch,
                producerSeq: seq,
                receivedAt: receivedAt,
                payload: ContextEventPayload(evidence: item)))
        }
        return (title, events)
    }
}
