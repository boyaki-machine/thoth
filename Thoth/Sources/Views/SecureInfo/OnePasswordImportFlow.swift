//
//  OnePasswordImportFlow.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa
import UniformTypeIdentifiers

/// 1Password の書き出しファイルを取り込む段取り
/// （読み取り → 取り込み済みの扱い → 添付ファイルの保存 → アイテムの保存 → 結果）。
///
/// 添付ファイルを先に保存する。失敗したときに、本体の無いアイテムだけが残らないようにするため
final class OnePasswordImportFlow {

    /// 閉じられていないウィンドウ。閉じた後なら nil
    private let window: () -> NSWindow?
    /// アイテムを保存する。保存して読み直せたら true
    private let apply: ([SecureMenuItem]) -> Bool

    private let progress = ProgressSheet()

    init(window: @escaping () -> NSWindow?, apply: @escaping ([SecureMenuItem]) -> Bool) {
        self.window = window
        self.apply = apply
    }

    static var contentType: UTType {
        return UTType(filenameExtension: OnePasswordImporter.fileExtension) ?? .zip
    }

    /// 取り込む内容。段取りを進めるたびに埋めていく
    struct Plan {
        let archive: ZipArchiveReader
        let result: OnePasswordImporter.Result
        var items: [SecureMenuItem]
        /// 保存した添付ファイルの数と場所。保存しなかったら nil
        var savedAttachments: (count: Int, folder: URL)?

        /// 取り込むアイテムに付いているもの。取り込み済みとして飛ばすアイテムのファイルは保存しない
        var attachments: [OnePasswordImporter.Attachment] {
            let itemIDs = Set(items.map(\.itemID))
            return result.attachments.filter { attachment in attachment.itemID.map(itemIDs.contains) ?? true }
        }
    }

    // MARK: - Steps

    func present(_ data: Data) {
        guard let window = window() else { return }
        progress.show(L10n.onePasswordReading, on: window)
        SecureExportFlow.runInBackground({
            guard let archive = try? ZipArchiveReader(data: data) else { throw OnePasswordImporter.ImportError.invalidFile }
            let result = try OnePasswordImporter.parse(archive)
            return Plan(archive: archive, result: result, items: result.items)
        }, completion: { [weak self] outcome in
            self?.progress.hide()
            switch outcome {
            case .success(let plan): self?.confirmExistingItems(plan)
            case .failure(let error): self?.showError(error)
            }
        })
    }

