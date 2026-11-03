// Native Artifacts surface. Paper: 2041 Design / Artifact UI Design, revised minimal direction.
import AppKit
import ImageIO
import PDFKit
import UniformTypeIdentifiers

private final class ArtifactCopyPathTarget: NSObject {
    let id: UUID
    let generation: UUID
    init(id: UUID, generation: UUID) { self.id = id; self.generation = generation }
}

private final class ArtifactSourceSetTarget: NSObject {
    let id: UUID
    let generation: UUID
    init(id: UUID, generation: UUID) { self.id = id; self.generation = generation }
}

/// Virtualized native checklist: existing managed files only, never a filesystem picker.
final class ArtifactCompanionPicker: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let candidates: [ArtifactEntry]
    private let labels: [String]
    private(set) var selectedIDs: Set<UUID>
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 380, height: 240))
    private let table = NSTableView()
    init(entries: [ArtifactEntry], mainID: UUID, selected: [UUID]) {
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        func label(_ entry: ArtifactEntry) -> String {
            var parts = [entry.name], parent = entry.parentID
            while let id = parent, let folder = byID[id] { parts.insert(folder.name, at: 0); parent = folder.parentID }
            let path = parts.joined(separator: " / ")
            return path + (entry.storedName == entry.name ? "" : " [stored: \(entry.storedName ?? entry.name)]")
        }
        let files = entries.filter { !$0.isFolder && $0.removal == nil && $0.id != mainID }
        candidates = files.sorted { label($0) == label($1) ? $0.id.uuidString < $1.id.uuidString : label($0).localizedStandardCompare(label($1)) == .orderedAscending }
        labels = candidates.map(label)
        selectedIDs = Set(selected).intersection(Set(candidates.map(\.id)))
        super.init()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("companion")); column.width = 360
        table.addTableColumn(column); table.headerView = nil; table.rowHeight = 28
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.delegate = self; table.dataSource = self
        table.setAccessibilityLabel("Available managed companion files")
        scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
    }
    var orderedSelection: [UUID] { candidates.filter { selectedIDs.contains($0.id) }.map(\.id) }
    func numberOfRows(in tableView: NSTableView) -> Int { candidates.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("companion-checkbox")
        let button = (tableView.makeView(withIdentifier: identifier, owner: self) as? NSButton) ?? NSButton(checkboxWithTitle: "", target: self, action: #selector(toggle(_:)))
        button.identifier = identifier; button.title = labels[row]; button.toolTip = labels[row]
        button.setAccessibilityLabel(labels[row]); button.tag = row
        button.state = selectedIDs.contains(candidates[row].id) ? .on : .off
        button.frame = NSRect(x: 0, y: 0, width: tableColumn?.width ?? 360, height: 28)
        button.autoresizingMask = [.width]; button.lineBreakMode = .byTruncatingMiddle
        return button
    }
    @objc private func toggle(_ sender: NSButton) {
        guard candidates.indices.contains(sender.tag) else { return }
        let id = candidates[sender.tag].id
        if sender.state == .on {
            guard selectedIDs.count < 64 else { sender.state = .off; NSSound.beep(); return }
            selectedIDs.insert(id)
        } else { selectedIDs.remove(id) }
    }
}

/// Resolve layer colors into a concrete sRGB ramp; dynamic NSColor.cgColor outside a
/// drawing appearance can otherwise produce light cards with dark-theme text.
private struct ArtifactPalette {
    let base: NSColor
    let raised: NSColor
    let primary: NSColor
    let secondary: NSColor
    let border: NSColor
    let selection: NSColor
    let selectionOutline: NSColor
    init(base: NSColor = NSColor(srgbRed: 32/255, green: 32/255, blue: 30/255, alpha: 1)) {
        let rgb = base.usingColorSpace(.sRGB) ?? .darkGray
        self.base = rgb
        let dark = (rgb.redComponent + rgb.greenComponent + rgb.blueComponent) / 3 < 0.5
        raised = rgb.blended(withFraction: dark ? 0.07 : 0.035, of: dark ? .white : .black) ?? rgb
        primary = dark ? NSColor(srgbRed: 240/255, green: 239/255, blue: 232/255, alpha: 1) : NSColor(white: 0.12, alpha: 1)
        secondary = dark ? NSColor(srgbRed: 185/255, green: 185/255, blue: 173/255, alpha: 1) : NSColor(white: 0.36, alpha: 1)
        border = rgb.blended(withFraction: dark ? 0.16 : 0.2, of: dark ? .white : .black) ?? rgb
        // Sidebar selection is a neutral tonal change, not a semantic accent.
        selection = rgb.blended(withFraction: dark ? 0.08 : 0.075, of: dark ? .white : .black) ?? rgb
        selectionOutline = NSColor(white: dark ? 0.52 : 0.44, alpha: 1)
    }
}

private final class ArtifactButton: NSButton {
    var palette = ArtifactPalette()
    private var hovered = false
    private var hoverTracking: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTracking { removeTrackingArea(hoverTracking) }
        let tracking = NSTrackingArea(rect: .zero, options: [.activeInActiveApp, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(tracking); hoverTracking = tracking
    }
    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        if isEnabled && (hovered || isHighlighted) {
            let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
            (isHighlighted ? palette.border : palette.raised).setFill(); shape.fill()
        }
        // Assigning an empty attributedTitle changes NSButton's imageOnly position to imageOverlaps.
        // Icon-only controls have no title to style; preserve their native image layout.
        if !title.isEmpty {
            attributedTitle = NSAttributedString(string: title, attributes: [.font: font ?? NSFont.systemFont(ofSize: 13),
                .foregroundColor: isEnabled ? palette.primary : palette.secondary])
        }
        contentTintColor = isEnabled ? palette.primary : palette.secondary
        super.draw(dirtyRect)
    }
}

private enum ArtifactGlyph {
    static func load(_ name: String, size: CGFloat) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "pdf"), let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true; image.size = NSSize(width: size, height: size)
        return image
    }
}

/// Keep native thumb dragging, paging and accessibility; only the painted rail is micro.
/// The 12-point interaction lane is intentionally wider than its 3-point visible thumb.
private final class ArtifactMicroScroller: NSScroller {
    var ink = NSColor.labelColor { didSet { if oldValue != ink { needsDisplay = true } } }
    var outlinesAgainstPaper = false
    override class var isCompatibleWithOverlayScrollers: Bool { true }
    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat { 12 }
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }
    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}
    override func drawKnob() {
        let knob = rect(for: .knob)
        guard !knob.isEmpty else { return }
        let width = min(3, knob.width)
        let scale = window?.backingScaleFactor ?? 1
        let x = (knob.midX - width / 2) * scale
        let thin = NSRect(x: x.rounded() / scale, y: knob.minY + 2, width: width, height: max(0, knob.height - 4))
        let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        // Thin geometry, not low contrast: keep the thumb discernible in both themes.
        ink.withAlphaComponent(contrast ? 0.8 : 0.6).setFill()
        let shape = NSBezierPath(roundedRect: thin, xRadius: width / 2, yRadius: width / 2)
        shape.fill()
        if outlinesAgainstPaper {
            // PDF pages stay white even in dark chrome. A half-point dark contour
            // preserves the light thumb's contrast when it overlays the paper edge.
            NSColor.black.withAlphaComponent(contrast ? 0.9 : 0.65).setStroke()
            shape.lineWidth = 0.5; shape.stroke()
        }
    }
}

/// PDFKit owns document layout, scrolling and input. Reuse our native micro thumb on
/// its AppKit scroll views without private class names, swizzling or global preferences.
private final class ArtifactPDFView: PDFView {
    var ink = NSColor.labelColor { didSet { if oldValue != ink { styleScrollers(in: self) } } }
    override func layout() { super.layout(); styleScrollers(in: self) }
    private func styleScrollers(in view: NSView) {
        if let scroll = view as? NSScrollView {
            if scroll.scrollerStyle != .overlay { scroll.scrollerStyle = .overlay }
            if let scroller = scroll.verticalScroller, !(scroller is ArtifactMicroScroller) {
                scroll.verticalScroller = ArtifactMicroScroller(frame: scroller.frame)
                // A new thumb otherwise starts with no range until PDFKit next scrolls.
                scroll.reflectScrolledClipView(scroll.contentView)
            }
            if let scroller = scroll.verticalScroller as? ArtifactMicroScroller {
                scroller.outlinesAgainstPaper = true; scroller.ink = ink
            }
            // PDFKit owns the page/tile tree beneath this document scroll view.
            // Styling its chrome must not walk those descendants on every layout.
            return
        }
        for child in view.subviews { styleScrollers(in: child) }
    }
}

/// Item widths depend on the current sidecar width, not a fixed flow itemSize.
/// Invalidate delegate metrics with the bounds so live resize cannot reuse a wide folder row.
private final class ArtifactFlowLayout: NSCollectionViewFlowLayout {
    override func shouldInvalidateLayout(forBoundsChange newBounds: NSRect) -> Bool {
        newBounds.width != collectionView?.bounds.width || super.shouldInvalidateLayout(forBoundsChange: newBounds)
    }
    override func invalidationContext(forBoundsChange newBounds: NSRect) -> NSCollectionViewLayoutInvalidationContext {
        let context = super.invalidationContext(forBoundsChange: newBounds)
        if let flow = context as? NSCollectionViewFlowLayoutInvalidationContext {
            flow.invalidateFlowLayoutDelegateMetrics = true
            flow.invalidateFlowLayoutAttributes = true
        }
        return context
    }
}

private final class ArtifactCollection: NSCollectionView {
    var openSelection: (() -> Void)?
    var makeMenu: ((IndexPath?) -> NSMenu?)?
    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        if event.clickCount == 2 { openSelection?() }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let path = indexPathForItem(at: point)
        if let path, !selectionIndexPaths.contains(path) { selectionIndexPaths = [path] }
        return makeMenu?(path)
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 { openSelection?(); return }
        super.keyDown(with: event)
    }
}

