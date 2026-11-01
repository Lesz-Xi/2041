// Offscreen native TeX controls; not installed-application, save-panel UI or VoiceOver acceptance.
import AppKit
import PDFKit
import Darwin
@main struct ArtifactTeXViewTests {
    static var checks = 0
    static func check(_ value: Bool, _ label: String) { checks += 1; print("\(value ? "ok" : "FAIL") - \(label)"); if !value { exit(1) } }
    static func pump(_ condition: () -> Bool, seconds: TimeInterval = 12) {
        let end = Date().addingTimeInterval(seconds)
        while !condition() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }
    static func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    static func main() throws {
        setbuf(stdout,nil); NSApplication.shared.setActivationPolicy(.prohibited)
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("2041-tex-view-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let work = root.appendingPathComponent("work"), base = root.appendingPathComponent("store")
        try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let source = work.appendingPathComponent("main.tex")
        let original = Data("\\documentclass{article}\\begin{document}Native PDF preview acceptance.\\newpage Second synthetic page.\\end{document}".utf8)
        try original.write(to: source)
        let store = try ArtifactStore(workspace: work, base: base)
        let main = try store.importFiles([source], parent: nil)[0]
        let window = NSWindow(contentRect: NSRect(x:0,y:0,width:528,height:730),styleMask:[.borderless],backing:.buffered,defer:false)
        let view = iTermArtifactsView(frame: window.contentView!.bounds, storageBase: base); window.contentView = view
        view.setWorkspaceDirectory(work.path,name:"TeX fixture")
        guard let collection = descendants(view).compactMap({$0 as? NSCollectionView}).first else { exit(1) }
        pump { collection.numberOfItems(inSection:0) == 1 }
        func openSelection(_ collection: NSCollectionView, window: NSWindow) {
            collection.selectionIndexPaths = [IndexPath(item:0,section:0)]
            if let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,characters:"\r",charactersIgnoringModifiers:"\r",isARepeat:false,keyCode:36) { collection.keyDown(with:event) }
        }
        openSelection(collection, window: window)
        pump { descendants(view).compactMap({$0 as? NSTextView}).contains(where:{$0.string.contains("Native PDF preview acceptance")}) }
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        guard let compile = buttons.first(where:{$0.action == NSSelectorFromString("compileTeXPreview")}),
              let download = buttons.first(where:{$0.action == NSSelectorFromString("downloadPDF")}),
              let sourceButton = buttons.first(where:{$0.action == NSSelectorFromString("toggleReadablePreview")}),
              let back = buttons.first(where:{$0.action == NSSelectorFromString("back")}),
              let pdf = descendants(view).compactMap({$0 as? PDFView}).first else { exit(1) }
        check(!compile.isHidden && compile.title == "Preview PDF" && compile.isEnabled,"TeX opens as source with an explicit Preview PDF control")
        check(pdf.document == nil && download.isHidden,"opening TeX does not compile or offer a nonexistent PDF download")
        var consents = 0
        view.confirmPDFStorageUpgrade = { _, reply in consents += 1; reply(false) }
        compile.performClick(nil); pump { compile.title != "Cancel" }
        check(try consents == 1 && pdf.document == nil && store.needsGeneratedPDFConsent(), "cancelled first-use consent neither compiles nor upgrades storage")
        view.confirmPDFStorageUpgrade = { _, reply in consents += 1; reply(true) }
        compile.performClick(nil); pump { compile.title != "Cancel" }
        check(pdf.document?.string?.contains("Native PDF preview acceptance") == true && !pdf.isHidden,"Preview PDF displays genuine compiler output in PDFKit")
        check(compile.title == "Recompile" && pdf.document?.pageCount == 2,"compiled preview exposes Recompile and both pages")
        let first = try store.savedPDF(for: main.id)!
        check(first.data.count > 0 && first.entry.name == "main.pdf", "successful native compilation publishes a saved PDF beside its source")
        check(!download.isHidden && download.isEnabled && download.title.isEmpty && download.accessibilityLabel() == "Download PDF", "saved output exposes one accessible icon-only Download PDF action")
        check(download.image?.representations.contains(where:{$0 is NSPDFImageRep}) == true, "download uses the bundled Phosphor Light vector")
        view.needsLayout = true; view.layoutSubtreeIfNeeded(); pdf.layoutSubtreeIfNeeded()
        check(!view.subviews.compactMap({$0 as? NSTextField}).contains(where:{ !$0.isHidden && ($0.stringValue.hasPrefix("TEX · ") || $0.stringValue.hasPrefix("Compiled PDF")) }), "successful PDF hides both redundant caption lines")
        let scrollers = descendants(pdf).compactMap { $0 as? NSScrollView }
        check(scrollers.contains { $0.verticalScroller.map { String(describing:type(of:$0)) == "ArtifactMicroScroller" } == true && $0.scrollerStyle == .overlay }, "PDFKit receives the shared micro overlay scroller")
        let lane = scrollers.compactMap(\.verticalScroller).first { String(describing:type(of:$0)) == "ArtifactMicroScroller" }
        check(lane.map { type(of:$0).scrollerWidth(for:.regular,scrollerStyle:.overlay) == 12 } == true, "PDF retains a 12-point native interaction lane around its thin thumb")
        pdf.goToNextPage(nil)
        check(pdf.currentPage.flatMap { pdf.document?.index(for:$0) } == 1, "native next-page navigation still works after scrollbar styling")
        let layoutDocument = pdf.document, layoutPage = pdf.currentPage
        for _ in 0..<40 { view.layout(); pdf.layout() }
        check(pdf.document === layoutDocument && pdf.currentPage === layoutPage, "repeated chrome layout preserves the same PDF and current page")
        check(scrollers.contains { $0.verticalScroller === lane }, "repeated layout retains the installed native micro scroller")
        if let documentScroll = scrollers.first(where: { $0.verticalScroller === lane }), let originalScroller = documentScroll.verticalScroller {
            documentScroll.verticalScroller = NSScroller(frame: originalScroller.frame)
            pdf.layout()
            check(documentScroll.verticalScroller.map { String(describing: type(of: $0)) == "ArtifactMicroScroller" } == true,
                  "PDFKit scroller replacement is restyled on the next layout")
            check(documentScroll.verticalScroller.map { $0.knobProportion > 0 && $0.knobProportion < 1 } == true,
                  "restyled PDF scroller has a usable proportional thumb without waiting for a user scroll")
        } else { check(false, "PDF document scroll view exists") }
        pdf.goToFirstPage(nil)
        func capture(_ name: String) throws {
            guard let directory = CommandLine.arguments.dropFirst().first else { return }
            view.needsLayout = true; view.layoutSubtreeIfNeeded(); pdf.needsLayout = true; pdf.layoutSubtreeIfNeeded()
            // PDFKit paints asynchronously; flash only this fixture's native scrollers for inspection.
            RunLoop.main.run(until:Date().addingTimeInterval(0.2))
            descendants(pdf).compactMap { $0 as? NSScrollView }.forEach { $0.flashScrollers() }
            RunLoop.main.run(until:Date().addingTimeInterval(0.05))
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { exit(1) }
            view.cacheDisplay(in:view.bounds,to:bitmap)
            try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:directory).appendingPathComponent(name+".png"))
        }
        view.appearance = NSAppearance(named:.darkAqua); try capture("compiled-dark")
        view.appearance = NSAppearance(named:.aqua); try capture("compiled-light")
        view.chromeScale = 1.35; view.frame.size.width = 320; try capture("compiled-narrow")
        check([download,compile].allSatisfy { $0.frame.height >= 32 && view.bounds.contains($0.frame) }, "download and recompile targets fit the narrow zoomed sidecar")
        view.chromeScale = 1; view.frame.size.width = 528
        let exported = work.appendingPathComponent("downloaded.pdf")
        view.presentPDFSavePanel = { panel, _, reply in
            check(panel.nameFieldStringValue == "main.pdf" && panel.allowedContentTypes.map(\.identifier) == ["com.adobe.pdf"] && !panel.allowsOtherFileTypes, "native Save request has the expected filename and PDF restriction")
            reply(exported)
        }
        download.performClick(nil); pump { download.isEnabled }
        check(try Data(contentsOf:exported) == first.data, "Download saves the exact displayed compiler bytes")
        check(try store.savedPDF(for:main.id)?.revision.id == first.revision.id, "Download never recompiles or creates a second revision")
        view.presentPDFSavePanel = { _, _, reply in reply(nil) }
        download.performClick(nil)
        check(download.isEnabled, "cancelled Save request returns to a usable download action")
        let firstPDF = pdf.document
        compile.performClick(nil); pump { compile.title != "Cancel" }
        check(try pdf.document != nil && pdf.document !== firstPDF && store.savedPDF(for:main.id)?.revision.id != first.revision.id, "Recompile runs a fresh job and publishes a fresh revision")
        check(consents == 2, "format consent is not repeated after successful migration")
        sourceButton.performClick(nil)
        check(pdf.isHidden && pdf.document == nil && download.isHidden && compile.title == "Recompile", "Source releases the PDF view and hides export without losing the saved output")
        let beforeToggle = try store.savedPDF(for:main.id)!.revision.id
        sourceButton.performClick(nil)
        check(try !pdf.isHidden && pdf.document != nil && store.savedPDF(for:main.id)?.revision.id == beforeToggle, "returning to saved Preview does not recompile")
        let cancelRevision = try store.savedPDF(for:main.id)!.revision.id
        compile.performClick(nil); compile.performClick(nil)
        check(try compile.title == "Recompile" && store.savedPDF(for:main.id)?.revision.id == cancelRevision && pdf.document != nil, "immediate compilation cancellation preserves the last PDF")
        back.performClick(nil)
        check(collection.numberOfItems(inSection:0) == 2, "returning to shelf shows one main.tex and one main.pdf")
        // A fresh native view reads the saved result, not a temporary preview or a new compilation.
        let window2 = NSWindow(contentRect:window.frame,styleMask:[.borderless],backing:.buffered,defer:false)
        let reopened = iTermArtifactsView(frame:window2.contentView!.bounds,storageBase:base); window2.contentView = reopened
        var unexpectedCompile = false; reopened.confirmPDFStorageUpgrade = { _, reply in unexpectedCompile = true; reply(false) }
        reopened.setWorkspaceDirectory(work.path,name:"Reopen fixture")
        let reopenedCollection = descendants(reopened).compactMap({$0 as? NSCollectionView}).first!
        let search = descendants(reopened).compactMap({$0 as? NSSearchField}).first!
        pump { reopenedCollection.numberOfItems(inSection:0) == 2 }
        search.stringValue = "main.tex"; reopened.controlTextDidChange(Notification(name:NSControl.textDidChangeNotification,object:search))
        openSelection(reopenedCollection,window:window2)
        let reopenedPDF = descendants(reopened).compactMap({$0 as? PDFView}).first!
        pump { reopenedPDF.document != nil }
        check(reopenedPDF.document?.pageCount == 2 && !unexpectedCompile, "fresh view reopens the durable PDF without starting a compiler")
        // Change selected sources and then make one unavailable: deterministic failure before execution.
        let bib = work.appendingPathComponent("extra.bib"); try Data("@book{fixture,title={Fixture}}".utf8).write(to:bib)
        let extra = try store.importFiles([bib],parent:nil)[0]
        try store.setCompanions(for:main.id,ids:[extra.id],replacing:[])
        pump { reopened.subviews.compactMap({$0 as? NSTextField}).contains { !$0.isHidden && $0.stringValue.hasPrefix("Previous PDF") } }
        check(reopenedPDF.document != nil && reopened.subviews.compactMap({$0 as? NSTextField}).contains { !$0.isHidden && $0.stringValue.hasPrefix("Previous PDF") }, "changed sources retain the PDF with an explicit previous-result warning")
        let reopenedSource = reopened.subviews.compactMap({$0 as? NSButton}).first { $0.action == NSSelectorFromString("toggleReadablePreview") }!
        reopenedSource.performClick(nil); reopenedSource.performClick(nil)
        check(reopened.subviews.compactMap({$0 as? NSTextField}).contains { !$0.isHidden && $0.stringValue.hasPrefix("Previous PDF") }, "Source/Preview toggling cannot erase the stale-result warning")
        _ = try store.remove([extra.id])
        let reopenedCompile = reopened.subviews.compactMap({$0 as? NSButton}).first { $0.action == NSSelectorFromString("compileTeXPreview") }!
        pump { reopenedPDF.document != nil && reopenedCompile.isEnabled }
        reopenedCompile.performClick(nil); pump { reopenedCompile.title != "Cancel" }
        check(try reopenedPDF.document != nil && store.savedPDF(for:main.id)?.revision.id == cancelRevision, "failed recompile leaves the previous successful PDF available")
        check(try Data(contentsOf:store.fileURL(for:main.id)) == original,"native preview leaves managed TeX bytes unchanged")
        let reopenedDownload = reopened.subviews.compactMap({$0 as? NSButton}).first { $0.action == NSSelectorFromString("downloadPDF") }!
        var delayedReply: ((URL?) -> Void)?
        reopened.presentPDFSavePanel = { _, _, reply in delayedReply = reply }
        reopenedDownload.performClick(nil)
        reopened.setWorkspaceDirectory("",name:"")
        let staleExport = work.appendingPathComponent("stale-export.pdf"); delayedReply?(staleExport)
        check(!fm.fileExists(atPath:staleExport.path) && reopenedPDF.document == nil && reopenedDownload.isHidden,"workspace switch suppresses pending old-preview export and releases its PDF")
        // A damaged saved result must leave the valid source and explicit repair path usable.
        try store.setCompanions(for:main.id,ids:[],replacing:[extra.id])
        let damagedURL = try store.fileURL(for:first.entry.id)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:damagedURL.path)
        let oldBytes = try Data(contentsOf:damagedURL)
        try Data(repeating:0,count:oldBytes.count).write(to:damagedURL)
        let window3 = NSWindow(contentRect:window.frame,styleMask:[.borderless],backing:.buffered,defer:false)
        let repair = iTermArtifactsView(frame:window3.contentView!.bounds,storageBase:base); window3.contentView = repair
        repair.setWorkspaceDirectory(work.path,name:"Repair fixture")
        let repairCollection = descendants(repair).compactMap({$0 as? NSCollectionView}).first!
        let repairSearch = descendants(repair).compactMap({$0 as? NSSearchField}).first!
        pump { repairCollection.numberOfItems(inSection:0) >= 2 }
        repairSearch.stringValue = "main.tex"; repair.controlTextDidChange(Notification(name:NSControl.textDidChangeNotification,object:repairSearch))
        openSelection(repairCollection,window:window3)
        let repairCompile = repair.subviews.compactMap({$0 as? NSButton}).first { $0.action == NSSelectorFromString("compileTeXPreview") }!
        pump { repairCompile.isEnabled && descendants(repair).compactMap({$0 as? NSTextView}).contains { $0.string.contains("Native PDF preview acceptance") } }
        check(repairCompile.isEnabled && repair.subviews.compactMap({$0 as? NSTextField}).contains { $0.stringValue.hasPrefix("Saved PDF unavailable") }, "corrupt saved PDF falls back to readable source with a usable compile action")
        repairCompile.performClick(nil); pump { repairCompile.title != "Cancel" }
        check(try store.savedPDF(for:main.id)?.data != nil && descendants(repair).compactMap({$0 as? PDFView}).contains { $0.document?.pageCount == 2 }, "explicit recompile repairs the corrupt derived result without editing source bytes")
        print("\(checks) native TeX UI checks passed")
    }
}
