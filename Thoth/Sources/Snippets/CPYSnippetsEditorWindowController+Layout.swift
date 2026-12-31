//
//  CPYSnippetsEditorWindowController+Layout.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//
//  スニペット編集の部品の組み立てと配置。左に一覧、右に選んだ項目
//

import Cocoa

extension CPYSnippetsEditorWindowController {

    private enum Layout {
        static let sidebarWidth: CGFloat = 230
        static let padding: CGFloat = 20
    }

    func buildContent() {
        let split = NSSplitViewController()
        let sidebar = NSViewController()
        sidebar.view = makeSidebar()
        let detail = NSViewController()
        detail.view = makeDetail()
        let sidebarItem = NSSplitViewItem(viewController: sidebar)
        sidebarItem.minimumThickness = 170
        sidebarItem.maximumThickness = 360
        // ウィンドウを広げたときは、右側（本文）だけを広げる
        sidebarItem.holdingPriority = .defaultLow + 1
        let detailItem = NSSplitViewItem(viewController: detail)
        detailItem.minimumThickness = 380
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(detailItem)
        let size = window?.contentRect(forFrameRect: window?.frame ?? .zero).size ?? .zero
        window?.contentViewController = split
        window?.setContentSize(size)
        split.splitView.setPosition(Layout.sidebarWidth, ofDividerAt: 0)
    }

    // MARK: - Sidebar

