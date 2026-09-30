// Disposable storage characterization helper. Never linked into the application.
import Darwin
import Foundation

private enum ProbeError: Error { case invalidArguments, unownedFixture, unexpectedOutcome }
private struct Fixture: Codable {
    let projectID: UUID
    let work: AuthoredWorkKey
    let command: AuthoredRequest
}
private struct Inspection: Codable {
    let version: UInt64
    let archived: Bool
    let receiptPresent: Bool
    let receiptMatchesState: Bool
    let preparedFiles: Int
}
private enum Candidate: String { case bundle, sqlite }

private func backend(_ candidate: Candidate, root: URL, create: Bool = false,
                     fault: AuthoredCheckpointFault? = nil) throws -> AuthoredCheckpointBackend {
    switch candidate {
    case .bundle: return try AuthoredBundleCheckpoint(root: root, createNew: create, fault: fault)
    case .sqlite: return try AuthoredSQLiteCheckpoint(root: root, createNew: create, fault: fault)
    }
}
private func output<T: Encodable>(_ value: T) throws {
    var data = try AuthoredWorkCodec.encode(value)
    data.append(0x0a)
    FileHandle.standardOutput.write(data)
}
private func committed(_ result: AuthoredWriteResult) throws -> AuthoredReceipt {
    guard case .committed(let receipt) = result else { throw ProbeError.unexpectedOutcome }
    return receipt
}
private func run() throws {
    let args = CommandLine.arguments
    guard args.count == 4 || args.count == 5, let candidate = Candidate(rawValue: args[2]) else {
        throw ProbeError.invalidArguments
    }
    let root = URL(fileURLWithPath: args[3], isDirectory: true).standardizedFileURL
    let marker = root.appendingPathComponent(".authored-storage-test-fixture")
    guard try String(contentsOf: marker, encoding: .utf8) == "owned isolated authored storage characterization v1\n" else {
        throw ProbeError.unownedFixture
    }
    let descriptor = root.appendingPathComponent("fixture.json")
    if args[1] == "bootstrap" {
        guard !FileManager.default.fileExists(atPath: descriptor.path) else { throw ProbeError.unownedFixture }
        let project = UUID()
        let work = AuthoredWorkKey.minted(projectID: project)
        let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, create: true),
                                            registeredProjectIDs: [project])
        let receipt = try committed(store.submit(.init(id: UUID(), work: work, expectedVersion: .init(0),
                                                       mutation: .create(title: "Synthetic crash fixture"))))
        let fixture = Fixture(projectID: project, work: work, command: .init(id: UUID(), work: work,
            expectedVersion: receipt.version, mutation: .archive(true)))
        try AuthoredWorkCodec.encode(fixture).write(to: descriptor, options: .atomic)
        try output(["bootstrapped": true])
        return
    }
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: descriptor))
    var fault: AuthoredCheckpointFault?
    if args[1] == "write" {
        guard args.count == 5, ["beforeCommit", "afterCommit", "none"].contains(args[4]) else {
            throw ProbeError.invalidArguments
        }
        let phase = args[4]
        fault = { boundary in
            switch (boundary, phase) {
            case (.beforeCommit, "beforeCommit"), (.afterCommit, "afterCommit"):
                // Parent observes READY then kills only this owned, stopped process.
                FileHandle.standardOutput.write(Data("READY\n".utf8))
                guard raise(SIGSTOP) == 0 else { throw ProbeError.unexpectedOutcome }
                throw ProbeError.unexpectedOutcome // Resuming is not part of this harness.
            default: break
            }
        }
    }
    let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: fault),
                                        registeredProjectIDs: [fixture.projectID])
    switch args[1] {
    case "write", "replay":
        _ = try committed(store.submit(fixture.command))
        try output(["committed": true])
    case "inspect":
        guard let state = try store.work(fixture.work) else { throw ProbeError.unexpectedOutcome }
        let receipt = try store.receipt(requestID: fixture.command.id, projectID: fixture.projectID)
        let prepared = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { $0.hasPrefix(".prepared-") }.count
        try output(Inspection(version: state.version.value, archived: state.archived,
            receiptPresent: receipt != nil,
            receiptMatchesState: receipt.map { $0.receipt.work == state.key && $0.receipt.version == state.version } ?? false,
            preparedFiles: prepared))
    default: throw ProbeError.invalidArguments
    }
}

do { try run() }
catch {
    // Content-free error type; no notes, source bodies, credentials or production paths.
    FileHandle.standardError.write(Data("Storage probe failed: \(type(of: error))\n".utf8))
    exit(1)
}
