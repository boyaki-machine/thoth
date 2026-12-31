//
//  CPYCryptoWindowController+Layout.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 暗号化画面の並べ方。区切りごとに作り、縦に積む
extension CPYCryptoViewController {

    private enum Layout {
        static let width: CGFloat = 540
        static let modeWidth: CGFloat = 122
    }

    func setupUI() {
        dropView.chooseButton.target = self
        dropView.chooseButton.action = #selector(chooseInput)
        dropView.chooseButton.toolTip = "⌘F"
        dropView.onDrop = { [weak self] in self?.updateInput(url: $0) }
        dropView.onRejectMultiple = { [weak self] in self?.showStatus(L10n.cryptoDropMultiple, isError: true) }
        outputNameField.placeholderString = L10n.cryptoOutputNamePlaceholder
        [outputNameField, passwordField].forEach { $0.delegate = self }
        configure(fingerprintButton, title: "Touch ID", symbol: "touchid", action: #selector(fingerprintAuthenticate))
        fingerprintButton.toolTip = ShortcutHint.toolTip(L10n.cryptoFingerprint, "⌘T")
        statusLabel.isSelectable = false

        formSections = [
            dropView,
            DialogLayout.labeledRow(L10n.cryptoOutputName, [outputNameField]),
            DialogLayout.labeledRow(L10n.cryptoKey, [passwordField, fingerprintButton]),
            statusLabel,
            makeFormFooter()
        ]
        resultSections = [makeResultCard(), makeCommandSection(), makeResultFooter()]
        DialogLayout.fill(view, with: [makeModeRow()] + formSections + resultSections, width: Layout.width)
    }

    private func configure(_ button: NSButton, title: String, symbol: String? = nil, action: Selector) {
        button.title = title
        button.bezelStyle = .rounded
        button.target = self
        button.action = action
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        guard let symbol = symbol else { return }
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageLeading
    }

    private func makeModeRow() -> NSView {
        modeControl.segmentCount = CryptoMode.allCases.count
        for mode in CryptoMode.allCases {
            modeControl.setLabel(mode.title, forSegment: mode.rawValue)
            modeControl.setWidth(Layout.modeWidth, forSegment: mode.rawValue)
        }
        modeControl.trackingMode = .selectOne
        modeControl.target = self
        modeControl.action = #selector(modeChanged)
        modeControl.translatesAutoresizingMaskIntoConstraints = false
        let row = NSView()
        row.addSubview(modeControl)
        for (index, anchor) in modeAnchors.enumerated() {
            anchor.translatesAutoresizingMaskIntoConstraints = false
            // 押す操作は切り替えの部品へ通す
            row.addSubview(anchor, positioned: .below, relativeTo: modeControl)
            let edge = index == 0 ? anchor.leadingAnchor.constraint(equalTo: modeControl.leadingAnchor)
                                  : anchor.trailingAnchor.constraint(equalTo: modeControl.trailingAnchor)
            NSLayoutConstraint.activate([
                edge,
                anchor.widthAnchor.constraint(equalTo: modeControl.widthAnchor, multiplier: 0.5),
                anchor.topAnchor.constraint(equalTo: modeControl.topAnchor),
                anchor.bottomAnchor.constraint(equalTo: modeControl.bottomAnchor)
            ])
        }
        NSLayoutConstraint.activate([
            modeControl.topAnchor.constraint(equalTo: row.topAnchor),
            modeControl.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            modeControl.centerXAnchor.constraint(equalTo: row.centerXAnchor)
        ])
        return row
    }

    private func makeFooter(_ views: [NSView]) -> NSView {
        let line = DialogLayout.separator()
        let row = DialogLayout.row(views)
        let stack = DialogLayout.column([line, row], spacing: 14)
        NSLayoutConstraint.activate([line, row].map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
        return stack
    }

    private func makeFormFooter() -> NSView {
        configure(manageButton, title: L10n.cryptoManageFingerprintPassword,
                  action: #selector(openFingerprintPasswordManager))
        runButton.target = self
        runButton.action = #selector(runAction)
        return makeFooter([manageButton, DialogLayout.spacer(), runButton])
    }

    // MARK: - Result

    private func makeResultCard() -> NSView {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)
        icon.symbolConfiguration = .init(pointSize: 18, weight: .medium)
        icon.contentTintColor = .controlAccentColor
        resultLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        resultNoteLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        resultNoteLabel.textColor = .secondaryLabelColor
        resultNoteLabel.lineBreakMode = .byTruncatingMiddle
        resultNoteLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        configure(revealButton, title: L10n.cryptoRevealInFinder, action: #selector(revealInFinder))
        let texts = DialogLayout.column([resultLabel, resultNoteLabel], spacing: 2)
        let card = FramedView()
        card.embed(DialogLayout.row([icon, texts, DialogLayout.spacer(), revealButton], spacing: 12))
        return card
    }

    private func makeCommandSection() -> NSView {
        let title = NSTextField(wrappingLabelWithString: L10n.cryptoRecoveryTitle)
        title.isSelectable = false
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        configure(copyCommandButton, title: L10n.cryptoCopyCommand, symbol: "doc.on.doc",
                  action: #selector(copyRecoveryCommand))
        recoveryCommandField.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        recoveryCommandField.textColor = .secondaryLabelColor
        recoveryCommandField.lineBreakMode = .byCharWrapping
        let card = FramedView(insets: NSEdgeInsets(top: 9, left: 11, bottom: 9, right: 11))
        card.embed(recoveryCommandField)
        let header = DialogLayout.row([title, DialogLayout.spacer(), copyCommandButton])
        let stack = DialogLayout.column([header, card], spacing: 7)
        NSLayoutConstraint.activate([header, card].map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
        return stack
    }

    private func makeResultFooter() -> NSView {
        configure(nextButton, title: L10n.cryptoChooseNext, action: #selector(chooseNextInput))
        nextButton.toolTip = "⌘F"
        return makeFooter([DialogLayout.spacer(), nextButton])
    }
}
