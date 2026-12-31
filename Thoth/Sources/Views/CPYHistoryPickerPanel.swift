//
//  CPYHistoryPickerPanel.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import Carbon
import Cocoa

// MARK: - CPYHistoryPickerPanel

/// コピー履歴の一覧・検索パネル（メイン/履歴ホットキー・ステータスバーの表示先）。
/// セキュアアイテム選択パネル（親アイテム → フィールド）と同じ 2 階層 UI で、
/// メインリストには履歴を 10 件ずつ区切ったグループ（"0 - 9" など）が並び、
/// グループを選ぶと右側のサブパネルにそのグループのクリップ一覧が表示される。
///
/// "/" キーで検索ボックスへ移り、インクリメンタルサーチで絞り込む。
/// 検索時も**元の並び順・グループ位置を維持**する: ヒットが元の 3 番目と 15 番目なら
/// "0 - 9" グループに 3 番目、"10 - 19" グループに 15 番目が表示される
/// （前に詰めない。ヒットの無いグループは非表示）。
///
/// NSMenu には生きた検索ボックスを置けないため、CPYSecurePickerPanel と同じ
/// NSPanel ベースの構成（上部に検索欄・下にリスト・sendEvent でキー処理）を採る。
///
/// 検索対象はタイトルに加えてコピー内容の全文。全文は表示時に
/// `ClipFullTextIndexer` がバックグラウンドで復号して索引化し、
/// 進捗に応じてヒットが順次追加表示される（索引はパネルを閉じると破棄）。
final class CPYHistoryPickerPanel: NSPanel {

    // MARK: - Row Data Model

    /// レイアウト計算（makeLayout）へ渡す設定の抜粋。
    /// 純粋関数を UserDefaults 非依存に保つための値型
    struct LayoutSpec {
        let placeInline: Int
        let groupSize: Int
        let numberOffset: Int
    }

    /// メニュータブの設定のスナップショット（パネル表示時に取得）。
    /// `init(defaults:)` は extension 側に定義し、テストからは memberwise init で
    /// 任意の組み合わせを注入できるようにしている
    struct DisplaySettings {
        /// メニュー項目に番号を付ける
        let markWithNumber: Bool
        /// 数字キーショートカットの有効/無効
        let numericKeysEnabled: Bool
        /// 番号の開始値（0 から開始なら 0、それ以外は 1）
        let numberOffset: Int
        /// 種別アイコンの表示
        let showIcon: Bool
        /// ツールチップの表示と最大長
        let showToolTip: Bool
        let maxToolTipLength: Int
        /// インライン（グループ化せず直接）表示する件数
        let placeInline: Int
        /// 1 グループあたりの件数（旧「フォルダ内に表示する項目数」）
        let groupSize: Int
        /// 画像サムネイル / カラーコードプレビューの表示
        let showImage: Bool
        let showColorCode: Bool
        /// タイトルの最大表示文字数
        let maxTitleLength: Int
        /// 「履歴を消去」行を表示するか
        let showsClearHistory: Bool

        var layoutSpec: LayoutSpec {
            return LayoutSpec(placeInline: placeInline, groupSize: groupSize, numberOffset: numberOffset)
        }
    }

    /// 履歴クリップの表示用スナップショット（保存層の ClipRecord から作る）
    struct ClipItem {
        /// 全履歴（未フィルタ）での元の位置。検索時のグループ判定・番号表示に使う
        let index: Int
        let dataHash: String
        /// 表示用タイトル（1 行目・最大表示文字数で切り詰め済み）
        let title: String
        /// ツールチップ用のタイトル全体（DB に保存された先頭部分）
        let fullTitle: String
        /// 検索用（切り詰め前の 1 行目を小文字化）
        let lowercasedTitle: String
        let hasThumbnail: Bool
        let isColorCode: Bool
        let ref: ClipFullTextIndexer.ClipRef

