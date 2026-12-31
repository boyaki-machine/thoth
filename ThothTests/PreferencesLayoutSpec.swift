//
//  PreferencesLayoutSpec.swift
//
//  ThothTests
//

import Quick
import Nimble
import AppKit
@testable import Thoth

/// 環境設定の全画面の配置の不変条件。
/// 部品を足したときに重なったりはみ出したりする崩れは、個別のスペックでは見逃しやすい。
/// どの画面でも、次を機械的に確かめる。
/// - 部品が親の外にはみ出さない
/// - 兄弟の部品同士が重ならない
/// - 文字が枠に収まる（長い訳でも、行の高さが伸びて収まる）
///
/// 座標を直値で固定しないので、配置を変えても条件を満たしていれば落ちない
class PreferencesLayoutSpec: QuickSpec {

    /// 重なり・はみ出しの許容量（枠線やフォーカスリングの分）
    static let tolerance: CGFloat = 1

    override class func spec() {
        builtPaneSpecs()
        longTextSpecs()
        translationSpecs()
    }

    // MARK: - Helpers

    /// 検査の対象にする部品（表示されている、大きさのある部品）
    static func visibleSubviews(of view: NSView) -> [NSView] {
        return view.subviews.filter { !$0.isHidden && $0.frame.width > 0 && $0.frame.height > 0 }
    }

    /// 部品の説明（失敗したときにどれか分かるように）
    static func describe(_ view: NSView) -> String {
        let text = (view as? NSButton)?.title ?? (view as? NSTextField)?.stringValue ?? ""
        return "\(type(of: view)) \"\(text.prefix(30))\" \(view.frame)"
    }

    /// 部品の中身まで見るか。スクロールビューの中身は大きくなるのが正しく、ボタン等の内部
    /// （macOS が描画のために持つ子）は枠をはみ出すことがあるので、その先は見ない
    static func checksInside(_ view: NSView) -> Bool {
        return !(view is NSScrollView) && !(view is NSControl) && !(view is ShortcutRecordView)
    }

