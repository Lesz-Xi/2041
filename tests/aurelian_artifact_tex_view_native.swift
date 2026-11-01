// Offscreen native TeX controls; not installed-application or VoiceOver acceptance.
import AppKit
import PDFKit
import Darwin
@main struct ArtifactTeXViewTests {
    static var checks = 0
    static func check(_ value: Bool, _ label: String) { checks += 1; print("\(value ? "ok" : "FAIL") - \(label)"); if !value { exit(1) } }
    static func pump(_ condition: () -> Bool, seconds: TimeInterval = 8) {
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
        let original = Data("\\documentclass{article}\\begin{document}Native PDF preview acceptance.\\end{document}".utf8)
        try original.write(to: source)
        let store = try ArtifactStore(workspace: work, base: base)
        let main = try store.importFiles([source], parent: nil)[0]
        let window = NSWindow(contentRect: NSRect(x:0,y:0,width:528,height:730),styleMask:[.borderless],backing:.buffered,defer:false)
        let view = iTermArtifactsView(frame: window.contentView!.bounds, storageBase: base); window.contentView = view
        view.setWorkspaceDirectory(work.path,name:"TeX fixture")
        guard let collection = descendants(view).compactMap({$0 as? NSCollectionView}).first else { exit(1) }
        pump { collection.numberOfItems(inSection:0) == 1 }
        collection.selectionIndexPaths = [IndexPath(item:0,section:0)]
        // Exercise the actual collection Return action.
        if let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,characters:"\r",charactersIgnoringModifiers:"\r",isARepeat:false,keyCode:36) { collection.keyDown(with:event) }
        pump { descendants(view).compactMap({$0 as? NSTextView}).contains(where:{$0.string.contains("Native PDF preview acceptance")}) }
        let buttons = descendants(view).compactMap { $0 as? NSButton }
        guard let compile = buttons.first(where:{$0.action == NSSelectorFromString("compileTeXPreview")}), let pdf = descendants(view).compactMap({$0 as? PDFView}).first else { exit(1) }
        check(!compile.isHidden && compile.title == "Preview PDF" && compile.isEnabled,"TeX opens as source with an explicit Preview PDF control")
        check(pdf.document == nil,"opening TeX does not compile automatically")
        compile.performClick(nil)
        pump { pdf.document != nil || compile.title != "Cancel" }
        check(pdf.document?.string?.contains("Native PDF preview acceptance") == true && !pdf.isHidden,"Preview PDF displays genuine compiler output in PDFKit")
        check(compile.title == "Recompile","compiled preview exposes Recompile")
        let firstPDF = pdf.document
        compile.performClick(nil)
        pump { pdf.document != nil || compile.title != "Cancel" }
        check(pdf.document != nil && pdf.document !== firstPDF && compile.title == "Recompile", "Recompile runs a fresh job instead of reusing an old PDF")
        let sourceButton = buttons.first { $0.action == NSSelectorFromString("toggleReadablePreview") }
        sourceButton?.performClick(nil)
        check(pdf.isHidden && pdf.document == nil && compile.title == "Preview PDF","Source returns to unchanged source and releases the PDF")
        check(try Data(contentsOf: store.fileURL(for: main.id)) == original,"native preview leaves managed TeX bytes unchanged")
        view.frame.size.width = 320; view.needsLayout = true; view.layoutSubtreeIfNeeded()
        check(compile.frame.height >= 32 && compile.frame.minX >= 0,"compile action retains an accessible target at narrow width")
        compile.performClick(nil)
        view.setWorkspaceDirectory("",name:"")
        pump { compile.title != "Cancel" }
        check(pdf.document == nil && pdf.isHidden,"workspace switch cancels and suppresses old compiler output")
        print("\(checks) native TeX UI checks passed")
    }
}