        /// - Parameter maxTitleLength: 0 なら切り詰めなし
        init(clip: ClipRecord, index: Int, maxTitleLength: Int = 0) {
            let primaryType = NSPasteboard.PasteboardType(rawValue: clip.primaryType)
            let firstLine = clip.title
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .newlines).first ?? ""
            // メニュー表示（makeClipMenuItem）と同じ特殊タイトル置換
            var display: String
            if primaryType == .deprecatedTIFF {
                display = "(Image)"
            } else if primaryType == .deprecatedPDF {
                display = "(PDF)"
            } else if primaryType == .deprecatedFilenames && firstLine.isEmpty {
                display = "(Filenames)"
            } else {
                display = firstLine
            }
            // 「メニュー項目タイトルの最大長」設定に従って切り詰める（trimTitle と同じ流儀）
            if maxTitleLength > 3, display.count > maxTitleLength {
                display = String(display.prefix(maxTitleLength - 3)) + "..."
            }
            self.index = index
            self.dataHash = clip.id
            self.title = display
            self.fullTitle = clip.title
            self.lowercasedTitle = firstLine.lowercased()
            self.hasThumbnail = clip.hasThumbnail
            self.isColorCode = clip.isColorCode
            self.ref = ClipFullTextIndexer.ClipRef(dataHash: clip.id,
                                                   dataPath: clip.dataPath,
                                                   primaryType: clip.primaryType)
        }
    }

    /// groupSize 件区切りの履歴グループ（検索時はヒットしたクリップのみを含む）
    struct ClipGroup {
        /// グループ先頭の元の位置（グループ内番号の計算に使う）
        let startIndex: Int
        /// 表示ラベル（元の位置 + 番号開始値に基づく "0 - 9" / "1 - 10" など）
        let title: String
        /// グループ内のクリップ（元順・検索時はヒットのみ）
        let clips: [ClipItem]
    }

    /// 下部固定行のアクション（旧メインメニューのスニペット・ツール・管理系に相当）
    enum PanelAction: CaseIterable {
        case snippets
        case generatePassword
        case crypto
        case secureInfo
        case clearHistory
        case editSnippets
        case preferences
        case quit

        /// メニュー表示中に押すと実行される単キーのショートカット（小文字）。
        ///
        /// **行の右端に出す札とキー処理の唯一の定義元。**
        /// 以前は表示の文字列とキー処理の switch が別々に書かれており、
        /// 行を追加したときに表示だけ付いてキーが効かない状態になっていた
        var shortcutKey: String? {
            switch self {
            case .generatePassword: return "p"
            case .crypto:           return "e"
            case .secureInfo:       return "s"
            case .snippets, .clearHistory, .editSnippets, .preferences, .quit: return nil
            }
        }

        var name: String {
            switch self {
            case .snippets:         return L10n.showSnippetMenu
            case .generatePassword: return L10n.generateNewPassword
            case .crypto:           return L10n.encryptDecrypt
            case .secureInfo:       return L10n.secureInfo
            case .clearHistory:     return L10n.clearHistory
            case .editSnippets:     return L10n.editSnippets
            case .preferences:      return L10n.preferences
            case .quit:             return L10n.quitThoth
            }
        }

        /// 行の先頭に出すアイコン
        var symbolName: String {
            switch self {
            case .snippets:         return "text.alignleft"
            case .generatePassword: return "key"
            case .crypto:           return "lock"
            case .secureInfo:       return "touchid"
            case .clearHistory:     return "trash"
            case .editSnippets:     return "square.and.pencil"
            case .preferences:      return "gearshape"
            case .quit:             return "power"
            }
        }

        /// 行の右端に出すもの
        var accessory: PickerRowAccessory {
            if let shortcutKey = shortcutKey { return .key(shortcutKey.uppercased()) }
            return self == .snippets ? .disclosure : .none
        }
    }

    /// 見出しの右に出す、その一覧を直接開くキー（利用者が変えられるので、出すたびに読む）
    struct SectionShortcuts {
        var history: String?
        var snippet: String?

        static var current: SectionShortcuts {
            let service = AppEnvironment.current.hotKeyService
            return SectionShortcuts(history: service.historyKeyCombo?.displayText,
                                    snippet: service.snippetKeyCombo?.displayText)
        }
    }

    enum Row {
        case sectionHeader(String, shortcut: String? = nil)
        /// インライン表示のクリップ（「インラインに表示する項目数」の範囲）
        case clip(ClipItem)
        case group(ClipGroup)
        case separator
        case action(PanelAction)
        case noResults

        var isSelectable: Bool {
            switch self {
            case .clip, .group, .action: return true
            default: return false
            }
        }
    }

    // MARK: - Cell Reuse Identifiers

    enum CellID {
        static let header = NSUserInterfaceItemIdentifier("HistoryHeader")
        static let clip   = NSUserInterfaceItemIdentifier("HistoryClip")
        static let group  = NSUserInterfaceItemIdentifier("HistoryGroup")
        static let sep    = NSUserInterfaceItemIdentifier("HistorySep")
        static let action = NSUserInterfaceItemIdentifier("HistoryAction")
        static let info   = NSUserInterfaceItemIdentifier("HistoryInfo")
    }

    // MARK: - Layout

    enum Layout {
        static let width: CGFloat     = 300
        static let maxTableH: CGFloat = 420
        static let searchH: CGFloat   = 26
        static let rowH: CGFloat      = 25
        static let sepRowH: CGFloat   = 9
        static let headerRowH: CGFloat = 24
        static let vPad: CGFloat      = 8
        static let hPad: CGFloat      = 8
        static let corner: CGFloat    = 8
        /// 画面の作業領域からこの分だけ余白を残す（画面いっぱいまで伸ばさない）
        static let screenMargin: CGFloat = 40
    }

    // MARK: - UI

    let effectView  = NSVisualEffectView()
    let searchField = NSSearchField()
    let divider     = NSBox()
    let scrollView  = NSScrollView()
    let tableView   = NSTableView()
    let searchKeyCap = PickerKeyCapView()
    let keyGuide    = PickerKeyGuideView()

    // MARK: - Data

    let allClips: [ClipItem]
    /// dataHash → 小文字化済み本文（索引ビルドの進捗に応じて増える）
    var fullText: [String: String] = [:]
    let indexer: ClipFullTextIndexer
    /// メニュータブの表示設定（表示時のスナップショット）
    let settings: DisplaySettings
    let sectionShortcuts: SectionShortcuts
    /// スニペット・ツール・設定の固定セクションを表示するか。
    /// メインメニュー（⌘⇧V・ステータスバー）では true、
    /// コピー履歴ウィンドウ（⌘⌃V）では false で履歴と検索のみを表示する
    let showsFixedSections: Bool
    var rows: [Row] = []
    var isBeingShown = false
    /// 表示してからキー入力が届いたか（デバッグ情報に 1 回だけ残す。どのキーかは残さない）
    private var hasReceivedKey = false
    private(set) var callerApp: NSRunningApplication?
    /// 選択中グループのクリップ一覧を表示するサブパネル
    var subPanel: CPYHistorySubPanel?
    var isInSubPanelMode = false
    /// サブパネルが左側に配置されているか（右側にスペースが無い場合のフォールバック）。
    /// ← → / h l の操作方向の入れ替えに使う
    var subPanelOnLeft = false {
        didSet { keyGuide.opensLeft = subPanelOnLeft }
    }
    /// パネル外クリックで閉じるためのイベントモニタ
    private let outsideClickMonitor = PanelOutsideClickMonitor()
    /// 登録中のモニタ数（テストでのライフサイクル検証用）
    var dismissMonitorCount: Int { outsideClickMonitor.count }

    // MARK: - Callbacks

    /// 履歴行の確定時に選択クリップの dataHash（主キー）を返す
    var onSelect: ((String) -> Void)?
    /// 下部固定行の確定時に呼ばれる
    var onAction: ((PanelAction) -> Void)?

    // MARK: - Init

    init(clips: [ClipItem], showsFixedSections: Bool = true,
         indexer: ClipFullTextIndexer = ClipFullTextIndexer(),
         settings: DisplaySettings = DisplaySettings(),
         sectionShortcuts: SectionShortcuts = .current) {
        self.allClips = clips
        self.showsFixedSections = showsFixedSections
        self.indexer  = indexer
        self.settings = settings
        self.sectionShortcuts = sectionShortcuts
        super.init(contentRect: .zero, styleMask: PickerPanelSupport.styleMask,
                   backing: .buffered, defer: false)
        isOpaque                    = false
        backgroundColor             = .clear
        hasShadow                   = true
        // システムの AutoFill ポップアップ等の背後に隠れないよう .screenSaver で表示する
        // （詳細は CPYSecurePickerPanel の同箇所を参照）
        level                       = .screenSaver
        // Thoth が前面でなくても（前面化を断られても）表示し続ける
        hidesOnDeactivate           = false
        isMovableByWindowBackground = false
        animationBehavior           = .utilityWindow
        collectionBehavior          = [.canJoinAllSpaces, .fullScreenAuxiliary]
        buildViews()
        rebuildRows()
        sizePanel()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let accepted = super.makeFirstResponder(responder)
        PickerPanelSupport.updateSearchKeyCap(searchKeyCap, for: searchField)
        return accepted
    }

    // MARK: - Keyboard

    /// キー処理の実体は CPYHistoryPickerPanel+TableView.swift の `handleKeyDown(_:)` に委譲する
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            if !hasReceivedKey {
                hasReceivedKey = true
                DebugLog.shared.record(.pickerFirstKeyReceived(menu: debugMenu, secureInput: IsSecureEventInputEnabled()))
            }
            if handleKeyDown(event) { return }
        }
        super.sendEvent(event)
    }

    // MARK: - Mouse Hover

    /// NSMenu と同じく、マウスカーソルが当たった行をハイライトし、
    /// グループ行ならサブパネルを表示する（tableView の NSTrackingArea 経由で呼ばれる）
    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let pointInTable = tableView.convert(event.locationInWindow, from: nil)
        let row = tableView.row(at: pointInTable)
        guard row >= 0, row < rows.count, rows[row].isSelectable,
              row != tableView.selectedRow else { return }
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        isInSubPanelMode = false
        updateSubPanel()
    }

    // MARK: - Window Lifecycle

    // キーウィンドウでなくなっても閉じない。システムの AutoFill ポップアップ等と
    // 最前面を奪い合って点滅・自動クローズするのを避けるため、パネルの解除は
    // 「ユーザーが実際にパネル外をクリックする」ことだけを契機にする（下記 dismissMonitors）。
    // resignKey では何もしない。

    override func close() {
        outsideClickMonitor.remove()
        if let sub = subPanel {
            removeChildWindow(sub)
            sub.close()
            subPanel = nil
        }
        isInSubPanelMode = false
        // 平文索引はパネルの生存期間のみ保持する（プライバシー配慮）
        indexer.cancel()
        fullText = [:]
        if isVisible { DebugLog.shared.record(.pickerClosed(menu: debugMenu)) }
        super.close()
    }

    // MARK: - Dismiss on Outside Click

    /// パネル外クリックで閉じるためのイベントモニタを開始する。
    /// 他アプリのクリック（別ウィンドウへのフォーカス）や、自アプリ内でパネル
    /// 以外へのクリックで閉じる。パネル/サブパネルへのクリックでは閉じない。
    /// キー喪失では閉じないため、フォーカスを取れなくてもユーザー操作まで残る。
    func installDismissMonitors() {
        outsideClickMonitor.install(belongsToPanel: { [weak self] window in
            self?.belongsToPanelGroup(window) ?? true
        }, onOutsideClick: { [weak self] in
            self?.dismissByOutsideClick()
        })
    }

    func belongsToPanelGroup(_ window: NSWindow?) -> Bool {
        if window === self { return true }
        if let children = childWindows, children.contains(where: { $0 === window }) { return true }
        return false
    }

    private func dismissByOutsideClick() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isVisible else { return }
            self.close()
        }
    }
}

