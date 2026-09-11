import XCTest
@testable import iTerm2SharedARC

final class WorkspaceFilesTreeTests: XCTestCase {
    private var root: String = ""

    override func setUp() {
        super.setUp()
        root = (NSTemporaryDirectory() as NSString).appendingPathComponent("aurelian-files-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: root)
        UserDefaults.standard.removeObject(forKey: "AurelianFilesTreeState.\((root as NSString).standardizingPath)")
        super.tearDown()
    }

    private func makeTree() -> iTermWorkspaceFilesTreeModel {
        let model = iTermWorkspaceFilesTreeModel()
        model.setRootPath(root)
        return model
    }

    private func mkdir(_ relative: String) -> String {
        let path = (root as NSString).appendingPathComponent(relative)
        try! FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    func testReloadKeepsExpandedPathsThatStillExist() {
        let nested = mkdir("alpha/beta")
        let model = makeTree()
        model.markPathExpanded(nested)
        XCTAssertTrue(model.expandedPaths.contains((nested as NSString).standardizingPath))
        model.reload()
        let expanded = model.expandedPaths.map { ($0 as NSString).standardizingPath }
        XCTAssertTrue(expanded.contains((nested as NSString).standardizingPath))
        XCTAssertTrue(expanded.contains((root as NSString).standardizingPath))
        XCTAssertNotNil(model.node(forPath: nested))
        XCTAssertTrue(model.node(forPath: nested)?.expanded == true)
    }

    func testReloadDropsMissingExpandedPaths() {
        let gone = mkdir("ephemeral")
        let model = makeTree()
        model.markPathExpanded(gone)
        try! FileManager.default.removeItem(atPath: gone)
        model.reload()
        XCTAssertFalse(model.expandedPaths.contains((gone as NSString).standardizingPath))
        XCTAssertTrue(model.expandedPaths.contains((root as NSString).standardizingPath))
    }

    func testPasteDestinationFolderVsFile() {
        let folder = mkdir("docs")
        let file = (folder as NSString).appendingPathComponent("readme.txt")
        FileManager.default.createFile(atPath: file, contents: Data("hi".utf8))
        let model = makeTree()
        XCTAssertEqual(model.pasteDestinationDirectory(forPath: folder), folder)
        XCTAssertEqual(model.pasteDestinationDirectory(forPath: file), folder)
        XCTAssertEqual(model.pasteDestinationDirectory(forPath: nil), (root as NSString).standardizingPath)
    }

    func testPasteURLsCopiesIntoDirectoryAndRefusesEscape() {
        let dest = mkdir("inbox")
        let sourceDir = (NSTemporaryDirectory() as NSString).appendingPathComponent("aurelian-src-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(atPath: sourceDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: sourceDir) }
        let source = (sourceDir as NSString).appendingPathComponent("note.txt")
        FileManager.default.createFile(atPath: source, contents: Data("copied".utf8))

        let model = makeTree()
        XCTAssertTrue(model.pasteURLs([URL(fileURLWithPath: source)], intoDirectory: dest, error: nil))
        XCTAssertTrue(FileManager.default.fileExists(atPath: (dest as NSString).appendingPathComponent("note.txt")))

        var error: NSError?
        let outside = "/tmp"
        XCTAssertFalse(model.pasteURLs([URL(fileURLWithPath: source)], intoDirectory: outside, error: &error))
        XCTAssertNotNil(error)
    }

    func testPasteImageWritesPNG() {
        let dest = mkdir("shots")
        let image = NSImage(size: NSSize(width: 8, height: 8))
        image.lockFocus()
        NSColor.red.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 8, height: 8)).fill()
        image.unlockFocus()
        let model = makeTree()
        XCTAssertTrue(model.pasteImage(image, intoDirectory: dest, error: nil))
        let written = (dest as NSString).appendingPathComponent("pasted-image.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: written))
    }

    func testPasteboardHelpersDetectFilesAndImages() {
        let pb = NSPasteboard.withUniqueName()
        pb.clearContents()
        XCTAssertFalse(iTermWorkspaceFilesTreeModel.pasteboardHasPasteableContent(pb))

        let file = (root as NSString).appendingPathComponent("clip.txt")
        FileManager.default.createFile(atPath: file, contents: Data("x".utf8))
        pb.clearContents()
        pb.writeObjects([URL(fileURLWithPath: file) as NSURL])
        XCTAssertTrue(iTermWorkspaceFilesTreeModel.pasteboardHasFiles(pb))
        XCTAssertTrue(iTermWorkspaceFilesTreeModel.pasteboardHasPasteableContent(pb))

        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus()
        NSColor.blue.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 4, height: 4)).fill()
        image.unlockFocus()
        pb.clearContents()
        pb.writeObjects([image])
        XCTAssertTrue(iTermWorkspaceFilesTreeModel.pasteboardHasImage(pb)
                      || iTermWorkspaceFilesTreeModel.pasteboardHasPasteableContent(pb))
    }

    func testStateSurvivesNewModelOnSameRoot() {
        let nested = mkdir("keep/me")
        let first = makeTree()
        first.markPathExpanded(nested)
        first.selectedPath = nested
        first.persistUIState()

        let second = iTermWorkspaceFilesTreeModel()
        second.setRootPath(root)
        XCTAssertTrue(second.expandedPaths.contains((nested as NSString).standardizingPath))
        XCTAssertEqual((second.selectedPath as NSString?)?.standardizingPath,
                       (nested as NSString).standardizingPath)
    }

    func testCannotTrashRootOrPathOutsideRoot() {
        let model = makeTree()
        XCTAssertFalse(model.canMovePath(toTrash: root))
        XCTAssertFalse(model.canMovePath(toTrash: "/tmp"))
        XCTAssertFalse(model.movePath(toTrash: root, error: nil))
    }

    func testMoveFileToTrashRemovesIt() {
        let folder = mkdir("inbox")
        let file = (folder as NSString).appendingPathComponent("gone.txt")
        FileManager.default.createFile(atPath: file, contents: Data("bye".utf8))
        let model = makeTree()
        XCTAssertTrue(model.canMovePath(toTrash: file))
        XCTAssertTrue(model.movePath(toTrash: file, error: nil))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file))
    }
}