    private func makeSidebar() -> NSView {
        let sidebar = NSVisualEffectView()
        sidebar.material = .sidebar
        sidebar.blendingMode = .behindWindow

        let column = NSTableColumn(identifier: SnippetOutlineCell.cellID)
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.style = .sourceList
        outlineView.rowHeight = 28
        outlineView.indentationPerLevel = 12
        outlineView.backgroundColor = .clear
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.target = self
        outlineView.doubleAction = #selector(editSelectedTitle)
        outlineView.registerForDraggedTypes([NSPasteboard.PasteboardType(rawValue: Constants.Common.draggedDataType)])
        let scrollView = NSScrollView()
        scrollView.documentView = outlineView
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        setUp(addButton, symbol: "plus", label: L10n.add, action: #selector(showAddMenu))
        setUp(deleteButton, symbol: "minus", label: ShortcutHint.toolTip(L10n.deleteItem, "⌘⌫"), action: #selector(deleteSelectedItem))
        setUp(moreButton, symbol: "ellipsis", label: L10n.snippetMore, action: #selector(showMoreMenu))
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let bar = NSStackView(views: [addButton, deleteButton, spacer, moreButton])
        bar.spacing = 4

        for view in [scrollView, bar] {
            view.translatesAutoresizingMaskIntoConstraints = false
            sidebar.addSubview(view)
        }
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            bar.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 6),
            bar.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 10),
            bar.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -10),
            bar.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -10)
        ])
        return sidebar
    }

    private func setUp(_ button: NSButton, symbol: String, label: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.toolTip = label
        button.isBordered = false
        button.target = self
        button.action = action
        button.widthAnchor.constraint(equalToConstant: 28).isActive = true
        button.heightAnchor.constraint(equalToConstant: 24).isActive = true
    }

    // MARK: - Detail

    private func makeDetail() -> NSView {
        titleField.font = .systemFont(ofSize: 14, weight: .semibold)
        titleField.controlSize = .large
        titleField.placeholderString = L10n.snippetNamePlaceholder
        titleField.lineBreakMode = .byTruncatingTail
        titleField.delegate = self
        titleField.setContentHuggingPriority(.init(1), for: .horizontal)
        titleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        enableLabel.textColor = .secondaryLabelColor
        enableSwitch.controlSize = .small
        enableSwitch.target = self
        enableSwitch.action = #selector(enableSwitchChanged)
        enableSwitch.setAccessibilityLabel(L10n.snippetShowInMenu)
        let header = NSStackView(views: [titleField, enableLabel, enableSwitch])
        header.spacing = 10

        setUpTextView()
        folderShortcutRecordView.delegate = self
        let shortcutCard = PreferenceCardView(rows: [
            PreferenceRowView(title: L10n.snippetFolderShortcut, note: L10n.snippetFolderShortcutNote, controls: [folderShortcutRecordView])
        ])
        folderCard.addArrangedSubview(shortcutCard)

        let autosaveLabel = NSTextField(labelWithString: L10n.secureInfoAutosaved)
        for label in [hintLabel, autosaveLabel] {
            label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            label.textColor = .secondaryLabelColor
        }
        hintLabel.isSelectable = false
        autosaveLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        for view in [header, textScrollView, folderCard, hintLabel, autosaveLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            detailView.addSubview(view)
        }
        let padding = Layout.padding
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: detailView.topAnchor, constant: padding),
            header.leadingAnchor.constraint(equalTo: detailView.leadingAnchor, constant: padding),
            header.trailingAnchor.constraint(equalTo: detailView.trailingAnchor, constant: -padding),
            textScrollView.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
            textScrollView.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            textScrollView.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            textScrollView.bottomAnchor.constraint(equalTo: autosaveLabel.topAnchor, constant: -10),
            folderCard.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 14),
            folderCard.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            folderCard.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            shortcutCard.widthAnchor.constraint(equalTo: folderCard.widthAnchor),
            autosaveLabel.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            autosaveLabel.bottomAnchor.constraint(equalTo: detailView.bottomAnchor, constant: -14),
            hintLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            hintLabel.trailingAnchor.constraint(lessThanOrEqualTo: autosaveLabel.leadingAnchor, constant: -16),
            hintLabel.firstBaselineAnchor.constraint(equalTo: autosaveLabel.firstBaselineAnchor)
        ])
        hintLabel.maximumNumberOfLines = 1
        hintLabel.lineBreakMode = .byTruncatingTail
        hintLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return detailView
    }

    private func setUpTextView() {
        textView.font = .systemFont(ofSize: 14)
        textView.textColor = .textColor
        textView.isRichText = false
        textView.allowsUndo = true
        // 書いたとおりに貼り付けるため、文字を置き換える機能はすべて切る
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.enabledTextCheckingTypes = 0
        textView.textContainerInset = NSSize(width: 5, height: 9)
        textView.placeHolderText = L10n.pleaseFillInTheContentsOfTheSnippet
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = .width
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = self
        textView.setAccessibilityLabel(L10n.snippet)
        textScrollView.documentView = textView
        textScrollView.hasVerticalScroller = true
        textScrollView.autohidesScrollers = true
        textScrollView.borderType = .lineBorder
    }

    // MARK: - Menus

    func makeAddMenu() -> NSMenu {
        let menu = NSMenu()
        let snippetItem = NSMenuItem(title: L10n.snippetAdd, action: #selector(addSnippet), keyEquivalent: "n")
        let folderItem = NSMenuItem(title: L10n.snippetAddFolder, action: #selector(addFolder), keyEquivalent: "n")
        folderItem.keyEquivalentModifierMask = [.command, .shift]
        // フォルダが 1 つも無いと、スニペットの入れ先が無い
        menu.autoenablesItems = false
        snippetItem.isEnabled = selectedFolder != nil
        for item in [snippetItem, folderItem] {
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    func makeMoreMenu() -> NSMenu {
        let menu = NSMenu()
        for (title, action) in [(L10n.snippetImport, #selector(importSnippets)), (L10n.snippetExport, #selector(exportSnippets))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    @objc private func showAddMenu() {
        makeAddMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: addButton.bounds.maxY + 4), in: addButton)
    }

    @objc private func showMoreMenu() {
        makeMoreMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: moreButton.bounds.maxY + 4), in: moreButton)
    }

    /// 一覧の項目をダブルクリック → 名前の入力へ移る
    @objc private func editSelectedTitle() {
        guard displayedItem != nil else { return }
        window?.makeFirstResponder(titleField)
    }
}

// MARK: - Cell

/// 一覧の 1 行。メニューに出さない項目は薄くして「オフ」と添える
final class SnippetOutlineCell: NSTableCellView {

    static let cellID = NSUserInterfaceItemIdentifier("snippetOutline")

    let statusLabel = NSTextField(labelWithString: L10n.snippetOff)

    init() {
        super.init(frame: .zero)
        identifier = Self.cellID
        let icon = NSImageView()
        let label = NSTextField(labelWithString: "")
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        statusLabel.textColor = .secondaryLabelColor
        imageView = icon
        textField = label
        let stack = NSStackView(views: [icon, label, statusLabel])
        stack.spacing = 6
        stack.setCustomSpacing(8, after: label)
        stack.translatesAutoresizingMaskIntoConstraints = false
        label.setContentHuggingPriority(.init(1), for: .horizontal)
        addSubview(stack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(title: String, isFolder: Bool, isEnabled: Bool) {
        textField?.stringValue = title
        imageView?.image = NSImage(systemSymbolName: isFolder ? "folder" : "text.alignleft", accessibilityDescription: nil)
        statusLabel.isHidden = isEnabled
        alphaValue = isEnabled ? 1 : 0.55
    }
}