private final class ArtifactItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("2041.ArtifactItem")
    let image = NSImageView()
    let nameLabel = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let snippet = NSTextField(wrappingLabelWithString: "")
    let star = NSButton()
    var entry: ArtifactEntry?
    var toggleFavorite: (() -> Void)?
    var scale: CGFloat = 1
    var palette = ArtifactPalette()
    override var isSelected: Bool { didSet { style() } }
    override func loadView() {
        view = NSView()
        view.wantsLayer = true
        [image, nameLabel, detail, snippet, star].forEach { view.addSubview($0) }
        image.imageScaling = .scaleProportionallyUpOrDown
        nameLabel.lineBreakMode = .byTruncatingMiddle
        detail.lineBreakMode = .byTruncatingTail
        snippet.maximumNumberOfLines = 3
        star.isBordered = false
        star.title = ""; star.imagePosition = .imageOnly
        star.setButtonType(.toggle)
        star.target = self; star.action = #selector(favorite)
        star.setAccessibilityLabel("Toggle favorite folder")
    }
    @objc private func favorite() { toggleFavorite?() }
    func configure(_ entry: ArtifactEntry, count: Int, scale: CGFloat, palette: ArtifactPalette) {
        _ = view
        self.entry = entry; self.scale = scale; self.palette = palette
        nameLabel.stringValue = entry.name
        nameLabel.isHidden = entry.isImageArtifact
        view.toolTip = entry.name
        detail.stringValue = entry.isFolder ? (count == 1 ? "1 item" : "\(count) items") : "\((entry.storedName ?? entry.name).pathExtensionLabel) · \(ByteCountFormatter.string(fromByteCount: entry.byteCount, countStyle: .file))"
        detail.font = .systemFont(ofSize: 10 * scale)
        snippet.font = .monospacedSystemFont(ofSize: 11 * scale, weight: .regular)
        nameLabel.textColor = palette.primary
        detail.textColor = palette.secondary; snippet.textColor = palette.secondary
        image.contentTintColor = palette.secondary
        image.setAccessibilityLabel(entry.name)
        image.image = NSImage(systemSymbolName: entry.isFolder ? "folder" : "doc", accessibilityDescription: entry.isFolder ? "Folder" : "File")
        star.isHidden = !entry.isFolder
        star.state = entry.favorite ? .on : .off
        star.image = NSImage(systemSymbolName: entry.favorite ? "star.fill" : "star", accessibilityDescription: entry.favorite ? "Favorite" : "Not favorite")
        star.contentTintColor = entry.favorite ? palette.primary : palette.secondary
        star.toolTip = entry.favorite ? "Remove from favorites" : "Favorite folder"
        snippet.stringValue = ""; snippet.isHidden = true; image.isHidden = false
        view.setAccessibilityLabel("\(entry.name), \(detail.stringValue)\(entry.favorite ? ", favorite" : "")")
        style(); view.needsLayout = true
    }
    private func style() {
        guard isViewLoaded else { return }
        view.layer?.cornerRadius = (entry?.isFolder == true ? 4 : 6) * scale
        view.layer?.backgroundColor = (isSelected ? palette.selection : (entry?.isFolder == true ? .clear : palette.raised)).cgColor
        view.layer?.borderWidth = isSelected ? 1 / max(1, view.window?.backingScaleFactor ?? 1) : 0
        view.layer?.borderColor = palette.selectionOutline.cgColor
        nameLabel.font = .systemFont(ofSize: 13 * scale, weight: isSelected ? .medium : .regular)
    }
    override func viewDidLayout() {
        super.viewDidLayout()
        style()
        let w = view.bounds.width, h = view.bounds.height, s = scale
        if entry?.isFolder == true {
            image.frame = NSRect(x: 8*s, y: (h-20*s)/2, width: 20*s, height: 20*s)
            nameLabel.frame = NSRect(x: 38*s, y: (h-18*s)/2, width: max(0,w-160*s), height: 18*s)
            detail.frame = NSRect(x: max(38*s,w-116*s), y: (h-16*s)/2, width: 70*s, height: 16*s)
            star.frame = NSRect(x: w-36*s, y: (h-32*s)/2, width: 32*s, height: 32*s)
        } else {
            nameLabel.frame = NSRect(x: 12*s, y: 28*s, width: max(0,w-24*s), height: 18*s)
            detail.frame = NSRect(x: 12*s, y: 10*s, width: max(0,w-24*s), height: 15*s)
            let imageY: CGFloat = (entry?.isImageArtifact == true ? 34 : 60)*s
            image.frame = NSRect(x: 12*s, y: imageY, width: max(0,w-24*s), height: max(0,h-imageY-10*s))
            snippet.frame = image.frame
        }
    }
}

private extension String {
    var pathExtensionLabel: String { let ext = (self as NSString).pathExtension; return ext.isEmpty ? "FILE" : ext.uppercased() }
    var isArtifactImageName: Bool { ["png","jpg","jpeg","heic","webp","gif","tif","tiff","bmp"].contains((self as NSString).pathExtension.lowercased()) }
}
private extension ArtifactEntry {
    var isImageArtifact: Bool { !isFolder && (storedName ?? name).isArtifactImageName }
}

@objc(iTermArtifactsView)
final class iTermArtifactsView: NSView, NSSearchFieldDelegate, NSCollectionViewDataSource, NSCollectionViewDelegateFlowLayout {
    /// Native host owns target-session validation and paste policy. No script or newline is sent by this view.
    @objc var onReferencePaths: (([String]) -> Void)?
    @objc var chromeScale: CGFloat = 1 {
        didSet {
            guard oldValue != chromeScale else { return }
            reloadAppearance()
        }
    }
    @objc var surfaceColor: NSColor? { didSet { if oldValue != surfaceColor { reloadAppearance() } } }
    private var palette: ArtifactPalette {
        if let surfaceColor { return ArtifactPalette(base: surfaceColor) }
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return ArtifactPalette(base: dark ? NSColor(srgbRed: 32/255, green: 32/255, blue: 30/255, alpha: 1) : NSColor(white: 0.97, alpha: 1))
    }
    private let storageBase: URL?
    private let io = DispatchQueue(label: "2041.artifacts.io", qos: .userInitiated)
    private var store: ArtifactStore?
    private var generation = UUID()
    private var previewGeneration = UUID()
    private var workspacePath = ""
    private var entries: [ArtifactEntry] = []
    private var visibleEntries: [ArtifactEntry] = []
    private var dragURLs: [UUID: URL] = [:]
    private var shelfLocation: ArtifactShelfLocation = .managed(parent: nil)
    private var folderID: UUID? {
        get { if case .managed(let parent) = shelfLocation { return parent }; return nil }
        set { shelfLocation = .managed(parent: newValue) }
    }
    private var projectRegistry: ArtifactProjectFolderBindings?
    private var projectBinding: ArtifactProjectFolderBinding?
    private let projectFiles = ArtifactProjectFileTable()
    private var projectListing: [ArtifactProjectFile] = []
    private var projectStatus = ""
    private var projectPreview: ArtifactProjectFile?
    private var projectPreviewURL: URL?
    private var draftSheet: ArtifactTextDraftSheet?
    private var activationObserver: NSObjectProtocol?
    private var previewing: Bool { previewID != nil || projectPreview != nil }
    private var previewID: UUID?
    private var previewSource: String?
    private var previewFormat: String?
    private var showingRenderedPreview = false
    private var renderedPreview: ArtifactRenderedPreview?
    private var texJob: ArtifactTeXCompiler?
    private var texDiagnostics: String?
    private var displayedPDF: ArtifactSavedPDF?
    private var pdfAttemptFailed = false
    private var savingPDF = false
    private let publicationOrigin = UUID()
    // Native presentation seams for the offscreen harness; no message bridge exposes them.
    var confirmPDFStorageUpgrade: (NSWindow, @escaping (Bool) -> Void) -> Void = { window, reply in
        let alert = NSAlert(); alert.messageText = "Save compiled PDFs in Artifacts?"
        alert.informativeText = "This workspace will use artifact format 4. Older 2041 builds cannot open it; quit older instances first. No downgrade is available. Successful compilation saves a PDF beside its sources. Retained revisions are limited to 256 MiB / 1024 revisions; existing paths are not automatically deleted. Nothing is uploaded or downloaded."
        alert.addButton(withTitle: "Compile & Save PDF"); alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { reply($0 == .alertFirstButtonReturn) }
    }
    var presentPDFSavePanel: (NSSavePanel, NSWindow, @escaping (URL?) -> Void) -> Void = { panel, window, reply in
        panel.beginSheetModal(for: window) { reply($0 == .OK ? panel.url : nil) }
    }
    private var sourceSetSnapshot: ArtifactSourceSet?
    private var sourceSetError: String?
    private var sourceSetGeneration = UUID()
    private var busy = false
    private var livePathConsentGeneration: UUID?
    // Injectable private pasteboard for the native harness; production defaults to the system clipboard.
    var pathPasteboard = NSPasteboard.general
    private var lastRemoval: UUID?
    private var observer: NSObjectProtocol?
    private let heading = NSTextField(labelWithString: "Artifacts")
    private let location = NSTextField(labelWithString: "")
    private let search = NSSearchField()
    private let importButton = ArtifactButton(title: "Import", target: nil, action: nil)
    private let folderButton = ArtifactButton()
    private let markdownButton = ArtifactButton()
    private let textButton = ArtifactButton()
    private let refreshButton = ArtifactButton(title: "Refresh", target: nil, action: nil)
    private let backingPicker = NSPopUpButton()
    private let backButton = ArtifactButton()
    private let previewModeButton = ArtifactButton()
    private let texCompileButton = ArtifactButton(title: "Preview PDF", target: nil, action: nil)
    private let sourcesButton = ArtifactButton()
    private let sourceSetStatus = NSTextField(labelWithString: "")
    private let sort = NSPopUpButton()
    private let undoButton = ArtifactButton(title: "Undo remove", target: nil, action: nil)
    private let scroll = NSScrollView()
    private let collection = ArtifactCollection()
    private let empty = NSTextField(labelWithString: "No artifacts yet")
    private let previewScroll = NSScrollView()
    private let previewText = NSTextView()
    private let previewImage = NSImageView()
    private let pdf = ArtifactPDFView()
    private let downloadButton = ArtifactButton()
    private let addButton = ArtifactButton()
    private let revealButton = ArtifactButton()

