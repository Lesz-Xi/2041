// Offscreen AppKit workflow; not an installed-app, VoiceOver or actual-agent receipt.
import AppKit
import Darwin

@main struct AuthoringViewTests {
    static var failures = 0, checks = 0
    static func check(_ value: @autoclosure () throws -> Bool, _ label: String) {
        checks += 1
        do { if try value() { print("ok - \(label)") } else { failures += 1; print("FAIL - \(label)") } }
        catch { failures += 1; print("FAIL - \(label): \(error)") }
    }
    static func pump(_ condition: () -> Bool, seconds: TimeInterval = 8) {
        let until = Date().addingTimeInterval(seconds)
        while !condition() && Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }
    static func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    static func main() throws {
        setbuf(stdout, nil); NSApplication.shared.setActivationPolicy(.prohibited)
        let fm = FileManager.default
        let root = (ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory).appendingPathComponent("authoring-ui-\(UUID())")
        let work = root.appendingPathComponent("project with spaces"), other = root.appendingPathComponent("other"), base = root.appendingPathComponent("support")
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        try fm.createDirectory(at: other, withIntermediateDirectories: true)
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let store = try ArtifactStore(workspace: work, base: base)
        let managedComs = try store.createFolder(name: "Coms", parent: nil, favorite: false)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 528, height: 730), styleMask: [.borderless], backing: .buffered, defer: false)
        let view = iTermArtifactsView(frame: NSRect(x: 0, y: 0, width: 528, height: 730), storageBase: base)
        window.contentView = view; view.appearance = NSAppearance(named: .darkAqua)
        let clipboard = NSPasteboard(name: .init("2041-authoring-test-\(UUID())")); view.pathPasteboard = clipboard
        var references: [String] = []; view.onReferencePaths = { references = $0 }
        view.setWorkspaceDirectory(work.path, name: "Fixture")
        guard let markdown = view.subviews.compactMap({ $0 as? NSButton }).first(where: { $0.accessibilityLabel() == "New Markdown" }),
              let plain = view.subviews.compactMap({ $0 as? NSButton }).first(where: { $0.accessibilityLabel() == "New Text" }),
              let picker = view.subviews.compactMap({ $0 as? NSPopUpButton }).first(where: { $0.numberOfItems == 6 }),
              let refresh = view.subviews.compactMap({ $0 as? NSButton }).first(where: { $0.title == "Refresh" }),
              let collection = descendants(view).compactMap({ $0 as? NSCollectionView }).first,
              let table = descendants(view).compactMap({ $0 as? NSTableView }).first else { throw TestFailure() }
        pump { markdown.isEnabled }
        func capture(_ name: String, _ target: NSView? = nil) throws {
            guard let folder = CommandLine.arguments.dropFirst().first else { return }
            let target = target ?? view
            target.layoutSubtreeIfNeeded()
            guard let bitmap = target.bitmapImageRepForCachingDisplay(in: target.bounds) else { throw TestFailure() }
            target.effectiveAppearance.performAsCurrentDrawingAppearance { target.cacheDisplay(in: target.bounds, to: bitmap) }
            guard let png = bitmap.representation(using: .png, properties: [:]) else { throw TestFailure() }
            try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"), options: .withoutOverwriting)
        }
        func draft(_ button: NSButton) throws -> ArtifactTextDraftSheet {
            button.performClick(nil); pump { window.attachedSheet != nil }
            guard let sheet = window.attachedSheet?.windowController as? ArtifactTextDraftSheet else { throw TestFailure() }
            return sheet
        }
        func back() { _ = view.perform(NSSelectorFromString("back")); view.layoutSubtreeIfNeeded() }
        func choose(_ index: Int) { picker.selectItem(at: index); _ = view.perform(NSSelectorFromString("changeBacking:"), with: picker) }
        func confirm(_ code: NSApplication.ModalResponse) throws {
            pump { window.attachedSheet != nil }; guard let sheet = window.attachedSheet else { throw TestFailure() }
            window.endSheet(sheet, returnCode: code); sheet.orderOut(nil)
            pump { window.attachedSheet == nil }
        }
        check(markdown.accessibilityLabel() == "New Markdown" && plain.accessibilityLabel() == "New Text", "both distinct actions expose their native accessible names")
        check(markdown.title.isEmpty && plain.title.isEmpty && markdown.imagePosition == .imageOnly && plain.imagePosition == .imageOnly && markdown.image != nil && plain.image != nil, "both document-creation buttons are icon-only with valid glyphs")
        check(markdown.toolTip == "New Markdown" && plain.toolTip == "New Text" && markdown.image?.tiffRepresentation != plain.image?.tiffRepresentation, "distinct document glyphs retain explanatory tooltips")
        for width: CGFloat in [240, 320, 528] {
            for scale: CGFloat in [0.75, 1, 1.25, 2] {
                view.frame.size = NSSize(width: width, height: 730); view.chromeScale = scale; view.layoutSubtreeIfNeeded()
                check(!markdown.isHidden && !plain.isHidden && markdown.frame.height >= 32 && plain.frame.height >= 32 && view.bounds.contains(markdown.frame) && view.bounds.contains(plain.frame) && !markdown.frame.intersects(plain.frame), "authoring controls fit width \(width), zoom \(scale), with 32-point targets")
            }
        }
        view.frame.size = NSSize(width: 240, height: 730); view.chromeScale = 1.25; view.layoutSubtreeIfNeeded(); try capture("narrow-zoom-dark")
        view.frame.size = NSSize(width: 528, height: 730); view.chromeScale = 1; view.layoutSubtreeIfNeeded(); try capture("managed-dark")
        let cancelled = try draft(markdown)
        cancelled.filename.stringValue = "cancelled"; cancelled.content.string = "not written"
        check(cancelled.window?.initialFirstResponder === cancelled.filename && cancelled.content.isRichText == false, "draft opens with native filename focus and plain-text content")
        cancelled.cancel(); pump { window.attachedSheet == nil }
        check(try store.allEntries().count == 1, "Cancel creates no document")
        let note = try draft(markdown)
        note.filename.stringValue = "native note"; note.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        note.content.string = "# Native\nExact λ\r\n"
        check(note.finalName.stringValue == "Will create: native note.md", "sheet shows exact final filename before publication")
        try capture("draft-dark", note.window?.contentView)
        note.submit(); note.submit(); pump { window.attachedSheet == nil }
        let entries = try store.allEntries()
        let authored = entries.first { $0.name == "native note.md" }
        check(try authored != nil && entries.count == 2 && Data(contentsOf: store.fileURL(for: authored!.id)) == Data("# Native\nExact λ\r\n".utf8), "native sheet creates exact managed text once, despite double submit")
        back()
        let conflict = try draft(markdown)
        conflict.filename.stringValue = "native note"; conflict.content.string = "keep this unsaved draft"
        conflict.submit(); pump { !conflict.pending }
        check(window.attachedSheet === conflict.window && conflict.content.string == "keep this unsaved draft" && conflict.filename.stringValue == "native note" && conflict.errorLabel.stringValue.contains("collision"), "collision retains draft and actionable cause in the same sheet")
        conflict.filename.stringValue = "new name"; conflict.submit(); pump { window.attachedSheet == nil }
        check(try store.allEntries().contains { $0.name == "new name.md" }, "retained failed draft can be renamed and retried")
        back()
        collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
        guard let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) else { throw TestFailure() }
        collection.keyDown(with: enter)
        let nested = try draft(plain)
        nested.filename.stringValue = "inside managed Coms"; nested.submit(); pump { window.attachedSheet == nil }
        check(try store.allEntries().first { $0.name == "inside managed Coms.txt" }?.parentID == managedComs.id, "native nested authoring preserves the managed destination identity")
        back(); back()
        let stale = try draft(plain)
        stale.filename.stringValue = "stale"; stale.content.string = "retain on workspace switch"
        view.setWorkspaceDirectory(other.path, name: "Other")
        check(!stale.createButton.isEnabled && stale.content.string == "retain on workspace switch", "unaccepted draft is disabled, not retargeted, on workspace switch")
        stale.submit(); stale.cancel(); pump { window.attachedSheet == nil && markdown.isEnabled }
        check(try ArtifactStore(workspace: other, base: base).allEntries().isEmpty, "stale draft writes nothing to new workspace")
        view.setWorkspaceDirectory(work.path, name: "Fixture"); pump { markdown.isEnabled }
        let accepted = try draft(plain)
        accepted.filename.stringValue = "accepted"; accepted.content.string = "old workspace"
        accepted.submit(); view.setWorkspaceDirectory(other.path, name: "Other")
        pump { window.attachedSheet == nil && markdown.isEnabled }
        check(try store.allEntries().contains { $0.name == "accepted.txt" } && ArtifactStore(workspace: other, base: base).allEntries().isEmpty, "accepted write finishes only in captured workspace; new workspace remains untouched")
        view.setWorkspaceDirectory(work.path, name: "Fixture"); pump { markdown.isEnabled }
        choose(2)
        pump { window.attachedSheet != nil }
        check(window.attachedSheet?.contentView.map { descendants($0).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("Project root:") && $0.stringValue.contains("Mailbox:") && $0.stringValue.contains("No agent") } } == true, "shared-folder confirmation discloses root, mailbox and no activation")
        try confirm(.alertFirstButtonReturn)
        pump { picker.indexOfSelectedItem == 1 && refresh.isEnabled }
        let registry = try ArtifactProjectFolderBindings(workspace: work, registryBase: base.appendingPathComponent("project-links"), managedBase: base)
        guard let binding = try registry.current() else { throw TestFailure() }
        check(try store.allEntries().contains { $0.id == managedComs.id && $0.isFolder } && fm.fileExists(atPath: binding.mailbox.path), "explicit project link leaves existing managed Coms unchanged")
        let importButton = view.subviews.compactMap { $0 as? NSButton }.first { $0.title == "Import" }
        check(importButton?.isEnabled == false && importButton?.toolTip?.contains("Managed import only") == true, "project backing disables managed import with a reason")
        choose(3); pump { clipboard.string(forType: .string)?.contains("Project root:") == true }
        check(clipboard.string(forType: .string) == binding.reference && references.isEmpty, "real clipboard handoff contains root/mailbox and never submits a prompt")
        let projectDraft = try draft(plain)
        projectDraft.filename.stringValue = "project note"; projectDraft.content.string = "real UTF-8 λ\n"
        projectDraft.submit(); pump { window.attachedSheet == nil }
        let projectURL = binding.mailbox.appendingPathComponent("project note.txt")
        check(try Data(contentsOf: projectURL) == Data("real UTF-8 λ\n".utf8) && !store.allEntries().contains { $0.name == "project note.txt" }, "project creation writes real file and never indexes a managed duplicate")
        back(); pump { refresh.isEnabled }
        try Data("# Peer\nexternal file\n".utf8).write(to: binding.mailbox.appendingPathComponent("peer.md"), options: .withoutOverwriting)
        refresh.performClick(nil); pump { table.numberOfRows == 2 }
        check(table.numberOfRows == 2, "explicit refresh observes peer file without managed import")
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false); table.keyDown(with: enter)
        pump { view.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue == "peer.md" } }
        check(view.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue == "peer.md" }, "keyboard Return opens a project file through the safe preview path")
        back(); pump { refresh.isEnabled }
        view.frame.size = NSSize(width: 320, height: 730); view.chromeScale = 1.25; view.layoutSubtreeIfNeeded(); try capture("project-narrow-dark")
        view.chromeScale = 1; view.frame.size = NSSize(width: 528, height: 730); view.appearance = NSAppearance(named: .aqua); view.surfaceColor = NSColor(white: 0.97, alpha: 1)
        view.layoutSubtreeIfNeeded(); try capture("project-light")
        let held = work.appendingPathComponent("held Coms")
        try fm.moveItem(at: binding.mailbox, to: held)
        refresh.performClick(nil)
        pump { view.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("Unavailable project folder") } }
        check(table.numberOfRows == 0 && !fm.fileExists(atPath: binding.mailbox.path) && view.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("Unavailable project folder") }, "missing mailbox is unavailable, not silently empty or recreated")
        try fm.moveItem(at: held, to: binding.mailbox)
        choose(5); try confirm(.alertFirstButtonReturn); pump { picker.indexOfSelectedItem == 0 && markdown.isEnabled }
        check(try registry.current() == nil && Data(contentsOf: projectURL) == Data("real UTF-8 λ\n".utf8), "native Remove link preserves real files")
        print("\(checks) native authoring checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
    struct TestFailure: Error {}
}
