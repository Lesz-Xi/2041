// Owned synthetic documents only. Real Tectonic runs offline under the production worker/profile.
import Foundation
import PDFKit
import Darwin

@main struct ArtifactTeXTests {
    static var checks = 0
    static func check(_ value: Bool, _ label: String) {
        checks += 1; print("\(value ? "ok" : "FAIL") - \(label)"); if !value { exit(1) }
    }
    static func rejects(_ label: String, _ f: () throws -> Void) {
        do { try f(); check(false, label) } catch { check(true, label) }
    }
    static func main() throws {
        let fm = FileManager.default
        let args = CommandLine.arguments
        guard args.count == 5 else { exit(64) }
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("2041-tex-tests-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let work = root.appendingPathComponent("work"), base = root.appendingPathComponent("store")
        try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        func file(_ name: String, _ text: String) throws -> URL {
            let url = work.appendingPathComponent(name); try Data(text.utf8).write(to: url); return url
        }
        let source = """
        \\documentclass{article}
        \\usepackage[round,authoryear]{natbib}
        \\begin{document}
        2041 genuine PDF acceptance. See \\citet{example}.
        \\bibliographystyle{fixture}
        \\bibliography{references}
        \\end{document}
        """
        // Test-owned bibliography style, avoiding download of a missing cache package.
        let bst = """
        ENTRY { author title year } {} {}
        FUNCTION {book} {
        "\\bibitem[Example(2026)]{" write$ cite$ write$ "}" write$ newline$
        author write$ ". " write$ title write$ ". " write$ year write$ "." write$ newline$
        }
        FUNCTION {begin.bib} { "\\begin{thebibliography}{1}" write$ newline$ }
        FUNCTION {end.bib} { "\\end{thebibliography}" write$ newline$ }
        READ
        EXECUTE {begin.bib}
        ITERATE {call.type$}
        EXECUTE {end.bib}
        """
        let originals = try [file("main.tex", source), file("references.bib", "@book{example,author={Ada Example},title={Synthetic Bibliography Acceptance},year={2026}}"), file("fixture.bst", bst)]
        let store = try ArtifactStore(workspace: work, base: base)
        let entries = try store.importFiles(originals, parent: nil)
        try store.setCompanions(for: entries[0].id, ids: entries.dropFirst().map(\.id), replacing: [])
        let snapshot = try store.sourceSet(for: entries[0].id)
        let inputs = try ArtifactTeXInputs(snapshot)
        check(inputs.plan.files.map(\.path) == ["main.tex", "references.bib", "fixture.bst"], "compile plan uses preserved original filenames")
        let before = try originals.map { try Data(contentsOf: $0) }
        let managedBefore = try snapshot.urls!.map { try Data(contentsOf: $0) }
        try store.rename(entries[0].id, to: "Shelf label only")
        check(try ArtifactTeXInputs(store.sourceSet(for: entries[0].id)).fingerprint == inputs.fingerprint, "shelf rename preserves build identity")
        let duplicate = try store.importFiles([originals[1]], parent: nil)[0]
        try store.setCompanions(for: entries[0].id, ids: [entries[1].id, duplicate.id], replacing: entries.dropFirst().map(\.id))
        rejects("colliding stored filenames cannot be staged") { _ = try ArtifactTeXInputs(store.sourceSet(for: entries[0].id)) }
        try store.setCompanions(for: entries[0].id, ids: entries.dropFirst().map(\.id), replacing: [entries[1].id, duplicate.id])
        let config = ArtifactTeXCompiler.Configuration(worker: URL(fileURLWithPath: args[1]), profile: URL(fileURLWithPath: args[2]), engine: URL(fileURLWithPath: args[3]).resolvingSymlinksInPath(), cache: fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/Tectonic").resolvingSymlinksInPath())
        let result = try ArtifactTeXCompiler().compile(inputs, configuration: config)
        let document = PDFDocument(data: result.pdf), text = document?.string ?? ""
        check(document?.pageCount == 1, "real compiler result is a readable PDF")
        check(text.contains("Synthetic Bibliography Acceptance") && text.contains("Ada Example"), "BibTeX bibliography is typeset in the PDF")
        check(!text.contains("[?]") && !result.diagnostics.contains("There were undefined citations"), "citations resolve across compiler passes")
        check(result.fingerprint == inputs.fingerprint, "result carries exact source-set identity")
        check(try originals.map { try Data(contentsOf: $0) } == before, "original imported sources remain unchanged")
        check(try snapshot.urls!.map { try Data(contentsOf: $0) } == managedBefore, "managed source copies remain unchanged")
        let cancelled = ArtifactTeXCompiler(); cancelled.cancel()
        rejects("cancelled job does not start") { _ = try cancelled.compile(inputs, configuration: config) }
        try store.setCompanions(for: entries[0].id, ids: [entries[1].id], replacing: entries.dropFirst().map(\.id))
        let missingStyle = try ArtifactTeXInputs(store.sourceSet(for: entries[0].id))
        rejects("BibTeX errors are not mislabeled as successful PDF compilation") { _ = try ArtifactTeXCompiler().compile(missingStyle, configuration: config) }
        check(missingStyle.fingerprint != inputs.fingerprint, "changed companions invalidate prior PDF identity")
        let removed = try store.remove([entries[1].id])
        rejects("removed companion makes the compile set unavailable") { _ = try ArtifactTeXInputs(store.sourceSet(for: entries[0].id)) }
        try store.restore(removed)
        let broken = try file("broken.tex", "\\documentclass{article}\\begin{document}\\undefinedFixtureCommand\\end{document}")
        let bad = try store.importFiles([broken], parent: nil)[0]
        rejects("TeX error does not produce a successful preview result") { _ = try ArtifactTeXCompiler().compile(try ArtifactTeXInputs(store.sourceSet(for: bad.id)), configuration: config) }
        let loop = try file("loop.tex", "\\documentclass{article}\\begin{document}\\loop\\iftrue\\repeat\\end{document}")
        let looping = try store.importFiles([loop], parent: nil)[0]
        let active = ArtifactTeXCompiler(), done = DispatchSemaphore(value: 0)
        let activeInputs = try ArtifactTeXInputs(store.sourceSet(for: looping.id))
        DispatchQueue.global().async {
            defer { done.signal() }
            do { _ = try active.compile(activeInputs, configuration: config); check(false, "running compiler cancellation") }
            catch { check(error.localizedDescription.contains("cancelled"), "running compiler cancellation") }
        }
        Thread.sleep(forTimeInterval: 0.5); active.cancel()
        check(done.wait(timeout: .now()+4) == .success, "cancellation reaps worker without waiting for CPU timeout")
        let canary = try file("outside-canary.txt", "Synthetic host-read canary")
        let hasDataAlias = fm.fileExists(atPath: "/System/Volumes/Data"+canary.path)
        if !hasDataAlias { print("SKIP - Data-volume alias is not mounted for this fixture; no alias-denial claim") }
        let probeSource = try file("probe.tex", canary.path)
        let probeMain = try store.importFiles([probeSource], parent: nil)[0]
        let probeInputs = try ArtifactTeXInputs(store.sourceSet(for: probeMain.id))
        let probeConfig = ArtifactTeXCompiler.Configuration(worker: config.worker, profile: config.profile, engine: URL(fileURLWithPath: args[4]), cache: config.cache)
        setenv("ARTIFACT_SYNTHETIC_SECRET", "Only a synthetic test value", 1)
        defer { unsetenv("ARTIFACT_SYNTHETIC_SECRET") }
        do { _ = try ArtifactTeXCompiler().compile(probeInputs, configuration: probeConfig); check(false, "containment probe must not produce a PDF") }
        catch {
            let markers = ["READ_DENIED=1", "WRITE_DENIED=1", "NETWORK_DENIED=1", "FORK_DENIED=1", "EXEC_DENIED=1", "ENV_ABSENT=1"] + (hasDataAlias ? ["DATA_ALIAS_DENIED=1"] : [])
            for marker in markers { check(error.localizedDescription.contains(marker), marker) }
        }
        check(try String(contentsOf: canary) == "Synthetic host-read canary", "outside-job canary remains unchanged")
        print("\(checks) TeX native checks passed")
    }
}
