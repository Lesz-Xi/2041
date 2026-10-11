// Owned process-death fixture only. Never point at application/live data.
import Darwin
import Foundation

private struct FixtureInfo: Codable {
    let project: UUID, target: UUID, other: UUID, request: UUID
}
private final class ProbeResult {
    private let lock = NSLock()
    private var value: Result<Void, Error>?
    func set(_ result: Result<Void, Error>) { lock.lock(); value = result; lock.unlock() }
    func get() throws { lock.lock(); defer { lock.unlock() }; guard let value = value else { throw NativeMutationFailure.unavailable }; try value.get() }
}
let arguments = CommandLine.arguments
// The parent process creates the owned marker, never the probe itself.
guard arguments.count == 5, let candidate = ContextCheckpointBackupCandidate(rawValue: arguments[3]) else { exit(2) }
let root = URL(fileURLWithPath: arguments[2], isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
let temporary = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath().path + "/"
guard root.path.hasPrefix(temporary), root.path.contains("native-mutation-death."),
      (try? String(contentsOf: root.appendingPathComponent(".owned-native-mutation-fixture"), encoding: .utf8)) == "owned native mutation fixture v1\n" else { exit(3) }
let roots = NativeMutationFixtureRoots(authority: root.appendingPathComponent("authority"), observations: root.appendingPathComponent("observations"), authored: root.appendingPathComponent("authored"), candidate: candidate)
private let box = ProbeResult(), done = DispatchSemaphore(value: 0)
DispatchQueue.global().async {
    box.set(Result {
        let infoURL = root.appendingPathComponent("fixture-info.json")
        switch arguments[1] {
        case "create":
            guard !FileManager.default.fileExists(atPath: infoURL.path) else { throw NativeMutationFailure.invalidRoots }
            let info = FixtureInfo(project: UUID(), target: UUID(), other: UUID(), request: UUID())
            var observations = ContextQualifiedObservationLedger()
            for (id, work) in [(info.target, "target"), (info.other, "other")] {
                observations.namespaces[id.uuidString] = .init(id: id, projectID: info.project, adapter: .liveProducer, origin: .nativeFreshIngress)
                let event = ContextWorkflowEvent.make(kind: .workDeclared, workID: .init(rawValue: work), producerID: "owned-process-fixture", producerEpoch: "fixed", producerSeq: 0, receivedAt: Date(timeIntervalSince1970: 1_700_000_000))
                let bytes = try ContextWorkJSON.encode(event)
                let alias = AuthoredObservationAlias(projectID: info.project, nativeAssociationID: id, sourceNamespace: ContextObservationAdapterNamespace.liveProducer.rawValue, externalWorkID: work)
                observations.histories[alias.storageKey] = [event.eventID.rawValue: .init(alias: alias, originalEventBytes: bytes, digest: ContextWorkHash.sha256Hex(bytes))]
            }
            _ = try ContextNativeMutationCoordinator.createOwnedFixture(roots: roots, seed: .init(registeredProjectIDs: [info.project], authoredCheckpointBytes: AuthoredWorkCodec.encode(AuthoredLedger()), observationCheckpointBytes: AuthoredWorkCodec.encode(observations)))
            try AuthoredWorkCodec.encode(info).write(to: infoURL, options: [.atomic])
            print("CREATED")
        case "delete":
            let info = try JSONDecoder().decode(FixtureInfo.self, from: Data(contentsOf: infoURL))
            let c = try ContextNativeMutationCoordinator.openExistingFixture(roots: roots, registeredProjectIDs: [info.project], fault: { boundary in
                let label: String
                switch boundary {
                case .afterIntent: label = "after-intent"
                case .afterReservation: label = "after-reservation"
                case .observationBeforeCommit: label = "observation-before-commit"
                case .observationAfterCommit: label = "observation-after-commit"
                case .afterOutcome: label = "after-outcome"
                default: label = "unused"
                }
                if label == arguments[4] {
                    guard kill(getpid(), SIGKILL) == 0 else { _exit(99) }
                    // Do not race the posted signal with _exit and mislabel exit(99)
                    // as SIGKILL. The parent requires the actual -SIGKILL status.
                    while true { pause() }
                }
            })
            let command = try c.prepareNamespaceDeletion(requestID: info.request, projectID: info.project, namespaceID: info.target, owner: c.ownerHandle())
            _ = try c.submit(command, owner: c.ownerHandle())
            throw NativeMutationFailure.inconsistent // Selected process-death boundary must have killed us.
        case "reconcile":
            let info = try JSONDecoder().decode(FixtureInfo.self, from: Data(contentsOf: infoURL))
            let c = try ContextNativeMutationCoordinator.openExistingFixture(roots: roots, registeredProjectIDs: [info.project])
            let result = try c.reconcile(requestID: info.request, owner: c.ownerHandle())
            guard case .pairDiagnostic(let counts) = try c.read(.pairDiagnostic, owner: c.ownerHandle()) else { throw NativeMutationFailure.inconsistent }
            print("{\"cleanup\":\"\(result.cleanup.rawValue)\",\"denial\":\"\(result.denial.rawValue)\",\"observations\":\(counts.observations),\"pending\":\(counts.pendingIntents)}")
        default: throw NativeMutationFailure.unsupported
        }
    }); done.signal()
}
guard done.wait(timeout: .now() + 30) == .success else { exit(4) }
do { try box.get() } catch { print("FIXTURE_ERROR: \(error)"); exit(1) }