// MARK: - Numbers

extension CPYHistoryPickerPanel.DisplaySettings {
    /// この番号の行を選べる数字キー。1 打で表せるのは先頭 10 件だけ
    /// （offset..offset+9。1 開始時の 10 は数字キー 0 に対応する）
    func digitKey(forNumber number: Int) -> Int? {
        guard number >= numberOffset, number < numberOffset + 10 else { return nil }
        return number % 10
    }

    /// 番号の見せ方。数字キーで選べる行は右端の札に、選べない行は題名の前に出す。
    /// 効かないキーを札にすると、押しても動かない案内になる
    func rowAccessory(number: Int) -> PickerRowAccessory {
        guard markWithNumber, numericKeysEnabled, let digit = digitKey(forNumber: number) else { return .none }
        return .key("\(digit)")
    }

    func rowTitle(_ title: String, number: Int) -> String {
        guard markWithNumber, rowAccessory(number: number) == .none else { return title }
        return "\(number). \(title)"
    }
}

// MARK: - DisplaySettings Loading

extension CPYHistoryPickerPanel.DisplaySettings {
    /// UserDefaults（メニュータブの設定値）からスナップショットを構築する
    init(defaults: UserDefaults = AppEnvironment.current.defaults) {
        self.init(markWithNumber: defaults.bool(forKey: Constants.UserDefaults.menuItemsAreMarkedWithNumbers),
                  numericKeysEnabled: defaults.bool(forKey: Constants.UserDefaults.addNumericKeyEquivalents),
                  numberOffset: defaults.bool(forKey: Constants.UserDefaults.menuItemsTitleStartWithZero) ? 0 : 1,
                  showIcon: defaults.bool(forKey: Constants.UserDefaults.showIconInTheMenu),
                  showToolTip: defaults.bool(forKey: Constants.UserDefaults.showToolTipOnMenuItem),
                  maxToolTipLength: max(0, defaults.integer(forKey: Constants.UserDefaults.maxLengthOfToolTip)),
                  placeInline: max(0, defaults.integer(forKey: Constants.UserDefaults.numberOfItemsPlaceInline)),
                  groupSize: max(1, defaults.integer(forKey: Constants.UserDefaults.numberOfItemsPlaceInsideFolder)),
                  showImage: defaults.bool(forKey: Constants.UserDefaults.showImageInTheMenu),
                  showColorCode: defaults.bool(forKey: Constants.UserDefaults.showColorPreviewInTheMenu),
                  maxTitleLength: max(0, defaults.integer(forKey: Constants.UserDefaults.maxMenuItemTitleLength)),
                  showsClearHistory: defaults.bool(forKey: Constants.UserDefaults.addClearHistoryMenuItem))
    }
}

