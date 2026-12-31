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
        /// 保存した添付ファイルの数
        var savedAttachmentCount = 0

        /// これから保存する添付ファイル。取り込み済みとして飛ばすアイテムのものと、
        /// 既に添付欄に入っていて本体もあるものは、保存し直さない
        func attachments(notIn store: SecureAttachmentStore) -> [OnePasswordImporter.Attachment] {
            let fields = Dictionary(items.map { ($0.itemID, $0.fields) }, uniquingKeysWith: { first, _ in first })
            return result.attachments.filter { attachment in
                guard let fields = fields[attachment.itemID] else { return false }
                let current = fields.first { $0.fieldID == attachment.fieldID }?.attachment
                return current.map { !store.contains($0.fileID) } ?? true
            }
        }
    }

    // MARK: - Steps

    func present(_ data: Data) {
        guard let window = window() else { return }
        let progress = ProgressSheet()
        progress.show(L10n.onePasswordReading, on: window)
        SecureExportFlow.runInBackground({
            guard let archive = try? ZipArchiveReader(data: data) else { throw OnePasswordImporter.ImportError.invalidFile }
            let result = try OnePasswordImporter.parse(archive)
            return Plan(archive: archive, result: result, items: result.items)
        }, completion: { [weak self] outcome in
            // 画面ロックなどで先に閉じられていたら、取り込みを始めない
            guard progress.hide() else { return }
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
        guard count > 0 else { return saveAttachments(plan) }

        let alert = makeAlert(L10n.onePasswordExistingItemsFormat(count),
                              buttons: [L10n.onePasswordAddNewOnly, L10n.onePasswordUpdateExisting, L10n.cancel])
        alert.beginSheetModal(for: window) { [weak self] response in
            // ボタン以外で閉じたとき（画面ロックなど）に、取り込みを始めない
            guard [.alertFirstButtonReturn, .alertSecondButtonReturn].contains(response) else { return }
            var plan = plan
            plan.items = Self.items(plan.items, existing: existing, updatesExisting: response == .alertSecondButtonReturn)
            self?.saveAttachments(plan)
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

    /// 添付ファイルを暗号化して保存し、アイテムの添付欄に入れる
    private func saveAttachments(_ plan: Plan) {
        guard let window = window() else { return }
        let store = SecureAttachmentStore.current
        let attachments = plan.attachments(notIn: store)
        guard !attachments.isEmpty else { return finish(plan, on: store) }
        guard let password = AppEnvironment.current.secureMenuService.ensureAttachmentPassword() else {
            return showNotice(L10n.secureInfoSaveFailed, style: .warning)
        }
        let progress = ProgressSheet()
        progress.show(L10n.onePasswordSavingAttachments, on: window)
        SecureExportFlow.runInBackground({
            try Self.save(attachments, from: plan.archive, to: store, password: password)
        }, completion: { [weak self] outcome in
            guard progress.hide() else {
                // 取りやめたので、どのアイテムにも付かないファイルを残さない
                if case .success(let saved) = outcome { store.delete(Set(saved.map(\.file.fileID))) }
                return
            }
            switch outcome {
            case .success(let saved): self?.finish(plan, saved: saved, on: store)
            case .failure(let error): self?.showError(error)
            }
        })
    }

    typealias SavedAttachment = (source: OnePasswordImporter.Attachment, file: SecureAttachment)

    /// すべて保存する。1 つでも失敗したら、書いたファイルを消して失敗を返す
    static func save(_ attachments: [OnePasswordImporter.Attachment], from archive: ZipArchiveReader,
                     to store: SecureAttachmentStore, password: String) throws -> [SavedAttachment] {
        var saved: [SavedAttachment] = []
        do {
            for attachment in attachments {
                try autoreleasepool {
                    saved.append((attachment, try store.save(archive.read(attachment.entry), password: password)))
                }
            }
        } catch {
            store.delete(Set(saved.map(\.file.fileID)))
            throw error
        }
        return saved
    }

    private func finish(_ plan: Plan, saved files: [SavedAttachment] = [], on store: SecureAttachmentStore) {
        var plan = plan
        plan.items = OnePasswordImporter.attaching(files, to: plan.items)
        plan.savedAttachmentCount = files.count
        // ウィンドウが閉じられていたら apply は失敗する。どのアイテムにも付かないファイルは残さない
        let saved = plan.items.isEmpty || apply(plan.items)
        // 保存を確かめられなかっただけで、使われているおそれもあるので、完全には消さない
        if !saved { store.moveToTrash(Set(files.map(\.file.fileID))) }
        showNotice(Self.summary(of: plan, saved: saved), style: saved ? .informational : .warning)
    }

    // MARK: - Messages

    /// 結果の文面（純粋関数）。取り込めなかったものがあれば、必ず数を伝える
    static func summary(of plan: Plan, saved: Bool) -> String {
        var lines = [saved ? L10n.importedSecureItemsFormat(plan.items.count) : L10n.secureInfoSaveFailed]
        if saved, plan.savedAttachmentCount > 0 {
            lines.append(L10n.onePasswordSavedAttachmentsFormat(plan.savedAttachmentCount))
        }
        if plan.result.missingAttachmentCount > 0 {
            lines.append(L10n.onePasswordMissingAttachmentsFormat(plan.result.missingAttachmentCount))
        }
        if plan.result.unreadableItemCount > 0 {
            lines.append(L10n.onePasswordUnreadableItemsFormat(plan.result.unreadableItemCount))
        }
        if saved { lines += [L10n.onePasswordPasskeysNotIncluded, L10n.onePasswordDeleteExportFile] }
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
