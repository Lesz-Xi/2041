//
//  iTermContextWorkView.swift
//  iTerm2SharedARC
//
//  Context surface: Task Run review above Setup | Run | Session operations.
//  Provenance remains authoritative; this view projects and observes.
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
    private let reviewView = ContextTaskRunReviewView()
    private let dividerView = ContextTaskRunDividerView()
    private let operationsView = FlippedContainer()
    private let operationsTitleField = NSTextField(labelWithString: "OPERATIONS")
    private let operationsPaneField = NSTextField(labelWithString: "SETUP")
    private let operationsCollapseButton = ContextTaskRunButton(title: "", target: nil, action: nil)
    private let tabs = NSSegmentedControl()
    private let scrollView = NSScrollView()
    private let stack = NSStackView()
    private let wellView = ContextScriptWellView()
    private let editorView = ContextScriptEditorView()
    private var operationsFraction: CGFloat = 0.36
    private var lastExpandedOperationsFraction: CGFloat = 0.36
    private var operationsCollapsed = false
    private var effectiveOperationsCollapsed = false
    private var shortHeightOperationsExpanded = false
    private var currentOperationsHeight: CGFloat = 0
    private var dragStartOperationsHeight: CGFloat = 0
    private var dividerDragShouldCollapse = false
    private var showsScriptWell = false
    private var showsScriptEditor = false
    private var showsSessionScroll = false
    private var persistenceLocator: String?
    private weak var priorOperationsFirstResponder: NSResponder?

    private static let defaultOperationsFraction: CGFloat = 0.36
    private static let layoutPreferenceKey = "NoSyncContextTaskRunSplitByWorkspace"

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

        var title: String {
            switch self {
            case .setup: return "SETUP"
            case .run: return "RUN"
            case .session: return "SESSION"
            }
        }
    }

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        reviewView.onInspect = { [weak self] item in
            guard let self else { return }
            if let locator = item.locator, !locator.isEmpty {
                self.workDelegate?.contextWorkView(self, didRequestInspectLocator: locator)
            } else if let identifier = item.evidenceIdentifier, !identifier.isEmpty {
                self.workDelegate?.contextWorkView(self, didSelectEvidenceIdentifier: identifier)
            }
        }
        addSubview(reviewView)

        dividerView.onBeginDrag = { [weak self] in
            guard let self else { return }
            self.dragStartOperationsHeight = self.currentOperationsHeight
            self.dividerDragShouldCollapse = false
        }
        dividerView.onDrag = { [weak self] delta in
            guard let self else { return }
            let requested = self.dragStartOperationsHeight + delta
            self.dividerDragShouldCollapse = requested <= self.scaled(36 + 24)
            if !self.dividerDragShouldCollapse {
                self.setOperationsHeight(requested)
            }
        }
        dividerView.onFinishDrag = { [weak self] in self?.finishDividerDrag() }
        dividerView.onKeyboardStep = { [weak self] delta in self?.adjustOperationsHeight(by: delta) }
        dividerView.onToggleCollapse = { [weak self] in self?.toggleOperationsCollapse() }
        dividerView.onReset = { [weak self] in self?.resetOperationsSplit() }
        addSubview(dividerView)

        operationsView.setAccessibilityElement(true)
        operationsView.setAccessibilityRole(.group)
        operationsView.setAccessibilityLabel("Operations")
        addSubview(operationsView)

        operationsTitleField.font = .systemFont(ofSize: 9, weight: .semibold)
        operationsTitleField.textColor = .secondaryLabelColor
        operationsTitleField.setAccessibilityLabel("Operations heading")
        operationsView.addSubview(operationsTitleField)

        operationsPaneField.font = .systemFont(ofSize: 9, weight: .medium)
        operationsPaneField.textColor = .tertiaryLabelColor
        operationsPaneField.setAccessibilityLabel("Selected operations pane")
        operationsView.addSubview(operationsPaneField)

        operationsCollapseButton.bezelStyle = .inline
        operationsCollapseButton.isBordered = false
        operationsCollapseButton.imagePosition = .imageOnly
        operationsCollapseButton.target = self
        operationsCollapseButton.action = #selector(toggleOperationsCollapseFromButton(_:))
        operationsView.addSubview(operationsCollapseButton)
        updateOperationsCollapseButton()

        tabs.segmentCount = 3
        tabs.segmentStyle = .rounded
        tabs.trackingMode = .selectOne
        tabs.setLabel("Setup", forSegment: 0)
        tabs.setLabel("Run", forSegment: 1)
        tabs.setLabel("Session", forSegment: 2)
        tabs.selectedSegment = 0
        tabs.target = self
        tabs.action = #selector(paneChanged(_:))
        tabs.setAccessibilityLabel("Operations panes")
        operationsView.addSubview(tabs)

        wellView.isHidden = true
        wellView.onPrompt = { [weak self] in self?.promptCompanion() }
        wellView.onEdit = { [weak self] in self?.beginEdit() }
        operationsView.addSubview(wellView)
        editorView.isHidden = true
        editorView.onPrompt = { [weak self] in self?.promptCompanion() }
        editorView.onSave = { [weak self] body in self?.saveScript(body) }
        editorView.onRun = { [weak self] in
            guard let self else { return }
            let body = self.editorView.body
            self.workDelegate?.contextWorkView(self, didRequestSaveScript: self.pane.kind, body: body)
            self.workDelegate?.contextWorkView(self, didRequestRunScript: self.pane.kind)
        }
        operationsView.addSubview(editorView)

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
        operationsView.addSubview(scrollView)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Context")
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is unused")
    }

    override func layout() {
        super.layout()
        let dividerHeight = dividerThickness
        let available = max(0, bounds.height - dividerHeight)
        let operationsHeight = resolvedOperationsHeight(available: available)
        currentOperationsHeight = operationsHeight
        updateOperationsCollapseButton()
        let reviewHeight = max(0, available - operationsHeight)

        reviewView.frame = NSRect(x: 0, y: 0, width: bounds.width, height: reviewHeight)
        dividerView.frame = NSRect(x: 0, y: reviewHeight, width: bounds.width, height: dividerHeight)
        operationsView.frame = NSRect(
            x: 0,
            y: reviewHeight + dividerHeight,
            width: bounds.width,
            height: operationsHeight)
        layoutOperations(collapsed: effectiveOperationsCollapsed)
        dividerView.updateAccessibility(
            reviewFraction: available > 0 ? reviewHeight / available : 1,
            operationsFraction: available > 0 ? operationsHeight / available : 0)
    }

    private func resolvedOperationsHeight(available: CGFloat) -> CGFloat {
        let collapsedHeight = min(scaled(36), available)
        guard available > 0 else {
            effectiveOperationsCollapsed = true
            return 0
        }
        if operationsCollapsed {
            effectiveOperationsCollapsed = true
            return collapsedHeight
        }

        let reviewMinimum = scaled(200)
        let operationsMinimum = scaled(152)
        if available >= reviewMinimum + operationsMinimum {
            effectiveOperationsCollapsed = false
            let maximum = min(available * 0.52, available - reviewMinimum)
            return min(maximum, max(operationsMinimum, available * operationsFraction))
        }

        if shortHeightOperationsExpanded || operationsHasFocus {
            effectiveOperationsCollapsed = false
            let compactReview = min(scaled(84), max(0, available - min(scaled(36), available)))
            let maximum = max(0, available - compactReview)
            let minimum = min(operationsMinimum, maximum)
            return min(maximum, max(minimum, available * operationsFraction))
        }

        effectiveOperationsCollapsed = true
        return collapsedHeight
    }

    private func layoutOperations(collapsed: Bool) {
        let width = operationsView.bounds.width
        let headerHeight = min(scaled(36), operationsView.bounds.height)
        let controlSize = max(28, scaled(28))
        let labelY = max(0, floor((headerHeight - 13) / 2))
        operationsTitleField.frame = NSRect(x: 0, y: labelY, width: min(78, width), height: 13)
        operationsPaneField.frame = NSRect(x: min(82, width), y: labelY, width: max(0, width - 118), height: 13)
        operationsCollapseButton.frame = NSRect(
            x: max(0, width - controlSize),
            y: max(0, floor((headerHeight - controlSize) / 2)),
            width: controlSize,
            height: controlSize)

        tabs.isHidden = collapsed
        wellView.isHidden = collapsed || !showsScriptWell
        editorView.isHidden = collapsed || !showsScriptEditor
        scrollView.isHidden = collapsed || !showsSessionScroll
        guard !collapsed else { return }

        let tabHeight = scaled(24)
        let tabY = headerHeight + scaled(2)
        tabs.sizeToFit()
        let tabWidth = min(max(tabs.fittingSize.width + 8, scaled(216)), width)
        tabs.frame = NSRect(x: 0, y: tabY, width: tabWidth, height: tabHeight)
        let bodyY = tabY + tabHeight + scaled(8)
        let body = NSRect(x: 0, y: bodyY, width: width, height: max(0, operationsView.bounds.height - bodyY))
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

    private func scaled(_ value: CGFloat) -> CGFloat {
        iTermWorkspaceChromeSize(value)
    }

    private var dividerThickness: CGFloat {
        max(10, scaled(10))
    }

    private var operationsHasFocus: Bool {
        guard let focusedView = window?.firstResponder as? NSView else { return false }
        return focusedView === operationsView || focusedView.isDescendant(of: operationsView)
    }

    private func applyOperationVisibility() {
        wellView.isHidden = effectiveOperationsCollapsed || !showsScriptWell
        editorView.isHidden = effectiveOperationsCollapsed || !showsScriptEditor
        scrollView.isHidden = effectiveOperationsCollapsed || !showsSessionScroll
        tabs.isHidden = effectiveOperationsCollapsed
    }

    private func setOperationsHeight(_ height: CGFloat) {
        let available = max(0, bounds.height - dividerThickness)
        guard available > 0 else { return }
        let reviewMinimum = scaled(200)
        let operationsMinimum = scaled(152)
        let hasRoomForBothMinima = available >= reviewMinimum + operationsMinimum
        let compactReview = min(scaled(84), max(0, available - min(scaled(36), available)))
        let maximum = hasRoomForBothMinima
            ? min(available * 0.52, available - reviewMinimum)
            : max(0, available - compactReview)
        let minimum = min(operationsMinimum, maximum)
        let clamped = min(maximum, max(minimum, height))
        operationsCollapsed = false
        shortHeightOperationsExpanded = true
        operationsFraction = min(1, max(0, clamped / available))
        if operationsFraction > 0 {
            lastExpandedOperationsFraction = operationsFraction
        }
        updateOperationsCollapseButton()
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    private func adjustOperationsHeight(by delta: CGFloat) {
        if operationsCollapsed {
            operationsCollapsed = false
            operationsFraction = lastExpandedOperationsFraction
        }
        setOperationsHeight(currentOperationsHeight + delta)
        persistLayoutState()
    }

    private func finishDividerDrag() {
        let shouldCollapse = dividerDragShouldCollapse
        dividerDragShouldCollapse = false
        if shouldCollapse {
            collapseOperations()
        } else {
            persistLayoutState()
        }
    }

    private func toggleOperationsCollapse() {
        if operationsCollapsed {
            restoreOperations()
        } else if effectiveOperationsCollapsed {
            shortHeightOperationsExpanded = true
            needsLayout = true
            layoutSubtreeIfNeeded()
            window?.makeFirstResponder(tabs)
        } else {
            collapseOperations()
        }
    }

    @objc private func toggleOperationsCollapseFromButton(_ sender: Any) {
        toggleOperationsCollapse()
    }

    private func collapseOperations() {
        guard !operationsCollapsed else { return }
        if let responder = window?.firstResponder as? NSView,
           responder !== operationsCollapseButton,
           responder.isDescendant(of: operationsView) {
            priorOperationsFirstResponder = responder
        }
        if operationsFraction > 0 {
            lastExpandedOperationsFraction = operationsFraction
        }
        shortHeightOperationsExpanded = false
        operationsCollapsed = true
        updateOperationsCollapseButton()
        needsLayout = true
        layoutSubtreeIfNeeded()
        window?.makeFirstResponder(operationsCollapseButton)
        persistLayoutState()
    }

    private func restoreOperations() {
        guard operationsCollapsed else { return }
        operationsCollapsed = false
        shortHeightOperationsExpanded = true
        operationsFraction = min(1, max(0.01, lastExpandedOperationsFraction))
        updateOperationsCollapseButton()
        needsLayout = true
        layoutSubtreeIfNeeded()
        if let responder = priorOperationsFirstResponder,
           let responderView = responder as? NSView,
           responderView.window === window,
           !responderView.isHidden {
            window?.makeFirstResponder(responder)
        } else {
            window?.makeFirstResponder(tabs)
        }
        persistLayoutState()
    }

    private func resetOperationsSplit() {
        operationsCollapsed = false
        shortHeightOperationsExpanded = false
        operationsFraction = Self.defaultOperationsFraction
        lastExpandedOperationsFraction = Self.defaultOperationsFraction
        updateOperationsCollapseButton()
        needsLayout = true
        persistLayoutState()
    }

    private func updateOperationsCollapseButton() {
        let collapsed = operationsCollapsed || effectiveOperationsCollapsed
        let label = collapsed ? "Restore operations" : "Collapse operations"
        let symbol = collapsed ? "chevron.up" : "chevron.down"
        let configuration = NSImage.SymbolConfiguration(pointSize: 10, weight: .medium)
        operationsCollapseButton.image = NSImage(
            systemSymbolName: symbol,
            accessibilityDescription: label)?.withSymbolConfiguration(configuration)
        operationsCollapseButton.setAccessibilityLabel(label)
        operationsCollapseButton.toolTip = label
        operationsCollapseButton.contentTintColor = .secondaryLabelColor
    }

    private func loadLayoutState(for locator: String?) {
        persistenceLocator = locator
        operationsFraction = Self.defaultOperationsFraction
        lastExpandedOperationsFraction = Self.defaultOperationsFraction
        operationsCollapsed = false
        shortHeightOperationsExpanded = false
        guard let locator, !locator.isEmpty else {
            updateOperationsCollapseButton()
            return
        }
        guard let all = iTermUserDefaults.userDefaults().dictionary(forKey: Self.layoutPreferenceKey),
              let entry = all[locator] as? [String: Any] else {
            updateOperationsCollapseButton()
            return
        }
        if let savedFraction = entry["operationsFraction"] as? NSNumber {
            operationsFraction = min(1, max(0.01, CGFloat(savedFraction.doubleValue)))
            lastExpandedOperationsFraction = operationsFraction
        }
        if let savedCollapsed = entry["collapsed"] as? NSNumber {
            operationsCollapsed = savedCollapsed.boolValue
        }
        updateOperationsCollapseButton()
    }

    private func persistLayoutState() {
        guard let locator = persistenceLocator, !locator.isEmpty else { return }
        var all = iTermUserDefaults.userDefaults().dictionary(forKey: Self.layoutPreferenceKey) ?? [:]
        all[locator] = [
            "operationsFraction": Double(lastExpandedOperationsFraction),
            "collapsed": operationsCollapsed
        ]
        iTermUserDefaults.userDefaults().set(all, forKey: Self.layoutPreferenceKey)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        reviewView.refreshAppearance()
        rebuild()
    }

    /// Restyles, in place, the chrome that follows the Hairlines switch rather
    /// than the appearance: the drawer divider, the cards and the empty script
    /// slot. Nothing is rebuilt, so an unsaved script edit survives, and the
    /// theme notification (one per Transparency slider tick) stays cheap.
    @objc func refreshChrome() {
        let light = usesLight
        dividerView.needsDisplay = true
        wellView.applyChrome(light: light)
        var pending: [NSView] = [stack]
        while let view = pending.popLast() {
            if let card = view as? ContextWorkCardView {
                card.applyChrome(light: light)
            }
            pending.append(contentsOf: view.subviews)
        }
    }

    @objc func apply(_ objcSnapshot: iTermContextSnapshot) {
        let next = objcSnapshot.snapshot
        if persistenceLocator != next.workspaceLocator {
            loadLayoutState(for: next.workspaceLocator)
        }
        if let current = snapshot, current.workID != next.workID {
            reviewView.resetForNewWork()
        }
        snapshot = next
        reviewView.apply(next.taskRun)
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
        empty.taskRun.state = .couldNotUpdate
        empty.taskRun.stateDetail = message
        empty.taskRun.blocker = message
        empty.taskRun.blockerResolver = "source"
        empty.taskRun.nextAction = "Retry the projection update or continue with the last known evidence"
        empty.taskRun.nextOwner = "Chief"
        snapshot = empty
        reviewView.apply(empty.taskRun)
        rebuild()
    }

    @objc private func paneChanged(_ sender: NSSegmentedControl) {
        pane = Pane(rawValue: sender.selectedSegment) ?? .setup
        operationsPaneField.stringValue = pane.title
        editing = false
        rebuild()
    }

    private func rebuild() {
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        guard let snapshot else {
            showsScriptWell = false
            showsScriptEditor = false
            showsSessionScroll = false
            applyOperationVisibility()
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
            showsScriptWell = false
            showsScriptEditor = false
            showsSessionScroll = true
            applyOperationVisibility()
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
            showsScriptWell = false
            showsSessionScroll = false
            showsScriptEditor = true
            editorView.configure(title: editorTitle,
                                 purpose: purpose,
                                 body: script ?? "",
                                 kind: kind,
                                 light: usesLight)
        } else {
            showsScriptEditor = false
            showsSessionScroll = false
            showsScriptWell = true
            wellView.configure(title: addTitle, purpose: purpose, light: usesLight)
        }
        applyOperationVisibility()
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
        return card(rows, running: working)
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
        let reviewButton = ContextTaskRunButton(title: "Review evidence", target: self, action: #selector(reviewRun(_:)))
        reviewButton.bezelStyle = .recessed
        reviewButton.controlSize = .small
        reviewButton.identifier = NSUserInterfaceItemIdentifier(run.runID.rawValue)
        reviewButton.setAccessibilityLabel("Review evidence for \(run.label)")
        rows.append(reviewButton)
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

    private func card(_ views: [NSView], running: Bool = false) -> NSView {
        let box = ContextWorkCardView()
        box.running = running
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

    @objc private func reviewRun(_ sender: NSButton) {
        guard let identifier = sender.identifier?.rawValue else { return }
        reviewView.revealVerification(for: identifier)
    }

    @objc private func selectWork(_ sender: NSButton) {
        workDelegate?.contextWorkView(self, didSelectWorkID: sender.identifier?.rawValue ?? "")
    }
}

private final class ContextTaskRunReviewView: NSView {
    var onInspect: ((ContextTaskRunSectionItem) -> Void)?

    private let scrollView = NSScrollView()
    private let stack = NSStackView()
    private var projection = ContextTaskRunProjection.lightweight()
    private var expandedKind: ContextTaskRunSectionKind?
    private var selectedRunIdentifier: String?
    private weak var selectedRunRow: NSView?

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Task Run review")

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScroller = ContextWorkMicroScroller(frame: .zero)

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.distribution = .fill
        stack.spacing = 7
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 0, bottom: 12, right: 0)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let document = FlippedContainer(frame: .zero)
        document.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor)
        ])
        scrollView.documentView = document
        addSubview(scrollView)
        rebuild()
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is unused")
    }

    override func layout() {
        super.layout()
        scrollView.frame = bounds
        updatePreferredWidths(bounds.width)
        if let document = scrollView.documentView {
            stack.layoutSubtreeIfNeeded()
            let contentHeight = stack.fittingSize.height + stack.edgeInsets.bottom
            document.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(contentHeight, bounds.height))
        }
    }

    func apply(_ next: ContextTaskRunProjection) {
        let previousState = projection.state
        let changed = next != projection
        projection = next
        if let expandedKind,
           !next.sections.contains(where: { $0.kind == expandedKind }) {
            self.expandedKind = nil
        }
        if let selectedRunIdentifier,
           !next.sections.contains(where: { $0.kind == .verification &&
               $0.items.contains(where: { $0.runIdentifier == selectedRunIdentifier }) }) {
            self.selectedRunIdentifier = nil
        }
        if changed { rebuild() }
        if previousState != next.state, shouldAnnounce(next.state) {
            NSAccessibility.post(
                element: self,
                notification: .announcementRequested,
                userInfo: [
                    .announcement: next.state.label,
                    .priority: NSAccessibilityPriorityLevel.medium.rawValue
                ])
        }
    }

    func refreshAppearance() {
        rebuild()
    }

    func resetForNewWork() {
        expandedKind = nil
        selectedRunIdentifier = nil
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        rebuild()
    }

    func revealVerification(for runIdentifier: String) {
        guard projection.sections.contains(where: { $0.kind == .verification &&
            $0.items.contains(where: { $0.runIdentifier == runIdentifier }) }) else { return }
        selectedRunIdentifier = runIdentifier
        if expandedKind != .verification {
            expandedKind = .verification
            rebuild()
        }
        layoutSubtreeIfNeeded()
        if let row = selectedRunRow, let document = scrollView.documentView {
            document.scrollToVisible(row.convert(row.bounds, to: document))
        }
    }

    private func shouldAnnounce(_ state: ContextTaskRunVisibleState) -> Bool {
        switch state {
        case .needsApproval, .blocked, .failed, .complete, .dataUnavailable, .couldNotUpdate:
            return true
        case .noTaskRun, .working, .checkingEvidence, .cancelled:
            return false
        }
    }

    private func rebuild() {
        let focusedView = window?.firstResponder as? NSView
        let focusedIdentifier = focusedView?.isDescendant(of: self) == true
            ? focusedView?.identifier : nil
        let scrollOrigin = scrollView.contentView.bounds.origin
        selectedRunRow = nil
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        addFullWidth(line(
            "TASK RUN",
            font: .systemFont(ofSize: 9, weight: .semibold),
            color: .secondaryLabelColor,
            accessibilityLabel: "Task Run review"))

        if let objective = projection.objective, !objective.isEmpty {
            let objectiveField = line(
                objective,
                font: .systemFont(ofSize: 13, weight: .semibold),
                color: .labelColor,
                accessibilityLabel: "Objective")
            objectiveField.maximumNumberOfLines = 2
            objectiveField.toolTip = objective
            addFullWidth(objectiveField)
        }

        let stateField = line(
            projection.state.label,
            font: .systemFont(ofSize: 11, weight: .medium),
            color: stateColor,
            accessibilityLabel: "State")
        addFullWidth(stateField)
        if let detail = projection.stateDetail,
           !detail.isEmpty,
           detail != projection.state.label {
            addFullWidth(line(
                detail,
                font: .systemFont(ofSize: 10),
                color: .secondaryLabelColor,
                accessibilityLabel: "State detail"))
        }

        if let blocker = projection.blocker, !blocker.isEmpty {
            let resolver = projection.blockerResolver.map { " · Needed from \($0)" } ?? ""
            addFullWidth(factRow(label: "Blocker", value: blocker + resolver, emphasized: true))
        }
        if let approval = projection.approval, !approval.isEmpty {
            addFullWidth(factRow(label: "Approval", value: approval, emphasized: true))
        }
        addFullWidth(factRow(
            label: "Next",
            value: "\(projection.nextAction) · \(projection.nextOwner)",
            emphasized: false))

        for section in projection.sections {
            addFullWidth(disclosureButton(section))
            if expandedKind == section.kind {
                for item in section.items {
                    let row = itemRow(item)
                    if section.kind == .verification && item.runIdentifier == selectedRunIdentifier {
                        selectedRunRow = row
                    }
                    addFullWidth(row)
                }
            }
        }
        needsLayout = true
        if let focusedIdentifier, let replacement = descendant(with: focusedIdentifier, in: stack) {
            window?.makeFirstResponder(replacement)
        }
        if scrollOrigin.y > 0 {
            layoutSubtreeIfNeeded()
            scrollView.contentView.scroll(to: scrollOrigin)
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
    }

    private func descendant(with identifier: NSUserInterfaceItemIdentifier, in view: NSView) -> NSView? {
        if view.identifier == identifier { return view }
        for child in view.subviews {
            if let match = descendant(with: identifier, in: child) { return match }
        }
        return nil
    }

    private var stateColor: NSColor {
        switch projection.state {
        case .needsApproval:
            return ContextWorkChrome.brass
        case .blocked, .dataUnavailable, .couldNotUpdate:
            return .systemOrange
        case .failed:
            return .systemRed
        case .complete:
            return usesLight
                ? NSColor(calibratedRed: 0.24, green: 0.52, blue: 0.30, alpha: 1)
                : NSColor(calibratedRed: 0.52, green: 0.78, blue: 0.55, alpha: 1)
        case .cancelled, .noTaskRun, .working, .checkingEvidence:
            return .labelColor
        }
    }

    private func factRow(label: String, value: String, emphasized: Bool) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .firstBaseline
        row.spacing = 8
        let name = line(
            label,
            font: .systemFont(ofSize: 9, weight: .semibold),
            color: emphasized ? stateColor : .secondaryLabelColor,
            accessibilityLabel: label)
        name.setContentHuggingPriority(.required, for: .horizontal)
        name.widthAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        let content = line(
            value,
            font: .systemFont(ofSize: 10.5),
            color: .labelColor,
            accessibilityLabel: label)
        row.addArrangedSubview(name)
        row.addArrangedSubview(content)
        row.setAccessibilityElement(true)
        row.setAccessibilityRole(.group)
        row.setAccessibilityLabel(label)
        row.setAccessibilityValue(value)
        return row
    }

    private func disclosureButton(_ section: ContextTaskRunSection) -> NSButton {
        let expanded = expandedKind == section.kind
        let button = ContextTaskRunButton(title: section.kind.title, target: self, action: #selector(toggleDisclosure(_:)))
        button.identifier = NSUserInterfaceItemIdentifier(section.kind.rawValue)
        button.bezelStyle = .inline
        button.isBordered = false
        button.alignment = .left
        button.font = .systemFont(ofSize: 10.5, weight: .medium)
        button.contentTintColor = .secondaryLabelColor
        button.imagePosition = .imageLeading
        button.image = NSImage(
            systemSymbolName: expanded ? "chevron.down" : "chevron.right",
            accessibilityDescription: nil)?.withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 8, weight: .medium))
        button.setAccessibilityLabel("\(expanded ? "Hide" : "Show") \(section.kind.title)")
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 28).isActive = true
        return button
    }

    private func itemRow(_ item: ContextTaskRunSectionItem) -> NSView {
        let row = NSStackView()
        row.orientation = .vertical
        row.alignment = .leading
        row.spacing = 2
        row.edgeInsets = NSEdgeInsets(top: 3, left: 16, bottom: 4, right: 2)
        if let runIdentifier = item.runIdentifier {
            row.identifier = NSUserInterfaceItemIdentifier("verification:\(runIdentifier)")
        }
        if item.locator != nil || item.evidenceIdentifier != nil {
            let button = ContextTaskRunItemButton(title: item.title, target: self, action: #selector(inspectItem(_:)))
            button.item = item
            let key = item.runIdentifier ?? item.evidenceIdentifier ?? item.locator ?? item.title
            button.identifier = NSUserInterfaceItemIdentifier("evidence:\(key)")
            button.bezelStyle = .inline
            button.isBordered = false
            button.alignment = .left
            button.font = .systemFont(ofSize: 10.5, weight: .medium)
            button.contentTintColor = .labelColor
            button.setAccessibilityLabel("Inspect \(item.title)")
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 28).isActive = true
            row.addArrangedSubview(button)
        } else {
            row.addArrangedSubview(line(
                item.title,
                font: .systemFont(ofSize: 10.5, weight: .medium),
                color: .labelColor,
                accessibilityLabel: item.title))
        }
        if let detail = item.detail, !detail.isEmpty {
            let detailField = line(
                detail,
                font: .systemFont(ofSize: 9.5),
                color: .secondaryLabelColor,
                accessibilityLabel: "\(item.title) detail")
            detailField.toolTip = item.locator ?? detail
            row.addArrangedSubview(detailField)
        }
        return row
    }

    private func line(_ text: String,
                      font: NSFont,
                      color: NSColor,
                      accessibilityLabel: String) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = font
        field.textColor = color
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 0
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityLabel(accessibilityLabel)
        field.setAccessibilityValue(text)
        return field
    }

    private func addFullWidth(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func updatePreferredWidths(_ width: CGFloat) {
        let maxWidth = max(40, width - 4)
        func walk(_ view: NSView) {
            if let field = view as? NSTextField {
                field.preferredMaxLayoutWidth = maxWidth
            }
            view.subviews.forEach(walk)
        }
        walk(stack)
    }

    private var usesLight: Bool {
        !effectiveAppearance.it_isDark
    }

    @objc private func toggleDisclosure(_ sender: NSButton) {
        guard let rawValue = sender.identifier?.rawValue,
              let kind = ContextTaskRunSectionKind(rawValue: rawValue) else { return }
        expandedKind = expandedKind == kind ? nil : kind
        rebuild()
    }

    @objc private func inspectItem(_ sender: ContextTaskRunItemButton) {
        guard let item = sender.item else { return }
        onInspect?(item)
    }
}