    /// 取り込み済みのアイテムがあれば、更新するかを選んでもらう
    private func confirmExistingItems(_ plan: Plan) {
        guard let window = window() else { return }
        let service = AppEnvironment.current.secureMenuService
        let saved = service.loadAllItems()
        guard !service.isKeychainAccessDenied else {
            return showNotice(L10n.secureItemsKeychainAccessDenied, style: .warning)
        }
        let existing = Dictionary(saved.map { ($0.itemID, $0) }, uniquingKeysWith: { first, _ in first })
        let count = plan.items.filter { existing[$0.itemID] != nil }.count
        guard count > 0 else { return askAttachments(plan) }

        let alert = makeAlert(L10n.onePasswordExistingItemsFormat(count),
                              buttons: [L10n.onePasswordAddNewOnly, L10n.onePasswordUpdateExisting, L10n.cancel])
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response != .alertThirdButtonReturn else { return }
            var plan = plan
            plan.items = Self.items(plan.items, existing: existing, updatesExisting: response == .alertSecondButtonReturn)
            self?.askAttachments(plan)
        }
    }

    /// 取り込むアイテムを決める（純粋関数）
    static func items(_ items: [SecureMenuItem], existing: [String: SecureMenuItem],
                      updatesExisting: Bool) -> [SecureMenuItem] {
        return items.compactMap { item in
            guard let current = existing[item.itemID] else { return item }
            return updatesExisting ? OnePasswordImporter.merged(item, into: current) : nil
        }
    }

    private func askAttachments(_ plan: Plan) {
        guard let window = window() else { return }
        guard !plan.attachments.isEmpty else { return finish(plan) }
        let alert = makeAlert(L10n.onePasswordAttachmentsFoundFormat(plan.attachments.count),
                              buttons: [L10n.onePasswordChooseFolder, L10n.onePasswordNamesOnly, L10n.cancel])
        alert.beginSheetModal(for: window) { [weak self] response in
            switch response {
            case .alertFirstButtonReturn:  self?.askPassword(plan)
            case .alertSecondButtonReturn: self?.finish(plan)
            default: break
            }
        }
    }

    private func askPassword(_ plan: Plan) {
        guard let window = window() else { return }
        SecureTransferPasswordPrompt(purpose: .attachments).present(for: window) { [weak self] password in
            self?.chooseFolder(plan, password: password)
        }
    }

    private func chooseFolder(_ plan: Plan, password: String) {
        guard let window = window() else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let parent = panel.url else { return }
            self?.saveAttachments(plan, into: parent, password: password)
        }
    }

    private func saveAttachments(_ plan: Plan, into parent: URL, password: String) {
        guard let window = window() else { return }
        let attachments = plan.attachments
        progress.show(L10n.onePasswordSavingAttachments, on: window)
        SecureExportFlow.runInBackground({
            try OnePasswordAttachmentStore.save(attachments, from: plan.archive, into: parent,
                                                folderName: L10n.onePasswordAttachmentsFolder, password: password)
        }, completion: { [weak self] outcome in
            self?.progress.hide()
            switch outcome {
            case .success(let folder):
                var plan = plan
                plan.savedAttachments = (attachments.count, folder)
                self?.finish(plan)
            case .failure(let error):
                self?.showError(error)
            }
        })
    }

    private func finish(_ plan: Plan) {
        let saved = plan.items.isEmpty || apply(plan.items)
        showNotice(Self.summary(of: plan, saved: saved), style: saved ? .informational : .warning)
    }

    // MARK: - Messages

    /// 結果の文面（純粋関数）。取り込めなかったものがあれば、必ず数を伝える
    static func summary(of plan: Plan, saved: Bool) -> String {
        var lines = [saved ? L10n.importedSecureItemsFormat(plan.items.count) : L10n.secureInfoSaveFailed]
        if let attachments = plan.savedAttachments {
            lines.append(L10n.onePasswordSavedAttachmentsFormat(attachments.count, attachments.folder.lastPathComponent))
        } else if !plan.attachments.isEmpty {
            lines.append(L10n.onePasswordSkippedAttachmentsFormat(plan.attachments.count))
        }
        if plan.result.missingAttachmentCount > 0 {
            lines.append(L10n.onePasswordMissingAttachmentsFormat(plan.result.missingAttachmentCount))
        }
        if plan.result.unreadableItemCount > 0 {
            lines.append(L10n.onePasswordUnreadableItemsFormat(plan.result.unreadableItemCount))
        }
        if saved { lines.append(L10n.onePasswordDeleteExportFile) }
        return lines.joined(separator: "\n\n")
    }

    private func makeAlert(_ text: String, buttons: [String]) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = L10n.onePasswordImportTitle
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
        // 言語によらず、Esc で取りやめられるようにする
        alert.buttons.last?.keyEquivalent = "\u{1b}"
        return alert
    }

    private func showNotice(_ text: String, style: NSAlert.Style) {
        // ウィンドウが閉じられていたら、認証なしで内容を出さない
        guard let window = window() else { return }
        NSAlert.showNotice(message: L10n.onePasswordImportTitle, informative: text, style: style, for: window)
    }

    private func showError(_ error: Error) {
        let error = error is ZipArchiveReader.ZipError ? OnePasswordImporter.ImportError.invalidFile : error
        showNotice(error.localizedDescription, style: .warning)
    }
}

// MARK: - ProgressSheet

/// 時間のかかる処理の間に出すシート。終わるまでウィンドウを操作させず、打ちかけの内容との食い違いを防ぐ
private final class ProgressSheet {

    private var panel: NSPanel?

    func show(_ message: String, on window: NSWindow) {
        let indicator = NSProgressIndicator()
        indicator.style = .spinning
        indicator.controlSize = .small
        indicator.startAnimation(nil)
        let stack = NSStackView(views: [indicator, NSTextField(labelWithString: message)])
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)

        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: stack.fittingSize), styleMask: [.titled],
                            backing: .buffered, defer: false)
        panel.contentView = stack
        self.panel = panel
        window.beginSheet(panel)
    }

    func hide() {
        guard let panel = panel else { return }
        panel.sheetParent?.endSheet(panel)
        panel.orderOut(nil)
        self.panel = nil
    }
}
