import AppKit

private final class ArtifactProjectTableView: NSTableView {
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76, let action = doubleAction {
            _ = NSApp.sendAction(action, to: target, from: self)
        } else { super.keyDown(with: event) }
    }
}

/// Project files are not synthesized ArtifactEntry objects and cannot enter managed selection/actions.
final class ArtifactProjectFileTable: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let scroll = NSScrollView()
    let table: NSTableView = ArtifactProjectTableView()
    var files: [ArtifactProjectFile] = [] { didSet { table.reloadData() } }
    var onOpen: ((ArtifactProjectFile) -> Void)?
    override init() {
        super.init()
        let column = NSTableColumn(identifier: .init("project-file")); column.title = "Project files"; column.resizingMask = .autoresizingMask
        table.addTableColumn(column); table.headerView = nil; table.dataSource = self; table.delegate = self
        table.target = self; table.doubleAction = #selector(openSelected); table.rowHeight = 38
        table.setAccessibilityLabel("Real project files in Coms; refresh to see external changes")
        scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.drawsBackground = false; table.backgroundColor = .clear
    }
    func numberOfRows(in tableView: NSTableView) -> Int { files.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard files.indices.contains(row) else { return nil }
        let label = NSTextField(labelWithString: files[row].name)
        label.font = .systemFont(ofSize: max(11, tableView.rowHeight * 0.34)); label.lineBreakMode = .byTruncatingMiddle
        label.toolTip = "\(files[row].name) · \(ByteCountFormatter.string(fromByteCount: files[row].byteCount, countStyle: .file)) · Project-backed"
        return label
    }
    @objc func openSelected() {
        guard files.indices.contains(table.selectedRow) else { return }
        onOpen?(files[table.selectedRow])
    }
}