private class ContextTaskRunButton: NSButton {
    override var acceptsFirstResponder: Bool { true }
}

private final class ContextTaskRunItemButton: ContextTaskRunButton {
    var item: ContextTaskRunSectionItem?
}

private final class ContextTaskRunDividerView: NSView {
    var onBeginDrag: (() -> Void)?
    var onDrag: ((CGFloat) -> Void)?
    var onFinishDrag: (() -> Void)?
    var onKeyboardStep: ((CGFloat) -> Void)?
    var onToggleCollapse: (() -> Void)?
    var onReset: (() -> Void)?

    private var dragOriginY: CGFloat?
    private var hovering = false

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        focusRingType = .exterior
        setAccessibilityElement(true)
        setAccessibilityRole(.splitter)
        setAccessibilityOrientation(.horizontal)
        setAccessibilityLabel("Review and operations divider")
        setAccessibilityMinValue(NSNumber(value: 0))
        setAccessibilityMaxValue(NSNumber(value: 100))
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is unused")
    }

    override var focusRingMaskBounds: NSRect {
        bounds.insetBy(dx: 1, dy: 1)
    }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: focusRingMaskBounds, xRadius: 3, yRadius: 3).fill()
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        needsDisplay = true
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        needsDisplay = true
        return accepted
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .resizeUpDown)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       // The sidecar is a child panel that is often not key.
                                       options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if event.clickCount == 2 {
            onReset?()
            return
        }
        dragOriginY = event.locationInWindow.y
        onBeginDrag?()
        NSCursor.resizeUpDown.set()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragOriginY else { return }
        onDrag?(event.locationInWindow.y - dragOriginY)
    }

    override func mouseUp(with event: NSEvent) {
        guard dragOriginY != nil else { return }
        dragOriginY = nil
        onFinishDrag?()
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 32 : 8
        switch event.keyCode {
        case 126: // Up enlarges review.
            onKeyboardStep?(-step)
        case 125: // Down enlarges operations.
            onKeyboardStep?(step)
        case 36, 76:
            onToggleCollapse?()
        default:
            super.keyDown(with: event)
        }
    }

    override func accessibilityPerformIncrement() -> Bool {
        onKeyboardStep?(-8)
        return true
    }

    override func accessibilityPerformDecrement() -> Bool {
        onKeyboardStep?(8)
        return true
    }

    func updateAccessibility(reviewFraction: CGFloat, operationsFraction: CGFloat) {
        let reviewPercent = Int(round(reviewFraction * 100))
        let operationsPercent = Int(round(operationsFraction * 100))
        setAccessibilityValue("Review \(reviewPercent)%, Operations \(operationsPercent)%")
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // Hairlines off: space sets the drawer apart, and the line shows only
        // while the divider is pointed at, dragged or focused, so it can
        // still be found.
        let handling = hovering || dragOriginY != nil || window?.firstResponder === self
        guard iTermWorkspaceChromeShowsHairlines() || handling else { return }
        let scale = max(1, window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1)
        let height = 1 / scale
        NSColor.separatorColor.setFill()
        NSBezierPath(rect: NSRect(
            x: 0,
            y: floor((bounds.height - height) / 2),
            width: bounds.width,
            height: height)).fill()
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
        applyChrome(light: light)
        needsLayout = true
    }

    /// Hairlines on: a dashed outline (drawn in draw(_:)). Off: a recessed
    /// tonal well instead.
    func applyChrome(light: Bool) {
        let fill: NSColor
        if iTermWorkspaceChromeShowsHairlines() {
            fill = light ? NSColor.white.withAlphaComponent(0.03) : NSColor.white.withAlphaComponent(0.025)
        } else {
            fill = light ? NSColor.black.withAlphaComponent(0.035) : NSColor.white.withAlphaComponent(0.04)
        }
        layer?.backgroundColor = fill.cgColor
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
        guard iTermWorkspaceChromeShowsHairlines() else { return }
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
    /// Running work keeps a brass edge whatever the Hairlines switch says: it
    /// is a state, not a rule.
    var running = false

    override var isFlipped: Bool { true }

    func applyChrome(light: Bool) {
        wantsLayer = true
        layer?.cornerRadius = 10
        // Hairlines off: the card is its fill alone.
        layer?.borderWidth = (running || iTermWorkspaceChromeShowsHairlines()) ? 0.5 : 0
        let fill = light
            ? NSColor.white.withAlphaComponent(0.42)
            : NSColor.black.withAlphaComponent(0.18)
        let hair = light
            ? NSColor.black.withAlphaComponent(0.09)
            : NSColor(calibratedRed: 231/255, green: 226/255, blue: 216/255, alpha: 0.10)
        layer?.backgroundColor = fill.cgColor
        layer?.borderColor = running ? ContextWorkChrome.brass.withAlphaComponent(0.55).cgColor : hair.cgColor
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
