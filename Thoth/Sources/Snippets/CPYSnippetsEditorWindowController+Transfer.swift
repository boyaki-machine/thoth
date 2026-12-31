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
        let xmlDocument = AEXMLDocument()
        let rootElement = xmlDocument.addChild(name: Constants.Xml.rootElement)

        snippetStore.folders().forEach { folder in
            let folderElement = rootElement.addChild(name: Constants.Xml.folderElement)

            folderElement.addChild(name: Constants.Xml.titleElement, value: folder.title)

            let snippetsElement = folderElement.addChild(name: Constants.Xml.snippetsElement)
            folder.snippets
                .forEach { snippet in
                    let snippetElement = snippetsElement.addChild(name: Constants.Xml.snippetElement)
                    snippetElement.addChild(name: Constants.Xml.titleElement, value: snippet.title)
                    snippetElement.addChild(name: Constants.Xml.contentElement, value: snippet.content)
                }
        }

        let panel = NSSavePanel()
        panel.accessoryView = nil
        panel.canSelectHiddenExtension = true
        panel.allowedContentTypes = [.xml]
        panel.allowsOtherFileTypes = false
        panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory())
        panel.nameFieldStringValue = "snippets"
        let returnCode = panel.runModal()

        if returnCode != NSApplication.ModalResponse.OK { return }

        guard let data = xmlDocument.xml.data(using: String.Encoding.utf8) else { return }
        guard let url = panel.url else { return }

        do {
            try data.write(to: url, options: .atomic)
        } catch {
            NSSound.beep()
        }
    }
}
