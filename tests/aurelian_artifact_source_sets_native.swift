// Source-set contract tests: private temporary storage, no engine, network, clipboard or real session.
import Foundation
import Darwin

@main
struct ArtifactSourceSetTests {
    static var checks = 0, failures = 0
    static func check(_ condition: @autoclosure () throws -> Bool, _ label: String) {
        checks += 1
        do { if try condition() { print("ok - \(label)") } else { failures += 1; print("FAIL - \(label)") } }
        catch { failures += 1; print("FAIL - \(label): \(error)") }
    }
    static func rejects(_ label: String, _ operation: () throws -> Void) {
        checks += 1
        do { try operation(); failures += 1; print("FAIL - \(label): accepted") } catch { print("ok - \(label)") }
    }
    struct Manifest: Codable { var version: Int; var entries: [ArtifactEntry] }
    static func main() throws {
        let fm = FileManager.default
        let temporary = ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory
        let root = temporary.resolvingSymlinksInPath().appendingPathComponent("2041-source-sets-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let work = root.appendingPathComponent("work"), other = root.appendingPathComponent("other"), base = root.appendingPathComponent("support")
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        try fm.createDirectory(at: other, withIntermediateDirectories: false)
        func file(_ name: String, _ text: String) throws -> URL {
            let url = work.appendingPathComponent(name); try Data(text.utf8).write(to: url); return url
        }
        let tex = try file("main.v0.6.tex", "\\documentclass{article}\n\\addbibresource{references.v0.6.bib}\n\\cite{example}\n")
        let bib = try file("references.v0.6.bib", "@book{example, title={Example}}\n")
        let oldBib = try file("references.v0.5.bib", "@book{older, title={Older}}\n")
        let note = try file("outline.md", "# Outline\n")
        let store = try ArtifactStore(workspace: work, base: base)
        let folder = try store.createFolder(name: "Paper", parent: nil, favorite: false)
        let files = try store.importFiles([tex, bib, oldBib, note], parent: folder.id)
        let main = files[0], bibliography = files[1], old = files[2], outline = files[3]
        let index = store.root.appendingPathComponent("manifest.json")
        let originalManifest = try Data(contentsOf: index)
        check(try JSONDecoder().decode(Manifest.self, from: originalManifest).version == 1, "legacy shelves remain format 1 until associations are saved")
        let originalMainURL = try store.fileURL(for: main.id), originalBibURL = try store.fileURL(for: bibliography.id)
        let originalMain = try Data(contentsOf: originalMainURL), originalBib = try Data(contentsOf: originalBibURL)
        let unassociated = try store.sourceSet(for: main.id)
        check(unassociated.members.count == 1 && unassociated.urls == [originalMainURL], "unassociated TeX stays an individual file")
        check(unassociated.bibliography.missingNames == ["references.v0.6.bib"], "unselected bibliography is missing even if present elsewhere on the shelf and original disk")
        check(try Data(contentsOf: index) == originalManifest, "checking sources does not mutate the manifest")
        try store.setCompanions(for: main.id, ids: [old.id], replacing: [])
        let wrongVersion = try store.sourceSet(for: main.id)
        check(wrongVersion.bibliography.missingNames == ["references.v0.6.bib"], "similar version is never substituted")
        try store.setCompanions(for: main.id, ids: [bibliography.id, outline.id], replacing: [old.id])
        let associated = try store.sourceSet(for: main.id)
        check(associated.members.map(\.id) == [main.id, bibliography.id, outline.id], "explicit association is one level and main-first")
        check(associated.issues.isEmpty && associated.bibliography.declaredNames == ["references.v0.6.bib"], "literal bibliography name resolves against selected stored filenames")
        check(associated.urls?.first == originalMainURL && associated.urls?[1] == originalBibURL, "source-set referencing retains exact managed URLs")
        check(associated.urls?[0].deletingLastPathComponent() != associated.urls?[1].deletingLastPathComponent(), "association does not pretend to create sibling files")
        let v2 = try Data(contentsOf: index)
        check(try JSONDecoder().decode(Manifest.self, from: v2).version == 2, "association uses a version older format-1 binaries refuse")
        check(try ArtifactStore(workspace: work, base: base).sourceSet(for: main.id).members.map(\.id) == associated.members.map(\.id), "source sets survive reopen")
        rejects("self association rejected") { try store.setCompanions(for: main.id, ids: [main.id], replacing: [bibliography.id, outline.id]) }
        rejects("duplicate association rejected") { try store.setCompanions(for: main.id, ids: [bibliography.id, bibliography.id], replacing: [bibliography.id, outline.id]) }
        rejects("folder association rejected") { try store.setCompanions(for: main.id, ids: [folder.id], replacing: [bibliography.id, outline.id]) }
        rejects("unknown identity rejected") { try store.setCompanions(for: main.id, ids: [UUID()], replacing: [bibliography.id, outline.id]) }
        rejects("association size is bounded") { try store.setCompanions(for: main.id, ids: (0..<65).map { _ in UUID() }, replacing: [bibliography.id, outline.id]) }
        rejects("non-TeX main rejected") { try store.setCompanions(for: outline.id, ids: [bibliography.id], replacing: []) }
        let foreignStore = try ArtifactStore(workspace: other, base: base)
        let foreign = try foreignStore.importFiles([bib], parent: nil)[0]
        rejects("cross-workspace association rejected") { try store.setCompanions(for: main.id, ids: [foreign.id], replacing: [bibliography.id, outline.id]) }
        check(try Data(contentsOf: index) == v2, "invalid association attempts are atomic")
        try store.rename(main.id, to: "Readable paper label")
        try store.rename(bibliography.id, to: "Shelf label only.bib")
        try store.move([bibliography.id], to: nil)
        check(try store.sourceSet(for: main.id).issues.isEmpty, "shelf rename and move do not change stored filename matching")
        check(try store.fileURL(for: main.id) == originalMainURL && store.fileURL(for: bibliography.id) == originalBibURL, "shelf organization leaves source-set paths stable")
        let anotherWindow = try ArtifactStore(workspace: work, base: base)
        try anotherWindow.setCompanions(for: main.id, ids: [bibliography.id], replacing: [bibliography.id, outline.id])
        let concurrent = try Data(contentsOf: index)
        rejects("stale chooser cannot overwrite another window") { try store.setCompanions(for: main.id, ids: [old.id], replacing: [bibliography.id, outline.id]) }
        check(try Data(contentsOf: index) == concurrent, "concurrent association survives stale save")
        let removed = try store.remove([bibliography.id])
        let unavailable = try store.sourceSet(for: main.id)
        check(unavailable.urls == nil && unavailable.bibliography.missingNames == ["references.v0.6.bib"], "removed companion prevents partial source-set reference")
        check(unavailable.main.companionIDs == [bibliography.id], "removal retains the association for undo")
        rejects("removed companion cannot be newly assigned") { try store.setCompanions(for: main.id, ids: [bibliography.id], replacing: [bibliography.id]) }
        try store.restore(removed)
        check(try store.sourceSet(for: main.id).urls == [originalMainURL, originalBibURL], "undo restores the complete association without reassignment")
        let held = root.appendingPathComponent("held.bib")
        try fm.moveItem(at: originalBibURL, to: held)
        check(try store.sourceSet(for: main.id).urls == nil, "missing payload never falls back to an original or another version")
        try fm.moveItem(at: held, to: originalBibURL)
        let removedMain = try store.remove([folder.id])
        rejects("removed main cannot be referenced") { _ = try store.sourceSet(for: main.id) }
        try store.restore(removedMain)
        check(try store.sourceSet(for: main.id).members.count == 2, "folder undo retains source-set identities")
        check(try Data(contentsOf: originalMainURL) == originalMain && Data(contentsOf: originalBibURL) == originalBib, "all association operations preserve managed source bytes")
        check(try Data(contentsOf: tex) == originalMain && Data(contentsOf: bib) == originalBib, "all association operations preserve original files")
        let committed = try Data(contentsOf: index)
        var bad = try JSONDecoder().decode(Manifest.self, from: committed)
        bad.version = 1
        try JSONEncoder().encode(bad).write(to: index)
        rejects("association fields cannot be smuggled into version 1") { _ = try store.allEntries() }
        try committed.write(to: index)
        for ids in [[main.id], [UUID()], [bibliography.id, bibliography.id], [folder.id]] {
            var hostile = try JSONDecoder().decode(Manifest.self, from: committed)
            let position = hostile.entries.firstIndex { $0.id == main.id }!
            hostile.entries[position].companionIDs = ids
            try JSONEncoder().encode(hostile).write(to: index)
            rejects("hostile stored association rejected: \(ids.count) IDs") { _ = try store.allEntries() }
            try committed.write(to: index)
        }
        try store.setCompanions(for: main.id, ids: [], replacing: [bibliography.id])
        check(try store.sourceSet(for: main.id).members.count == 1, "clearing companions is reversible metadata-only work")
        check(try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: index)).version == 1, "clearing the last association permits format 1 again")

