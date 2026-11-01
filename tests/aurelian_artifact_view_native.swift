// Offscreen AppKit harness, not a built/running 2041 integration test.
import AppKit
import PDFKit
import Darwin

@main
struct ArtifactViewTests {
    static var failures = 0
    static func check(_ ok: Bool, _ label: String) {
        print("\(ok ? "ok" : "FAIL") - \(label)")
        if !ok { failures += 1 }
    }
    static func pump(until condition: () -> Bool, seconds: TimeInterval = 5) {
        let end = Date().addingTimeInterval(seconds)
        while !condition() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }
    static func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    static func main() throws {
        setbuf(stdout, nil)
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let fm = FileManager.default
        let temporary = ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory
        let root = temporary.resolvingSymlinksInPath().appendingPathComponent("2041-artifact-view-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let work = root.appendingPathComponent("work")
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        let base = root.appendingPathComponent("support")
        let source = work.appendingPathComponent("manuscript.tex")
        try Data("\\documentclass{article}\n\\title{Test}\n\\addbibresource{references.v0.6.bib}\n".utf8).write(to: source)
        let notes = work.appendingPathComponent("notes.md")
        let noteText = "# Notes\n<!-- impeccable:product-schema 1 -->\n<!-- metadata\n    private-field: do not display\n-->\nSource text\n\n" + (1...120).map { "Line \($0): a read-only Markdown preview keeps its source and native scrolling." }.joined(separator: "\n")
        try Data(noteText.utf8).write(to: notes)
        let imageURL = work.appendingPathComponent("figure.png")
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 16, pixelsHigh: 16, bitsPerSample: 8,
                                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                           bytesPerRow: 0, bitsPerPixel: 0) else { check(false, "image fixture"); exit(1) }
        var rgba = [51, 115, 204, 255]
        for x in 0..<16 { for y in 0..<16 { bitmap.setPixel(&rgba, atX: x, y: y) } }
        guard let png = bitmap.representation(using: .png, properties: [:]) else { check(false, "PNG fixture"); exit(1) }
        try png.write(to: imageURL)
        let pdfURL = work.appendingPathComponent("paper.pdf")
        let document = PDFDocument()
        let image = NSImage(size: NSSize(width: 16, height: 16)); image.addRepresentation(bitmap)
        guard let page = PDFPage(image: image) else { check(false, "PDF fixture"); exit(1) }
        document.insert(page, at: 0); check(document.write(to: pdfURL), "PDF fixture written")
        let store = try ArtifactStore(workspace: work, base: base)
        let folder = try store.createFolder(name: "Research", parent: nil, favorite: true)
        let imported = try store.importFiles([source, notes, imageURL, pdfURL], parent: nil)
        let folderNote = work.appendingPathComponent("design-details.md")
        try Data("```html\n<!-- deliberate-example -->\n```\nOne note inside this folder.\n".utf8).write(to: folderNote)
        _ = try store.importFiles([folderNote], parent: folder.id)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 528, height: 730), styleMask: [.borderless], backing: .buffered, defer: false)
        let view = iTermArtifactsView(frame: NSRect(x: 0, y: 0, width: 528, height: 730), storageBase: base)
        window.contentView = view
        view.appearance = NSAppearance(named: .darkAqua)
        view.setWorkspaceDirectory(work.path, name: "Fixture")
        guard let collection = descendants(view).compactMap({ $0 as? NSCollectionView }).first,
              let search = descendants(view).compactMap({ $0 as? NSSearchField }).first else { check(false, "native controls exist"); exit(1) }
        pump { collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 5 }
        view.layoutSubtreeIfNeeded(); collection.layoutSubtreeIfNeeded()
        func capture(_ name: String) throws {
            guard let directory = CommandLine.arguments.dropFirst().first else { return }
            view.layoutSubtreeIfNeeded(); collection.layoutSubtreeIfNeeded()
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { check(false, "offscreen render available"); return }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            guard let data = bitmap.representation(using: .png, properties: [:]) else { check(false, "PNG render available"); return }
            let url = URL(fileURLWithPath: directory).appendingPathComponent(name + ".png")
            try data.write(to: url, options: .withoutOverwriting)
            print("capture: \(url.path)")
        }
        pump { descendants(collection).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("# Notes") } }
        try capture("shelf")
        check(collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 5, "async load renders folder and four files")
        check(collection.frame.width > 400, "collection receives a usable document width")
        let imageCard = (0..<5).compactMap { collection.item(at: IndexPath(item: $0, section: 0)) }.first { $0.view.accessibilityLabel()?.hasPrefix("figure.png,") == true }
        check(imageCard.map { item in
            let fields = descendants(item.view).compactMap { $0 as? NSTextField }
            return fields.contains { $0.stringValue == "figure.png" && $0.isHidden }
                && fields.contains { $0.stringValue.hasPrefix("PNG · ") && !$0.isHidden && $0.font?.pointSize == 10 }
                && item.view.toolTip == "figure.png"
        } == true, "image card displays only micro format/size; filename remains in hover and accessibility")
        check(descendants(collection).compactMap { $0 as? NSTextField }.filter { $0.stringValue.contains(" · ") }.allSatisfy { $0.font?.pointSize == 10 }, "file metadata uses a consistent 10-point secondary style")
        check(!descendants(collection).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("impeccable:") || $0.stringValue.contains("private-field:") }, "Markdown card teasers omit standalone schema and indented metadata comments")
        guard let importAction = view.subviews.compactMap({ $0 as? NSButton }).first(where: { $0.title == "Import" }),
              let folderAction = view.subviews.compactMap({ $0 as? NSButton }).first(where: { $0.toolTip == "New folder" }) else {
            check(false, "header actions exist"); exit(1)
        }
        check(importAction.font == .systemFont(ofSize: 13, weight: .regular) && folderAction.image?.size.width == 16, "header matches sidebar 13-point regular UI text with a 16-point glyph")
        check(folderAction.image?.isTemplate == true && folderAction.image?.representations.contains(where: { $0 is NSPDFImageRep }) == true,
              "new-folder glyph is the bundled Phosphor Light vector, not a system fallback")
        check(importAction.accessibilityLabel() == "Import files" && folderAction.accessibilityLabel() == "New folder", "quiet actions retain accessible names")
        folderAction.updateTrackingAreas()
        check(folderAction.trackingAreas.contains { $0.options.contains(.activeInActiveApp) }, "header hover remains available when the terminal, not the sidecar panel, is key")
        if let hover = NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                               context: nil, eventNumber: 0, trackingNumber: 0, userData: nil) {
            folderAction.mouseEntered(with: hover)
            try capture("header-hover")
            folderAction.mouseExited(with: hover)
        }
        check(!view.subviews.compactMap { $0 as? NSTextField }.contains { !$0.isHidden && $0.stringValue.contains(" · Local") }, "shelf omits the redundant workspace subtitle")
        for (index, width) in [340.0, 620.0, 320.0, 528.0].enumerated() {
            view.layoutSubtreeIfNeeded()
            let oldWidth = view.bounds.width, importX = importAction.frame.minX, folderX = folderAction.frame.minX
            if index.isMultiple(of: 2) { view.frame = NSRect(x: 0, y: 0, width: width, height: 730) }
            else { view.setFrameSize(NSSize(width: width, height: 730)) }
            // No forced layout or run-loop pump after resize: match the native host's live drag.
            let delta = width - oldWidth
            check(abs(importAction.frame.minX - importX - delta) < 0.5 && abs(folderAction.frame.minX - folderX - delta) < 0.5,
                  "header actions immediately track frame-only resize to \(Int(width)) points")
            check(view.bounds.contains(importAction.frame) && view.bounds.contains(folderAction.frame), "resized actions remain inside their panel")
        }
        let first = collection.item(at: IndexPath(item: 0, section: 0))
        check(first.map { descendants($0.view).compactMap { $0 as? NSTextField }.contains { $0.stringValue == "Research" } } == true,
              "favorite folder precedes files")
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        collection.layoutSubtreeIfNeeded()
        func checkSelection(_ label: String) {
            guard let item = collection.item(at: IndexPath(item: 0, section: 0)),
                  let border = item.view.layer?.borderColor,
                  let ink = NSColor(cgColor: border)?.usingColorSpace(.sRGB) else {
                check(false, "\(label): selection style exists"); return
            }
            check(abs(ink.redComponent-ink.greenComponent) < 0.001 && abs(ink.redComponent-ink.blueComponent) < 0.001, "\(label): selection outline is monochrome")
            let pixel = 1 / max(1, window.backingScaleFactor)
            check(abs((item.view.layer?.borderWidth ?? 0)-pixel) < 0.01, "\(label): selection outline is one physical pixel")
            check(descendants(item.view).compactMap { $0 as? NSTextField }.contains { $0.stringValue == "1 item" }, "\(label): singular folder count is accurate")
        }
        checkSelection("dark")
        try capture("selected-folder-dark")
        view.surfaceColor = NSColor(srgbRed: 0.96, green: 0.96, blue: 0.94, alpha: 1)
        view.appearance = NSAppearance(named: .aqua)
        view.layoutSubtreeIfNeeded(); collection.layoutSubtreeIfNeeded()
        checkSelection("light")
        pump { descendants(collection).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("# Notes") } }
        check(collection.selectionIndexPaths == [IndexPath(item: 0, section: 0)], "appearance changes preserve the selected folder")
        try capture("selected-folder-light")
        view.chromeScale = 1.25
        check(collection.selectionIndexPaths == [IndexPath(item: 0, section: 0)], "chrome zoom preserves the selected folder")
        view.chromeScale = 1
        view.surfaceColor = nil; view.appearance = NSAppearance(named: .darkAqua)
        view.layoutSubtreeIfNeeded(); collection.layoutSubtreeIfNeeded()
        search.stringValue = "notes"
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        view.layoutSubtreeIfNeeded(); collection.layoutSubtreeIfNeeded()
        check(collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 1, "search filters files")
        // Wait for the worker-prepared URL, then exercise the same explicit native action as the menu.
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        var references: [String] = []
        view.onReferencePaths = { references = $0 }
        let action = NSSelectorFromString("referenceSelection")
        pump(until: { _ = view.perform(action); return !references.isEmpty })
        check(references.count == 1 && references.first?.hasSuffix("notes.md") == true, "explicit reference returns one managed file path")
        check(references.allSatisfy { !$0.contains("\n") && !$0.contains("\r") }, "reference action adds no send/newline")
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                       context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) { collection.keyDown(with: event) }
        pump { descendants(view).compactMap { $0 as? NSTextView }.contains { $0.string.contains("# Notes") } }
        check(descendants(view).compactMap { $0 as? NSTextView }.contains { $0.string.contains("# Notes") && !$0.isEditable }, "Markdown preview is read only and loads source bytes")
        let initialMode = view.subviews.compactMap { $0 as? NSButton }.first { $0.action == NSSelectorFromString("toggleReadablePreview") }
        let initialReader = view.subviews.compactMap { $0 as? ArtifactRenderedPreview }.first
        check(initialReader != nil && initialMode?.toolTip == "View source" && descendants(view).compactMap { $0 as? NSTextView }.first?.enclosingScrollView?.isHidden == true,
              "opening Markdown defaults to rendered Preview, not Source")
        initialMode?.performClick(nil)
        check(view.subviews.compactMap { $0 as? ArtifactRenderedPreview }.isEmpty && initialMode?.toolTip == "View readable preview", "Source remains an explicit reversible action")
        view.setWorkspaceDirectory(work.path, name: "Fixture")
        check(view.subviews.compactMap { $0 as? NSTextField }.contains { !$0.isHidden && $0.stringValue.hasPrefix("MD · ") && $0.font?.pointSize == 10 && !$0.stringValue.contains("Read only") },
              "same-workspace refresh preserves micro metadata without redundant Read only copy")
        view.layoutSubtreeIfNeeded()
        let previewBack = descendants(view).compactMap { $0 as? NSButton }.first { $0.toolTip == "Back to parent folder" }
        check(previewBack?.image?.isTemplate == true && previewBack?.image?.size.width == 14 && previewBack?.image?.representations.contains(where: { $0 is NSPDFImageRep }) == true,
              "folder and preview Back share a 14-point Phosphor Light vector")
        check(previewBack?.frame.height == 32 && previewBack?.accessibilityLabel() == "Back to parent folder", "micro Back preserves its hit target and accessible name")
        let revealAction = NSSelectorFromString("reveal")
        let previewActions = view.subviews.compactMap { $0 as? NSButton }.filter { $0.action == action || $0.action == revealAction }
        guard previewActions.count == 2, let addIcon = previewActions.first(where: { $0.action == action }),
              let finderIcon = previewActions.first(where: { $0.action == revealAction }) else { check(false, "preview has both explicit actions"); exit(1) }
        // AppKit normalizes an empty attributed title to imageOverlaps during drawing.
        check(previewActions.allSatisfy { $0.title.isEmpty && $0.attributedTitle.string.isEmpty && ($0.imagePosition == .imageOnly || $0.imagePosition == .imageOverlaps) }, "preview actions display icons instead of descriptions")
        check(previewActions.allSatisfy { $0.image?.isTemplate == true && $0.image?.size == NSSize(width: 16, height: 16) && $0.image?.representations.contains(where: { $0 is NSPDFImageRep }) == true }, "preview actions use bundled 16-point Phosphor Light vectors")
        check(previewActions.allSatisfy { $0.frame.size == NSSize(width: 32, height: 32) && !$0.isBordered && $0.focusRingType == .exterior }, "icon-only actions retain quiet 32-point targets and focus-ring configuration")
        check(addIcon.toolTip == "Add file paths to the prompt without sending" && addIcon.accessibilityLabel() == addIcon.toolTip && finderIcon.toolTip == "Reveal in Finder" && finderIcon.accessibilityLabel() == finderIcon.toolTip, "icon-only actions keep explanatory tooltips and accessible names")
        check(addIcon.target === view && finderIcon.target === view, "both icons remain bound to the existing view actions")
        references = []; addIcon.performClick(nil)
        check(references.count == 1 && references.first?.hasSuffix("notes.md") == true, "clicking the add-paths icon references the current preview")
        check(references.allSatisfy { !$0.contains("\n") && !$0.contains("\r") }, "add-paths icon preserves the no-send path callback")
        guard let textView = descendants(view).compactMap({ $0 as? NSTextView }).first(where: { $0.string.contains("# Notes") }),
              let textScroll = textView.enclosingScrollView, let scroller = textScroll.verticalScroller else { check(false, "preview has a native scrollbar"); exit(1) }
        textScroll.layoutSubtreeIfNeeded()
        pump { scroller.knobProportion > 0 && scroller.knobProportion < 1 }
        check(textScroll.scrollerStyle == .overlay && scroller.scrollerStyle == .overlay && scroller.controlSize == .small, "preview uses a small overlay scroller without a permanent track")
        check(type(of: scroller).scrollerWidth(for: .small, scrollerStyle: .overlay) == 12, "micro thumb retains a 12-point native interaction lane")
        check(scroller.knobProportion > 0 && scroller.knobProportion < 1, "long Markdown has a proportional native scroll thumb")
        let origin = textScroll.contentView.bounds.origin
        textScroll.contentView.scroll(to: NSPoint(x: 0, y: origin.y + 100)); textScroll.reflectScrolledClipView(textScroll.contentView)
        check(textScroll.contentView.bounds.origin.y > origin.y, "preview scroll position changes through the native clip view")
        func checkMicroThumb(_ label: String) {
            view.layoutSubtreeIfNeeded()
            let knob = scroller.convert(scroller.rect(for: .knob), to: view)
            let lane = scroller.convert(scroller.bounds, to: view)
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { check(false, "thumb render exists"); return }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let sx = CGFloat(bitmap.pixelsWide) / view.bounds.width
            let sy = CGFloat(bitmap.pixelsHigh) / view.bounds.height
            let x = Int(knob.midX*sx), y = Int(knob.midY*sy)
            guard let ink = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                  let background = bitmap.colorAt(x: x-Int(4*sx), y: y)?.usingColorSpace(.sRGB) else {
                check(false, "thumb colors exist"); return
            }
            func luminance(_ color: NSColor) -> CGFloat {
                func linear(_ value: CGFloat) -> CGFloat { value <= 0.04045 ? value/12.92 : pow((value+0.055)/1.055, 2.4) }
                return 0.2126*linear(color.redComponent) + 0.7152*linear(color.greenComponent) + 0.0722*linear(color.blueComponent)
            }
            let a = luminance(ink), b = luminance(background)
            let ratio = (max(a,b)+0.05)/(min(a,b)+0.05)
            check(ratio >= 3, "\(label): micro thumb has at least 3:1 contrast (\(String(format: "%.2f", Double(ratio))):1)")
            let painted = (Int(ceil(lane.minX*sx))..<Int(floor(lane.maxX*sx))).filter { pixel in
                guard let color = bitmap.colorAt(x: pixel, y: y)?.usingColorSpace(.sRGB) else { return false }
                return abs(color.redComponent-background.redComponent) > 0.03
            }.count
            check(painted > 0 && CGFloat(painted) <= ceil(3*sx), "\(label): painted thumb is no wider than three points")
        }
        checkMicroThumb("dark")
        try capture("preview")
        if let hover = NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                               context: nil, eventNumber: 0, trackingNumber: 0, userData: nil) {
            previewBack?.mouseEntered(with: hover); try capture("preview-back-hover"); previewBack?.mouseExited(with: hover)
        }
        view.surfaceColor = NSColor(srgbRed: 0.96, green: 0.96, blue: 0.94, alpha: 1); view.appearance = NSAppearance(named: .aqua)
        checkMicroThumb("light")
        try capture("preview-light")
        view.chromeScale = 1.25; view.frame.size = NSSize(width: 320, height: 600); view.layoutSubtreeIfNeeded()
        check(previewActions.allSatisfy { view.bounds.contains($0.frame) && $0.frame.size == NSSize(width: 40, height: 40) && $0.image?.size == NSSize(width: 20, height: 20) }, "zoomed narrow preview scales icon glyphs and usable targets")
        check(!addIcon.frame.intersects(finderIcon.frame) && addIcon.frame.minY == finderIcon.frame.minY, "narrow preview keeps both icons in one nonoverlapping footer")
        check(textScroll.frame.maxY <= addIcon.frame.minY-15, "preview content stays clear of the icon footer")
        try capture("preview-narrow-zoom")
        view.chromeScale = 0.75; view.layoutSubtreeIfNeeded()
        check(previewActions.allSatisfy { $0.frame.width >= 32 && $0.frame.height >= 32 && view.bounds.contains($0.frame) }, "zooming out does not shrink preview icon targets below 32 points")
        view.chromeScale = 1; view.frame.size = NSSize(width: 528, height: 730)
        view.surfaceColor = nil; view.appearance = NSAppearance(named: .darkAqua)
        guard let mode = view.subviews.compactMap({ $0 as? NSButton }).first(where: { $0.action == NSSelectorFromString("toggleReadablePreview") }) else { check(false,"source/preview control exists"); exit(1) }
        check(!mode.isHidden && mode.isEnabled && mode.toolTip == "View readable preview" && mode.frame.width >= 32 && mode.frame.height >= 32 && mode.image?.representations.contains(where: { $0 is NSPDFImageRep }) == true, "Markdown exposes the bundled, usable source/preview toggle")
        let originalSource = textView.string
        guard let noteEntry = imported.first(where: { $0.name == "notes.md" }) else { check(false,"managed Markdown fixture exists"); exit(1) }
        let managedNote = try store.fileURL(for: noteEntry.id)
        let originalBytes = try Data(contentsOf: managedNote)
        mode.performClick(nil)
        if let reader = view.subviews.compactMap({ $0 as? ArtifactRenderedPreview }).first {
            var rendered = false
            reader.onFinished = { rendered = $0 }
            pump(until: { rendered }, seconds:15)
            check(rendered && textScroll.isHidden && mode.toolTip == "View source", "toggle opens the same Markdown in a readable renderer")
        } else { check(false,"readable renderer is attached") }
        mode.performClick(nil)
        check(!textScroll.isHidden && textView.string == originalSource && view.subviews.compactMap({ $0 as? ArtifactRenderedPreview }).isEmpty, "returning to Source preserves exact text and releases the renderer")
        check(try Data(contentsOf: managedNote) == originalBytes, "Source/Preview toggling leaves the managed file bytes unchanged")
        previewBack?.performClick(nil)
        for (query, isPDF) in [("figure.png", false), ("paper.pdf", true)] {
            search.stringValue = query; view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
            collection.layoutSubtreeIfNeeded(); collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
            if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                           context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) { collection.keyDown(with: event) }
            pump {
                if isPDF { return view.subviews.compactMap { $0 as? PDFView }.contains { $0.document?.pageCount == 1 && !$0.isHidden } }
                return view.subviews.compactMap { $0 as? NSImageView }.contains { $0.image?.size.width == 16 && !$0.isHidden }
            }
            if isPDF { check(view.subviews.compactMap { $0 as? PDFView }.contains { $0.document?.pageCount == 1 && !$0.isHidden }, "PDF preview opens the imported page") }
            else { check(view.subviews.compactMap { $0 as? NSImageView }.contains { $0.image?.size.width == 16 && !$0.isHidden }, "image preview decodes the managed image") }
            try capture(isPDF ? "pdf-preview" : "image-preview")
            previewBack?.performClick(nil)
        }
        search.stringValue = ""
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        collection.layoutSubtreeIfNeeded()
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                       context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) { collection.keyDown(with: event) }
        check(collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 1, "keyboard Return opens a folder with its Markdown note")
        view.layoutSubtreeIfNeeded()
        check(view.subviews.compactMap { $0 as? NSTextField }.contains { !$0.isHidden && $0.stringValue == "Research" }, "folder navigation keeps its location label")
        pump { descendants(collection).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("deliberate-example") } }
        check(descendants(collection).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("<!-- deliberate-example -->") }, "Markdown card teasers preserve deliberately fenced comment examples")
        try capture("folder")
        let back = descendants(view).compactMap { $0 as? NSButton }.first { $0.toolTip == "Back to parent folder" }
        back?.performClick(nil)
        check(collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 5, "Back returns to the shelf")
        search.stringValue = "notes.md"
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        _ = view.perform(NSSelectorFromString("removeSelection"))
        pump { collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 0 }
        check(collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 0, "Remove updates the shelf asynchronously")
        search.stringValue = "figure.png"
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                       context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) { collection.keyDown(with: event) }
        pump { view.subviews.compactMap { $0 as? NSImageView }.contains { !$0.isHidden } }
        let undo = view.subviews.compactMap { $0 as? NSButton }.first { $0.title == "Undo remove" }
        check(undo?.isHidden == true, "pending removal recovery does not reappear over preview content")
        previewBack?.performClick(nil)
        undo?.performClick(nil)
        search.stringValue = ""
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        pump { collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 5 }
        check(collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 5, "Undo restores the removed file in the shelf")
        view.frame.size = NSSize(width: 320, height: 600); view.layoutSubtreeIfNeeded()
        let directButtons = view.subviews.compactMap { $0 as? NSButton }.filter { !$0.isHidden }
        check(directButtons.allSatisfy { view.bounds.contains($0.frame) }, "visible controls fit the narrow sidecar")
        check(directButtons.allSatisfy { $0.frame.height >= 32 }, "compact controls retain 32-point hit areas")
        check(directButtons.allSatisfy { $0.title != "Button" }, "icon-only controls do not render the default Button title")
        try capture("narrow")
        view.chromeScale = 1.25; view.layoutSubtreeIfNeeded()
        check(view.subviews.compactMap { $0 as? NSButton }.filter { !$0.isHidden }.allSatisfy { view.bounds.contains($0.frame) }, "zoomed controls fit the narrow sidecar")
        try capture("narrow-zoom")
        view.chromeScale = 1; view.frame.size = NSSize(width: 528, height: 730)
        view.surfaceColor = NSColor(srgbRed: 0.96, green: 0.96, blue: 0.94, alpha: 1)
        view.appearance = NSAppearance(named: .aqua)
        pump { descendants(collection).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("# Notes") } }
        try capture("light")
        check(view.layer?.backgroundColor?.alpha == 1, "light shelf paints an opaque readable surface matching its host color")
        // Source sets use explicit existing-file selection; ordinary add-paths remains individual.
        let bibURL = work.appendingPathComponent("references.v0.6.bib")
        let oldBibURL = work.appendingPathComponent("references.v0.5.bib")
        try Data("@book{right, title={Right version}}".utf8).write(to: bibURL)
        try Data("@book{old, title={Old version}}".utf8).write(to: oldBibURL)
        let bibs = try store.importFiles([bibURL, oldBibURL], parent: nil)
        let texEntry = imported[0]
        let texBytes = try Data(contentsOf: store.fileURL(for: texEntry.id))
        search.stringValue = "manuscript.tex"
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        pump { collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 1 }
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                       context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) { collection.keyDown(with: event) }
        guard let sources = view.subviews.compactMap({ $0 as? NSButton }).first(where: { $0.action == NSSelectorFromString("showSourceSetMenu:") }) else { check(false,"Sources control exists"); exit(1) }
        pump { sources.menu?.items.count == 3 }
        view.layoutSubtreeIfNeeded()
        check(!sources.isHidden && sources.frame.height >= 32 && sources.frame.width >= 32, "TeX preview exposes a usable Sources control")
        check(sources.title.isEmpty && sources.image?.isTemplate == true && sources.image?.representations.contains(where: { $0 is NSPDFImageRep }) == true && sources.image?.size.width == 16 && sources.accessibilityLabel() == "Paper source-set actions" && sources.toolTip?.contains("source") == true,
              "Sources is a bundled Phosphor Light icon with an accessible name and tooltip")
        check(view.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue == "1 file · Check sources" }, "missing bibliography is visible, not silently paired by version")
        guard let choose = sources.menu?.items.first(where: { $0.title == "Choose companion files…" }),
              let noSetReference = sources.menu?.items.first(where: { $0.title == "Add source-set paths to prompt" }) else { check(false,"source-set actions exist"); exit(1) }
        check(!noSetReference.isEnabled, "source-set reference is disabled before companions are associated")
        let beforeChooser = try Data(contentsOf: store.root.appendingPathComponent("manifest.json"))
        let picker = ArtifactCompanionPicker(entries: try store.allEntries(), mainID: texEntry.id, selected: [bibs[0].id])
        check(!picker.candidates.contains { $0.id == texEntry.id || $0.isFolder }, "companion chooser excludes the main and folders")
        check(picker.orderedSelection == [bibs[0].id], "chooser preselects exact saved identities")
        if let table = picker.scroll.documentView as? NSTableView,
           let row = picker.candidates.firstIndex(where: { $0.id == bibs[1].id }),
           let button = picker.tableView(table, viewFor: table.tableColumns.first, row: row) as? NSButton {
            button.performClick(nil)
            check(picker.selectedIDs.contains(bibs[1].id), "native checkbox selects the explicit other version without substitution")
        } else { check(false,"native checkbox available") }
        check(try Data(contentsOf: store.root.appendingPathComponent("manifest.json")) == beforeChooser, "checkbox edits do not persist before Save")
        _ = view.perform(NSSelectorFromString("chooseCompanions:"), with: choose)
        pump { window.attachedSheet != nil }
        if let sheet = window.attachedSheet {
            check(descendants(sheet.contentView ?? NSView()).contains { $0 is NSScrollView }, "actual chooser sheet contains the native file checklist")
            window.endSheet(sheet, returnCode: .alertSecondButtonReturn); sheet.orderOut(nil)
            pump { window.attachedSheet == nil }
            check(try Data(contentsOf: store.root.appendingPathComponent("manifest.json")) == beforeChooser, "Cancel leaves association metadata unchanged")
        } else { check(false,"companion sheet opens") }
        _ = view.perform(NSSelectorFromString("chooseCompanions:"), with: choose)
        pump { window.attachedSheet != nil }
        if let sheet = window.attachedSheet {
            let bibButton = descendants(sheet.contentView ?? NSView()).compactMap { $0 as? NSButton }.first { $0.title == "references.v0.6.bib" }
            check(bibButton != nil, "sheet lists the exact requested bibliography")
            bibButton?.performClick(nil)
            window.endSheet(sheet, returnCode: .alertFirstButtonReturn); sheet.orderOut(nil)
            pump { sources.menu?.items.first(where: { $0.title == "Add source-set paths to prompt" })?.isEnabled == true }
            check(try store.sourceSet(for: texEntry.id).main.companionIDs == [bibs[0].id], "saving the actual sheet persists the explicit companion")
        } else { check(false,"companion sheet reopens") }
        guard let setReference = sources.menu?.items.first(where: { $0.title == "Add source-set paths to prompt" }) else { check(false,"source-set reference prepared"); exit(1) }
        references = []
        _ = view.perform(NSSelectorFromString("referenceSourceSet:"), with: setReference)
        check(references == (try store.sourceSet(for: texEntry.id).urls?.map(\.path) ?? []), "explicit source-set action references main and bibliography together")
        check(references.count == 2 && references.allSatisfy { !$0.contains("\n") && !$0.contains("\r") }, "source-set callback retains no-send path semantics")
        references = []; addIcon.performClick(nil)
        check(references == [try store.fileURL(for: texEntry.id).path], "ordinary add-paths icon still references only the individual file")
        view.chromeScale = 1.25; view.frame.size = NSSize(width: 320, height: 600); view.layoutSubtreeIfNeeded()
        check(view.bounds.contains(sources.frame) && !sources.frame.intersects(mode.frame), "Sources control fits narrow zoom without covering Source/Preview")
        try capture("source-set-narrow-zoom")
        view.chromeScale = 1; view.frame.size = NSSize(width: 528, height: 730); view.layoutSubtreeIfNeeded()
        try capture("source-set")
        let removal = try store.remove([bibs[0].id])
        pump { sources.menu?.items.first(where: { $0.title == "Add source-set paths to prompt" })?.isEnabled == false }
        references = []
        _ = view.perform(NSSelectorFromString("referenceSourceSet:"), with: setReference)
        check(references.isEmpty, "removed companion cannot produce a partial or stale reference")
        try store.restore(removal)
        pump { sources.menu?.items.first(where: { $0.title == "Add source-set paths to prompt" })?.isEnabled == true }
        check(try Data(contentsOf: store.fileURL(for: texEntry.id)) == texBytes, "source-set UI preserves the main document bytes")
        previewBack?.performClick(nil)
        search.stringValue = "references.v0.6.bib"; view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                       context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) { collection.keyDown(with: event) }
        pump { textView.string.contains("@book{right") }
        view.layoutSubtreeIfNeeded()
        check(!textScroll.isHidden && !textView.isEditable && textScroll.frame.minY == 52, "BIB opens read-only without reserving a metadata row")
        check(!view.subviews.compactMap { $0 as? NSTextField }.contains { !$0.isHidden && $0.stringValue.hasPrefix("BIB · ") }, "BIB preview omits its format, size and Read only caption")
        try capture("bib-preview")
        previewBack?.performClick(nil)
        search.stringValue = "notes.md"; view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                       context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) { collection.keyDown(with: event) }
        pump { view.subviews.contains { $0 is ArtifactRenderedPreview } }
        check(textScroll.isHidden && mode.toolTip == "View source", "reopening Markdown resets to Preview even after reading Source")
        check(try Data(contentsOf: managedNote) == originalBytes, "default Preview and comment filtering leave the managed Markdown unchanged")
        view.setWorkspaceDirectory("", name: "")
        references = []
        _ = view.perform(NSSelectorFromString("referenceSourceSet:"), with: setReference)
        _ = view.perform(NSSelectorFromString("chooseCompanions:"), with: choose)
        check(references.isEmpty && window.attachedSheet == nil, "old workspace menu actions cannot reference or edit the new workspace")
        try capture("unavailable")
        check(view.subviews.compactMap { $0 as? NSButton }.filter { $0.title == "Import" || $0.toolTip == "New folder" }.allSatisfy { !$0.isEnabled },
              "no local workspace disables mutation controls")
        check(try store.allEntries().contains { $0.id == folder.id } && imported.count == 4, "view navigation does not mutate stored sources")
        try ArtifactMaterializer.removeOwnedTree(root)
        print("\(failures) view failures")
        exit(failures == 0 ? 0 : 1)
    }
}
