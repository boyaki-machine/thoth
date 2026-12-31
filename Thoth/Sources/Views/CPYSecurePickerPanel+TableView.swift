//
//  CPYSecurePickerPanel+TableView.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa

// MARK: - NSTableViewDataSource

extension CPYSecurePickerPanel: NSTableViewDataSource {
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
}

// MARK: - NSTableViewDelegate

extension CPYSecurePickerPanel: NSTableViewDelegate {

    func tableView(_ tableView: NSTableView,
                   viewFor tableColumn: NSTableColumn?,
                   row: Int) -> NSView? {
        switch rows[row] {
        case .parent(let item):
            let cell = rowCell(CellID.parent)
            cell.configure(title: item.title, accessory: .disclosure)
            return cell

        case .separator:
            return tableView.makeView(withIdentifier: CellID.sep, owner: nil)
                ?? PickerPanelSupport.makeSeparatorView(identifier: CellID.sep)

        case .noResults:
            let cell = (tableView.makeView(withIdentifier: CellID.info, owner: nil) as? NSTableCellView)
                       ?? PickerPanelSupport.makeTextCell(identifier: CellID.info, indent: PickerRowCell.Layout.sidePadding)
            cell.textField?.stringValue = L10n.secureMenuNoResults
            cell.textField?.textColor   = .secondaryLabelColor
            return cell

        case .manage:
            let cell = rowCell(CellID.manage)
            cell.configure(title: L10n.openSecureInfo,
                           icon: NSImage(systemSymbolName: CPYHistoryPickerPanel.PanelAction.secureInfo.symbolName,
                                         accessibilityDescription: nil),
                           accessory: .key(Self.secureInfoShortcutKey.uppercased()))
            return cell

        case .pageControl:
            let view: PageControlView
            if let existing = tableView.makeView(withIdentifier: CellID.page, owner: nil) as? PageControlView {
                view = existing
            } else {
                view = PageControlView()
                view.onPrev = { [weak self] in self?.goToPrevPage() }
                view.onNext = { [weak self] in self?.goToNextPage() }
            }
            let total = max(1, (allFilteredItems.count + Layout.pageSize - 1) / Layout.pageSize)
            view.configure(current: currentPage + 1, total: total)
            return view
        }
    }

    private func rowCell(_ identifier: NSUserInterfaceItemIdentifier) -> PickerRowCell {
        return (tableView.makeView(withIdentifier: identifier, owner: nil) as? PickerRowCell)
            ?? PickerRowCell(identifier: identifier)
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return PickerRowView()
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row] {
        case .separator:   return Layout.sepRowH
        case .pageControl: return Layout.pageControlH
        default:           return Layout.rowH
        }
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        rows[row].isSelectable
    }
}

// MARK: - NSSearchFieldDelegate

extension CPYSecurePickerPanel: NSSearchFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        guard (obj.object as? NSSearchField) === searchField else { return }
        currentPage = 0  // クエリ変更時は先頭ページに戻す
        rebuildRows()
    }
}
