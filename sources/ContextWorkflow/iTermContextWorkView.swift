//
//  iTermContextWorkView.swift
//  iTerm2SharedARC
//
//  Context inner surface: Setup | Run | Session. Provenance header owns
//  identity. Companion writes .aurelian/workspace.toml; this view observes.
//

import AppKit

@objc protocol iTermContextWorkViewDelegate: AnyObject {
    func contextWorkViewDidRequestImport(_ view: iTermContextWorkView)
    func contextWorkViewDidRequestReset(_ view: iTermContextWorkView)
    func contextWorkView(_ view: iTermContextWorkView, didRequestRunScript kind: String)
    func contextWorkView(_ view: iTermContextWorkView, didRequestPromptCompanion kind: String)
    func contextWorkView(_ view: iTermContextWorkView, didRequestSaveScript kind: String, body: String)
    func contextWorkView(_ view: iTermContextWorkView, didSelectWorkID workID: String)
    func contextWorkView(_ view: iTermContextWorkView, didRequestInspectLocator locator: String)
    func contextWorkView(_ view: iTermContextWorkView, didRequestRevealLocator locator: String)
    func contextWorkView(_ view: iTermContextWorkView, didRequestCopyLocator locator: String)
    func contextWorkView(_ view: iTermContextWorkView, didSelectEvidenceIdentifier identifier: String)
}

@objc(iTermContextWorkView)
final class iTermContextWorkView: NSView {
    @objc weak var workDelegate: iTermContextWorkViewDelegate?
    private var snapshot: ContextSnapshot?
    private var pane: Pane = .setup
    private var editing = false
    private let tabs = NSSegmentedControl()
    private let scrollView = NSScrollView()
    private let stack = NSStackView()
    private let wellView = ContextScriptWellView()
    private let editorView = ContextScriptEditorView()

    private enum Pane: Int {
        case setup = 0
        case run = 1
        case session = 2

        var kind: String {
            switch self {
            case .setup: return "setup"
            case .run: return "run"
            case .session: return "session"
            }
        }
    }

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        tabs.segmentCount = 3
        tabs.segmentStyle = .rounded
        tabs.trackingMode = .selectOne
        tabs.setLabel("Setup", forSegment: 0)
        tabs.setLabel("Run", forSegment: 1)
        tabs.setLabel("Session", forSegment: 2)
        tabs.selectedSegment = 0
        tabs.target = self
        tabs.action = #selector(paneChanged(_:))
        tabs.setAccessibilityLabel("Context panes")
        addSubview(tabs)

