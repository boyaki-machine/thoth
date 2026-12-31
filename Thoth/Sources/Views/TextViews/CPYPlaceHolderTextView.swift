//
//  CPYPlaceHolderTextView.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/06/29.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa

/// 空のときに、薄い字で案内を出す入力欄
final class CPYPlaceHolderTextView: NSTextView {

    // MARK: - Properties
    var placeHolderText: String = "" {
        didSet { needsDisplay = true }
    }

    // MARK: - Draw
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeHolderText.isEmpty else { return }
        let attributes: [NSAttributedString.Key: Any] = [.font: font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize),
                                                         .foregroundColor: NSColor.placeholderTextColor]
        let padding = textContainer?.lineFragmentPadding ?? 0
        (placeHolderText as NSString).draw(at: NSPoint(x: textContainerOrigin.x + padding, y: textContainerOrigin.y),
                                           withAttributes: attributes)
    }

}
