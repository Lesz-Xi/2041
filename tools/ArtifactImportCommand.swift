// Narrow non-GUI adapter. Persistence belongs exclusively to ArtifactStore, shared with native Import.
import Foundation
import Darwin

@main
struct ArtifactImportCommand {
    struct Destination: Encodable {
        var workspace: String?
        var reference: String?
        var expectedStore: String?
        var requestedFolderID: String?
    }
    struct Item: Encodable {
        let source: String
        let status: String
        var artifactID: UUID? = nil
        var parentID: UUID? = nil
        var name: String? = nil
        var sha256: String? = nil
        var byteCount: Int64? = nil
        var reason: String? = nil
    }
    struct Receipt: Encodable {
        let schemaVersion = 1
        let collisionPolicy = "reject-batch"
        let atomicity = "all-or-nothing-batch"
        let ok: Bool
        let destination: Destination
        let results: [Item]
        let error: String?
    }
    static let usage = """
    Usage: bash tools/artifacts-import --workspace ABSOLUTE_WORKSPACE \\
      --destination COPIED_LIVE_FOLDER_PATH [--storage-base ABSOLUTE_BASE] -- ABSOLUTE_FILE ...

    Import 1–256 regular files through 2041's canonical store. No GUI or app launch.
    --workspace is the project root selected by Artifacts (or its fallback local working directory).
    --destination must be that store's copied live-folders/current/folders/UUID path.
    --storage-base overrides the default ~/Library/Application Support/2041/Artifacts;
      use it for isolated fixtures, not to infer a workspace from a hash.
    No overwrites, automatic renames, skipping, directory import or content execution.
    A collision or any file/publication failure rejects the entire batch.
    JSON receipt on stdout: exit 0 = all imported, 1 = rejected/rolled back, 2 = usage error.
    Build/launcher failures write diagnostics to stderr and may have no JSON receipt.
    """
    static func localPath(_ path: String) throws -> URL {
        guard path.hasPrefix("/"),
              !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              !path.components(separatedBy: "/").contains(where: { $0 == "." || $0 == ".." }) else {
            throw ArtifactStoreError(message: "Use absolute local paths without traversal or control characters: \(path.debugDescription)")
        }
        return URL(fileURLWithPath: path)
    }
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args == ["--help"] { print(usage); return }
        let separator = args.firstIndex(of: "--")
        let sources = separator.map { Array(args.dropFirst($0 + 1)) } ?? []
        var destination = Destination()
        var result: Receipt
        var exitCode: Int32 = 2
        do {
            guard let separator else { throw ArtifactStoreError(message: usage) }
            let options = Array(args.prefix(separator))
            var values: [String: String] = [:]
            var index = 0
            while index < options.count {
                let key = options[index]
                guard ["--workspace", "--destination", "--storage-base"].contains(key),
                      index + 1 < options.count, values[key] == nil else {
                    throw ArtifactStoreError(message: "Unknown, duplicate or incomplete option: \(key)")
                }
                values[key] = options[index + 1]; index += 2
            }
            destination.workspace = values["--workspace"]
            destination.reference = values["--destination"]
            guard let workspace = destination.workspace, let reference = destination.reference,
                  !sources.isEmpty, sources.count <= 256 else {
                throw ArtifactStoreError(message: usage)
            }
            // Treat parsed path and store errors as operation failures, not command syntax failures.
            exitCode = 1
            let workspaceURL = try localPath(workspace)
            _ = try localPath(reference)
            let base = try values["--storage-base"].map { try localPath($0) }
            let urls = try sources.map { try localPath($0) }
            let store = try ArtifactStore(workspace: workspaceURL, base: base)
            destination.expectedStore = store.root.path
            destination.requestedFolderID = UUID(uuidString: URL(fileURLWithPath: reference).lastPathComponent)?.uuidString
            let entries = try store.importFiles(urls, destinationReference: reference)
            result = Receipt(ok: true, destination: destination, results: zip(sources, entries).map { source, entry in
                Item(source: source, status: "imported", artifactID: entry.id, parentID: entry.parentID,
                     name: entry.name, sha256: entry.digest, byteCount: entry.byteCount)
            }, error: nil)
            exitCode = 0
        } catch {
            let message = error.localizedDescription
            result = Receipt(ok: false, destination: destination, results: sources.map {
                Item(source: $0, status: "failed", reason: "No file in this batch was committed: \(message)")
            }, error: message)
        }
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(result)
            FileHandle.standardOutput.write(data + Data([10]))
        } catch {
            // A missing receipt is never evidence of rollback. Inspect the store before retrying.
            FileHandle.standardError.write(Data("Could not encode import receipt: \(error)\n".utf8))
            exit(1)
        }
        exit(exitCode)
    }
}
