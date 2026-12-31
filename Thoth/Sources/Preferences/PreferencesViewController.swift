//
//  PreferencesViewController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 環境設定の外枠。左に画面の一覧、右に選んだ画面を出す。
///
/// ウィンドウの大きさは、いちばん背の高い画面に合わせて固定する。
/// 画面ごとに大きさを変えると、切り替えるたびに左の一覧の位置が動いて押しにくい
final class PreferencesViewController: NSViewController {

    static let sidebarWidth: CGFloat = 180
    private static let cellID = NSUserInterfaceItemIdentifier("preferencePane")

    private let sidebar = NSVisualEffectView()
    let tableView = NSTableView()
    private let container = NSView()
    private let panes = PreferencePane.allCases.map { $0.makeViewController() }
    private(set) var selectedPane = PreferencePane.general

    private lazy var shortcutHintController = ShortcutHintController { [weak self] in self?.shortcutHints ?? [] }

    /// ⌘ を押している間に出す札。割り当ての記録中は、押したキーが記録されるので出さない
    var shortcutHints: [ShortcutHint] {
        guard view.window?.isRecordingShortcut != true else { return [] }
        return PreferencePane.allCases.compactMap { pane in
            tableView.view(atColumn: 0, row: pane.rawValue, makeIfNecessary: true)
                .map { ShortcutHint($0, "⌘\(pane.digit)", placement: .trailing) }
        }
    }

    // MARK: - View Lifecycle

    override func loadView() {
        panes.forEach { addChild($0) }
        let height = panes.map { $0.view.fittingSize.height }.max() ?? 0
        let width = Self.sidebarWidth + 1 + PreferencePaneViewController.Layout.width
        view = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        buildSidebar()

        let line = NSBox()
        line.boxType = .separator
        for subview in [sidebar, line, container] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
            subview.topAnchor.constraint(equalTo: view.topAnchor).isActive = true
            subview.bottomAnchor.constraint(equalTo: view.bottomAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: Self.sidebarWidth),
            line.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            line.widthAnchor.constraint(equalToConstant: 1),
            container.leadingAnchor.constraint(equalTo: line.trailingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            view.widthAnchor.constraint(equalToConstant: width),
            view.heightAnchor.constraint(equalToConstant: height)
        ])
        select(.general)
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(tableView)
        shortcutHintController.attach(to: view.window)
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        shortcutHintController.detach()
    }

    private func buildSidebar() {
        sidebar.material = .sidebar
        sidebar.blendingMode = .behindWindow
        tableView.addTableColumn(NSTableColumn(identifier: Self.cellID))
        tableView.headerView = nil
        tableView.style = .sourceList
        tableView.rowHeight = 30
        tableView.backgroundColor = .clear
        tableView.allowsEmptySelection = false
        tableView.dataSource = self
        tableView.delegate = self
        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        sidebar.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 8),
            scrollView.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor)
        ])
    }

    // MARK: - Selection

    func select(_ pane: PreferencePane) {
        if tableView.selectedRow != pane.rawValue {
            tableView.selectRowIndexes(IndexSet(integer: pane.rawValue), byExtendingSelection: false)
        }
        show(pane)
    }

    private func show(_ pane: PreferencePane) {
        let newView = panes[pane.rawValue].view
        guard newView.superview !== container else { return }
        // 入力途中の件数などを確定させてから切り替える
        view.window?.makeFirstResponder(tableView)
        container.subviews.forEach { $0.removeFromSuperview() }
        selectedPane = pane
        newView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(newView)
        NSLayoutConstraint.activate([
            newView.topAnchor.constraint(equalTo: container.topAnchor),
            newView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            newView.leadingAnchor.constraint(equalTo: container.leadingAnchor)
        ])
    }
}

// MARK: - NSTableView

extension PreferencesViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int { PreferencePane.allCases.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let pane = PreferencePane(rawValue: row) else { return nil }
        let cell = (tableView.makeView(withIdentifier: Self.cellID, owner: nil) as? IconLabelCell)
            ?? IconLabelCell(identifier: Self.cellID)
        cell.imageView?.image = NSImage(systemSymbolName: pane.symbolName, accessibilityDescription: nil)
        cell.textField?.stringValue = pane.title
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let pane = PreferencePane(rawValue: tableView.selectedRow) else { return }
        show(pane)
    }
}