        wellView.isHidden = true
        wellView.onPrompt = { [weak self] in self?.promptCompanion() }
        wellView.onEdit = { [weak self] in self?.beginEdit() }
        addSubview(wellView)
        editorView.isHidden = true
        editorView.onPrompt = { [weak self] in self?.promptCompanion() }
        editorView.onSave = { [weak self] body in self?.saveScript(body) }
        editorView.onRun = { [weak self] in
            guard let self else { return }
            let body = self.editorView.body
            self.workDelegate?.contextWorkView(self, didRequestSaveScript: self.pane.kind, body: body)
            self.workDelegate?.contextWorkView(self, didRequestRunScript: self.pane.kind)
        }
        addSubview(editorView)

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.distribution = .fill
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 0, bottom: 10, right: 0)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let document = FlippedContainer(frame: .zero)
        document.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor)
        ])
        scrollView.documentView = document
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScroller = ContextWorkMicroScroller(frame: .zero)
        addSubview(scrollView)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Context")
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is unused")
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        let tabH: CGFloat = 24
        tabs.sizeToFit()
        let tabW = min(max(tabs.fittingSize.width + 8, 216), width)
        tabs.frame = NSRect(x: 0, y: 0, width: tabW, height: tabH)
        let body = NSRect(x: 0, y: tabH + 10, width: width, height: max(0, bounds.height - tabH - 10))
        let well = body.insetBy(dx: 2, dy: 2)
        wellView.frame = well
        if editorView.isHidden {
            editorView.frame = well
        } else {
            let height = editorView.preferredHeight(filling: well.height)
            editorView.frame = NSRect(x: well.minX, y: well.minY, width: well.width, height: height)
        }
        scrollView.frame = body
        updatePreferredWidths(width)
        if let document = scrollView.documentView {
            stack.layoutSubtreeIfNeeded()
            let contentHeight = stack.fittingSize.height + stack.edgeInsets.bottom
            document.frame = NSRect(x: 0, y: 0, width: width, height: max(contentHeight, body.height))
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuild()
    }

    @objc func apply(_ objcSnapshot: iTermContextSnapshot) {
        snapshot = objcSnapshot.snapshot
        rebuild()
    }

    @objc func applyError(_ message: String) {
        var empty = snapshot ?? ContextSnapshot(
            workID: ContextWorkID(rawValue: "error"),
            title: "Context",
            originLabel: "",
            headline: message,
            freshnessLabel: nil,
            sessionActivity: nil,
            limitations: [],
            runs: [],
            evidence: [],
            importedWorks: [],
            environmentLines: [],
            errorText: message,
            followingFolder: true,
            pinnedWork: false,
            activityLines: [],
            canReset: false)
        empty.errorText = message
        snapshot = empty
        rebuild()
    }

    @objc private func paneChanged(_ sender: NSSegmentedControl) {
        pane = Pane(rawValue: sender.selectedSegment) ?? .setup
        editing = false
        rebuild()
    }

    private func rebuild() {
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        guard let snapshot else {
            wellView.isHidden = true
            editorView.isHidden = true
            scrollView.isHidden = true
            return
        }
        switch pane {
        case .setup:
            showScriptPane(kind: "setup",
                           addTitle: "Add setup script",
                           editorTitle: "Setup script",
                           purpose: "Commands that prepare this folder — deps, environment, one-time install.",
                           script: snapshot.setupScript)
        case .run:
            showScriptPane(kind: "run",
                           addTitle: "Add run script",
                           editorTitle: "Run script",
                           purpose: "The command you repeat here — tests, a server, a trial.",
                           script: snapshot.runScript)
        case .session:
            wellView.isHidden = true
            editorView.isHidden = true
            scrollView.isHidden = false
            rebuildSession(snapshot)
        }
        needsLayout = true
    }

    private func showScriptPane(kind: String,
                                addTitle: String,
                                editorTitle: String,
                                purpose: String,
                                script: String?) {
        let hasScript = script?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        if hasScript || editing {
            wellView.isHidden = true
            scrollView.isHidden = true
            editorView.isHidden = false
            editorView.configure(title: editorTitle,
                                 purpose: purpose,
                                 body: script ?? "",
                                 kind: kind,
                                 light: usesLight)
        } else {
            editorView.isHidden = true
            scrollView.isHidden = true
            wellView.isHidden = false
            wellView.configure(title: addTitle, purpose: purpose, light: usesLight)
        }
    }

    private func beginEdit() {
        editing = true
        rebuild()
    }

    private func promptCompanion() {
        workDelegate?.contextWorkView(self, didRequestPromptCompanion: pane.kind)
    }

    private func saveScript(_ body: String) {
        workDelegate?.contextWorkView(self, didRequestSaveScript: pane.kind, body: body)
        editing = false
    }

    private func rebuildSession(_ snapshot: ContextSnapshot) {
        let showingImported = snapshot.originLabel == "Imported record" || snapshot.pinnedWork
        if showingImported {
            addFullWidth(line(snapshot.originLabel, secondary: true, accessibility: "Observation origin"))
            addFullWidth(line(snapshot.title, font: .systemFont(ofSize: 13, weight: .semibold), accessibility: "Work title"))
        }
        if let freshness = snapshot.freshnessLabel {
            addFullWidth(line(freshness, secondary: true, accessibility: "Observation freshness"))
        }
        if let activity = snapshot.sessionActivity {
            addFullWidth(statusChip(activity))
        }
        if let error = snapshot.errorText, !error.isEmpty {
            addFullWidth(line(error, color: .systemOrange, accessibility: "Import error"))
        }
        if !snapshot.activityLines.isEmpty {
            addFullWidth(sectionLabel("Session now"))
            addFullWidth(activityCard(snapshot.activityLines, working: snapshot.sessionActivity == "working"))
        }
        if !snapshot.runs.isEmpty {
            addFullWidth(sectionLabel("Observed runs"))
            for run in snapshot.runs {
                addFullWidth(runCard(run))
            }
        }
        if !snapshot.environmentLines.isEmpty {
            addFullWidth(sectionLabel("Model, endpoint & limits"))
            addFullWidth(card(snapshot.environmentLines.map { line($0, secondary: true, accessibility: $0) }))
        }
        if !snapshot.importedWorks.isEmpty {
            addFullWidth(sectionLabel("Imported work"))
            var rows: [NSView] = []
            for work in snapshot.importedWorks {
                let mark = work.selected ? "● " : "○ "
                rows.append(button(mark + work.title, workID: work.workID.rawValue, action: #selector(selectWork(_:))))
            }
            addFullWidth(card(rows))
        }
        addFullWidth(actionRow(canReset: snapshot.canReset))
    }

    private func addFullWidth(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func activityCard(_ lines: [ContextSnapshotActivityLine], working: Bool) -> NSView {
        var rows: [NSView] = []
        for item in lines.suffix(12) {
            rows.append(activityRow(item))
        }
        let view = card(rows)
        if working {
            view.layer?.borderColor = ContextWorkChrome.brass.withAlphaComponent(0.55).cgColor
        }
        return view
    }

    private func activityRow(_ item: ContextSnapshotActivityLine) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        let glyph = NSImageView()
        let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .regular)
        glyph.image = NSImage(systemSymbolName: item.symbolName, accessibilityDescription: item.tool)?.withSymbolConfiguration(config)
        glyph.contentTintColor = ContextWorkChrome.glyphColor(light: usesLight)
        glyph.translatesAutoresizingMaskIntoConstraints = false
        glyph.widthAnchor.constraint(equalToConstant: 14).isActive = true
        glyph.heightAnchor.constraint(equalToConstant: 14).isActive = true
        let text = NSStackView()
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1
        text.addArrangedSubview(line(item.tool.lowercased(), font: .systemFont(ofSize: 11, weight: .medium), accessibility: item.tool))
        if !item.detail.isEmpty {
            text.addArrangedSubview(line(
                item.detail,
                font: .monospacedSystemFont(ofSize: 9.5, weight: .regular),
                secondary: true,
                accessibility: item.detail))
        }
        let state = line(item.stateLabel, font: .systemFont(ofSize: 10, weight: .medium), color: stateColor(item.stateLabel), accessibility: item.stateLabel)
        row.addArrangedSubview(glyph)
        row.addArrangedSubview(text)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(state)
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return row
    }

    private func runCard(_ run: ContextSnapshotRun) -> NSView {
        var rows: [NSView] = []
        var title = run.label
        title += "  \(run.executionLabel)"
        if let duration = run.durationLabel {
            title += "  \(duration)"
        }
        rows.append(line(title, font: .systemFont(ofSize: 12, weight: .medium), accessibility: "Run \(run.label)"))
        if let policy = run.policyLine {
            rows.append(line(policy, secondary: true, accessibility: "Policy and dispatch"))
        }
        if let metrics = run.metricsLine {
            rows.append(line(metrics, secondary: true, accessibility: "Run metrics"))
        }
        for step in run.steps.prefix(16) {
            rows.append(line("  \(step.label)  \(step.stateLabel)", secondary: true, accessibility: "Step \(step.label) \(step.stateLabel)"))
        }
        if let inspect = run.inspectLocator, let inspectTitle = run.inspectTitle {
            rows.append(button(inspectTitle, locator: inspect, action: #selector(inspect(_:))))
        }
        return card(rows)
    }

    private func actionRow(canReset: Bool) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.addArrangedSubview(button("Import trial reports…", action: #selector(importWork(_:))))
        row.addArrangedSubview(resetButton(enabled: canReset))
        return row
    }

    private func resetButton(enabled: Bool) -> NSButton {
        let button = NSButton(title: "", target: self, action: #selector(resetWork(_:)))
        button.bezelStyle = .recessed
        button.controlSize = .small
        button.imagePosition = .imageOnly
        button.refusesFirstResponder = true
        let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
        button.image = NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: "Reset to source")?.withSymbolConfiguration(config)
        button.isEnabled = enabled
        button.setAccessibilityLabel("Reset to source")
        button.toolTip = enabled ? "Return to the live source folder" : "Already showing the live source"
        return button
    }

    private func statusChip(_ activity: String) -> NSView {
        let color: NSColor
        switch activity.lowercased() {
        case "working": color = NSColor(calibratedRed: 1, green: 149/255, blue: 0, alpha: 1)
        case "waiting": color = NSColor(calibratedRed: 95/255, green: 135/255, blue: 1, alpha: 1)
        case "idle": color = NSColor(calibratedRed: 0, green: 215/255, blue: 95/255, alpha: 1)
        default: color = .secondaryLabelColor
        }
        return line("Session  \(activity)", font: .systemFont(ofSize: 11, weight: .medium), color: color, accessibility: "Session activity")
    }

    private func stateColor(_ state: String) -> NSColor {
        switch state {
        case "running": return NSColor(calibratedRed: 1, green: 149/255, blue: 0, alpha: 1)
        case "waiting": return NSColor(calibratedRed: 95/255, green: 135/255, blue: 1, alpha: 1)
        case "done", "succeeded": return usesLight
            ? NSColor(calibratedRed: 0.24, green: 0.52, blue: 0.30, alpha: 1)
            : NSColor(calibratedRed: 0.52, green: 0.78, blue: 0.55, alpha: 1)
        default: return .secondaryLabelColor
        }
    }

    private func card(_ views: [NSView]) -> NSView {
        let box = ContextWorkCardView()
        let inner = NSStackView()
        inner.orientation = .vertical
        inner.alignment = .leading
        inner.spacing = 4
        inner.translatesAutoresizingMaskIntoConstraints = false
        views.forEach { inner.addArrangedSubview($0) }
        box.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
            inner.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -10),
            inner.topAnchor.constraint(equalTo: box.topAnchor, constant: 8),
            inner.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -8)
        ])
        box.applyChrome(light: usesLight)
        return box
    }

    private func sectionLabel(_ text: String) -> NSTextField {
        line(text.uppercased(), font: .systemFont(ofSize: 9, weight: .semibold), secondary: true, accessibility: text)
    }

    private func line(_ text: String,
                      font: NSFont = .systemFont(ofSize: 11),
                      secondary: Bool = false,
                      color: NSColor? = nil,
                      accessibility: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = font
        field.textColor = color ?? (secondary ? .secondaryLabelColor : .labelColor)
        field.lineBreakMode = .byTruncatingTail
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityLabel(accessibility)
        field.setAccessibilityValue(text)
        field.maximumNumberOfLines = 4
        field.preferredMaxLayoutWidth = max(40, bounds.width - 8)
        return field
    }

    private func button(_ title: String, locator: String? = nil, workID: String? = nil, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .recessed
        button.controlSize = .small
        button.refusesFirstResponder = true
        button.identifier = NSUserInterfaceItemIdentifier(locator ?? workID ?? title)
        button.setAccessibilityLabel(title)
        return button
    }

    private func updatePreferredWidths(_ width: CGFloat) {
        let maxW = max(40, width - 8)
        func walk(_ view: NSView) {
            if let field = view as? NSTextField {
                field.preferredMaxLayoutWidth = maxW
            }
            view.subviews.forEach(walk)
        }
        walk(stack)
    }

    private var usesLight: Bool {
        !effectiveAppearance.it_isDark
    }

    @objc private func importWork(_ sender: Any) {
        workDelegate?.contextWorkViewDidRequestImport(self)
    }

    @objc private func resetWork(_ sender: Any) {
        workDelegate?.contextWorkViewDidRequestReset(self)
    }

    @objc private func runScript(_ sender: NSButton) {
        workDelegate?.contextWorkView(self, didRequestRunScript: sender.identifier?.rawValue ?? "")
    }

    @objc private func inspect(_ sender: NSButton) {
        workDelegate?.contextWorkView(self, didRequestInspectLocator: sender.identifier?.rawValue ?? "")
    }

    @objc private func selectWork(_ sender: NSButton) {
        workDelegate?.contextWorkView(self, didSelectWorkID: sender.identifier?.rawValue ?? "")
    }
}

