//
//  CPYSnippetsEditorWindowController+Transfer.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2018 Clipy Project.
//

import AEXML
import Cocoa
import UniformTypeIdentifiers

// MARK: - Import / Export
extension CPYSnippetsEditorWindowController {
    @objc func importSnippets() {
        guard isEditable else {
            NSSound.beep()
            return
        }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory())
        panel.allowedContentTypes = [.xml]
        let returnCode = panel.runModal()

        if returnCode != NSApplication.ModalResponse.OK { return }

        let fileURLs = panel.urls
        guard let url = fileURLs.first else { return }
        guard let data = try? Data(contentsOf: url) else { return }

        do {
            var folderIndex = snippetStore.nextFolderIndex()
            // Create Document
            var options = AEXMLOptions()
            options.parserSettings.shouldTrimWhitespace = false
            let xmlDocument = try AEXMLDocument(xml: data, options: options)
            var imported = [SnippetFolderRecord]()
            xmlDocument[Constants.Xml.rootElement]
                .children
                .forEach { folderElement in
                    var folder = SnippetFolderRecord(index: folderIndex,
                                                     title: folderElement[Constants.Xml.titleElement].value ?? "untitled folder")
                    // Snippet
                    var snippetIndex = 0
                    folderElement[Constants.Xml.snippetsElement][Constants.Xml.snippetElement]
                        .all?
                        .forEach { snippetElement in
                            folder.snippets.append(SnippetRecord(index: snippetIndex,
                                                                 title: snippetElement[Constants.Xml.titleElement].value ?? "untitled snippet",
                                                                 content: snippetElement[Constants.Xml.contentElement].value ?? ""))
                            snippetIndex += 1
                        }
                    folderIndex += 1
                    imported.append(folder)
                }
            snippetStore.importFolders(imported)
            folders.append(contentsOf: imported.map(SnippetFolderNode.init))
            outlineView.reloadData()
            folders.forEach { outlineView.expandItem($0) }
        } catch {
            NSSound.beep()
        }
    }

    @objc func exportSnippets() {
        let (xml, hasRemovedCharacters) = Self.exportedXML(of: snippetStore.folders())

        let panel = NSSavePanel()
        panel.accessoryView = nil
        panel.canSelectHiddenExtension = true
        panel.allowedContentTypes = [.xml]
        panel.allowsOtherFileTypes = false
        panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory())
        panel.nameFieldStringValue = "snippets"
        let returnCode = panel.runModal()

        if returnCode != NSApplication.ModalResponse.OK { return }

        guard let data = xml.data(using: .utf8) else { return }
        guard let url = panel.url else { return }

        do {
            try data.write(to: url, options: .atomic)
        } catch {
            NSSound.beep()
            return
        }
        if hasRemovedCharacters {
            NSAlert.showNotice(message: L10n.snippet, informative: L10n.snippetExportRemovedCharacters, for: window)
        }
    }

    /// 書き出す XML を作る（純粋関数）。
    /// - Returns: `hasRemovedCharacters` は、XML に書けない文字を除いたか
    static func exportedXML(of folders: [SnippetFolderRecord]) -> (xml: String, hasRemovedCharacters: Bool) {
        var hasRemovedCharacters = false
        func valid(_ text: String) -> String {
            let result = xmlText(text)
            if result != text { hasRemovedCharacters = true }
            return result
        }
        let xmlDocument = AEXMLDocument()
        let rootElement = xmlDocument.addChild(name: Constants.Xml.rootElement)
        for folder in folders {
            let folderElement = rootElement.addChild(name: Constants.Xml.folderElement)
            folderElement.addChild(name: Constants.Xml.titleElement, value: valid(folder.title))
            let snippetsElement = folderElement.addChild(name: Constants.Xml.snippetsElement)
            for snippet in folder.snippets {
                let snippetElement = snippetsElement.addChild(name: Constants.Xml.snippetElement)
                snippetElement.addChild(name: Constants.Xml.titleElement, value: valid(snippet.title))
                snippetElement.addChild(name: Constants.Xml.contentElement, value: valid(snippet.content))
            }
        }
        return (xmlDocument.xml, hasRemovedCharacters)
    }

    /// XML 1.0 で書けない制御文字を除く。1 つでも残っていると、書き出したファイル全体を読み込めなくなる
    static func xmlText(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: text.unicodeScalars.filter { scalar in
            switch scalar.value {
            case 0x09, 0x0A, 0x0D, 0x20...0xFFFD, 0x10000...: return true
            default: return false
            }
        })
        return String(scalars)
    }
}
