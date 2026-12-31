//
//  PreferencePaneViewController.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

/// 環境設定の 1 画面。見出しと枠付きの区切りを上から並べる。
/// 配置は座標でなく制約で決めるので、訳が長い言語でも行の高さが伸びて収まる
class PreferencePaneViewController: NSViewController {

    enum Layout {
        static let width: CGFloat = 512
        static let padding: CGFloat = 22
        static var contentWidth: CGFloat { width - padding * 2 }
    }

    let stack = NSStackView()
    private(set) var controls = [PreferenceControl]()
    var defaults: UserDefaults { AppEnvironment.current.defaults }

    // MARK: - View Lifecycle

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: Layout.width, height: 400))
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: Layout.width),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: Layout.padding - 4),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Layout.padding),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Layout.padding),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -Layout.padding)
        ])
        buildContent()
        reloadControls()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        reloadControls()
    }

    /// 画面の中身を組み立てる（各画面で実装する）
    func buildContent() {}

    /// 画面を出したときに最初に操作する部品（無ければ選ばない）
    var initialFirstResponder: NSView? { nil }

    func reloadControls() {
        controls.forEach { $0.reload() }
    }

    // MARK: - Sections

    func addSection(_ title: String?, rows: [NSView]) {
        if let title = title {
            let label = NSTextField(labelWithString: title)
            label.font = .boldSystemFont(ofSize: NSFont.systemFontSize - 1)
            label.textColor = .secondaryLabelColor
            stack.addArrangedSubview(label)
        }
        let card = PreferenceCardView(rows: rows)
        addFullWidth(card)
        stack.setCustomSpacing(16, after: card)
    }

    @discardableResult
    func addNote(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        addFullWidth(label)
        stack.setCustomSpacing(12, after: label)
        return label
    }

    func addFullWidth(_ view: NSView) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    // MARK: - Controls

    private func register<Control: PreferenceControl>(_ control: Control) -> Control {
        controls.append(control)
        return control
    }

    func makeSwitch(_ key: String, enabledWhen: @escaping () -> Bool = { true }) -> PreferenceSwitch {
        return makeSwitch(read: { [weak self] in self?.defaults.bool(forKey: key) ?? false },
                          write: { [weak self] in self?.defaults.set($0, forKey: key) },
                          enabledWhen: enabledWhen)
    }

    func makeSwitch(read: @escaping () -> Bool, write: @escaping (Bool) -> Void,
                    enabledWhen: @escaping () -> Bool = { true }) -> PreferenceSwitch {
        return register(PreferenceSwitch(read: read, write: { [weak self] value in
            write(value)
            // ほかの部品の使える・使えないが、この値で変わることがある
            self?.reloadControls()
        }, enabledWhen: enabledWhen))
    }

    func makeNumberField(_ key: String, minimum: Int = 0,
                         enabledWhen: @escaping () -> Bool = { true }) -> PreferenceNumberField {
        return register(PreferenceNumberField(minimum: minimum,
                                              read: { [weak self] in self?.defaults.integer(forKey: key) ?? 0 },
                                              write: { [weak self] in self?.defaults.set($0, forKey: key) },
                                              enabledWhen: enabledWhen))
    }

    func makePopUp(_ key: String, items: [PreferencePopUp.Item],
                   enabledWhen: @escaping () -> Bool = { true }) -> PreferencePopUp {
        return makePopUp(items: items,
                         read: { [weak self] in self?.defaults.integer(forKey: key) ?? 0 },
                         write: { [weak self] in self?.defaults.set($0, forKey: key) },
                         enabledWhen: enabledWhen)
    }

    func makePopUp(items: [PreferencePopUp.Item], read: @escaping () -> Int, write: @escaping (Int) -> Void,
                   enabledWhen: @escaping () -> Bool = { true }) -> PreferencePopUp {
        return register(PreferencePopUp(items: items, read: read, write: write, enabledWhen: enabledWhen))
    }

    /// 入力欄の右に置く単位（件・文字など）。桁が変わっても入力欄の位置がずれないよう幅をそろえる
    func makeUnit(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        return label
    }
}