private enum ContextWorkChrome {
    static let brass = NSColor(calibratedRed: 201/255, green: 163/255, blue: 90/255, alpha: 1)

    static func glyphColor(light: Bool) -> NSColor {
        light ? NSColor(calibratedWhite: 0.22, alpha: 0.68) : .secondaryLabelColor
    }
}

private final class ContextScriptWellView: NSView {
    var onPrompt: (() -> Void)?
    var onEdit: (() -> Void)?
    private let titleField = NSTextField(labelWithString: "")
    private let purposeField = NSTextField(wrappingLabelWithString: "")
    private let promptButton = NSButton(title: "Prompt companion", target: nil, action: nil)
    private let editButton = NSButton(title: "Edit", target: nil, action: nil)

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        titleField.font = .systemFont(ofSize: 15, weight: .semibold)
        titleField.alignment = .center
        purposeField.font = .systemFont(ofSize: 11)
        purposeField.textColor = .secondaryLabelColor
        purposeField.alignment = .center
        purposeField.maximumNumberOfLines = 3
        promptButton.bezelStyle = .rounded
        promptButton.controlSize = .regular
        promptButton.target = self
        promptButton.action = #selector(promptTapped)
        promptButton.setAccessibilityLabel("Prompt companion")
        if #available(macOS 11.0, *) {
            promptButton.bezelColor = ContextWorkChrome.brass
        }
        editButton.bezelStyle = .rounded
        editButton.controlSize = .regular
        editButton.target = self
        editButton.action = #selector(editTapped)
        editButton.setAccessibilityLabel("Edit script")
        addSubview(titleField)
        addSubview(promptButton)
        addSubview(editButton)
        addSubview(purposeField)
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is unused")
    }

    func configure(title: String, purpose: String, light: Bool) {
        titleField.stringValue = title
        purposeField.stringValue = purpose
        titleField.textColor = .labelColor
        purposeField.textColor = .secondaryLabelColor
        layer?.cornerRadius = 12
        layer?.backgroundColor = (light
            ? NSColor.white.withAlphaComponent(0.03)
            : NSColor.white.withAlphaComponent(0.025)).cgColor
        needsLayout = true
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        let inset: CGFloat = 24
        let innerW = max(40, bounds.width - inset * 2)
        titleField.preferredMaxLayoutWidth = innerW
        purposeField.preferredMaxLayoutWidth = min(innerW, 280)
        promptButton.sizeToFit()
        editButton.sizeToFit()
        let promptW = max(132, promptButton.frame.width + 16)
        let editW = max(72, editButton.frame.width + 16)
        let btnH: CGFloat = 28
        let gap: CGFloat = 8
        let titleH = ceil(titleField.intrinsicContentSize.height)
        let purposeH = ceil(purposeField.sizeThatFits(NSSize(width: min(innerW, 280), height: 64)).height)
        let blockH = titleH + 14 + btnH + 12 + purposeH
        var y = max(inset, (bounds.height - blockH) / 2)
        titleField.frame = NSRect(x: inset, y: y, width: innerW, height: titleH)
        y += titleH + 14
        let rowW = promptW + gap + editW
        let rowX = inset + max(0, (innerW - rowW) / 2)
        promptButton.frame = NSRect(x: rowX, y: y, width: promptW, height: btnH)
        editButton.frame = NSRect(x: rowX + promptW + gap, y: y, width: editW, height: btnH)
        y += btnH + 12
        let purposeW = min(innerW, 280)
        purposeField.frame = NSRect(x: inset + max(0, (innerW - purposeW) / 2), y: y, width: purposeW, height: purposeH)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
        path.lineWidth = 1
        let dash: [CGFloat] = [5, 4]
        path.setLineDash(dash, count: 2, phase: 0)
        let light = !effectiveAppearance.it_isDark
        (light ? NSColor.black.withAlphaComponent(0.16) : NSColor.white.withAlphaComponent(0.20)).setStroke()
        path.stroke()
    }

    @objc private func promptTapped() { onPrompt?() }
    @objc private func editTapped() { onEdit?() }
}

