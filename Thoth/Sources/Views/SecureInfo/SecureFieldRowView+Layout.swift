//
//  SecureFieldRowView+Layout.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Layout
//
// 行ビューの組み立て。左から `[ラベル] [値 ...] [👁][↗][⧉][⋯]` の順に並ぶ。
// 掴み手 ≡ は左端の余白の中に置き、マウスが乗ったときだけ見せる。
extension SecureFieldRowView {

    // MARK: - UI

    func setupUI() {
        translatesAutoresizingMaskIntoConstraints = false

        labelField.stringValue = field.label
        labelField.textColor = .secondaryLabelColor
        labelField.lineBreakMode = .byTruncatingTail
        labelField.isEditable = Self.isLabelEditable(isReadOnly: isReadOnly)
        labelField.isBordered = false
        labelField.drawsBackground = false
        labelField.delegate = self
        labelField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(labelField)
        setupHiddenMark()

        let valueContainer = makeValueContainer()
        let buttonStack = makeButtonStack()
        setupDragHandle()
        setupSeparator()

        // 履歴パネルは値エリアの真下へ差し込むので、基準として控えておく
        valueContainerForHistory = valueContainer
        // 行の高さの基準。折りたたみ時は値エリアの下端が行の下端になる。
        // 展開すると無効化され、履歴パネルの下端が基準に変わる（+History.swift）
        let topInset = field.kind.isMultiline ? Layout.verticalInset : 0
        let bottomInset = field.kind.isMultiline ? NoteResizeHandle.height + 2 : 0
        collapsedBottomConstraint = valueContainer.bottomAnchor.constraint(equalTo: bottomAnchor,
                                                                           constant: -bottomInset)

        NSLayoutConstraint.activate([
            labelField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.leadingInset),
            labelField.widthAnchor.constraint(equalToConstant: Layout.labelWidth - (isMarkedHidden ? Layout.hiddenMarkWidth : 0)),

            valueContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.leadingInset + Layout.labelWidth + Layout.spacing),
            valueContainer.topAnchor.constraint(equalTo: topAnchor, constant: topInset),
            collapsedBottomConstraint!,
            valueContainer.trailingAnchor.constraint(equalTo: buttonStack.leadingAnchor, constant: -Layout.spacing),

            buttonStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.trailingInset),
            buttonStack.heightAnchor.constraint(equalToConstant: Layout.buttonSize),
            // メモや履歴で行が高くなっても、ラベルとボタンは 1 行目にそろえたままにする
            labelField.centerYAnchor.constraint(equalTo: topAnchor, constant: Layout.rowHeight / 2),
            buttonStack.centerYAnchor.constraint(equalTo: topAnchor, constant: Layout.rowHeight / 2)
        ])
    }

    /// もともと出ない種別（メモ）には付けない
    private var isMarkedHidden: Bool { field.isHiddenInPicker && field.kind.isVisibleInPicker }

    private func setupHiddenMark() {
        hiddenMark.isHidden = !isMarkedHidden
        hiddenMark.image = NSImage(systemSymbolName: "rectangle.slash", accessibilityDescription: L10n.secureInfoHiddenInPicker)
        hiddenMark.symbolConfiguration = .init(pointSize: 10, weight: .regular)
        hiddenMark.contentTintColor = .tertiaryLabelColor
        hiddenMark.toolTip = L10n.secureInfoHiddenInPicker
        hiddenMark.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hiddenMark)
        NSLayoutConstraint.activate([
            hiddenMark.leadingAnchor.constraint(equalTo: labelField.trailingAnchor, constant: 2),
            hiddenMark.centerYAnchor.constraint(equalTo: labelField.centerYAnchor)
        ])
    }

    private func setupSeparator() {
        separatorLine.boxType = .separator
        separatorLine.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separatorLine)
        NSLayoutConstraint.activate([
            separatorLine.leadingAnchor.constraint(equalTo: leadingAnchor),
            separatorLine.trailingAnchor.constraint(equalTo: trailingAnchor),
            separatorLine.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    // MARK: - Drag handle

    /// 掴み手を組み立てる。読み取り専用では並べ替えられないので置かない
    private func setupDragHandle() {
        guard !isReadOnly else { return }
        dragHandle.image = NSImage(systemSymbolName: "line.3.horizontal",
                                   accessibilityDescription: L10n.secureInfoMoveField)
        dragHandle.contentTintColor = .tertiaryLabelColor
        dragHandle.toolTip = L10n.secureInfoMoveField
        dragHandle.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dragHandle)
        NSLayoutConstraint.activate([
            dragHandle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.handleLeading),
            dragHandle.centerYAnchor.constraint(equalTo: topAnchor, constant: Layout.rowHeight / 2),
            dragHandle.widthAnchor.constraint(equalToConstant: Layout.handleWidth),
            dragHandle.heightAnchor.constraint(equalToConstant: Layout.buttonSize)
        ])
        setHovered(false)
    }

    /// 値エリアを組み立てる。複数行の種別だけスクロール付きの NSTextView にする
    private func makeValueContainer() -> NSView {
        let isSecret = field.isPassword || field.isTOTP
        noteTextView.concealsCopy = isSecret
        valueField.concealsCopy = isSecret
        guard field.kind.isMultiline else { return makeSingleLineContainer() }

        noteTextView.isSelectable = true
        noteTextView.isRichText = false
        // 打鍵単位の取り消しは AppKit に任せる（既定は false で ⌘Z が効かない）。
        // 単一行のフィールドはウィンドウ共有のフィールドエディタが同じ役目を持つ。
        // 行ビューは使い捨てなので、行を作り直せば打鍵の履歴も一緒に消える
        noteTextView.allowsUndo = true
        noteTextView.delegate = self
        // メモは URL 等を自動リンク化せずそのまま見せる（誤操作で外部アプリが開くのを避ける）
        noteTextView.isAutomaticLinkDetectionEnabled = false
        noteTextView.enabledTextCheckingTypes = 0
        noteTextView.drawsBackground = false
        noteTextView.textColor = .labelColor
        noteTextView.font = .systemFont(ofSize: NSFont.systemFontSize)
        // 本文の左端を、他の行の値とそろえる
        noteTextView.textContainer?.lineFragmentPadding = 2

        // コードから生成した NSTextView は、Interface Builder の「Text View」と違い
        // スクロールビューへの載せ方が自動設定されない。この 5 行が無いと
        // 本文が折り返されず、行数に応じたスクロールもできない
        noteTextView.minSize = NSSize(width: 0, height: 0)
        noteTextView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                      height: CGFloat.greatestFiniteMagnitude)
        noteTextView.isVerticallyResizable = true
        noteTextView.isHorizontallyResizable = false
        noteTextView.autoresizingMask = .width
        noteTextView.textContainer?.widthTracksTextView = true
        noteTextView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)

        noteScrollView.documentView = noteTextView
        noteScrollView.hasVerticalScroller = true
        noteScrollView.borderType = .noBorder
        noteScrollView.drawsBackground = false
        noteScrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(noteScrollView)
        let handle = NoteResizeHandle(target: noteScrollView)
        addSubview(handle)
        NSLayoutConstraint.activate([
            handle.topAnchor.constraint(equalTo: noteScrollView.bottomAnchor),
            handle.leadingAnchor.constraint(equalTo: noteScrollView.leadingAnchor),
            handle.trailingAnchor.constraint(equalTo: noteScrollView.trailingAnchor)
        ])
        return noteScrollView
    }

    /// 単一行の値エリア。値の右に、残り時間や「伏せ字に戻ります」の補足を並べる
    private func makeSingleLineContainer() -> NSView {
        // 編集できない状態でも選択・コピーはできるようにする
        valueField.isSelectable = true
        valueField.isBordered = false
        valueField.drawsBackground = false
        valueField.placeholderString = L10n.secureInfoValuePlaceholder
        valueField.lineBreakMode = .byTruncatingTail
        valueField.delegate = self
        valueField.setContentHuggingPriority(.init(1), for: .horizontal)
        valueField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        for label in [revealNoteLabel, totpRemainingLabel] {
            label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            label.textColor = .secondaryLabelColor
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        }
        revealNoteLabel.stringValue = L10n.secureInfoRevealNoteFormat(Int(Self.revealTimeout))
        revealNoteLabel.isHidden = true

        let container = NSStackView(views: [valueField])
        container.orientation = .horizontal
        container.alignment = .centerY
        container.spacing = Layout.spacing
        container.translatesAutoresizingMaskIntoConstraints = false
        if field.isTOTP {
            // コードのすぐ右に棒を置く。値を伸ばすと棒が右端へ離れてしまう
            valueField.setContentHuggingPriority(.required, for: .horizontal)
            valueField.setContentCompressionResistancePriority(.required, for: .horizontal)
            totpProgressView.widthAnchor.constraint(equalToConstant: 64).isActive = true
            totpProgressView.heightAnchor.constraint(equalToConstant: 4).isActive = true
            let spacer = NSView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            [totpProgressView, totpRemainingLabel, spacer].forEach { container.addArrangedSubview($0) }
        } else {
            container.addArrangedSubview(revealNoteLabel)
        }
        addSubview(container)
        container.heightAnchor.constraint(equalToConstant: Layout.rowHeight).isActive = true
        return container
    }

    /// 種別に応じたボタン列を組み立てる
    private func makeButtonStack() -> NSStackView {
        configure(revealButton, symbol: "eye", toolTip: ShortcutHint.toolTip(L10n.secureInfoRevealValue, "⌘Y"),
                  action: #selector(revealTapped))
        configure(openButton, symbol: "arrow.up.right.square", toolTip: L10n.secureInfoOpenURL,
                  action: #selector(openTapped))
        configure(copyButton, symbol: "doc.on.doc", toolTip: L10n.secureInfoCopyValue, action: #selector(copyTapped))
        configure(moreButton, symbol: "ellipsis", toolTip: L10n.secureInfoMoreActions, action: #selector(moreTapped))

        // 種別ごとに使えないボタンは並べない（押せないボタンを見せない）
        var buttons: [NSView] = []
        if field.isPassword && field.kind.allowsPasswordToggle { buttons.append(revealButton) }
        if field.kind == .url { buttons.append(openButton) }
        buttons.append(copyButton)
        if makeActionMenu() != nil { buttons.append(moreButton) }

        let stack = NSStackView(views: buttons)
        stack.orientation = .horizontal
        stack.spacing = Layout.buttonSpacing
        // 余った幅は値エリアが受け持つ。ここが伸びるとボタンが値のほうへ寄ってしまう
        stack.setHuggingPriority(.required, for: .horizontal)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        return stack
    }

    private func configure(_ button: NSButton, symbol: String, toolTip: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)
        button.toolTip = toolTip
        button.target = self
        button.action = action
        button.bezelStyle = .smallSquare
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: Layout.buttonSize).isActive = true
        button.heightAnchor.constraint(equalToConstant: Layout.buttonSize).isActive = true
    }

    // MARK: - Actions

    @objc func revealTapped() {
        toggleReveal()
    }

    @objc func openTapped() {
        onOpenURL?(self)
    }

    @objc func copyTapped() {
        onCopy?(self)
    }
}