    /// 文字を持つ部品について、文字を出すのに必要な大きさ。対象外なら nil
    static func requiredSize(of view: NSView) -> NSSize? {
        if let button = view as? NSButton, !(view is NSPopUpButton), !button.title.isEmpty { return button.fittingSize }
        guard let field = view as? NSTextField, !field.isEditable, !field.stringValue.isEmpty, let cell = field.cell else { return nil }
        guard cell.wraps else { return field.fittingSize }
        // 折り返す文は、いまの幅で必要な高さを見る
        let height = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: field.frame.width, height: .greatestFiniteMagnitude)).height
        return NSSize(width: 0, height: height)
    }

    static func checkLayout(of view: NSView, name: String) {
        let views = visibleSubviews(of: view)
        for (index, subview) in views.enumerated() {
            let area = view.bounds.insetBy(dx: -tolerance, dy: -tolerance)
            // 枠線の分だけ外へ出る部品があるので、見た目の範囲（alignmentRect）で比べる
            let frame = subview.alignmentRect(forFrame: subview.frame)
            expect(area.contains(frame)).to(beTrue(), description: "\(name): \(describe(subview)) が \(view.bounds) の外")
            for other in views[(index + 1)...] {
                let overlaps = frame.insetBy(dx: tolerance, dy: tolerance)
                    .intersects(other.alignmentRect(forFrame: other.frame).insetBy(dx: tolerance, dy: tolerance))
                expect(overlaps).to(beFalse(), description: "\(name): \(describe(subview)) と \(describe(other)) が重なる")
            }
            if let required = requiredSize(of: subview) {
                expect(required.width).to(beLessThanOrEqualTo(subview.frame.width + tolerance),
                                          description: "\(name): \(describe(subview)) には幅 \(required.width) が要る")
                expect(required.height).to(beLessThanOrEqualTo(subview.frame.height + tolerance),
                                           description: "\(name): \(describe(subview)) には高さ \(required.height) が要る")
            }
            if checksInside(subview) { checkLayout(of: subview, name: name) }
        }
    }

    // MARK: - Panes

    private static func builtPaneSpecs() {
        describe("環境設定の全画面（表示中の言語）") {
            it("実際のウィンドウで開く → 部品がはみ出さず、重ならず、文字が収まる") {
                let controller = PreferencesViewController()
                let window = NSWindow(contentViewController: controller)
                window.isReleasedWhenClosed = false
                for pane in PreferencePane.allCases {
                    controller.select(pane)
                    window.layoutIfNeeded()
                    checkLayout(of: controller.view, name: "\(pane)")
                }
                window.close()
            }

            it("画面を切り替えても、ウィンドウの大きさが変わらない（左の一覧の位置が動かない）") {
                let controller = PreferencesViewController()
                let window = NSWindow(contentViewController: controller)
                window.isReleasedWhenClosed = false
                let sizes = PreferencePane.allCases.map { pane -> NSSize in
                    controller.select(pane)
                    window.layoutIfNeeded()
                    return window.frame.size
                }
                expect(Set(sizes.map { "\($0)" }).count) == 1
                window.close()
            }
        }
    }

    // MARK: - Long Text

    private static func longTextSpecs() {
        describe("長い訳の行") {
            it("項目名と補足が長い → 行が高くなって収まり、右の部品と重ならない") {
                let long = String(repeating: "Sehr lange Bezeichnung ", count: 8)
                let row = PreferenceRowView(title: long, note: long, controls: [NSSwitch()])
                let card = PreferenceCardView(rows: [row, PreferenceRowView(title: "a", controls: [NSSwitch()])])
                card.widthAnchor.constraint(equalToConstant: PreferencePaneViewController.Layout.contentWidth).isActive = true
                let container = NSView(frame: NSRect(x: 0, y: 0, width: 468, height: 600))
                container.addSubview(card)
                card.translatesAutoresizingMaskIntoConstraints = false
                card.topAnchor.constraint(equalTo: container.topAnchor).isActive = true
                card.leadingAnchor.constraint(equalTo: container.leadingAnchor).isActive = true
                container.layoutSubtreeIfNeeded()
                expect(row.frame.height) > 60
                checkLayout(of: container, name: "long")
            }
        }
    }

    // MARK: - Translations

    private static func translationSpecs() {
        describe("環境設定の文言（全言語）") {
            func table(_ language: String) -> [String: String] {
                let path = Bundle(for: AppDelegate.self).path(forResource: "Localizable", ofType: "strings",
                                                              inDirectory: nil, forLocalization: language)
                return path.flatMap { NSDictionary(contentsOfFile: $0) as? [String: String] } ?? [:]
            }

            it("英語にある項目が、日本語・ドイツ語・中国語・イタリア語・ラテン語にもすべてある") {
                let keys = table("en").keys.filter { $0.hasPrefix("Pref ") }
                expect(keys.count) >= 70
                for language in ["ja", "de", "zh-Hans", "it", "la"] {
                    let missing = keys.filter { table(language)[$0] == nil }
                    expect(missing).to(beEmpty(), description: language)
                }
            }

            it("左の一覧の項目名が、どの言語でも一覧の幅に収まる") {
                let keys = ["Pref General", "History", "Pref Menu", "Pref Shortcuts", "Pref Exclude", "Pref Secure Info", "Pref Beta", "Pref About"]
                // 左右の余白・アイコン・その間隔を除いた幅
                let available = PreferencesViewController.sidebarWidth - 60
                for language in ["en", "ja", "de", "zh-Hans", "it", "la", "egy"] {
                    for title in keys.compactMap({ table(language)[$0] }) {
                        let width = (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: NSFont.systemFontSize)]).width
                        expect(width).to(beLessThanOrEqualTo(available), description: "\(language): \(title)")
                    }
                }
            }
        }
    }
}
