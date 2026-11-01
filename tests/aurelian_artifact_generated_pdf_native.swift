// Synthetic PDFs and owned stores only. No engine, user paper, app launch or clipboard.
import Foundation
import PDFKit
import CoreGraphics
import Darwin

@main struct ArtifactGeneratedPDFTests {
    static var checks = 0
    static func check(_ value: Bool, _ label: String) {
        checks += 1; print("\(value ? "ok" : "FAIL") - \(label)"); if !value { exit(1) }
    }
    static func rejects(_ label: String, _ action: () throws -> Void) {
        do { try action(); check(false, label) } catch { check(true, label) }
    }
    static func pdf(_ shade: CGFloat) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 400, height: 600)
        let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        context.beginPDFPage(nil); context.setFillColor(gray: shade, alpha: 1)
        context.fill(CGRect(x: 40, y: 40, width: 320, height: 520)); context.endPDFPage(); context.closePDF()
        return data as Data
    }
    static func main() throws {
        setbuf(stdout, nil)
        let fm = FileManager.default
        let args = CommandLine.arguments
        if args.count == 7, args[1] == "--publish-fixture", let mainID = UUID(uuidString: args[4]) {
            let childStore = try ArtifactStore(workspace: URL(fileURLWithPath: args[2]), base: URL(fileURLWithPath: args[3]))
            let fingerprint = try ArtifactTeXInputs(childStore.sourceSet(for: mainID)).fingerprint
            let deadline = Date().addingTimeInterval(8)
            while !fm.fileExists(atPath: args[6]) && Date() < deadline { usleep(1000) }
            guard fm.fileExists(atPath: args[6]) else { exit(2) }
            let output = ArtifactTeXResult(pdf: try Data(contentsOf: URL(fileURLWithPath: args[5])), diagnostics: "Owned process fixture", fingerprint: fingerprint, warnings: false)
            _ = try childStore.publishPDF(output, for: mainID)
            return
        }
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("2041-generated-pdf-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let workspace = root.appendingPathComponent("work"), base = root.appendingPathComponent("store")
        try fm.createDirectory(at: workspace, withIntermediateDirectories: false)
        let tex = workspace.appendingPathComponent("main.tex"), bib = workspace.appendingPathComponent("references.bib")
        let texBytes = Data("\\documentclass{article}\\begin{document}Owned fixture\\end{document}".utf8)
        try texBytes.write(to: tex); try Data("@book{fixture,title={Owned fixture}}".utf8).write(to: bib)
        let store = try ArtifactStore(workspace: workspace, base: base)
        let folder = try store.createFolder(name: "Manuscript", parent: nil, favorite: false)
        let sources = try store.importFiles([tex, bib], parent: folder.id), main = sources[0]
        let mainURL = try store.fileURL(for: main.id)
        let fingerprint = try ArtifactTeXInputs(store.sourceSet(for: main.id)).fingerprint
        func result(_ data: Data, fingerprint: String = fingerprint) -> ArtifactTeXResult {
            .init(pdf: data, diagnostics: "Synthetic compilation log", fingerprint: fingerprint, warnings: true)
        }
        let firstData = pdf(0.2), nextData = pdf(0.7)
        check(try store.needsGeneratedPDFConsent(), "ordinary import does not silently upgrade storage")
        rejects("first publication requires explicit format consent") { _ = try store.publishPDF(result(firstData), for: main.id) }
        rejects("invalid PDF cannot migrate or publish") { _ = try store.publishPDF(result(Data("not PDF".utf8)), for: main.id, allowMigration: true) }
        check(try store.needsGeneratedPDFConsent(), "rejected publication leaves the legacy manifest authoritative")
        let first = try store.publishPDF(result(firstData), for: main.id, allowMigration: true)
        check(first.entry.parentID == folder.id && first.entry.name == "main.pdf", "generated output appears beside its sources")
        check(first.revision.mainID == main.id && first.revision.sourceIDs == [main.id] && first.revision.warnings, "output carries source identity, time and warnings")
        check(try first.isCurrent && first.data == firstData && !store.needsGeneratedPDFConsent(), "first verified revision commits format 4")
        let manifest = try String(contentsOf: store.root.appendingPathComponent("manifest.json"))
        check(manifest.contains("\"version\":4"), "newer storage has an explicit unsupported-by-old-build version")
        let firstURL = try store.fileURL(for: first.entry.id)
        let reopened = try ArtifactStore(workspace: workspace, base: base)
        check(try reopened.savedPDF(for: main.id)?.data == firstData, "saved PDF reopens after creating a fresh store")
        let second = try reopened.publishPDF(result(nextData), for: main.id)
        check(second.entry.id == first.entry.id && second.revision.id != first.revision.id, "recompile preserves one output identity and advances its revision")
        check(try reopened.allEntries().filter { $0.generatedPDF != nil }.count == 1, "recompiles never accumulate duplicate PDF cards")
        check(try Data(contentsOf: firstURL) == firstData, "previously handed-out revision paths keep their exact bytes")
        let destination = workspace.appendingPathComponent("exported.pdf")
        try reopened.exportPDF(first, to: destination)
        check(try Data(contentsOf: destination) == firstData, "export pins the selected revision, not a later current pointer")
        rejects("export cannot overwrite managed sources or output") { try reopened.exportPDF(second, to: mainURL) }
        check(try Data(contentsOf: mainURL) == texBytes && Data(contentsOf: tex) == texBytes, "publication and export preserve imported and original source bytes")
        try reopened.rename(main.id, to: "Paper title")
        check(try reopened.savedPDF(for: main.id)?.isCurrent == true, "shelf rename neither breaks output ownership nor changes source identity")
        let countBefore = try fm.contentsOfDirectory(atPath: reopened.root.appendingPathComponent("generated-pdfs").path).count
        rejects("cancelled job cannot publish a prepared revision") {
            let cancelled = ArtifactTeXCompiler(); cancelled.cancel()
            _ = try reopened.publishPDF(result(firstData), for: main.id, commitPermission: cancelled.publishIfActive)
        }
        check(try reopened.savedPDF(for: main.id)?.revision.id == second.revision.id, "cancel preserves the last successful revision")
        check(try fm.contentsOfDirectory(atPath: reopened.root.appendingPathComponent("generated-pdfs").path).count == countBefore, "cancel rolls back only its new payload")
        try reopened.setCompanions(for: main.id, ids: [sources[1].id], replacing: [])
        check(try reopened.savedPDF(for: main.id)?.isCurrent == false, "changed selected sources mark the previous PDF as stale")
        rejects("source association race rejects old compiler output") { _ = try reopened.publishPDF(result(firstData), for: main.id) }
        let freshFingerprint = try ArtifactTeXInputs(reopened.sourceSet(for: main.id)).fingerprint
        let current = try reopened.publishPDF(result(nextData, fingerprint: freshFingerprint), for: main.id)
        check(current.isCurrent, "fresh source-set compilation restores a current result")
        let live = try reopened.liveFolderURL(for: folder.id)
        check(try Data(contentsOf: live.appendingPathComponent("main.pdf")) == nextData, "registered live folder includes the saved output")
        let liveRevision = try reopened.publishPDF(result(firstData, fingerprint: freshFingerprint), for: main.id)
        check(try Data(contentsOf: live.appendingPathComponent("main.pdf")) == firstData, "same live folder handle advances with the publication transaction")
        rejects("live-view preparation failure keeps old metadata and PDF") {
            _ = try reopened.publishPDF(result(nextData, fingerprint: freshFingerprint), for: main.id, commitPermission: { _ in
                throw ArtifactStoreError(message: "Injected before atomic commit")
            })
        }
        check(try reopened.savedPDF(for: main.id)?.revision.id == liveRevision.revision.id && Data(contentsOf: live.appendingPathComponent("main.pdf")) == firstData, "publication failure keeps the previous live view and latest revision consistent")
        let other = try reopened.createFolder(name: "Other", parent: nil, favorite: false)
        rejects("generated output cannot be moved away from its owning main") { try reopened.move([current.entry.id], to: other.id) }
        try reopened.move([main.id], to: other.id)
        check(try reopened.savedPDF(for: main.id)?.entry.parentID == other.id, "moving the main moves its generated output atomically")
        let removed = try reopened.remove([main.id])
        check(try reopened.savedPDF(for: current.entry.id) == nil, "removing the main also removes its generated output")
        try reopened.restore(removed)
        check(try reopened.savedPDF(for: main.id)?.data == firstData, "Undo restores the main and saved output together")
        let outputRemoval = try reopened.remove([current.entry.id])
        try reopened.move([main.id], to: folder.id)
        try reopened.restore(outputRemoval)
        check(try reopened.savedPDF(for: main.id)?.entry.parentID == folder.id, "separately restored output follows its main's current folder")
        let managedPDF = try reopened.fileURL(for: current.entry.id)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: managedPDF.path)
        try Data(repeating: 0, count: firstData.count).write(to: managedPDF)
        rejects("externally changed PDF bytes cannot be opened/exported as verified output") { _ = try reopened.savedPDF(for: main.id) }
        try firstData.write(to: managedPDF); try fm.setAttributes([.posixPermissions: 0o400], ofItemAtPath: managedPDF.path)
        let collisionDir = try reopened.createFolder(name: "Collision", parent: nil, favorite: false)
        let collisionMain = try reopened.importFiles([tex], parent: collisionDir.id)[0]
        let importedPDF = workspace.appendingPathComponent("main.pdf"); try firstData.write(to: importedPDF)
        let imported = try reopened.importFiles([importedPDF], parent: collisionDir.id)[0]
        let collisionFP = try ArtifactTeXInputs(reopened.sourceSet(for: collisionMain.id)).fingerprint
        rejects("unrelated imported main.pdf is never overwritten") { _ = try reopened.publishPDF(result(nextData, fingerprint: collisionFP), for: collisionMain.id) }
        check(try Data(contentsOf: reopened.fileURL(for: imported.id)) == firstData, "collision keeps imported PDF bytes unchanged")
        // Upgrade an already-published format-3 live folder, including marker-write rollback.
        let legacy = try ArtifactStore(workspace: workspace, base: root.appendingPathComponent("legacy-store"))
        let legacyFolder = try legacy.createFolder(name: "Legacy", parent: nil, favorite: false)
        let legacyMain = try legacy.importFiles([tex], parent: legacyFolder.id)[0]
        let legacyFP = try ArtifactTeXInputs(legacy.sourceSet(for: legacyMain.id)).fingerprint
        let legacyLive = try legacy.liveFolderURL(for: legacyFolder.id)
        let marker = legacy.root.appendingPathComponent("manifest.json"), backup = legacy.root.appendingPathComponent("fixture-index-backup")
        rejects("format-3 to format-4 marker failure restores the previous live generation") {
            _ = try legacy.publishPDF(result(nextData, fingerprint: legacyFP), for: legacyMain.id, allowMigration: true, commitPermission: { operation in
                try fm.moveItem(at: marker, to: backup)
                try fm.createDirectory(at: marker, withIntermediateDirectories: false)
                defer { try? fm.removeItem(at: marker); try? fm.moveItem(at: backup, to: marker) }
                try operation()
            })
        }
        check(try legacy.needsGeneratedPDFConsent() && !fm.fileExists(atPath: legacyLive.appendingPathComponent("main.pdf").path), "failed migration retains format 3 and its original live-folder contents")
        let migrated = try legacy.publishPDF(result(nextData, fingerprint: legacyFP), for: legacyMain.id, allowMigration: true)
        check(try !legacy.needsGeneratedPDFConsent() && Data(contentsOf: legacyLive.appendingPathComponent("main.pdf")) == nextData, "approved migration upgrades metadata and the same live handle together")
        rejects("uncertain post-commit acknowledgement is surfaced") {
            _ = try legacy.publishPDF(result(firstData, fingerprint: legacyFP), for: legacyMain.id, commitPermission: { operation in
                try operation(); throw ArtifactStoreError(message: "Injected acknowledgement failure after commit")
            })
        }
        check(try legacy.savedPDF(for: legacyMain.id)?.data == firstData && Data(contentsOf: legacyLive.appendingPathComponent("main.pdf")) == firstData, "cleanup never deletes bytes still referenced by a published generation")
        let committedJob = ArtifactTeXCompiler()
        _ = try legacy.publishPDF(result(nextData, fingerprint: legacyFP), for: legacyMain.id, commitPermission: committedJob.publishIfActive)
        check(!committedJob.cancel(), "cancellation reports that publication already won its ordering point")
        check(migrated.entry.id == (try legacy.savedPDF(for: legacyMain.id))?.entry.id, "migration and later publication retain one logical output identity")
        let fixturePDF = root.appendingPathComponent("process.pdf"), gate = root.appendingPathComponent("process-gate")
        try firstData.write(to: fixturePDF)
        let children = try (0..<2).map { _ -> Process in
            let child = Process(); child.executableURL = URL(fileURLWithPath: args[0]).standardizedFileURL
            child.arguments = ["--publish-fixture", workspace.path, root.appendingPathComponent("legacy-store").path, legacyMain.id.uuidString, fixturePDF.path, gate.path]
            child.environment = ["HOME": fm.homeDirectoryForCurrentUser.path, "PATH": "/usr/bin:/bin", "TMPDIR": fm.temporaryDirectory.path]
            child.standardOutput = FileHandle.nullDevice; child.standardError = FileHandle.nullDevice
            try child.run(); return child
        }
        try Data().write(to: gate)
        children.forEach { $0.waitUntilExit() }
        check(children.allSatisfy { $0.terminationStatus == 0 }, "two owned processes can publish the same paper through the workspace lease")
        check(try legacy.allEntries().filter { $0.generatedPDF?.mainID == legacyMain.id }.count == 1 && legacy.savedPDF(for: legacyMain.id)?.data == firstData, "concurrent process publication keeps one output identity with a complete payload")
        let retainedRoot = legacy.root.appendingPathComponent("generated-pdfs")
        let existingCount = try fm.contentsOfDirectory(atPath: retainedRoot.path).count
        for _ in existingCount..<ArtifactStore.maximumGeneratedRevisions {
            try fm.createDirectory(at: retainedRoot.appendingPathComponent(UUID().uuidString), withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        rejects("revision-count budget stops publication without deleting retained revisions") { _ = try legacy.publishPDF(result(nextData, fingerprint: legacyFP), for: legacyMain.id) }
        let retained = reopened.root.appendingPathComponent("generated-pdfs").appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: retained, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let sparse = retained.appendingPathComponent("retained.pdf")
        _ = fm.createFile(atPath: sparse.path, contents: nil)
        let handle = try FileHandle(forWritingTo: sparse); try handle.truncate(atOffset: UInt64(ArtifactStore.maximumGeneratedBytes)); try handle.close()
        rejects("retention budget blocks new output instead of deleting old path targets") { _ = try reopened.publishPDF(result(nextData, fingerprint: freshFingerprint), for: main.id) }
        check(try Data(contentsOf: firstURL) == firstData, "storage pressure does not reclaim exposed revisions")
        print("\(checks) generated PDF checks passed")
    }
}
