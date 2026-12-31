//
//  NSWindow+Sheets.swift
//
//  Thoth
//  GitHub: https://github.com/boyaki-machine/Thoth
//

import Cocoa

extension NSWindow {

    /// 開いているシートを、重なったものも含めて上から順に、すべて「キャンセル」として閉じる
    func cancelSheets() {
        while let sheet = attachedSheet {
            sheet.cancelSheets()
            if let presented = sheet.contentViewController, let presenter = presented.presentingViewController {
                // presentAsSheet で出したものは、出した側の記録も消えるように dismiss で閉じる
                presenter.dismiss(presented)
            } else {
                endSheet(sheet, returnCode: .cancel)
                sheet.orderOut(nil)
            }
            // 閉じられないシートがあっても、ここで止まり続けない
            guard attachedSheet !== sheet else { return }
        }
    }
}