private final class ContextScriptEditorView: NSView, NSTextViewDelegate {
    var onPrompt: (() -> Void)?
    var onSave: ((String) -> Void)?
    var onRun: (() -> Void)?

    private let titleField = NSTextField(labelWithString: "")
    private let purposeField = NSTextField(labelWithString: "")
    private let collapseButton = NSButton(title: "", target: nil, action: nil)
    private let gutter = NSTextField(labelWithString: "1")
    private let scrollView = NSScrollView()
    private let textView = NSTextView()
    private let saveButton = NSButton(title: "Save", target: nil, action: nil)
    private let runButton = NSButton(title: "Run", target: nil, action: nil)
    private let promptButton = NSButton(title: "Prompt companion", target: nil, action: nil)
    private var kind = "setup"
    private var previewCollapsed = false
    private var collapsedByKind: [String: Bool] = [:]

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        titleField.font = .systemFont(ofSize: 13, weight: .semibold)
        purposeField.font = .systemFont(ofSize: 11)
        purposeField.textColor = .secondaryLabelColor
        collapseButton.bezelStyle = .inline
        collapseButton.isBordered = false
        collapseButton.imagePosition = .imageOnly
        collapseButton.refusesFirstResponder = true
        collapseButton.target = self
        collapseButton.action = #selector(collapseTapped)
        gutter.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        gutter.textColor = .tertiaryLabelColor
        gutter.alignment = .right
        textView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        textView.isRichText = false
        textView.usesFontPanel = false
        textView.delegate = self
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.setAccessibilityLabel("Script body")
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .lineBorder
        scrollView.documentView = textView
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScroller = ContextWorkMicroScroller(frame: .zero)
        saveButton.bezelStyle = .rounded
        saveButton.controlSize = .small
        saveButton.target = self
        saveButton.action = #selector(saveTapped)
        runButton.bezelStyle = .rounded
        runButton.controlSize = .small
        runButton.target = self
        runButton.action = #selector(runTapped)
        promptButton.bezelStyle = .recessed
        promptButton.controlSize = .small
        promptButton.target = self
        promptButton.action = #selector(promptTapped)
        [titleField, collapseButton, purposeField, gutter, scrollView, saveButton, runButton, promptButton].forEach { addSubview($0) }
        refreshCollapseButton()
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is unused")
    }

    var body: String { textView.string }

    func preferredHeight(filling available: CGFloat) -> CGFloat {
        previewCollapsed ? 74 : available
    }

    func configure(title: String, purpose: String, body: String, kind: String, light: Bool) {
        self.kind = kind
        titleField.stringValue = title
        purposeField.stringValue = purpose
        if textView.string != body {
            textView.string = body
        }
        runButton.title = kind == "setup" ? "Run setup" : "Run"
        runButton.isEnabled = !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        textView.backgroundColor = light
            ? NSColor.white.withAlphaComponent(0.06)
            : NSColor.black.withAlphaComponent(0.18)
        previewCollapsed = collapsedByKind[kind] ?? false
        applyPreviewVisibility()
        refreshCollapseButton()
        refreshGutter()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let w = bounds.width
        let collapseW: CGFloat = 22
        titleField.frame = NSRect(x: 0, y: 0, width: max(40, w - collapseW - 4), height: 18)
        collapseButton.frame = NSRect(x: w - collapseW, y: 0, width: collapseW, height: 18)
        purposeField.frame = NSRect(x: 0, y: 20, width: w, height: 16)
        let btnH: CGFloat = 24
        let editorTop: CGFloat = 42
        let editorH = previewCollapsed ? 0 : max(48, bounds.height - editorTop - btnH - 10)
        gutter.frame = NSRect(x: 0, y: editorTop, width: 28, height: editorH)
        scrollView.frame = NSRect(x: 32, y: editorTop, width: max(40, w - 32), height: editorH)
        if !previewCollapsed {
            textView.textContainer?.containerSize = NSSize(width: max(20, scrollView.contentSize.width), height: CGFloat.greatestFiniteMagnitude)
        }
        var x: CGFloat = 0
        let y = previewCollapsed ? editorTop : editorTop + editorH + 8
        saveButton.sizeToFit()
        runButton.sizeToFit()
        promptButton.sizeToFit()
        saveButton.frame = NSRect(x: x, y: y, width: max(56, saveButton.frame.width + 8), height: btnH)
        x += saveButton.frame.width + 6
        runButton.frame = NSRect(x: x, y: y, width: max(64, runButton.frame.width + 8), height: btnH)
        x += runButton.frame.width + 6
        promptButton.frame = NSRect(x: x, y: y, width: max(120, promptButton.frame.width + 8), height: btnH)
    }

    func textDidChange(_ notification: Notification) {
        refreshGutter()
        runButton.isEnabled = !textView.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func refreshGutter() {
        let count = max(1, textView.string.components(separatedBy: "\n").count)
        gutter.stringValue = (1...count).map(String.init).joined(separator: "\n")
    }

    @objc private func saveTapped() { onSave?(textView.string) }
    @objc private func runTapped() { onRun?() }
    @objc private func promptTapped() { onPrompt?() }

    @objc private func collapseTapped() {
        previewCollapsed.toggle()
        collapsedByKind[kind] = previewCollapsed
        applyPreviewVisibility()
        refreshCollapseButton()
        needsLayout = true
        superview?.needsLayout = true
    }

    private func applyPreviewVisibility() {
        gutter.isHidden = previewCollapsed
        scrollView.isHidden = previewCollapsed
    }

    private func refreshCollapseButton() {
        let name = previewCollapsed ? "plus.rectangle" : "minus.rectangle"
        let label = previewCollapsed ? "Show script" : "Hide script"
        let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
        collapseButton.image = NSImage(systemSymbolName: name, accessibilityDescription: label)?
            .withSymbolConfiguration(config)
        collapseButton.setAccessibilityLabel(label)
        collapseButton.toolTip = label
        collapseButton.contentTintColor = .secondaryLabelColor
    }
}

