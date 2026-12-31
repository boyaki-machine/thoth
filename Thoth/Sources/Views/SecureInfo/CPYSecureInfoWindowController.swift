//
//  CPYSecureInfoWindowController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// セキュア情報確認ウィンドウのコントローラ。
/// アプリ起動中に一度だけ生成されるシングルトンで、表示のたびに内容を読み直す。
///
/// このウィンドウは値を平文で画面に表示するため、**表示前に必ず認証を通すこと**
/// （導線は `AppDelegate.showSecureInfoWindow()`）。
/// メインメニューからもセキュアアイテム選択パネルからも直接開けるため、
/// 認証ゲートが無いと未認証で機密情報を閲覧できてしまう。
final class CPYSecureInfoWindowController: NSWindowController {

    private enum Layout {
        static let width: CGFloat     = 880
        static let height: CGFloat    = 600
        /// 右ペインに「フィールドを追加 / パスワード生成 / 自動保存の案内」が
        /// 並ぶため、サイドバー最小幅 180 を引いても収まる値にしてある
        static let minWidth: CGFloat  = 680
        static let minHeight: CGFloat = 420
    }

    static let shared: CPYSecureInfoWindowController = {
        let splitViewController = CPYSecureInfoSplitViewController()
        let window = NSWindow(contentViewController: splitViewController)
        window.title = L10n.secureInfo
        window.setContentSize(NSSize(width: Layout.width, height: Layout.height))
        window.contentMinSize = NSSize(width: Layout.minWidth, height: Layout.minHeight)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        // NSWindow にキービューループの自動再計算を委ねる（Tab キーナビゲーション）
        window.autorecalculatesKeyViewLoop = true
        // 画面共有・画面収録からこのウィンドウを除外する。
        // 値を平文で表示するため、会議の画面共有に映り込む事故を防ぐ。
        // 代償としてスクリーンショットにも写らなくなる（サポート用の画面提供には
        // エクスポート機能を使う）
        window.sharingType = .none
        window.toolbar = splitViewController.toolbar.makeToolbar()
        window.toolbarStyle = .unified
        window.delegate = splitViewController
        window.center()
        return CPYSecureInfoWindowController(window: window)
    }()

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        (contentViewController as? CPYSecureInfoSplitViewController)?.reloadItems()
        window?.makeKeyAndOrderFront(self)
    }
}