// MARK: - Show

extension CPYHistoryPickerPanel {
    /// デバッグ情報での呼び名（⌘⇧V のコピーメニューか、履歴だけのウィンドウか）
    var debugMenu: DebugEvent.Menu { showsFixedSections ? .copy : .history }

    func show(near point: NSPoint) {
        DebugLog.shared.record(.pickerShowRequested(menu: debugMenu))
        callerApp = NSWorkspace.shared.frontmostApplication
        setFrameOrigin(PickerPanelSupport.panelOrigin(near: point, panelSize: frame.size,
                                                      visible: PickerPanelSupport.visibleFrame(containing: point)))
        isBeingShown = true
        // メニューが閉じた直後の空白を作らないよう、まず即座に表示だけ行う
        // （キーウィンドウ化は、直前のメニューが閉じ終わってから行う）
        orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self = self else { return }
            // セキュアアイテム選択パネルと同じく初期フォーカスはリスト側に置く
            // （j/k で即移動でき、"/" キーで検索ボックスへ移る）
            PickerPanelSupport.makeKey(self, focusing: self.tableView)
            // Thoth 自身のウィンドウから開いたときは、戻す先は無い
            let hasReturnTarget = CallerAppActivator.returnTarget(atHotKey: nil, atShow: self.callerApp) != nil
            PickerPanelSupport.recordPresentation(of: self, menu: self.debugMenu, hasReturnTarget: hasReturnTarget)
            self.updateSubPanel()
            self.isBeingShown = false
            // パネル起動時のクリック（ステータスバー等）を誤検知しないよう、
            // 表示が落ち着いてから外部クリック監視を開始する
            self.installDismissMonitors()
        }
        // 全文索引のビルドを開始。進捗が届くたびに再フィルタして
        // 本文ヒットを順次追加表示する（空クエリ時は表示が変わらないため省略）
        indexer.build(clips: allClips.map { $0.ref }) { [weak self] partial in
            guard let self = self else { return }
            self.fullText.merge(partial) { _, new in new }
            if !self.searchField.stringValue.isEmpty {
                self.rebuildRows()
            }
        }
    }
}