    override var isFlipped: Bool { true }
    override convenience init(frame: NSRect) { self.init(frame: frame, storageBase: nil) }
    init(frame: NSRect, storageBase: URL?) {
        self.storageBase = storageBase
        super.init(frame: frame)
        wantsLayer = true
        for child in [heading, location, search, importButton, folderButton, backButton, previewModeButton, texCompileButton, sourcesButton, sourceSetStatus, sort, undoButton, scroll, empty,
                      previewScroll, previewImage, pdf, downloadButton, addButton, revealButton, markdownButton, textButton, refreshButton, backingPicker, projectFiles.scroll] { addSubview(child) }
        configure(markdownButton, action: #selector(createMarkdown), label: "New Markdown")
        configure(textButton, action: #selector(createTextDocument), label: "New Text")
        for button in [markdownButton, textButton] { button.title = ""; button.imagePosition = .imageOnly }
        let documentSymbol = NSImage.SymbolConfiguration(pointSize: 16, weight: .light)
        markdownButton.image = NSImage(systemSymbolName: "doc.richtext", accessibilityDescription: "New Markdown")?.withSymbolConfiguration(documentSymbol)
        textButton.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: "New Text")?.withSymbolConfiguration(documentSymbol)
        configure(refreshButton, action: #selector(refreshProjectFolder), label: "Refresh project folder")
        backingPicker.addItems(withTitles: ["Managed artifacts", "Coms · Project-backed", "Set up shared folder…", "Copy collaboration reference", "Copy folder path", "Remove link…"])
        backingPicker.target = self; backingPicker.action = #selector(changeBacking(_:)); backingPicker.menu?.autoenablesItems = false
        backingPicker.setAccessibilityLabel("Artifact storage backing and shared-folder actions")
        projectFiles.onOpen = { [weak self] file in self?.previewProjectFile(file) }
        heading.font = .systemFont(ofSize: 14, weight: .medium)
        location.textColor = .secondaryLabelColor
        location.lineBreakMode = .byTruncatingMiddle
        search.placeholderString = "Find a file or folder"
        search.delegate = self
        search.setAccessibilityLabel("Find an artifact")
        configure(importButton, action: #selector(importFiles), label: "Import files")
        configure(folderButton, action: #selector(createFolder), label: "New folder")
        folderButton.title = ""; folderButton.imagePosition = .imageOnly
        // Phosphor Icons 2.1.1 / Light; original SVGs and MIT notice are in Resources.
        folderButton.image = ArtifactGlyph.load("ArtifactsFolderPlusLight", size: 16) ?? NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: "New folder")
        configure(backButton, action: #selector(back), label: "Back to parent folder")
        backButton.title = ""; backButton.imagePosition = .imageOnly
        backButton.image = ArtifactGlyph.load("ArtifactsCaretLeftLight", size: 14) ?? NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")
        configure(previewModeButton, action: #selector(toggleReadablePreview), label: "View readable preview")
        previewModeButton.title = ""; previewModeButton.imagePosition = .imageOnly
        previewModeButton.setButtonType(.toggle)
        configure(texCompileButton, action: #selector(compileTeXPreview), label: "Compile PDF preview; no upload or automatic package downloads")
        configure(sourcesButton, action: #selector(showSourceSetMenu(_:)), label: "Paper source-set actions")
        sourcesButton.title = ""; sourcesButton.imagePosition = .imageOnly
        sourcesButton.image = ArtifactGlyph.load("ArtifactsFilesLight", size: 16) ?? NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Paper sources")
        sourceSetStatus.lineBreakMode = .byTruncatingTail
        configure(undoButton, action: #selector(undoRemoval), label: "Undo remove")
        configure(addButton, action: #selector(referenceSelection), label: "Add file paths to the prompt without sending")
        addButton.title = ""; addButton.imagePosition = .imageOnly
        addButton.image = ArtifactGlyph.load("ArtifactsListPlusLight", size: 16) ?? NSImage(systemSymbolName: "text.badge.plus", accessibilityDescription: "Add paths to prompt")
        configure(downloadButton, action: #selector(downloadPDF), label: "Download PDF")
        downloadButton.title = ""; downloadButton.imagePosition = .imageOnly
        downloadButton.image = ArtifactGlyph.load("ArtifactsDownloadLight", size: 16) ?? NSImage(systemSymbolName: "arrow.down.to.line", accessibilityDescription: "Download PDF")
        configure(revealButton, action: #selector(reveal), label: "Reveal in Finder")
        revealButton.title = ""; revealButton.imagePosition = .imageOnly
        revealButton.image = ArtifactGlyph.load("ArtifactsFolderOpenLight", size: 16) ?? NSImage(systemSymbolName: "folder", accessibilityDescription: "Reveal in Finder")
        sort.addItems(withTitles: ["Date added", "Name"])
        sort.target = self; sort.action = #selector(sortChanged)
        sort.setAccessibilityLabel("Sort artifacts")
        let flow = ArtifactFlowLayout()
        flow.minimumInteritemSpacing = 12
        flow.minimumLineSpacing = 12
        collection.collectionViewLayout = flow
        collection.register(ArtifactItem.self, forItemWithIdentifier: ArtifactItem.identifier)
        collection.dataSource = self; collection.delegate = self
        collection.isSelectable = true; collection.allowsMultipleSelection = true
        collection.backgroundColors = [.clear]
        collection.autoresizingMask = [.width]
        collection.setDraggingSourceOperationMask(.copy, forLocal: false)
        collection.setDraggingSourceOperationMask(.copy, forLocal: true)
        collection.registerForDraggedTypes([.fileURL])
        collection.openSelection = { [weak self] in self?.openSelection() }
        collection.makeMenu = { [weak self] path in self?.menuForSelection(path) }
        scroll.documentView = collection
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.drawsBackground = false
        empty.textColor = .secondaryLabelColor; empty.alignment = .center
        previewText.isEditable = false; previewText.isSelectable = true
        previewText.drawsBackground = false
        previewText.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        previewText.textContainerInset = NSSize(width: 16, height: 16)
        previewText.autoresizingMask = [.width]
        previewText.isVerticallyResizable = true
        previewText.textContainer?.widthTracksTextView = true
        previewScroll.documentView = previewText; previewScroll.hasVerticalScroller = true
        previewScroll.verticalScroller = ArtifactMicroScroller(frame: .zero)
        previewScroll.verticalScroller?.controlSize = .small
        previewScroll.scrollerStyle = .overlay
        previewScroll.autohidesScrollers = true
        previewScroll.drawsBackground = false
        previewImage.imageScaling = .scaleProportionallyUpOrDown
        pdf.autoScales = true
        pdf.displaysPageBreaks = true
        registerForDraggedTypes([.fileURL])
        observer = NotificationCenter.default.addObserver(forName: ArtifactStore.didChange, object: nil, queue: .main) { [weak self] note in
            guard let self, let root = note.object as? String, root == self.store?.root.path, !self.busy,
                  note.userInfo?["publicationOrigin"] as? UUID != self.publicationOrigin else { return }
            self.reload()
        }
        activationObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.refreshProjectFolder() }
        showPreview(false); updateEnabled()
    }
    required init?(coder: NSCoder) { nil }
    deinit {
        texJob?.cancel()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = frame.size != newSize
        super.setFrameSize(newSize)
        if changed {
            // The native sidecar updates frames during drag before its display pass.
            // Manual child frames must follow now, not at the next run-loop layout.
            needsLayout = true
            layoutSubtreeIfNeeded()
        }
    }

    private func reloadAppearance() {
        // A visual change must not silently deselect the operator's files/folders.
        let selectedPaths = collection.selectionIndexPaths
        collection.reloadData()
        collection.selectionIndexPaths = selectedPaths
        needsLayout = true
    }

    private func configure(_ button: NSButton, action: Selector, label: String) {
        button.target = self; button.action = action
        button.isBordered = false
        button.font = .systemFont(ofSize: 13, weight: .regular)
        button.focusRingType = .exterior
        button.setAccessibilityLabel(label)
        button.toolTip = label
    }

    @objc func setWorkspaceDirectory(_ path: String, name: String) {
        if workspacePath != path { draftSheet?.invalidateDestination(); projectRegistry = nil; projectBinding = nil; projectPreview = nil; projectPreviewURL = nil; projectListing = []; projectFiles.files = [] }
        heading.toolTip = name.isEmpty ? nil : "Artifacts in \(name)"
        guard !path.isEmpty, path.hasPrefix("/") else {
            workspacePath = ""; generation = UUID(); previewGeneration = UUID()
            folderID = nil; previewID = nil; store = nil; entries = []; dragURLs = [:]; lastRemoval = nil; busy = false
            showPreview(false); filter()
            location.stringValue = "Local workspace unavailable"
            empty.stringValue = "Select a local workspace"
            return
        }
        guard workspacePath != path else { return }
        workspacePath = path
        generation = UUID(); previewGeneration = UUID()
        folderID = nil; previewID = nil; lastRemoval = nil; store = nil; entries = []; dragURLs = [:]; busy = false
        search.stringValue = ""
        showPreview(false); filter()
        location.stringValue = ""
        let token = generation
        let base = storageBase
        io.async { [weak self] in
            do {
                let store = try ArtifactStore(workspace: URL(fileURLWithPath: path), base: base)
                let entries = try store.allEntries()
                var registry: ArtifactProjectFolderBindings?, binding: ArtifactProjectFolderBinding?, linkError: String?
                do {
                    registry = try ArtifactProjectFolderBindings(workspace: URL(fileURLWithPath: path), registryBase: base?.appendingPathComponent("project-links"), managedBase: base)
                    binding = try registry?.current()
                } catch { linkError = error.localizedDescription }
                DispatchQueue.main.async {
                    guard let self, self.generation == token else { return }
                    self.store = store; self.entries = entries; self.projectRegistry = registry; self.projectBinding = binding
                    self.filter()
                    self.backingPicker.toolTip = linkError ?? "Managed copies and real project files have different storage authorities."
                }
            } catch { DispatchQueue.main.async { if self?.generation == token { self?.report(error) } } }
        }
    }

    private func perform(_ operation: @escaping (ArtifactStore) throws -> Void) {
        performResult(operation) { _ in }
    }
    private func performResult<T>(_ operation: @escaping (ArtifactStore) throws -> T, completion: @escaping (T) -> Void) {
        guard shelfLocation.isManaged, let store, !busy else { return }
        let reopen = previewFormat == "tex" || displayedPDF != nil ? previewID : nil
        if reopen != nil {
            texJob?.cancel(); texJob = nil; previewGeneration = UUID()
            displayedPDF = nil; showingRenderedPreview = false; pdf.document = nil; pdf.isHidden = true; previewScroll.isHidden = false
            updatePreviewModeControl()
        }
        busy = true; sourceSetSnapshot = nil; sourceSetGeneration = UUID(); updateEnabled()
        let token = generation
        io.async { [weak self] in
            do {
                let result = try operation(store)
                let entries = try store.allEntries()
                DispatchQueue.main.async {
                    guard let self, token == self.generation else { return }
                    self.busy = false; self.entries = entries; self.filter(); self.updateEnabled()
                    if let reopen, self.previewID == reopen, let entry = entries.first(where: { $0.id == reopen }) { self.preview(entry) }
                    completion(result)
                }
            } catch {
                DispatchQueue.main.async {
                    guard let self, token == self.generation else { return }
                    self.busy = false; self.updateEnabled(); self.refreshSourceSet()
                    if let reopen, self.previewID == reopen, let entry = self.entries.first(where: { $0.id == reopen }) { self.preview(entry) }
                    self.report(error)
                }
            }
        }
    }
    private func reload() { perform { _ in } }
    private func report(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Artifacts"
        alert.informativeText = error.localizedDescription
        if let window { alert.beginSheetModal(for: window) } else { alert.runModal() }
    }
    private func updateEnabled() {
        importButton.isEnabled = shelfLocation.isManaged && store != nil && !busy
        importButton.toolTip = shelfLocation.isManaged ? "Import files" : "Managed import only; project files are created directly in Coms."
        folderButton.isEnabled = shelfLocation.isManaged && store != nil && !busy
        markdownButton.isEnabled = store != nil && !busy && draftSheet == nil
        textButton.isEnabled = markdownButton.isEnabled
        refreshButton.isEnabled = !busy && projectRegistry != nil
        sort.isEnabled = shelfLocation.isManaged
        if !shelfLocation.isManaged { sort.selectItem(at: 1) }
        backingPicker.isEnabled = !busy && store != nil && draftSheet == nil
        backingPicker.selectItem(at: shelfLocation.isManaged ? 0 : 1)
        backingPicker.item(at: 1)?.isEnabled = projectBinding != nil
        backingPicker.item(at: 2)?.isEnabled = projectRegistry != nil
        for index in 3...5 { backingPicker.item(at: index)?.isEnabled = projectBinding != nil }
        undoButton.isHidden = previewing || !shelfLocation.isManaged || lastRemoval == nil
        undoButton.isEnabled = !busy
        addButton.isEnabled = !busy && (projectPreviewURL != nil || (store != nil && previewID.flatMap({ dragURLs[$0] }) != nil))
        previewModeButton.isEnabled = !busy && texJob == nil && previewSource != nil && previewFormat != nil
        downloadButton.isHidden = displayedPDF == nil || !showingRenderedPreview
        downloadButton.isEnabled = !downloadButton.isHidden && !busy && texJob == nil && !savingPDF
        texCompileButton.isEnabled = texJob != nil || (!busy && store != nil && previewSource != nil)
        sourcesButton.isEnabled = !busy && store != nil
    }
    private func filter() {
        if !shelfLocation.isManaged {
            let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            projectFiles.files = projectListing.filter { query.isEmpty || $0.name.localizedStandardContains(query) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            projectFiles.scroll.isHidden = previewing
            scroll.isHidden = true; empty.stringValue = projectStatus
            empty.isHidden = previewing || !projectFiles.files.isEmpty
            backButton.isHidden = !previewing
            if !previewing { location.stringValue = projectStatus }
            updateEnabled(); needsLayout = true; return
        }
        projectFiles.scroll.isHidden = true
        if let folderID, !entries.contains(where: { $0.id == folderID && $0.isFolder }) { self.folderID = nil }
        if let previewID, !entries.contains(where: { $0.id == previewID }) { self.previewID = nil; showPreview(false) }
        let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        visibleEntries = entries.filter { query.isEmpty ? $0.parentID == folderID : $0.name.localizedStandardContains(query) }
        visibleEntries.sort {
            if $0.isFolder != $1.isFolder { return $0.isFolder }
            if $0.favorite != $1.favorite { return $0.favorite }
            if sort.indexOfSelectedItem == 1 { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return $0.added == $1.added ? $0.id.uuidString < $1.id.uuidString : $0.added > $1.added
        }
        dragURLs = dragURLs.filter { id, _ in entries.contains { $0.id == id } }
        collection.selectionIndexPaths = []
        collection.reloadData()
        empty.stringValue = query.isEmpty ? "No artifacts yet" : "No matching artifacts"
        empty.isHidden = !visibleEntries.isEmpty || previewID != nil
        backButton.isHidden = folderID == nil && previewID == nil
        if previewID == nil { location.stringValue = folderID.flatMap { id in entries.first { $0.id == id }?.name } ?? "" }
        updateEnabled(); refreshSourceSet(); needsLayout = true
    }
    func controlTextDidChange(_ obj: Notification) { filter() }
    @objc private func sortChanged() { filter() }

    override func layout() {
        super.layout()
        let colors = palette
        let s = max(0.75, chromeScale)
        layer?.backgroundColor = colors.base.cgColor
        heading.textColor = colors.primary; location.textColor = colors.secondary; empty.textColor = colors.secondary
        previewText.textColor = colors.primary
        sourceSetStatus.textColor = colors.secondary; sourceSetStatus.font = .systemFont(ofSize: 12*s)
        for button in [importButton, folderButton, markdownButton, textButton, refreshButton, backButton, previewModeButton, texCompileButton, sourcesButton, undoButton, downloadButton, addButton, revealButton] {
            button.palette = colors; button.font = .systemFont(ofSize: 13*s, weight: .regular); button.needsDisplay = true
        }
        (previewScroll.verticalScroller as? ArtifactMicroScroller)?.ink = colors.primary
        pdf.ink = colors.primary
        search.textColor = colors.primary
        search.placeholderAttributedString = NSAttributedString(string: "Find a file or folder", attributes: [.foregroundColor: colors.secondary])
        sort.isBordered = false
        sort.itemArray.forEach { $0.attributedTitle = NSAttributedString(string: $0.title, attributes: [.foregroundColor: colors.secondary, .font: NSFont.systemFont(ofSize: 12*s)]) }
        let p = 16*s, w = bounds.width, inner = max(0,w-2*p)
        let previewing = self.previewing
        let hasReadablePreview = previewing && previewFormat != nil
        previewModeButton.isHidden = !hasReadablePreview
        previewModeButton.frame = NSRect(x: w-p-36*s-max(32,32*s), y: 8*s, width: max(32,32*s), height: max(32,32*s))
        previewModeButton.image?.size = NSSize(width: 16*s, height: 16*s)
        renderedPreview?.updatePalette(renderPalette)
        let savedPreview = showingRenderedPreview && displayedPDF != nil
        let previewEntry = entries.first { $0.id == previewID }
        let previewExtension = ((previewEntry?.storedName ?? previewEntry?.name ?? "") as NSString).pathExtension.lowercased()
        let bibliographyPreview = previewing && previewExtension == "bib"
        location.isHidden = (shelfLocation.isManaged && !previewing && folderID == nil) || savedPreview || bibliographyPreview
        heading.frame = NSRect(x: p, y: 15*s, width: max(0,inner-(previewing ? (hasReadablePreview ? 80 : 40) : 104)*s), height: 18*s)
        heading.font = .systemFont(ofSize: 14*s, weight: .medium)
        let hasSourceSet = previewing && sourceSetMainID != nil
        let quietPDF = savedPreview && displayedPDF?.isCurrent == true && !pdfAttemptFailed && texJob == nil
        sourcesButton.isHidden = !hasSourceSet; sourceSetStatus.isHidden = !hasSourceSet || quietPDF
        texCompileButton.isHidden = !hasSourceSet || previewFormat != "tex"
        let sourceActionSize = max(32,32*s)
        let sourcesY = 8*s + sourceActionSize + 4*s
        let statusY = sourcesY + sourceActionSize + 4*s
        sourcesButton.frame = NSRect(x: w-p-sourceActionSize, y: sourcesY, width: sourceActionSize, height: sourceActionSize)
        sourcesButton.image?.size = NSSize(width: 16*s, height: 16*s)
        texCompileButton.frame = NSRect(x: sourcesButton.frame.minX-104*s, y: sourcesY, width: 96*s, height: sourceActionSize)
        sourceSetStatus.frame = NSRect(x: p, y: statusY, width: inner, height: 16*s)
        let locationY = hasSourceSet ? sourcesY+(sourceActionSize-18*s)/2 : 44*s
        location.frame = NSRect(x: p, y: locationY, width: max(0,inner-(hasSourceSet ? sourceActionSize+112*s : 0)), height: 18*s)
        location.font = .systemFont(ofSize: 10*s)
        importButton.frame = NSRect(x: w-p-60*s, y: 8*s, width: 60*s, height: 32*s)
        folderButton.frame = NSRect(x: w-p-96*s, y: 8*s, width: 32*s, height: 32*s)
        for button in [folderButton, markdownButton, textButton] { button.image?.size = NSSize(width: 16*s, height: 16*s) }
        backButton.image?.size = NSSize(width: 14*s, height: 14*s)
        for button in [addButton, downloadButton, revealButton] { button.image?.size = NSSize(width: 16*s, height: 16*s) }
        let backingY: CGFloat = (location.isHidden ? 44 : 68)*s
        backingPicker.frame = NSRect(x: p, y: backingY, width: max(0, inner - (shelfLocation.isManaged ? 0 : 76*s)), height: max(32,32*s))
        backingPicker.font = .systemFont(ofSize: 12*s)
        refreshButton.frame = NSRect(x: w-p-72*s, y: backingY, width: 72*s, height: max(32,32*s))
        refreshButton.isHidden = previewing || shelfLocation.isManaged
        let creationHeight = max(32,32*s), authorY = backingY + creationHeight + 8*s
        let wrapAuthoring = inner < 2*creationHeight+8*s
        markdownButton.frame = NSRect(x: p, y: authorY, width: creationHeight, height: creationHeight)
        textButton.frame = NSRect(x: wrapAuthoring ? p : p+creationHeight+8*s, y: authorY+(wrapAuthoring ? creationHeight+4*s : 0), width: creationHeight, height: creationHeight)
        let searchY: CGFloat = authorY + (wrapAuthoring ? 2*creationHeight+12*s : creationHeight+8*s)
        let sortY = searchY + 38*s
        search.font = .systemFont(ofSize: 13*s)
        search.frame = NSRect(x: p, y: searchY, width: inner, height: 28*s)
        backButton.frame = NSRect(x: p, y: sortY, width: 32*s, height: 32*s)
        sort.frame = NSRect(x: w-p-116*s, y: sortY, width: 116*s, height: 32*s)
        undoButton.frame = NSRect(x: p+40*s, y: sortY, width: min(116*s,max(0,inner-160*s)), height: 32*s)
        let shelfY = sortY + 40*s
        scroll.frame = NSRect(x: p, y: shelfY, width: inner, height: max(0,bounds.height-shelfY-p))
        projectFiles.scroll.frame = scroll.frame; projectFiles.table.rowHeight = 38*s
        projectFiles.table.tableColumns.first?.width = projectFiles.scroll.contentSize.width
        collection.setFrameSize(NSSize(width: scroll.contentSize.width, height: max(collection.frame.height, scroll.contentSize.height)))
        (collection.collectionViewLayout as? NSCollectionViewFlowLayout)?.invalidateLayout()
        empty.frame = NSRect(x: p, y: max(180*s,bounds.height*0.45), width: inner, height: 24*s)
        let actionSize = max(32, 32*s)
        let footerY = max(0, bounds.height - p - actionSize)
        let previewY = hasSourceSet ? (sourceSetStatus.isHidden ? statusY+4*s : statusY+28*s) : (location.isHidden ? 52 : 84)*s
        let previewRect = NSRect(x: p, y: previewY, width: inner, height: max(0,footerY-12*s-previewY))
        previewScroll.frame = previewRect; previewImage.frame = previewRect; pdf.frame = previewRect
        renderedPreview?.frame = previewRect
        if previewing { backButton.frame = NSRect(x: w-p-32*s, y: 8*s, width: 32*s, height: 32*s) }
        addButton.frame = NSRect(x: p, y: footerY, width: actionSize, height: actionSize)
        revealButton.frame = NSRect(x: w-p-actionSize, y: footerY, width: actionSize, height: actionSize)
        downloadButton.frame = NSRect(x: w-p-2*actionSize-8*s, y: footerY, width: actionSize, height: actionSize)
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { visibleEntries.count }
    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let result = collectionView.makeItem(withIdentifier: ArtifactItem.identifier, for: indexPath)
        guard let item = result as? ArtifactItem else { return result }
        let entry = visibleEntries[indexPath.item]
        item.configure(entry, count: entries.filter { $0.parentID == entry.id }.count, scale: chromeScale, palette: palette)
        item.toggleFavorite = { [weak self] in self?.perform { try $0.setFavorite(entry.id, to: !entry.favorite) } }
        if !entry.isFolder, let store {
            let token = generation
            io.async { [weak self, weak item] in
                guard let url = try? store.fileURL(for: entry.id) else { return }
                let image = Self.thumbnail(url: url, name: entry.storedName ?? entry.name)
                let snippet = image == nil ? Self.textThumbnail(url: url, name: entry.storedName ?? entry.name) : nil
                DispatchQueue.main.async {
                    guard let self, self.generation == token, self.entries.contains(where: { $0.id == entry.id }) else { return }
                    self.dragURLs[entry.id] = url
                    self.updateEnabled()
                    guard let item, item.entry?.id == entry.id else { return }
                    if let image { item.image.image = image }
                    else if let snippet { item.snippet.stringValue = snippet; item.snippet.isHidden = false; item.image.isHidden = true }
                }
            }
        }
        return item
    }
    func collectionView(_ collectionView: NSCollectionView, layout collectionViewLayout: NSCollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> NSSize {
        // During reload/resize the clip view and collection can briefly have different
        // widths. Fit the smaller measured surface, leaving a point for rounding.
        let s = chromeScale
        let width = max(0, floor(min(scroll.contentSize.width, collectionView.bounds.width)) - 1)
        if visibleEntries[indexPath.item].isFolder { return NSSize(width: width, height: 40*s) }
        let columns: CGFloat = width >= 360*s ? 2 : 1
        return NSSize(width: floor((width-(columns-1)*12)/columns), height: 134*s)
    }

    private static func thumbnail(url: URL, name: String) -> NSImage? {
        guard name.isArtifactImageName,
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1024, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }
    private static func textThumbnail(url: URL, name: String) -> String? {
        guard ["md", "markdown", "tex", "txt", "json", "csv", "bib"].contains((name as NSString).pathExtension.lowercased()),
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 512) else { return nil }
        var lines = String(decoding: data, as: UTF8.self).components(separatedBy: .newlines)
        if ["md", "markdown"].contains((name as NSString).pathExtension.lowercased()) {
            // A bounded source teaser, not a second Markdown renderer: skip standalone
            // metadata comments (including a tail cut off by the 512-byte read), but keep code.
            var inComment = false
            var fence: (mark: Character, count: Int)?
            lines = lines.compactMap { line in
                var text = line.trimmingCharacters(in: .whitespaces)
                if !inComment, let mark = text.first, mark == "`" || mark == "~" {
                    let count = text.prefix { $0 == mark }.count
                    if let open = fence {
                        if mark == open.mark && count >= open.count && text.dropFirst(count).trimmingCharacters(in: .whitespaces).isEmpty { fence = nil }
                    } else if count >= 3 { fence = (mark, count) }
                    return line
                }
                if !inComment && (fence != nil || line.hasPrefix("    ") || line.hasPrefix("\t")) { return line }
                if inComment {
                    guard let end = text.range(of: "-->") else { return nil }
                    inComment = false; text = String(text[end.upperBound...]).trimmingCharacters(in: .whitespaces)
                }
                while text.hasPrefix("<!--") {
                    guard let end = text.range(of: "-->") else { inComment = true; return nil }
                    text = String(text[end.upperBound...]).trimmingCharacters(in: .whitespaces)
                }
                return text.isEmpty ? nil : text
            }
        }
        let snippet = lines.filter { !$0.isEmpty }.prefix(3).map { String($0.prefix(44)) }.joined(separator: "\n")
        return snippet.isEmpty ? nil : snippet
    }

    private var selection: [ArtifactEntry] {
        collection.selectionIndexPaths.sorted().compactMap { path in path.item < visibleEntries.count ? visibleEntries[path.item] : nil }
    }
    private func openSelection() {
        guard let entry = selection.first else { return }
        if entry.isFolder { folderID = entry.id; search.stringValue = ""; filter() }
        else { preview(entry) }
    }
    private var renderPalette: ArtifactRenderedPreview.Palette {
        func hex(_ color: NSColor) -> String {
            let rgb = color.usingColorSpace(.sRGB) ?? .black
            return String(format: "#%02x%02x%02x", Int(rgb.redComponent*255), Int(rgb.greenComponent*255), Int(rgb.blueComponent*255))
        }
        return .init(background: hex(palette.base), foreground: hex(palette.primary), secondary: hex(palette.secondary), scale: Double(chromeScale))
    }
    @objc private func toggleReadablePreview() {
        guard previewing, let source = previewSource, let format = previewFormat else { return }
        if format == "tex" {
            if showingRenderedPreview {
                showingRenderedPreview = false; pdf.document = nil; pdf.isHidden = true; previewScroll.isHidden = false
                updatePreviewModeControl(); refreshSourceSet()
            } else if let saved = displayedPDF {
                pdf.document = PDFDocument(data: saved.data); pdf.isHidden = false; previewScroll.isHidden = true
                showingRenderedPreview = true
                sourceSetStatus.stringValue = pdfAttemptFailed ? "Previous PDF — latest compilation did not succeed; see log" : (saved.isCurrent ? "Compiled PDF" : "Previous PDF — source selection changed; recompile")
                updatePreviewModeControl()
            } else { compileTeXPreview() }
            return
        }
        showingRenderedPreview.toggle()
        if showingRenderedPreview {
            showReadablePreview(source: source, format: format)
        } else {
            renderedPreview?.removeFromSuperview(); renderedPreview = nil
            previewScroll.isHidden = false
        }
        updatePreviewModeControl(); needsLayout = true
    }
    private func showReadablePreview(source: String, format: String) {
        let reader = ArtifactRenderedPreview(frame: previewScroll.frame)
        renderedPreview = reader; addSubview(reader)
        reader.render(source: source, format: format, palette: renderPalette)
        previewScroll.isHidden = true
    }
    private func updatePreviewModeControl() {
        let label = texJob != nil ? "Cancel PDF compilation" : (showingRenderedPreview ? "View source" : (previewFormat == "tex" ? "Compile PDF preview" : "View readable preview"))
        texCompileButton.title = texJob != nil ? "Cancel" : (displayedPDF != nil ? "Recompile" : "Preview PDF")
        texCompileButton.setAccessibilityLabel(texJob != nil ? "Cancel PDF compilation" : "Compile PDF preview")
        texCompileButton.toolTip = texJob != nil ? "Cancel PDF compilation" : "Compile the selected sources locally to PDF; no upload or automatic downloads"
        previewModeButton.setAccessibilityLabel(label); previewModeButton.toolTip = label
        previewModeButton.state = showingRenderedPreview ? .on : .off
        let resource = showingRenderedPreview ? "ArtifactsCodeLight" : "ArtifactsEyeLight"
        let fallback = showingRenderedPreview ? "chevron.left.forwardslash.chevron.right" : "eye"
        previewModeButton.image = texJob != nil ? NSImage(systemSymbolName: "stop", accessibilityDescription: label) : (ArtifactGlyph.load(resource, size: 16*chromeScale) ?? NSImage(systemSymbolName: fallback, accessibilityDescription: label))
        sourcesButton.toolTip = displayedPDF?.revision.warnings == true ? "Paper sources; compilation warnings are available in Compilation log" : "Paper source-set actions"
        updateEnabled(); needsLayout = true
    }
    private func showPreview(_ show: Bool) {
        if !show {
            texJob?.cancel(); texJob = nil; texDiagnostics = nil
            renderedPreview?.removeFromSuperview(); renderedPreview = nil
            previewSource = nil; previewFormat = nil; showingRenderedPreview = false
            displayedPDF = nil; pdfAttemptFailed = false; savingPDF = false
            pdf.document = nil; updatePreviewModeControl()
        }
        previewModeButton.isHidden = !show || previewFormat == nil
        downloadButton.isHidden = !show || displayedPDF == nil || !showingRenderedPreview
        [search, importButton, folderButton, sort, scroll, markdownButton, textButton, backingPicker].forEach { $0.isHidden = show }
        projectFiles.scroll.isHidden = show || shelfLocation.isManaged
        if !shelfLocation.isManaged { scroll.isHidden = true }
        undoButton.isHidden = show || lastRemoval == nil
        [previewScroll, previewImage, pdf].forEach { $0.isHidden = true }
        [addButton, revealButton].forEach { $0.isHidden = !show }
        heading.stringValue = show ? projectPreview?.name ?? entries.first { $0.id == previewID }?.name ?? "Artifact" : "Artifacts"
        heading.lineBreakMode = .byTruncatingMiddle
        needsLayout = true
    }
    private func preview(_ entry: ArtifactEntry) {
        guard let store else { return }
        texJob?.cancel(); texJob = nil; texDiagnostics = nil
        displayedPDF = nil; pdfAttemptFailed = false; savingPDF = false
        downloadButton.toolTip = "Download PDF"
        renderedPreview?.removeFromSuperview(); renderedPreview = nil
        previewSource = nil; showingRenderedPreview = false
        let extensionName = entry.isTeXSource ? "tex" : ((entry.storedName ?? entry.name) as NSString).pathExtension.lowercased()
        previewFormat = ["md", "markdown", "tex"].contains(extensionName) ? (extensionName == "tex" ? "tex" : "markdown") : nil
        updatePreviewModeControl()
        previewID = entry.id; previewGeneration = UUID()
        let token = previewGeneration
        showPreview(true); backButton.isHidden = false; empty.isHidden = true
        refreshSourceSet(); updateEnabled()
        location.stringValue = "\((entry.storedName ?? entry.name).pathExtensionLabel) · \(ByteCountFormatter.string(fromByteCount: entry.byteCount, countStyle: .file))"
        previewText.string = "Loading…"; previewScroll.isHidden = false
        io.async { [weak self] in
            do {
                let url = try store.fileURL(for: entry.id)
                let image = Self.thumbnail(url: url, name: entry.storedName ?? entry.name)
                let ext = ((entry.storedName ?? entry.name) as NSString).pathExtension.lowercased()
                let isPDF = ext == "pdf"
                let textExtensions = ["md","markdown","tex","txt","csv","json","yaml","yml","toml","log","swift","m","h","js","ts","py","rs","css","html","xml","bib"]
                var text = "No preview for this file."
                if textExtensions.contains(ext) {
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    let data = try handle.read(upToCount: 524_288) ?? Data()
                    text = String(decoding: data, as: UTF8.self)
                    if entry.byteCount > 524_288 { text += "\n\n[Preview limited to 512 KB]" }
                }
                // PDFKit document creation stays off the main thread; no HTML or LaTeX is executed.
                let saved: ArtifactSavedPDF?
                var savedFailure: Error?
                do { saved = try store.savedPDF(for: entry.id) }
                catch {
                    // A damaged derived result must not block reading/recompiling valid TeX.
                    guard entry.isTeXSource else { throw error }
                    saved = nil; savedFailure = error
                }
                let document = saved.map { PDFDocument(data: $0.data) } ?? (isPDF ? PDFDocument(url: url) : nil)
                DispatchQueue.main.async {
                    guard let self, token == self.previewGeneration, self.previewID == entry.id else { return }
                    self.dragURLs[entry.id] = url
                    self.previewSource = text; self.updateEnabled()
                    self.previewScroll.isHidden = image != nil || document != nil
                    self.previewImage.image = image; self.previewImage.isHidden = image == nil
                    self.pdf.document = document; self.pdf.isHidden = document == nil
                    self.displayedPDF = saved; self.showingRenderedPreview = saved != nil
                    if let saved {
                        self.texDiagnostics = saved.revision.diagnostics
                        self.sourceSetStatus.stringValue = saved.isCurrent ? "Compiled PDF" : "Previous PDF — source selection changed; recompile"
                        self.sourcesButton.menu = self.makeSourceSetMenu(saved.revision.mainID)
                    }
                    if let savedFailure {
                        self.pdfAttemptFailed = true; self.texDiagnostics = savedFailure.localizedDescription
                        self.sourceSetStatus.stringValue = "Saved PDF unavailable — recompile or see Compilation log"
                        self.sourceSetStatus.toolTip = savedFailure.localizedDescription
                        self.sourcesButton.menu = self.makeSourceSetMenu(entry.id)
                    }
                    self.previewText.string = text; self.previewText.textColor = self.palette.primary
                    // Opening Markdown always starts in the reader; Source remains an explicit, lossless toggle.
                    if self.previewFormat == "markdown" {
                        self.showingRenderedPreview = true
                        self.showReadablePreview(source: text, format: "markdown")
                    }
                    self.updatePreviewModeControl()
                }
            } catch { DispatchQueue.main.async { if self?.previewGeneration == token { self?.report(error) } } }
        }
    }
    @objc private func back() {
        previewGeneration = UUID()
        if projectPreview != nil { projectPreview = nil; projectPreviewURL = nil; showPreview(false); refreshProjectFolder(); return }
        if previewID != nil { previewID = nil; pdf.document = nil; previewImage.image = nil; showPreview(false) }
        else if let id = folderID { folderID = entries.first { $0.id == id }?.parentID }
        filter()
    }
    @objc private func compileTeXPreview() {
        if let job = texJob {
            guard job.cancel() else { return } // The final publication already won; deliver that result.
            finishTeXJob(.failure(ArtifactStoreError(message: "PDF compilation cancelled. The previous saved PDF was kept.")))
            return
        }
        guard previewFormat == "tex", let id = previewID, let store, !busy else { return }
        let job = ArtifactTeXCompiler(), workspace = generation, preview = previewGeneration
        texJob = job; pdfAttemptFailed = false
        sourceSetStatus.stringValue = "Compiling PDF locally…"
        sourceSetStatus.toolTip = "Explicit offline compilation of selected source copies. Cancel or leave this preview to stop."
        updatePreviewModeControl()
        io.async { [weak self] in
            let consent = Result { try store.needsGeneratedPDFConsent() }
            DispatchQueue.main.async {
                guard let self, self.generation == workspace, self.previewGeneration == preview, self.texJob === job else { return }
                switch consent {
                case .failure(let error): self.finishTeXJob(.failure(error))
                case .success(false): self.runTeXJob(job, mainID: id, store: store, allowMigration: false)
                case .success(true):
                    guard let window = self.window else { self.finishTeXJob(.failure(ArtifactStoreError(message: "Open this preview in a window to approve PDF storage."))); return }
                    self.confirmPDFStorageUpgrade(window) { [weak self] approved in
                        guard let self, self.generation == workspace, self.previewGeneration == preview, self.texJob === job else { return }
                        if approved { self.runTeXJob(job, mainID: id, store: store, allowMigration: true) }
                        else { self.finishTeXJob(.failure(ArtifactStoreError(message: "PDF compilation cancelled. Artifact storage was not upgraded."))) }
                    }
                }
            }
        }
    }
    private func runTeXJob(_ job: ArtifactTeXCompiler, mainID: UUID, store: ArtifactStore, allowMigration: Bool) {
        let workspace = generation, preview = previewGeneration, origin = publicationOrigin
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { () throws -> (ArtifactSavedPDF, PDFDocument) in
                let inputs = try ArtifactTeXInputs(store.sourceSet(for: mainID))
                let output = try job.compile(inputs, configuration: .installed())
                guard let document = PDFDocument(data: output.pdf), document.pageCount > 0, document.pageCount <= 500 else {
                    throw ArtifactStoreError(message: "Compiler output is not a readable PDF within the 500-page limit.")
                }
                let saved = try store.publishPDF(output, for: mainID, allowMigration: allowMigration,
                    origin: origin, commitPermission: job.publishIfActive)
                return (saved, document)
            }
            DispatchQueue.main.async {
                guard let self, self.generation == workspace, self.previewGeneration == preview, self.texJob === job else { return }
                self.finishTeXJob(result)
            }
        }
    }
    private func finishTeXJob(_ result: Result<(ArtifactSavedPDF, PDFDocument), Error>) {
        texJob = nil
        switch result {
        case .success(let (saved, document)):
            displayedPDF = saved; pdfAttemptFailed = false
            downloadButton.toolTip = "Download PDF"
            texDiagnostics = saved.revision.diagnostics; pdf.document = document
            pdf.isHidden = false; previewScroll.isHidden = true; showingRenderedPreview = true
            if let index = entries.firstIndex(where: { $0.id == saved.entry.id }) { entries[index] = saved.entry }
            else { entries.append(saved.entry) }
            sourceSetStatus.stringValue = "Compiled PDF"
        case .failure(let error):
            texDiagnostics = error.localizedDescription; pdfAttemptFailed = true
            sourceSetStatus.stringValue = displayedPDF == nil ? "PDF unavailable — Sources → Compilation log" : "Previous PDF — latest compilation did not succeed; see log"
        }
        sourceSetStatus.toolTip = texDiagnostics
        if let id = sourceSetMainID { sourcesButton.menu = makeSourceSetMenu(id) }
        updatePreviewModeControl()
    }
    @objc private func downloadPDF() {
        guard let saved = displayedPDF, showingRenderedPreview, texJob == nil, !busy, !savingPDF,
              let store, let window, window.attachedSheet == nil else { return }
        let workspace = generation, preview = previewGeneration
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]; panel.allowsOtherFileTypes = false
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = (saved.entry.name as NSString).deletingPathExtension + ".pdf"
        panel.title = "Download PDF"; panel.prompt = "Save"
        savingPDF = true; updateEnabled()
        presentPDFSavePanel(panel, window) { [weak self] destination in
            guard let self, self.generation == workspace, self.previewGeneration == preview,
                  self.displayedPDF?.revision.id == saved.revision.id else { return }
            guard let destination else { self.savingPDF = false; self.updateEnabled(); return }
            // Save confirms this frozen revision. Later navigation cannot retarget the accepted write.
            self.io.async { [weak self] in
                let result = Result { try store.exportPDF(saved, to: destination) }
                DispatchQueue.main.async {
                    guard let self, self.generation == workspace, self.previewGeneration == preview,
                          self.displayedPDF?.revision.id == saved.revision.id else { return }
                    self.savingPDF = false; self.updateEnabled()
                    switch result {
                    case .success: self.downloadButton.toolTip = "Download PDF · last saved as \(destination.lastPathComponent)"
                    case .failure(let error): self.report(error)
                    }
                }
            }
        }
    }
    @objc private func showTeXLog(_ sender: NSMenuItem) {
        guard sourceSetTarget(sender) != nil, let text = texDiagnostics, let window else { return }
        let alert = NSAlert(); alert.messageText = "PDF compilation log"
        alert.informativeText = "Local compiler diagnostics. Nothing was uploaded; missing resources are not downloaded automatically."
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 580, height: 320))
        let view = NSTextView(frame: scroll.bounds); view.isEditable = false; view.string = text
        view.isVerticallyResizable = true; view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        scroll.documentView = view; scroll.hasVerticalScroller = true; alert.accessoryView = scroll
        alert.beginSheetModal(for: window)
    }
    private var sourceSetMainID: UUID? {
        if let id = previewID, let entry = entries.first(where: { $0.id == id }) {
            return entry.isTeXSource ? entry.id : entry.generatedPDF?.mainID
        }
        return selection.count == 1 && selection[0].isTeXSource ? selection[0].id : nil
    }
    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) { refreshSourceSet() }
    func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) { refreshSourceSet() }

    private func refreshSourceSet() {
        sourceSetGeneration = UUID(); sourceSetSnapshot = nil; sourceSetError = nil
        if !showingRenderedPreview {
            sourceSetStatus.stringValue = "Checking source filenames…"
            sourceSetStatus.toolTip = "Literal bibliography check only; not compilation."
        }
        sourcesButton.menu = nil
        guard let id = sourceSetMainID, let store else { return }
        let token = sourceSetGeneration, workspace = generation
        io.async { [weak self] in
            let result = Result { try store.sourceSet(for: id) }
            DispatchQueue.main.async {
                guard let self, self.generation == workspace, self.sourceSetGeneration == token, self.sourceSetMainID == id else { return }
                switch result {
                case .success(let snapshot):
                    self.sourceSetSnapshot = snapshot
                    if self.texJob == nil && !self.showingRenderedPreview && !self.pdfAttemptFailed {
                        self.sourceSetStatus.stringValue = snapshot.summary
                        self.sourceSetStatus.toolTip = snapshot.explanation
                    }
                case .failure(let error):
                    self.sourceSetError = error.localizedDescription
                    self.sourceSetStatus.stringValue = "Source check unavailable"
                    self.sourceSetStatus.toolTip = error.localizedDescription
                }
                self.sourcesButton.menu = self.makeSourceSetMenu(id)
            }
        }
    }
    private func makeSourceSetMenu(_ id: UUID) -> NSMenu {
        let menu = NSMenu()
        let target = ArtifactSourceSetTarget(id: id, generation: generation)
        func add(_ title: String, _ action: Selector, enabled: Bool = true) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self; item.representedObject = target; item.isEnabled = enabled
        }
        menu.autoenablesItems = false
        add("Choose companion files…", #selector(chooseCompanions(_:)), enabled: !busy && texJob == nil)
        add("Compilation log…", #selector(showTeXLog(_:)), enabled: texDiagnostics != nil)
        let snapshot = sourceSetSnapshot.flatMap { $0.main.id == id ? $0 : nil }
        add("Add source-set paths to prompt", #selector(referenceSourceSet(_:)),
            enabled: !busy && snapshot?.urls != nil && (snapshot?.members.count ?? 0) > 1)
        add("Bibliography check…", #selector(showSourceSetCheck(_:)), enabled: !busy && (snapshot != nil || sourceSetError != nil))
        return menu
    }
    private func sourceSetTarget(_ sender: NSMenuItem) -> UUID? {
        guard !busy, let target = sender.representedObject as? ArtifactSourceSetTarget,
              target.generation == generation, target.id == sourceSetMainID else { return nil }
        return target.id
    }
    @objc private func showSourceSetMenu(_ sender: NSButton) {
        guard let id = sourceSetMainID, !busy else { return }
        let menu = makeSourceSetMenu(id)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }
    @objc private func referenceSourceSet(_ sender: NSMenuItem) {
        guard let id = sourceSetTarget(sender), let snapshot = sourceSetSnapshot, snapshot.main.id == id,
              let current = entries.first(where: { $0.id == id }), current.companionIDs == snapshot.main.companionIDs,
              let urls = snapshot.urls, urls.count > 1,
              snapshot.members.allSatisfy({ member in entries.contains(where: { $0.id == member.id }) }) else { return }
        // Worker-prepared paths, synchronously delivered on the explicit click; never send or retarget later.
        onReferencePaths?(urls.map(\.path))
    }
    @objc private func showSourceSetCheck(_ sender: NSMenuItem) {
        guard let id = sourceSetTarget(sender), let window else { return }
        let alert = NSAlert(); alert.messageText = "Paper sources"
        alert.informativeText = "Filename checks are not proof of citation resolution or a compile-ready project."
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 380, height: 220))
        text.isEditable = false; text.isSelectable = true
        text.font = .systemFont(ofSize: 12); text.textContainerInset = NSSize(width: 8, height: 8)
        text.autoresizingMask = [.width]; text.isVerticallyResizable = true
        text.textContainer?.widthTracksTextView = true
        text.string = sourceSetSnapshot.flatMap { $0.main.id == id ? $0.explanation : nil } ?? sourceSetError ?? "Source check unavailable."
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 380, height: 220))
        scroll.documentView = text; scroll.hasVerticalScroller = true
        alert.accessoryView = scroll
        alert.addButton(withTitle: "Done"); alert.beginSheetModal(for: window)
    }
    @objc private func chooseCompanions(_ sender: NSMenuItem) {
        guard let id = sourceSetTarget(sender), let store else { return }
        let token = generation
        io.async { [weak self] in
            do {
                let entries = try store.allEntries()
                guard let main = entries.first(where: { $0.id == id && $0.isTeXSource }) else { return }
                DispatchQueue.main.async {
                    guard let self, self.generation == token, self.sourceSetMainID == id, !self.busy, let window = self.window else { return }
                    let picker = ArtifactCompanionPicker(entries: entries, mainID: id, selected: main.companionIDs ?? [])
                    let alert = NSAlert(); alert.messageText = "Companion files for \(main.name)"
                    alert.informativeText = "Choose up to 64 existing files. Names do not imply a version match. Saving replaces this association; unavailable companions are omitted. No source bytes or paths change. Older builds cannot open a shelf while source-set associations are stored."
                    alert.accessoryView = picker.scroll
                    alert.addButton(withTitle: "Save companions"); alert.addButton(withTitle: "Cancel")
                    alert.beginSheetModal(for: window) { [weak self, picker] response in
                        guard response == .alertFirstButtonReturn, let self, self.generation == token,
                              self.entries.contains(where: { $0.id == id && $0.isTeXSource }) else { return }
                        guard !self.busy else {
                            self.report(ArtifactStoreError(message: "The shelf is refreshing. Reopen Sources before saving companions.")); return
                        }
                        let ids = picker.orderedSelection
                        self.perform { try $0.setCompanions(for: id, ids: ids, replacing: main.companionIDs ?? []) }
                    }
                }
            } catch { DispatchQueue.main.async { if self?.generation == token && self?.sourceSetMainID == id { self?.report(error) } } }
        }
    }

    @objc private func createMarkdown() { beginTextDraft(.markdown) }
    @objc private func createTextDocument() { beginTextDraft(.text) }
    private func beginTextDraft(_ kind: ArtifactTextKind) {
        guard let window, let store, !busy, draftSheet == nil else { return }
        let token = generation, destination = shelfLocation, registry = projectRegistry
        let label: String
        switch destination {
        case .managed(let parent): label = "Managed artifacts / \(parent.flatMap { id in entries.first { $0.id == id }?.name } ?? "All artifacts")"
        case .project(let binding): label = "Project-backed · \(binding.mailbox.path)"
        }
        let sheet = ArtifactTextDraftSheet(kind: kind, destination: label)
        draftSheet = sheet; updateEnabled()
        sheet.onClose = { [weak self, weak sheet] in
            guard let self, self.draftSheet === sheet else { return }
            self.draftSheet = nil; self.updateEnabled()
        }
        sheet.onCreate = { [weak self] document, reply in
            guard let self, self.generation == token, self.shelfLocation == destination, !self.busy else {
                reply(.failure(ArtifactStoreError(message: "The destination changed. The draft was not saved."))); return
            }
            self.busy = true; self.updateEnabled()
            self.io.async { [weak self] in
                do {
                    let managed: ArtifactEntry?, project: ArtifactProjectCreation?
                    switch destination {
                    case .managed(let parent): managed = try store.createText(document, parent: parent); project = nil
                    case .project(let binding):
                        guard let registry, try registry.current() == binding else { throw ArtifactStoreError(message: "The shared-folder link changed. Refresh before creating a document.") }
                        project = try registry.access.create(document, binding: binding); managed = nil
                    }
                    // Publication succeeded. A subsequent refresh failure must not misreport it as a failed write.
                    let refreshed = managed == nil ? nil : try? store.allEntries()
                    DispatchQueue.main.async {
                        reply(.success(()))
                        guard let self, self.generation == token, self.shelfLocation == destination else { return }
                        self.busy = false
                        if let managed {
                            if let refreshed { self.entries = refreshed } else { self.entries.append(managed) }
                            self.filter(); self.preview(managed)
                        } else if let project {
                            self.projectListing.append(project.file); self.filter(); self.previewProjectFile(project.file)
                        }
                        self.updateEnabled()
                    }
                } catch {
                    DispatchQueue.main.async {
                        reply(.failure(error))
                        guard let self, self.generation == token else { return }
                        self.busy = false; self.updateEnabled()
                    }
                }
            }
        }
        sheet.present(for: window)
    }

    @objc private func changeBacking(_ sender: NSPopUpButton) {
        let index = sender.indexOfSelectedItem
        sender.selectItem(at: shelfLocation.isManaged ? 0 : 1)
        guard !busy, draftSheet == nil else { return }
        switch index {
        case 0:
            projectPreview = nil; projectPreviewURL = nil; previewID = nil; previewGeneration = UUID()
            shelfLocation = .managed(parent: nil); search.stringValue = ""; showPreview(false); filter()
        case 1:
            guard let binding = projectBinding else { return }
            previewID = nil; projectPreview = nil; projectPreviewURL = nil; previewGeneration = UUID()
            shelfLocation = .project(binding); search.stringValue = ""; showPreview(false); refreshProjectFolder()
        case 2: setupProjectFolder()
        case 3: copyProjectReference(mailboxOnly: false)
        case 4: copyProjectReference(mailboxOnly: true)
        case 5: removeProjectLink()
        default: break
        }
    }
    @objc private func setupProjectFolder() {
        guard !busy, let registry = projectRegistry, let window, draftSheet == nil else { return }
        let token = generation
        let alert = NSAlert(); alert.messageText = "Set up project-backed shared folder?"
        alert.informativeText = "Project root: \(registry.access.workspace.path)\nMailbox: \(registry.access.workspace.appendingPathComponent("Coms").path)\n\nCreate Coms if absent, or link this exact real directory. Project files remain externally editable and do not have managed Undo. Existing managed folders remain unchanged. No agent, review or instruction-file update is started."
        alert.addButton(withTitle: "Create or link Coms"); alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn, self.generation == token, !self.busy else { return }
            self.busy = true; self.updateEnabled()
            self.io.async { [weak self] in
                do {
                    let binding = try registry.setup()
                    DispatchQueue.main.async {
                        guard let self, self.generation == token else { return }
                        self.busy = false; self.projectBinding = binding; self.shelfLocation = .project(binding)
                        self.previewID = nil; self.projectPreview = nil; self.showPreview(false); self.refreshProjectFolder()
                    }
                } catch { DispatchQueue.main.async { if let self, self.generation == token { self.busy = false; self.updateEnabled(); self.report(error) } } }
            }
        }
    }
    @objc private func refreshProjectFolder() {
        guard case .project(let binding) = shelfLocation, let registry = projectRegistry, !busy else { return }
        let token = generation
        busy = true; projectStatus = "Reading project folder…"; updateEnabled()
        io.async { [weak self] in
            do {
                guard try registry.current() == binding else { throw ArtifactStoreError(message: "Shared-folder link changed. Choose the backing again after workspace refresh.") }
                let listing = try registry.access.listing(binding)
                DispatchQueue.main.async {
                    guard let self, self.generation == token, self.shelfLocation == .project(binding) else { return }
                    self.busy = false; self.projectListing = listing.files
                    self.projectStatus = listing.truncated ? "Project-backed · Showing at most 1024 files; listing truncated" : "Project-backed · \(listing.files.count) files · \(listing.omitted) omitted"
                    self.filter()
                    self.location.toolTip = "Real project files · Name order · \(listing.omitted) hidden, linked or special entries omitted · Refresh is not a peer read receipt."
                }
            } catch { DispatchQueue.main.async {
                guard let self, self.generation == token, self.shelfLocation == .project(binding) else { return }
                self.busy = false; self.projectListing = []; self.projectStatus = "Unavailable project folder: \(error.localizedDescription)"; self.filter()
            } }
        }
    }
    private func copyProjectReference(mailboxOnly: Bool) {
        guard let binding = projectBinding, let registry = projectRegistry, !busy else { return }
        let token = generation, pasteboard = pathPasteboard, count = pathPasteboard.changeCount
        busy = true; updateEnabled()
        io.async { [weak self] in
            do {
                guard try registry.current() == binding else { throw ArtifactStoreError(message: "Shared-folder link changed; refresh before copying.") }
                let reference = try registry.access.validatedReference(binding)
                DispatchQueue.main.async {
                    guard let self, self.generation == token else { return }
                    self.busy = false; self.updateEnabled()
                    guard pasteboard.changeCount == count else { self.location.stringValue = "Clipboard changed; copy again"; return }
                    pasteboard.clearContents()
                    let copied = pasteboard.setString(mailboxOnly ? binding.mailbox.path : reference, forType: .string)
                    self.location.stringValue = copied ? "\(mailboxOnly ? "Project mailbox path" : "Collaboration reference") copied · Access must be verified by each agent" : "Reference could not be copied"
                }
            } catch { DispatchQueue.main.async { if let self, self.generation == token { self.busy = false; self.updateEnabled(); self.report(error) } } }
        }
    }
    private func removeProjectLink() {
        guard let binding = projectBinding, let registry = projectRegistry, !busy, let window else { return }
        let token = generation
        let alert = NSAlert(); alert.messageText = "Remove this Artifacts link?"
        alert.informativeText = "Only the link to \(binding.mailbox.path) is removed. All project files stay where they are; this does not revoke other agents’ filesystem access."
        alert.addButton(withTitle: "Remove link"); alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, self.generation == token, response == .alertFirstButtonReturn, !self.busy else { return }
            self.busy = true; self.updateEnabled()
            self.io.async { [weak self] in
                do {
                    try registry.remove(binding)
                    DispatchQueue.main.async {
                        guard let self, self.generation == token else { return }
                        self.busy = false; self.projectBinding = nil; self.projectListing = []; self.projectFiles.files = []
                        self.shelfLocation = .managed(parent: nil); self.projectPreview = nil; self.projectPreviewURL = nil
                        self.showPreview(false); self.filter()
                    }
                } catch { DispatchQueue.main.async { if let self, self.generation == token { self.busy = false; self.updateEnabled(); self.report(error) } } }
            }
        }
    }
    private func previewProjectFile(_ file: ArtifactProjectFile) {
        guard case .project(let binding) = shelfLocation, let registry = projectRegistry, !busy else { return }
        previewID = nil; projectPreview = file; projectPreviewURL = nil; previewGeneration = UUID()
        let token = previewGeneration, workspace = generation
        showPreview(false); showPreview(true); backButton.isHidden = false; empty.isHidden = true
        previewText.string = "Reading project file…"; previewScroll.isHidden = false
        location.stringValue = "Project-backed · Read snapshot · \(ByteCountFormatter.string(fromByteCount: file.byteCount, countStyle: .file))"
        let ext = (file.name as NSString).pathExtension.lowercased()
        io.async { [weak self] in
            do {
                guard try registry.current() == binding else { throw ArtifactStoreError(message: "The shared-folder link changed.") }
                let textTypes = ["md", "markdown", "txt", "json", "csv", "log", "tex", "bib", "swift", "m", "h", "py", "ts", "js", "html", "css", "yaml", "yml", "toml", "xml", "rs"]
                let isText = textTypes.contains(ext), isImage = file.name.isArtifactImageName, isPDF = ext == "pdf"
                if !isText && (isImage || isPDF) && file.byteCount > 32 * 1024 * 1024 { throw ArtifactStoreError(message: "Preview is limited to 32 MiB. The project file was not changed.") }
                let bytes = try registry.access.read(file, binding: binding, limit: isText ? 524_288 : ((isImage || isPDF) ? 32 * 1024 * 1024 : 1))
                var text = isText ? String(decoding: bytes, as: UTF8.self) : "No preview for this project file."
                if isText && file.byteCount > Int64(bytes.count) { text += "\n\n[Preview truncated at 512 KiB]" }
                var image: NSImage?
                if isImage, let source = CGImageSourceCreateWithData(bytes as CFData, nil),
                   let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1024] as CFDictionary) {
                    image = NSImage(cgImage: thumb, size: NSSize(width: thumb.width, height: thumb.height))
                }
                let document = isPDF ? PDFDocument(data: bytes) : nil
                DispatchQueue.main.async {
                    guard let self, self.generation == workspace, self.previewGeneration == token, self.projectPreview == file else { return }
                    self.projectPreviewURL = binding.mailbox.appendingPathComponent(file.name)
                    self.previewText.string = text; self.previewSource = isText ? text : nil
                    self.previewFormat = ["md", "markdown"].contains(ext) ? "markdown" : nil
                    self.previewScroll.isHidden = image != nil || document != nil; self.previewImage.image = image; self.previewImage.isHidden = image == nil
                    self.pdf.document = document; self.pdf.isHidden = document == nil
                    if self.previewFormat == "markdown" { self.showingRenderedPreview = true; self.showReadablePreview(source: text, format: "markdown") }
                    self.updatePreviewModeControl()
                }
            } catch { DispatchQueue.main.async {
                guard let self, self.generation == workspace, self.previewGeneration == token else { return }
                self.previewText.string = "Unavailable project file: \(error.localizedDescription)"; self.updateEnabled()
            } }
        }
    }

