import Cocoa

final class CPYTOTPImportViewController: NSViewController {
    var onImport: ((String) -> Void)?
    private let inputField = NSTextField()
    private let statusLabel = DialogLayout.note()
    private let cancelButton = NSButton()
    private lazy var hintController = ShortcutHintController { [weak self] in
        self.map { [ShortcutHint($0.cancelButton, "Esc")] } ?? []
    }

    override func loadView() {
        view = NSView()
        setupUI()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        // 入力欄に出る URI には、コードを作る鍵がそのまま入っている
        view.window?.sharingType = .none
        hintController.attach(to: view.window)
        view.window?.makeFirstResponder(inputField)
        if inputField.stringValue.isEmpty, let value = QRDecodeService.otpAuthFromClipboard() {
            inputField.stringValue = value
            showStatus(L10n.totpImportedFromClipboard, isError: false)
        }
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        hintController.detach()
    }

    override func cancelOperation(_ sender: Any?) {
        dismiss(self)
    }

    @objc private func pasteFromClipboard() {
        if let value = QRDecodeService.otpAuthFromClipboard() {
            inputField.stringValue = value
            showStatus(L10n.totpImportedFromClipboard, isError: false)
        } else {
            showStatus(L10n.totpNotFoundInClipboard, isError: true)
        }
    }

    @objc private func captureQR() {
        QRDecodeService.captureAndDecode { [weak self] payload in
            guard let self = self else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.view.window?.makeKeyAndOrderFront(nil)
            if let payload = payload {
                self.inputField.stringValue = payload
                self.showStatus(L10n.totpReadQRSuccess, isError: false)
            } else {
                self.showStatus(L10n.totpReadQRFailed, isError: true)
            }
        }
    }

    @objc private func addAction() {
        let input = inputField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard TOTPService.isValid(input) else {
            showStatus(L10n.totpInvalidInput, isError: true)
            return
        }
        onImport?(input)
        dismiss(self)
    }

    @objc private func cancelAction() {
        dismiss(self)
    }

    private func showStatus(_ text: String, isError: Bool) {
        statusLabel.stringValue = text
        statusLabel.textColor = isError ? .systemRed : .secondaryLabelColor
        statusLabel.isHidden = text.isEmpty
        resizeWindowToFitContent()
    }
}

fileprivate extension CPYTOTPImportViewController {
    func setupUI() {
        let titleLabel = NSTextField(labelWithString: L10n.totpImportTitle)
        titleLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let descriptionLabel = DialogLayout.note(L10n.totpImportDescription)
        inputField.placeholderString = L10n.totpImportPlaceholder
        inputField.limitToRomanInput()
        inputField.lineBreakMode = .byTruncatingTail
        statusLabel.isHidden = true

        let pasteButton = NSButton(title: L10n.totpFromClipboard, target: self, action: #selector(pasteFromClipboard))
        let captureButton = NSButton(title: L10n.totpReadQROnScreen, target: self, action: #selector(captureQR))
        cancelButton.title = L10n.cancel
        cancelButton.keyEquivalent = "\u{1B}"
        cancelButton.toolTip = "Esc"
        cancelButton.target = self
        cancelButton.action = #selector(cancelAction)
        [pasteButton, captureButton, cancelButton].forEach { $0.bezelStyle = .rounded }
        let addButton = PrimaryActionButton()
        addButton.configure(title: L10n.add, key: "⏎")
        addButton.keyEquivalent = "\r"
        addButton.target = self
        addButton.action = #selector(addAction)

        DialogLayout.fill(view, with: [
            titleLabel, descriptionLabel, inputField,
            DialogLayout.row([pasteButton, captureButton, DialogLayout.spacer()]),
            statusLabel,
            DialogLayout.footer([DialogLayout.spacer(), cancelButton, addButton])
        ], width: 470)
    }
}
