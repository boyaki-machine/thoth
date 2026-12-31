//
//  CPYSecureInfoSplitViewController+Observers.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

// MARK: - Observers
//
// 「保存を取りこぼさない」「平文を見せたまま放置しない」ための通知の受け口。
// 登録は viewDidAppear、解除は viewWillDisappear（どちらも本体側）。
//
// 監視トークンは登録したセンターごとに分けて持つ。まとめて持つと、
// 解除時にどのセンターへ返せばよいか分からなくなる。
extension CPYSecureInfoSplitViewController {

    /// ウィンドウが非アクティブになったとき・アプリ終了時にも取りこぼさず保存する。
    /// あわせて画面ロック・スリープでウィンドウを閉じ、平文が残らないようにする
    func installCommitObservers() {
        guard windowObservers.isEmpty, workspaceObservers.isEmpty,
              distributedObservers.isEmpty, let window = view.window else { return }
        let center = NotificationCenter.default
        windowObservers.append(center.addObserver(forName: NSWindow.didResignKeyNotification,
                                                  object: window, queue: .main) { [weak self] _ in
            self?.view.window?.makeFirstResponder(nil)
            self?.commitIfNeeded()
            // 他のアプリへ移った隙に平文が見えたままにならないよう伏せ字へ戻す
            self?.detailViewController.hideAllRevealedValues()
        })
        windowObservers.append(center.addObserver(forName: NSApplication.willTerminateNotification,
                                                  object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            self.view.window?.makeFirstResponder(nil)
            self.commitIfNeeded()
            // ウィンドウを閉じずに終了しても、使われなくなった添付ファイルを片付け、一覧を書き終える
            guard !self.isSavingAttachments else { return }
            self.finishAttachments()
            self.attachmentQueue.waitUntilAllOperationsAreFinished()
        })
        // スリープ復帰後にロック画面の背後で開いたままにならないよう閉じる
        workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.closeForSecurity()
        })
        // 画面ロックは AppKit ではなく分散通知で届く
        distributedObservers.append(DistributedNotificationCenter.default().addObserver(
            forName: Self.screenIsLockedNotification, object: nil, queue: .main) { [weak self] _ in
            self?.closeForSecurity()
        })
        // 他の経路（インポートなど）で起きた変更に追従する
        windowObservers.append(center.addObserver(forName: .secureItemsDidChange,
                                                  object: nil, queue: .main) { [weak self] _ in
            self?.applyExternalChangeIfNeeded()
        })
    }

    /// 監視の解除。NotificationCenter / NSWorkspace / DistributedNotificationCenter は
    /// それぞれ別のセンターなので、登録元へ返す
    func removeCommitObservers() {
        windowObservers.forEach { NotificationCenter.default.removeObserver($0) }
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        distributedObservers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        windowObservers = []
        workspaceObservers = []
        distributedObservers = []
    }

    /// 自分の変更として実行する。実行中に届いた変更通知は無視し、
    /// 終了時に反映済みの通し番号を更新する。
    /// 取り消し・入出力の拡張（+Undo.swift / +Transfer.swift）からも使うため internal
    @discardableResult
    func performLocalChange<T>(_ body: () -> T) -> T {
        isApplyingLocalChange = true
        defer {
            isApplyingLocalChange = false
            appliedChangeToken = AppEnvironment.current.secureMenuService.itemsChangeToken
        }
        return body()
    }

    /// 他の画面での変更を取り込む。
    ///
    /// 未保存の編集がある場合は勝手に読み直さず、案内バーを出して選択を委ねる。
    /// ここで読み直すと、打ちかけの内容が黙って消えてしまう
    func applyExternalChangeIfNeeded() {
        let service = AppEnvironment.current.secureMenuService
        // 自分が起こした変更なら何もしない（再読込で入力中のフォーカスが飛ぶ）。
        // 保存の途中で同期的に届く通知もここで弾く
        guard !isApplyingLocalChange else { return }
        guard service.itemsChangeToken != appliedChangeToken else { return }
        // 環境設定で保護を切り替えると鍵も変わる。編集中で読み直さないときも、保存に使う鍵は持ち替える
        vaultSession = service.holdVaultSession()
        guard !editor.isDirty else {
            // 読み直さない経路なので、ここで取り消しの世代を捨てておく。
            // 残したままにすると控えてある状態が他の画面の変更を含まず、
            // 取り消した瞬間に相手の変更ごと巻き戻してしまう
            clearUndoHistory()
            detailViewController.showExternalChangeBanner { [weak self] in
                self?.reloadItems()
            }
            return
        }
        reloadItems()
    }

    /// 画面ロック・スリープを機に、編集内容を保存してからウィンドウを閉じる。
    /// 開いているシートはすべて取りやめたものとして扱い、書き出しや削除などの続きへ進ませない
    func closeForSecurity() {
        guard let window = view.window else { return }
        isClosingForSecurity = true
        defer { isClosingForSecurity = false }
        detailViewController.hideAllRevealedValues()
        // シートが出たままだとウィンドウを閉じられない
        window.cancelSheets()
        window.makeFirstResponder(nil)
        restoreTitleIfEmpty()
        // 前に出した知らせも閉じたので、保存できなければ改めて理由を出す
        hasShownCommitFailure = false
        // 保存できなかったときに閉じると編集内容が失われるので、伏せ字にして残す
        guard commitIfNeeded() else { return }
        window.close()
    }

    /// タイトルが空だと保存できず、閉じるとほかの編集まで失われる。保存されているタイトルに戻す
    private func restoreTitleIfEmpty() {
        guard case .titleRequired = editor.commitOutcome(), let itemID = editor.draft?.itemID else { return }
        let saved = editor.items.first { $0.itemID == itemID }?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        editor.updateTitle(saved.isEmpty ? L10n.newSecureItemTitle : saved)
    }
}
