//
//  CPYExcludeAppPreferenceViewController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/08/08.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa
import UniformTypeIdentifiers

/// 環境設定「除外アプリ」。ここに入れたアプリでコピーした内容は履歴に残さない
final class CPYExcludeAppPreferenceViewController: PreferencePaneViewController {

    private let tableView = NSTableView()
    private let removeButton = NSButton()

    private static let cellID = NSUserInterfaceItemIdentifier("excludedApp")
    private var service: ExcludeAppService { AppEnvironment.current.excludeAppService }

    override var initialFirstResponder: NSView? { tableView }

    // MARK: - Layout

    override func buildContent() {
        addNote(L10n.prefExcludeNote)

        let column = NSTableColumn(identifier: Self.cellID)
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 32
        tableView.style = .plain
        tableView.dataSource = self
        tableView.delegate = self
        tableView.allowsMultipleSelection = true
        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .lineBorder
        scrollView.heightAnchor.constraint(equalToConstant: 330).isActive = true
        addFullWidth(scrollView)

        let addButton = NSButton()
        for (button, symbol, label, action) in [(addButton, "plus", L10n.add, #selector(addApplications)),
                                                (removeButton, "minus", L10n.prefExcludeRemove, #selector(removeApplications))] {
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            button.toolTip = label
            button.isBordered = false
            button.target = self
            button.action = action
            button.widthAnchor.constraint(equalToConstant: 26).isActive = true
            button.heightAnchor.constraint(equalToConstant: 24).isActive = true
        }
        let buttons = NSStackView(views: [addButton, removeButton])
        buttons.spacing = 4
        stack.addArrangedSubview(buttons)
        updateButtons()
    }

    private func updateButtons() {
        removeButton.isEnabled = !tableView.selectedRowIndexes.isEmpty
    }

    // MARK: - Actions

    @objc private func addApplications() {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.applicationBundle]
        openPanel.allowsMultipleSelection = true
        openPanel.resolvesAliases = true
        openPanel.prompt = L10n.add
        let directories = NSSearchPathForDirectoriesInDomains(.applicationDirectory, .localDomainMask, true)
        openPanel.directoryURL = URL(fileURLWithPath: directories.first ?? NSHomeDirectory())

        guard openPanel.runModal() == .OK else { return }
        openPanel.urls.forEach {
            guard let bundle = Bundle(url: $0), let info = bundle.infoDictionary else { return }
            guard let appInfo = CPYAppInfo(info: info as [String: AnyObject]) else { return }
            service.add(with: appInfo)
        }
        tableView.reloadData()
        updateButtons()
    }

    @objc private func removeApplications() {
        // 後ろから消す（前から消すと、残りの行番号がずれる）
        tableView.selectedRowIndexes.reversed().forEach { service.delete(with: $0) }
        tableView.reloadData()
        updateButtons()
    }

    override func keyDown(with event: NSEvent) {
        // delete / fn+delete
        guard event.keyCode == 51 || event.keyCode == 117, removeButton.isEnabled else {
            super.keyDown(with: event)
            return
        }
        removeApplications()
    }
}

// MARK: - NSTableView

extension CPYExcludeAppPreferenceViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        return service.applications.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let application = service.applications[safe: row] else { return nil }
        let cell = (tableView.makeView(withIdentifier: Self.cellID, owner: nil) as? IconLabelCell)
            ?? IconLabelCell(identifier: Self.cellID)
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: application.identifier)
        cell.imageView?.image = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
        cell.textField?.stringValue = application.name
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateButtons()
    }
}

/// アイコンと名前だけの行
final class IconLabelCell: NSTableCellView {

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        let icon = NSImageView()
        let label = NSTextField(labelWithString: "")
        label.lineBreakMode = .byTruncatingTail
        imageView = icon
        textField = label
        for view in [icon, label] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
