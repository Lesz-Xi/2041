// Focused native shelf/clipboard acceptance. No rendered document, compiler, real session or user's clipboard.
import AppKit
import Darwin

@main
struct ArtifactClipboardTests {
    static var checks = 0, failures = 0
    static func check(_ value: @autoclosure () throws -> Bool, _ label: String) {
        checks += 1
        do { if try value() { print("ok - \(label)") } else { failures += 1; print("FAIL - \(label)") } }
        catch { failures += 1; print("FAIL - \(label): \(error)") }
    }
    static func pump(_ condition: () -> Bool, seconds: TimeInterval = 5) {
        let end = Date().addingTimeInterval(seconds)
        while !condition() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }
    static func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    static func main() throws {
        setbuf(stdout, nil)
        NSApplication.shared.setActivationPolicy(.prohibited)
        let fm = FileManager.default
        let temporary = ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory
        let root = temporary.resolvingSymlinksInPath().appendingPathComponent("2041-clipboard-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let work = root.appendingPathComponent("workspace"), base = root.appendingPathComponent("support")
        try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let original = work.appendingPathComponent("inside notes.txt"), bytes = Data("Read-only managed content".utf8)
        try bytes.write(to: original)
        let store = try ArtifactStore(workspace: work, base: base)
        let folder = try store.createFolder(name: "Research", parent: nil, favorite: true)
        let nested = try store.createFolder(name: "Sections", parent: folder.id, favorite: false)
        let note = try store.importFiles([original], parent: nested.id)[0], payload = try store.fileURL(for: note.id)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 528, height: 730), styleMask: [.borderless], backing: .buffered, defer: false)
        let view = iTermArtifactsView(frame: NSRect(x: 0, y: 0, width: 528, height: 730), storageBase: base)
        window.contentView = view
        let clipboard = NSPasteboard(name: .init("2041-copy-path-tests-\(UUID())"))
        defer { clipboard.releaseGlobally() }
        view.pathPasteboard = clipboard
        var references: [String] = []
        view.onReferencePaths = { references = $0 }
        view.setWorkspaceDirectory(work.path, name: "Fixture")
        guard let collection = descendants(view).compactMap({ $0 as? NSCollectionView }).first,
              let search = descendants(view).compactMap({ $0 as? NSSearchField }).first else { throw TestFailed() }
        pump { collection.dataSource?.collectionView(collection, numberOfItemsInSection: 0) == 1 }
        func copyItem(query: String) -> NSMenuItem? {
            search.stringValue = query
            view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
            view.layoutSubtreeIfNeeded(); collection.layoutSubtreeIfNeeded()
            collection.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
            guard let item = collection.item(at: IndexPath(item: 0, section: 0)) else { return nil }
            let point = item.view.convert(NSPoint(x: item.view.bounds.midX, y: item.view.bounds.midY), to: nil)
            guard let event = NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
                                                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1) else { return nil }
            return collection.menu(for: event)?.items.first(where: { $0.title == "Copy path" || $0.title == "Copy read-only view path" })
        }
        clipboard.clearContents(); clipboard.setString("before copy", forType: .string)
        guard let fileCopy = copyItem(query: "inside notes.txt") else { check(false, "file menu has Copy path"); throw TestFailed() }
        check(fileCopy.isEnabled && fileCopy.toolTip?.contains("not its original location") == true, "file action explains managed-copy path semantics")
        _ = view.perform(NSSelectorFromString("copyPath:"), with: fileCopy)
        pump { clipboard.string(forType: .string) == payload.path }
        check(clipboard.string(forType: .string) == payload.path, "real native menu copies a file inside a folder as an absolute managed path")
        check(clipboard.string(forType: .string)?.contains("inside notes.txt") == true && clipboard.string(forType: .string)?.contains("\n") == false, "clipboard contains plain path text with spaces preserved and no send/newline")
        check(references.isEmpty, "file clipboard action does not call prompt insertion")
        _ = view.perform(NSSelectorFromString("copyPath:"), with: fileCopy)
        clipboard.clearContents(); clipboard.setString("newer clipboard value", forType: .string)
        pump { view.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("Clipboard changed") } }
        check(clipboard.string(forType: .string) == "newer clipboard value", "asynchronous path preparation cannot overwrite a newer clipboard owner")
        guard let folderCopy = copyItem(query: "Research") else { check(false, "folder menu has Copy path"); throw TestFailed() }
        check(folderCopy.toolTip?.contains("stable live folder") == true && folderCopy.toolTip?.contains("read only") == true && folderCopy.toolTip?.contains("tools/artifacts-import") == true, "folder menu explains the read-only reference and supported import command")
        let index = store.root.appendingPathComponent("manifest.json"), beforeConsent = try Data(contentsOf: index)
        _ = view.perform(NSSelectorFromString("copyPath:"), with: folderCopy)
        pump { window.attachedSheet != nil }
        if let sheet = window.attachedSheet {
            check(descendants(sheet.contentView ?? NSView()).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("format 3") && $0.stringValue.contains("not imported") && $0.stringValue.contains("tools/artifacts-import") && $0.stringValue.contains("do not copy files into this view") }, "first copy explains read-only synchronization, supported import and older-build compatibility")
            window.endSheet(sheet, returnCode: .alertSecondButtonReturn); sheet.orderOut(nil)
            pump { window.attachedSheet == nil }
        } else { check(false, "first folder copy requires consent") }
        check(try Data(contentsOf: index) == beforeConsent && clipboard.string(forType: .string) == "newer clipboard value", "Cancel changes neither storage format nor clipboard")
        _ = view.perform(NSSelectorFromString("copyPath:"), with: folderCopy)
        pump { window.attachedSheet != nil }
        if let sheet = window.attachedSheet {
            window.endSheet(sheet, returnCode: .alertFirstButtonReturn); sheet.orderOut(nil)
            pump { clipboard.string(forType: .string)?.contains("/current/folders/") == true }
        } else { check(false, "folder consent can be retried after Cancel") }
        guard let path = clipboard.string(forType: .string), path.contains("/current/folders/") else { check(false, "folder copies a live handle"); throw TestFailed() }
        let live = URL(fileURLWithPath: path)
        check(try Data(contentsOf: live.appendingPathComponent("Sections/inside notes.txt")) == bytes, "folder clipboard path opens its real nested contents")
        check(try Set(fm.contentsOfDirectory(atPath: live.path)) == ["Sections"], "copied folder is not the workspace object-store root")
        let addition = work.appendingPathComponent("after-copy.txt"); try Data("new import".utf8).write(to: addition)
        _ = try store.importFiles([addition], parent: folder.id)
        check(try Data(contentsOf: live.appendingPathComponent("after-copy.txt")) == Data("new import".utf8) && clipboard.string(forType: .string) == path, "the exact clipboard path sees later imports without recopying")
        try store.rename(note.id, to: "renamed notes.txt")
        check(try Data(contentsOf: live.appendingPathComponent("Sections/renamed notes.txt")) == bytes && !fm.fileExists(atPath: live.appendingPathComponent("Sections/inside notes.txt").path), "the already-copied folder reflects subsequent artifact renames")
        check(try store.fileURL(for: note.id) == payload && Data(contentsOf: payload) == bytes && Data(contentsOf: original) == bytes, "live UI operations preserve canonical file paths and original bytes")
        check(references.isEmpty, "live folder copying never adds or sends an agent prompt")
        view.setWorkspaceDirectory("", name: "")
        _ = view.perform(NSSelectorFromString("copyPath:"), with: fileCopy)
        _ = view.perform(NSSelectorFromString("copyPath:"), with: folderCopy)
        check(clipboard.string(forType: .string) == path && window.attachedSheet == nil, "old workspace menu actions cannot retarget, migrate or alter the clipboard")
        check(view.subviews.compactMap { $0 as? NSButton }.filter { $0.title == "Import" || $0.toolTip == "New folder" }.allSatisfy { !$0.isEnabled }, "no local workspace disables shelf mutations")
        window.contentView = nil
        print("\(checks) native clipboard checks, \(failures) failures")
        if failures != 0 { throw TestFailed() }
    }
    struct TestFailed: Error {}
}
