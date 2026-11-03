import AppKit

/// A retained native draft. Persistence, destination validation and publication belong to its caller.
final class ArtifactTextDraftSheet: NSWindowController, NSTextFieldDelegate, NSTextViewDelegate {
    let kind: ArtifactTextKind
    let filename = NSTextField(string: "")
    let content = NSTextView()
    let finalName = NSTextField(labelWithString: "")
    let errorLabel = NSTextField(wrappingLabelWithString: "")
    let createButton = NSButton(title: "Create", target: nil, action: nil)
    let cancelButton = NSButton(title: "Cancel", target: nil, action: nil)
    private(set) var pending = false
    private var validDestination = true
    var onCreate: ((ArtifactTextDocument, @escaping (Result<Void, Error>) -> Void) -> Void)?
    var onClose: (() -> Void)?

    init(kind: ArtifactTextKind, destination: String) {
        self.kind = kind
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 440), styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = kind.title
        super.init(window: panel)
        guard let body = panel.contentView else { return }
        let destinationLabel = NSTextField(wrappingLabelWithString: "Destination: \(destination)")
        destinationLabel.setAccessibilityLabel("Destination: \(destination)")
        destinationLabel.font = .systemFont(ofSize: 12); destinationLabel.isSelectable = true
        filename.placeholderString = "Filename (.\(kind.fileExtension))"; filename.delegate = self
        filename.setAccessibilityLabel("Filename for new .\(kind.fileExtension) document")
        content.isRichText = false; content.importsGraphics = false; content.allowsUndo = true
        content.isAutomaticQuoteSubstitutionEnabled = false; content.isAutomaticDashSubstitutionEnabled = false
        content.isAutomaticTextReplacementEnabled = false
        content.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        content.delegate = self; content.setAccessibilityLabel("Initial content, optional; 512 KiB UTF-8 maximum")
        content.isVerticallyResizable = true; content.autoresizingMask = [.width]
        content.textContainer?.widthTracksTextView = true
        let scroll = NSScrollView(); scroll.documentView = content; scroll.hasVerticalScroller = true; scroll.borderType = .bezelBorder
        let hint = NSTextField(labelWithString: "Initial content · optional · 512 KiB UTF-8 maximum")
        hint.font = .systemFont(ofSize: 11); hint.textColor = .secondaryLabelColor
        finalName.font = .systemFont(ofSize: 11); finalName.textColor = .secondaryLabelColor
        errorLabel.textColor = .systemRed; errorLabel.font = .systemFont(ofSize: 12)
        errorLabel.setAccessibilityLabel("Creation status")
        createButton.target = self; createButton.action = #selector(submit); createButton.keyEquivalent = "\r"; createButton.bezelStyle = .rounded
        cancelButton.target = self; cancelButton.action = #selector(cancel); cancelButton.keyEquivalent = "\u{1b}"; cancelButton.bezelStyle = .rounded
        let buttons = NSStackView(views: [cancelButton, createButton]); buttons.orientation = .horizontal; buttons.spacing = 8
        let stack = NSStackView(views: [destinationLabel, filename, finalName, hint, scroll, errorLabel, buttons])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false; body.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: 20), stack.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: body.topAnchor, constant: 20), stack.bottomAnchor.constraint(equalTo: body.bottomAnchor, constant: -20),
            filename.widthAnchor.constraint(equalTo: stack.widthAnchor), scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            destinationLabel.widthAnchor.constraint(equalTo: stack.widthAnchor), errorLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 160)
        ])
        panel.initialFirstResponder = filename
        updateName()
    }
    required init?(coder: NSCoder) { nil }
    func present(for parent: NSWindow) {
        guard let window else { return }
        window.appearance = parent.contentView?.effectiveAppearance ?? parent.effectiveAppearance
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            window.backgroundColor = .windowBackgroundColor
            window.contentView?.wantsLayer = true
            window.contentView?.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        parent.beginSheet(window)
    }
    func invalidateDestination() {
        validDestination = false
        guard !pending else { return } // An accepted write is not cancelled or retargeted by navigation.
        createButton.isEnabled = false
        errorLabel.stringValue = "Workspace or destination changed. This draft has not been saved; copy it before cancelling."
    }
    private func updateName() {
        do { finalName.stringValue = "Will create: \(try ArtifactTextDocument.filename(filename.stringValue, kind: kind))" }
        catch { finalName.stringValue = "Choose a .\(kind.fileExtension) filename" }
    }
    func controlTextDidChange(_ obj: Notification) { updateName() }
    @objc func submit() {
        guard !pending, validDestination, let onCreate else { return }
        do {
            let document = try ArtifactTextDocument(name: filename.stringValue, kind: kind, content: content.string)
            pending = true; createButton.isEnabled = false; cancelButton.isEnabled = false
            filename.isEnabled = false; content.isEditable = false; errorLabel.stringValue = "Creating…"
            onCreate(document) { [weak self] result in
                guard let self else { return }
                self.pending = false
                switch result {
                case .success: self.finish()
                case .failure(let error):
                    self.filename.isEnabled = true; self.content.isEditable = true; self.cancelButton.isEnabled = true
                    self.createButton.isEnabled = self.validDestination
                    self.errorLabel.stringValue = error.localizedDescription // Fields are deliberately retained.
                }
            }
        } catch { errorLabel.stringValue = error.localizedDescription }
    }
    @objc func cancel() { guard !pending else { return }; finish() }
    private func finish() {
        if let window { window.sheetParent?.endSheet(window); window.orderOut(nil) }
        onClose?()
    }
}