private final class ContextWorkCardView: NSView {
    override var isFlipped: Bool { true }

    func applyChrome(light: Bool) {
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.borderWidth = 0.5
        let fill = light
            ? NSColor.white.withAlphaComponent(0.42)
            : NSColor.black.withAlphaComponent(0.18)
        let hair = light
            ? NSColor.black.withAlphaComponent(0.09)
            : NSColor(calibratedRed: 231/255, green: 226/255, blue: 216/255, alpha: 0.10)
        layer?.backgroundColor = fill.cgColor
        layer?.borderColor = hair.cgColor
    }
}

private final class FlippedContainer: NSView {
    override var isFlipped: Bool { true }
}

private final class ContextWorkMicroScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }

    override class func scrollerWidth(for controlSize: NSControl.ControlSize,
                                      scrollerStyle: NSScroller.Style) -> CGFloat {
        6
    }

    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    override func drawKnob() {
        let knob = rect(for: .knob)
        if knob.isEmpty {
            return
        }
        var thin = knob.insetBy(dx: 1.5, dy: 3)
        if thin.width < 2 {
            thin.size.width = 2
            thin.origin.x = knob.minX + max(0, (knob.width - 2) / 2)
        }
        let light = !effectiveAppearance.it_isDark
        NSColor(calibratedWhite: light ? 0 : 1, alpha: 0.28).setFill()
        NSBezierPath(roundedRect: thin, xRadius: thin.width / 2, yRadius: thin.width / 2).fill()
    }
}
