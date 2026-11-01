// Explicit, local full-document compilation. Never used by import, thumbnails or Markdown.
import Foundation
import CryptoKit
import Darwin

struct ArtifactTeXInputs {
    let mainName: String
    let plan: ArtifactTreePlan
    let fingerprint: String
    init(_ sources: ArtifactSourceSet) throws {
        guard let urls = sources.urls, urls.count == sources.members.count,
              let main = sources.main.storedName else { throw ArtifactStoreError(message: "Select all required source files before compiling.") }
        let files = try zip(sources.members, urls).map { entry, url -> ArtifactTreeFile in
            guard let name = entry.storedName, !name.contains("/"), let digest = entry.digest else {
                throw ArtifactStoreError(message: "A selected source has no verified stored filename or digest.")
            }
            return .init(path: name, source: url, digest: digest, byteCount: entry.byteCount)
        }
        let plan = ArtifactTreePlan(name: "paper", directories: [], files: files)
        try ArtifactMaterializer.validate(plan)
        guard files.reduce(Int64(0), { $0+$1.byteCount }) <= 32*1024*1024 else { throw ArtifactStoreError(message: "Paper sources exceed 32 MiB.") }
        self.mainName = main; self.plan = plan
        // Structured length-delimited identity: labels are irrelevant; stored names and bytes are authoritative.
        let rows = sources.members.map { [$0.id.uuidString, $0.storedName ?? "", $0.digest ?? "", String($0.byteCount)] }
        let identity = try JSONEncoder().encode(rows)
        fingerprint = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
    }
}
struct ArtifactTeXResult {
    let pdf: Data
    let diagnostics: String
    let fingerprint: String
    let warnings: Bool
    let compiledAt = Date()
}
final class ArtifactTeXCompiler {
    struct Configuration {
        let worker: URL
        let profile: URL
        let engine: URL
        let cache: URL
        static func installed() throws -> Self {
            let fm = FileManager.default
            guard let executable = Bundle.main.executableURL,
                  let profile = Bundle.main.url(forResource: "ArtifactTeX", withExtension: "sb"),
                  let engine = ["/opt/homebrew/bin/tectonic", "/usr/local/bin/tectonic"].first(where: { fm.isExecutableFile(atPath: $0) }) else {
                throw ArtifactStoreError(message: "PDF compilation needs the bundled isolation worker and a local Tectonic installation. No engine or packages are downloaded automatically.")
            }
            // Auxiliary code lives beside the app executable, not among document resources.
            let worker = executable.deletingLastPathComponent().appendingPathComponent("ArtifactTeXWorker")
            return .init(worker: worker, profile: profile, engine: URL(fileURLWithPath: engine).resolvingSymlinksInPath(),
                         cache: fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/Tectonic"))
        }
    }
    private let lock = NSLock()
    private var cancelled = false
    private var published = false
    private var process: Process?
    @discardableResult func cancel() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !published else { return false }
        cancelled = true
        if let process, process.isRunning {
            let pid = process.processIdentifier
            // The trusted worker establishes this group before executing the engine.
            if getpgid(pid) == pid { kill(-pid, SIGKILL) } else { process.terminate() }
        }
        return true
    }
    private func checkCancelled() throws {
        lock.lock(); defer { lock.unlock() }
        if cancelled { throw ArtifactStoreError(message: "PDF compilation cancelled.") }
    }
    /// Cancellation and the store's final commit have one ordering point. The caller must
    /// finish expensive staging first; only atomic pointer/marker publication runs here.
    func publishIfActive(_ commit: () throws -> Void) throws {
        lock.lock(); defer { lock.unlock() }
        if cancelled { throw ArtifactStoreError(message: "PDF compilation cancelled. The previous saved PDF was kept.") }
        guard !published else { throw ArtifactStoreError(message: "This compilation has already published its result.") }
        try commit()
        published = true
    }
    /// Synchronous worker-side API; caller delivers only a still-current result to the main thread.
    func compile(_ inputs: ArtifactTeXInputs, configuration: Configuration) throws -> ArtifactTeXResult {
        try checkCancelled()
        let fm = FileManager.default
        for file in [configuration.worker, configuration.profile, configuration.engine] { try ArtifactMaterializer.checked(file, directory: false) }
        try ArtifactMaterializer.checked(configuration.cache, directory: true)
        guard fm.isExecutableFile(atPath: configuration.worker.path), fm.isExecutableFile(atPath: configuration.engine.path),
              fm.isExecutableFile(atPath: "/usr/bin/sandbox-exec") else { throw ArtifactStoreError(message: "Local compiler isolation is unavailable; compilation was not started.") }
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("2041-tex-\(UUID())", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let input = root.appendingPathComponent("inputs"), output = root.appendingPathComponent("outputs")
        try ArtifactMaterializer.materialize(inputs.plan, at: input)
        try fm.createDirectory(at: output, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let temp = output.appendingPathComponent("tmp")
        try fm.createDirectory(at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let logURL = output.appendingPathComponent(".2041-diagnostics.capture")
        guard fm.createFile(atPath: logURL.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw ArtifactStoreError(message: "Cannot create compilation diagnostics.") }
        let log = try FileHandle(forWritingTo: logURL)
        defer { try? log.close() }
        let task = Process()
        task.executableURL = configuration.worker
        task.arguments = [configuration.profile.path, input.path, output.path, configuration.engine.path, configuration.cache.path, input.appendingPathComponent(inputs.mainName).path]
        task.environment = ["HOME": fm.homeDirectoryForCurrentUser.path, "PATH": "/usr/bin:/bin", "TMPDIR": temp.path, "LANG": "en_US.UTF-8", "TECTONIC_UNTRUSTED_MODE": "1"]
        task.standardInput = FileHandle.nullDevice; task.standardOutput = log; task.standardError = log
        lock.lock()
        if cancelled { lock.unlock(); throw ArtifactStoreError(message: "PDF compilation cancelled.") }
        do { try task.run(); process = task; lock.unlock() }
        catch { lock.unlock(); throw error }
        let deadline = Date().addingTimeInterval(50)
        var budgetFailure: String?
        while task.isRunning {
            var bytes: Int64 = 0, count = 0
            if let files = fm.enumerator(at: output, includingPropertiesForKeys: [.fileSizeKey, .isSymbolicLinkKey]) {
                for case let file as URL in files {
                    count += 1
                    let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isSymbolicLinkKey])
                    if values?.isSymbolicLink == true { files.skipDescendants(); budgetFailure = "Compiler produced a symbolic link."; break }
                    bytes += Int64(values?.fileSize ?? 0)
                    if count > 256 || bytes > 64*1024*1024 { budgetFailure = "Compiler output exceeded its budget."; break }
                }
            }
            let size = (try? fm.attributesOfItem(atPath: logURL.path)[.size] as? NSNumber)?.intValue ?? 0
            if size > 262144 { budgetFailure = "Compiler diagnostics exceeded 256 KiB." }
            if Date() > deadline { budgetFailure = "PDF compilation timed out." }
            if budgetFailure != nil { cancel() }
            Thread.sleep(forTimeInterval: 0.05)
        }
        task.waitUntilExit()
        lock.lock(); process = nil; lock.unlock()
        let logHandle = try FileHandle(forReadingFrom: logURL)
        defer { try? logHandle.close() }
        var diagnostics = String(decoding: try logHandle.read(upToCount: 262144) ?? Data(), as: UTF8.self)
        let stem = (inputs.mainName as NSString).deletingPathExtension
        // Engine exit 0 can still include BibTeX errors. Preserve actual engine logs, not filename heuristics.
        for suffix in ["log", "blg"] {
            let file = output.appendingPathComponent(stem+"."+suffix)
            if fm.fileExists(atPath: file.path) {
                try ArtifactMaterializer.checked(file, directory: false)
                let handle = try FileHandle(forReadingFrom: file)
                diagnostics += "\n\n" + String(decoding: (try? handle.read(upToCount: 65536)) ?? Data(), as: UTF8.self)
                try? handle.close()
            }
        }
        if let budgetFailure { throw ArtifactStoreError(message: budgetFailure) }
        try checkCancelled()
        let bibErrors = diagnostics.contains("errors were issued by BibTeX") || diagnostics.range(of: "There (was|were) [1-9][0-9]* error message", options: .regularExpression) != nil
        guard task.terminationStatus == 0, !bibErrors else {
            throw ArtifactStoreError(message: "PDF compilation failed. Required packages/styles must already be cached locally; no downloads were attempted.\n\n" + diagnostics)
        }
        let pdfURL = output.appendingPathComponent(stem+".pdf")
        try ArtifactMaterializer.checked(pdfURL, directory: false)
        let handle = try FileHandle(forReadingFrom: pdfURL); defer { try? handle.close() }
        let data = try handle.read(upToCount: 32*1024*1024+1) ?? Data()
        guard data.count <= 32*1024*1024, data.starts(with: Data("%PDF-".utf8)) else { throw ArtifactStoreError(message: "The compiler did not produce a bounded PDF.") }
        return .init(pdf: data, diagnostics: diagnostics, fingerprint: inputs.fingerprint,
                     warnings: diagnostics.localizedCaseInsensitiveContains("warning"))
    }
}
