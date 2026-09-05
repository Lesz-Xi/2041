//
//  SourceObservationAdapter.swift
//  iTerm2SharedARC
//
//  Maps current Context source artifacts to a work record with zero runs.
//  Dirty git is evidence, not execution.
//

import Foundation

enum SourceObservationAdapter {
    static func snapshot(directory: String,
                         workspaceName: String,
                         followingFolder: Bool,
                         artifacts: [ContextSourceArtifactDTO],
                         sessionActivity: String?,
                         importedWorks: [ContextSnapshotImportedWork] = []) -> ContextSnapshot {
        let activity: String?
        if let sessionActivity, ["working", "waiting", "idle"].contains(sessionActivity.lowercased()) {
            activity = sessionActivity.lowercased()
        } else {
            activity = sessionActivity
        }
        return ContextSnapshotFactory.sourceObservation(
            directory: directory,
            workspaceName: workspaceName,
            followingFolder: followingFolder,
            artifacts: artifacts,
            sessionActivity: activity,
            importedWorks: importedWorks)
    }

    static func artifacts(from dictionaries: [[String: Any]]) -> [ContextSourceArtifactDTO] {
        dictionaries.compactMap { dict in
            guard let identifier = dict["identifier"] as? String, !identifier.isEmpty,
                  let title = dict["title"] as? String else {
                return nil
            }
            let scopeRaw = dict["digestScope"] as? String
            let scope = ContextDigestScope(rawValue: scopeRaw ?? "") ?? .fileBytes
            return ContextSourceArtifactDTO(
                identifier: identifier,
                title: title,
                kind: dict["kind"] as? String ?? "other",
                summary: dict["summary"] as? String,
                path: dict["path"] as? String,
                digest: dict["digest"] as? String,
                digestScope: scope,
                gateWord: dict["gateWord"] as? String)
        }
    }
}