    @objc private func importFiles() {
        guard shelfLocation.isManaged, !busy else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false; panel.canChooseFiles = true
        panel.allowsMultipleSelection = true; panel.allowsOtherFileTypes = true
        panel.prompt = "Import"
        guard let window else { return }
        let token = generation
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, self?.generation == token else { return }; self?.importURLs(panel.urls)
        }
    }
    private func importURLs(_ urls: [URL]) {
        let parent = folderID
        perform { _ = try $0.importFiles(urls, parent: parent) }
    }
    private func askName(title: String, value: String, favorite: Bool = false, completion: @escaping (String, Bool) -> Void) {
        guard let window else { return }
        let alert = NSAlert(); alert.messageText = title
        let field = NSTextField(string: value)
        field.frame = NSRect(x: 0, y: 38, width: 280, height: 24)
        let toggle = NSButton(checkboxWithTitle: "Favorite folder", target: nil, action: nil)
        toggle.frame = NSRect(x: 0, y: 0, width: 280, height: 24); toggle.state = favorite ? .on : .off
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 66))
        content.addSubview(field)
        if title == "New folder" { content.addSubview(toggle) }
        alert.accessoryView = content
        alert.addButton(withTitle: title == "New folder" ? "Create folder" : "Rename")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        let token = generation
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertFirstButtonReturn, self?.generation == token { completion(field.stringValue, toggle.state == .on) }
        }
    }
    @objc private func createFolder() {
        guard shelfLocation.isManaged, !busy else { return }
        let parent = folderID
        askName(title: "New folder", value: "") { [weak self] name, favorite in
            self?.perform { _ = try $0.createFolder(name: name, parent: parent, favorite: favorite) }
        }
    }
    @objc private func renameSelection() {
        guard let entry = selection.first else { return }
        askName(title: "Rename", value: entry.name) { [weak self] name, _ in self?.perform { try $0.rename(entry.id, to: name) } }
    }
    @objc private func removeSelection() {
        let ids = Set(selection.map(\.id))
        guard !ids.isEmpty else { return }
        let token = generation
        perform { [weak self] store in
            let batch = try store.remove(ids)
            DispatchQueue.main.async { if self?.generation == token { self?.lastRemoval = batch; self?.updateEnabled() } }
        }
    }
    @objc private func undoRemoval() {
        guard let batch = lastRemoval else { return }
        let token = generation
        perform { [weak self] store in
            try store.restore(batch)
            DispatchQueue.main.async { if self?.generation == token { self?.lastRemoval = nil; self?.updateEnabled() } }
        }
    }
    @objc private func referenceSelection() {
        if !shelfLocation.isManaged { if let url = projectPreviewURL, !busy { onReferencePaths?([url.path]) }; return }
        let ids = previewID.map { [$0] } ?? selection.filter { !$0.isFolder }.map(\.id)
        guard !ids.isEmpty else { return }
        let paths = ids.compactMap { dragURLs[$0]?.path }
        guard paths.count == ids.count, !busy else { return }
        // Synchronous delivery binds the explicit click to the current target session; no async retargeting.
        onReferencePaths?(paths)
    }
    @objc private func copyPath(_ sender: NSMenuItem) {
        guard !busy, let target = sender.representedObject as? ArtifactCopyPathTarget,
              target.generation == generation, let entry = entries.first(where: { $0.id == target.id }) else { return }
        if entry.isFolder && livePathConsentGeneration != generation {
            guard let window else { return }
            let alert = NSAlert(); alert.messageText = "Enable a live folder path?"
            alert.informativeText = "This read-only managed folder stays synchronized with Artifacts. Edits made outside Artifacts are not imported. For non-GUI imports, pass this path and the workspace to the repository’s tools/artifacts-import command; do not copy files into this view. Individual managed file paths remain unchanged.\n\nThis enables live-folder storage (format 3 unless this workspace already uses a newer format). Newer formats are preserved; older builds cannot open newer workspace formats. Quit older app instances before enabling."
            alert.addButton(withTitle: "Enable and copy path"); alert.addButton(withTitle: "Cancel")
            alert.beginSheetModal(for: window) { [weak self] response in
                guard let self, response == .alertFirstButtonReturn, target.generation == self.generation else { return }
                self.livePathConsentGeneration = self.generation
                self.copyResolvedPath(entry, generation: target.generation)
            }
        } else { copyResolvedPath(entry, generation: target.generation) }
    }
    private func copyResolvedPath(_ entry: ArtifactEntry, generation token: UUID) {
        guard !busy, token == generation else { return }
        let pasteboard = pathPasteboard, changeCount = pasteboard.changeCount
        location.stringValue = entry.isFolder ? "Preparing live folder…" : "Copying managed path…"
        performResult({ store in
            let url = entry.isFolder ? try store.liveFolderURL(for: entry.id) : try store.fileURL(for: entry.id)
            guard !url.path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
                throw ArtifactStoreError(message: "This path contains control characters and cannot be copied.")
            }
            return url
        }) { [weak self] url in
            guard let self, self.generation == token else { return }
            guard self.entries.contains(where: { $0.id == entry.id }) else { self.location.stringValue = "Artifact no longer available"; return }
            // A slow materialization must not overwrite a newer copy made in another app.
            guard pasteboard.changeCount == changeCount else { self.location.stringValue = "Clipboard changed; copy the path again"; return }
            pasteboard.clearContents()
            guard pasteboard.setString(url.path, forType: .string) else { self.location.stringValue = "Path could not be copied"; return }
            self.location.stringValue = entry.isFolder ? "Live folder path copied · Read only" : "Managed file path copied"
        }
    }
    @objc private func reveal() {
        if !shelfLocation.isManaged { if let url = projectPreviewURL, !busy { NSWorkspace.shared.activateFileViewerSelecting([url]) }; return }
        let ids = previewID.map { [$0] } ?? selection.filter { !$0.isFolder }.map(\.id)
        perform { store in
            let urls = try store.referenceURLs(for: ids)
            DispatchQueue.main.async { NSWorkspace.shared.activateFileViewerSelecting(urls) }
        }
    }
    private func menuForSelection(_ path: IndexPath?) -> NSMenu? {
        let menu = NSMenu(); menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector) { let item = menu.addItem(withTitle: title, action: action, keyEquivalent: ""); item.target = self }
        if path != nil {
            if selection.count == 1 {
                let entry = selection[0]
                let item = menu.addItem(withTitle: entry.isFolder ? "Copy read-only view path" : "Copy path", action: #selector(copyPath(_:)), keyEquivalent: "")
                item.target = self; item.isEnabled = !busy
                item.representedObject = ArtifactCopyPathTarget(id: entry.id, generation: generation)
                item.toolTip = entry.isFolder ? "Copy a stable live folder reference (read only). For non-GUI imports, use tools/artifacts-import with this path and the workspace; never write into the view." : "Copy the managed file’s absolute path, not its original location."
            }
            if selection.allSatisfy({ !$0.isFolder }) {
                add("Add paths to prompt", #selector(referenceSelection)); add("Reveal in Finder", #selector(reveal))
            }
            if selection.count == 1 && selection[0].isTeXSource {
                let sourceMenu = makeSourceSetMenu(selection[0].id)
                for item in sourceMenu.items { sourceMenu.removeItem(item); menu.addItem(item) }
            }
            if selection.count == 1 { add("Rename…", #selector(renameSelection)) }
            let move = NSMenu()
            for destination in [nil] + entries.filter({ $0.isFolder }).map({ Optional($0) }) {
                let item = move.addItem(withTitle: destination?.name ?? "All artifacts", action: #selector(moveSelection(_:)), keyEquivalent: "")
                item.target = self; item.representedObject = destination?.id.uuidString ?? "root"
            }
            let moveItem = menu.addItem(withTitle: "Move to", action: nil, keyEquivalent: ""); moveItem.submenu = move
            menu.addItem(.separator()); add("Remove", #selector(removeSelection))
        } else {
            add("Import…", #selector(importFiles)); add("New folder…", #selector(createFolder))
            add("New Markdown…", #selector(createMarkdown)); add("New Text…", #selector(createTextDocument))
            add("Set up shared folder…", #selector(setupProjectFolder))
        }
        if lastRemoval != nil { add("Undo remove", #selector(undoRemoval)) }
        return menu
    }
    @objc private func moveSelection(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        let ids = Set(selection.map(\.id))
        perform { try $0.move(ids, to: UUID(uuidString: value)) }
    }
    func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath) -> NSPasteboardWriting? {
        guard !busy, indexPath.item < visibleEntries.count,
              let url = dragURLs[visibleEntries[indexPath.item].id] else { return nil }
        // No disk reads or large copies during drag initiation; worker-prepared file URLs only.
        return url as NSURL
    }
    func collectionView(_ collectionView: NSCollectionView, validateDrop draggingInfo: NSDraggingInfo,
                        proposedIndexPath: AutoreleasingUnsafeMutablePointer<NSIndexPath>, dropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>) -> NSDragOperation {
        !shelfLocation.isManaged || busy || draggingInfo.draggingSource as? NSCollectionView === collectionView ? [] : .copy
    }
    func collectionView(_ collectionView: NSCollectionView, acceptDrop draggingInfo: NSDraggingInfo,
                        indexPath: IndexPath, dropOperation: NSCollectionView.DropOperation) -> Bool { acceptFiles(draggingInfo) }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { !shelfLocation.isManaged || busy || store == nil ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { acceptFiles(sender) }
    private func acceptFiles(_ sender: NSDraggingInfo) -> Bool {
        guard shelfLocation.isManaged, !busy, store != nil, sender.draggingSource as? NSCollectionView !== collection,
              let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else { return false }
        importURLs(urls); return true
    }
}