        func inspect(_ source: String, names: [String] = []) -> ArtifactBibliographyCheck { ArtifactBibliographyCheck.inspect(source, companionNames: names) }
        check(inspect("\\bibliography{a, b.bib}", names: ["a.bib", "b.bib"]).issues.isEmpty, "BibTeX comma list and implicit .bib extension supported")
        check(inspect("\\addbibresource{./references.v0.6.bib}", names: ["references.v0.6.bib"]).issues.isEmpty, "explicit dot-relative basename supported")
        check(inspect("\\addbibresource{文献.bib}", names: ["文献.bib"]).issues.isEmpty, "literal Unicode filenames supported")
        check(inspect("% \\bibliography{wrong}\n\\bibliography % comment\n{right}", names: ["right.bib"]).declaredNames == ["right.bib"], "comments do not create dependencies")
        check(inspect("\\verb|\\bibliography{wrong}|\n\\bibliography{right}", names: ["right.bib"]).declaredNames == ["right.bib"], "inline verbatim does not create dependencies")
        check(inspect("\\begin{verbatim}\n\\bibliography{wrong}\n\\end{verbatim}\n\\bibliography{right}", names: ["right.bib"]).declaredNames == ["right.bib"], "verbatim environment does not create dependencies")
        check(inspect("\\\\bibliography{wrong}").declaredNames.isEmpty, "escaped backslash does not become a bibliography command")
        for argument in ["\\jobname", "../refs.bib", "/tmp/refs.bib", "https://example.invalid/refs.bib", "data/refs.bib", "refs{suffix}.bib"] {
            let result = inspect("\\addbibresource{\(argument)}")
            check(result.declaredNames.isEmpty && result.issues.contains { $0.contains("Unresolved") }, "nonliteral or layout-dependent resource remains unresolved: \(argument)")
        }
        let options = inspect("\\addbibresource[location=remote]{refs.bib}", names: ["refs.bib"])
        check(options.declaredNames == ["refs.bib"] && options.issues.contains { $0.contains("options") }, "resource options are not falsely evaluated")
        check(inspect("\\bibliography{refs}", names: ["refs.bib", "refs.bib"]).issues.contains { $0.contains("Ambiguous") }, "same stored filename across two selected versions is ambiguous")
        check(inspect("\\mybibliography").issues.contains { $0.contains("macro-generated") }, "absence of literal declarations is not a completeness claim")
        check(inspect("\\bibliography{unfinished").issues.contains { $0.contains("Unresolved") }, "malformed declaration remains unresolved")
        check(inspect("\\begin{verbatim}\n\\bibliography{wrong}").issues.contains { $0.contains("incomplete") }, "unclosed verbatim is explicit")
        let many = (0..<300).map { "\\bibliography{ref\($0)}" }.joined(separator: "\n")
        let bounded = inspect(many)
        check(bounded.declaredNames.count <= 256 && bounded.issues.contains { $0.contains("limit") }, "declaration/name processing is bounded")
        let commas = inspect(String(repeating: "\\bibliography{" + String(repeating: ",", count: 3000) + "}\n", count: 100))
        check(commas.issues.count <= 520 && commas.issues.contains { $0.contains("limit") }, "malformed comma lists cannot create unbounded diagnostics")
        let oversized = try file("oversized.tex", String(repeating: "x", count: 524_289) + "\\bibliography{late}")
        let oversizedEntry = try store.importFiles([oversized], parent: nil)[0]
        check(try store.sourceSet(for: oversizedEntry.id).issues.contains { $0.contains("512 KB") }, "store inspection is byte bounded and labels truncated dependencies unknown")
        let invalidUTF8 = work.appendingPathComponent("binary.tex")
        try Data([0xff, 0xfe, 0xff]).write(to: invalidUTF8)
        let binary = try store.importFiles([invalidUTF8], parent: nil)[0]
        check(try store.sourceSet(for: binary.id).issues.contains { $0.contains("UTF-8") }, "undecodable source is not claimed checked")
        print("\(checks) source-set checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
