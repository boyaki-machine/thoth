// swiftlint:disable all
// Generated using SwiftGen — https://github.com/SwiftGen/SwiftGen

import Foundation

// swiftlint:disable superfluous_disable_command file_length implicit_return prefer_self_in_static_references

// MARK: - Strings

// swiftlint:disable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:disable nesting type_body_length type_name vertical_whitespace_opening_braces
internal enum L10n {
  /// Add
  internal static let add = L10n.tr("Localizable", "Add", fallback: "Add")
  /// Add Item
  internal static let addSecureItem = L10n.tr("Localizable", "Add Secure Item", fallback: "Add Item")
  /// Add TOTP...
  internal static let addTOTP = L10n.tr("Localizable", "Add TOTP", fallback: "Add TOTP...")
  /// Are you sure want to delete this item?
  internal static let areYouSureWantToDeleteThisItem = L10n.tr("Localizable", "Are you sure want to delete this item?", fallback: "Are you sure want to delete this item?")
  /// Are you sure you want to delete this item?
  internal static let areYouSureWantToDeleteThisSecureItem = L10n.tr("Localizable", "Are you sure want to delete this secure item?", fallback: "Are you sure you want to delete this item?")
  /// Are you sure you want to clear your clipboard history?
  internal static let areYouSureYouWantToClearYourClipboardHistory = L10n.tr("Localizable", "Are you sure you want to clear your clipboard history?", fallback: "Are you sure you want to clear your clipboard history?")
  /// Save debug information
  internal static let betaDebugLog = L10n.tr("Localizable", "Beta Debug Log", fallback: "Save debug information")
  /// No debug information has been saved yet.
  internal static let betaDebugLogEmpty = L10n.tr("Localizable", "Beta Debug Log Empty", fallback: "No debug information has been saved yet.")
  /// Records only the steps of pasting and showing menus, with times, to ~/Library/Logs/Thoth/debug.log. Copied content, secure items and app names are never saved. Turning this off deletes the file.
  internal static let betaDebugLogNote = L10n.tr("Localizable", "Beta Debug Log Note", fallback: "Records only the steps of pasting and showing menus, with times, to ~/Library/Logs/Thoth/debug.log. Copied content, secure items and app names are never saved. Turning this off deletes the file.")
  /// Show
  internal static let betaDebugLogShow = L10n.tr("Localizable", "Beta Debug Log Show", fallback: "Show")
  /// 𓂀 Hieroglyphs
  internal static let betaLanguageHieroglyphs = L10n.tr("Localizable", "Beta Language Hieroglyphs", fallback: "𓂀 Hieroglyphs")
  /// Lingua Latina (Latin)
  internal static let betaLanguageLatin = L10n.tr("Localizable", "Beta Language Latin", fallback: "Lingua Latina (Latin)")
  /// The language change will take effect after restarting Thoth.
  internal static let betaLanguageRestartMessage = L10n.tr("Localizable", "Beta Language Restart Message", fallback: "The language change will take effect after restarting Thoth.")
  /// Restart Now
  internal static let betaLanguageRestartNow = L10n.tr("Localizable", "Beta Language Restart Now", fallback: "Restart Now")
  /// System Default
  internal static let betaLanguageSystemDefault = L10n.tr("Localizable", "Beta Language System Default", fallback: "System Default")
  /// Show the photo of the QR code you took with your smartphone to this Mac's camera.
  internal static let cameraQRDescription = L10n.tr("Localizable", "Camera QR Description", fallback: "Show the photo of the QR code you took with your smartphone to this Mac's camera.")
  /// Looking for a QR code…
  internal static let cameraQRGuide = L10n.tr("Localizable", "Camera QR Guide", fallback: "Looking for a QR code…")
  /// No camera is available on this Mac.
  internal static let cameraQRNoCamera = L10n.tr("Localizable", "Camera QR No Camera", fallback: "No camera is available on this Mac.")
  /// Open System Settings
  internal static let cameraQROpenSettings = L10n.tr("Localizable", "Camera QR Open Settings", fallback: "Open System Settings")
  /// Camera access is denied. Allow Thoth in System Settings > Privacy & Security > Camera.
  internal static let cameraQRPermissionDenied = L10n.tr("Localizable", "Camera QR Permission Denied", fallback: "Camera access is denied. Allow Thoth in System Settings > Privacy & Security > Camera.")
  /// Receive from Another Mac
  internal static let cameraQRTitle = L10n.tr("Localizable", "Camera QR Title", fallback: "Receive from Another Mac")
  /// This QR code is not a Thoth password QR.
  internal static let cameraQRWrongPayload = L10n.tr("Localizable", "Camera QR Wrong Payload", fallback: "This QR code is not a Thoth password QR.")
  /// Cancel
  internal static let cancel = L10n.tr("Localizable", "Cancel", fallback: "Cancel")
  /// Characters
  internal static let characterTypes = L10n.tr("Localizable", "Character Types", fallback: "Characters")
  /// Clear History
  internal static let clearHistory = L10n.tr("Localizable", "Clear History", fallback: "Clear History")
  /// Close
  internal static let close = L10n.tr("Localizable", "Close", fallback: "Close")
  /// Copied
  internal static let copied = L10n.tr("Localizable", "Copied", fallback: "Copied")
  /// Copy
  internal static let copyPassword = L10n.tr("Localizable", "Copy Password", fallback: "Copy")
  /// Choose…
  internal static let cryptoChoose = L10n.tr("Localizable", "Crypto Choose", fallback: "Choose…")
  /// Choose Another File…
  internal static let cryptoChooseNext = L10n.tr("Localizable", "Crypto Choose Next", fallback: "Choose Another File…")
  /// Copy
  internal static let cryptoCopyCommand = L10n.tr("Localizable", "Crypto Copy Command", fallback: "Copy")
  /// Decrypt
  internal static let cryptoDecrypt = L10n.tr("Localizable", "Crypto Decrypt", fallback: "Decrypt")
  /// Decrypting…
  internal static let cryptoDecrypting = L10n.tr("Localizable", "Crypto Decrypting", fallback: "Decrypting…")
  /// Encrypted
  internal static let cryptoDoneTitle = L10n.tr("Localizable", "Crypto Done Title", fallback: "Encrypted")
  /// Choose one item at a time.
  internal static let cryptoDropMultiple = L10n.tr("Localizable", "Crypto Drop Multiple", fallback: "Choose one item at a time.")
  /// You can also drop a file here
  internal static let cryptoDropNote = L10n.tr("Localizable", "Crypto Drop Note", fallback: "You can also drop a file here")
  /// You can choose one at a time
  internal static let cryptoDropNoteEmpty = L10n.tr("Localizable", "Crypto Drop Note Empty", fallback: "You can choose one at a time")
  /// This file is encrypted, so “Decrypt” was selected
  internal static let cryptoDropNoteEncrypted = L10n.tr("Localizable", "Crypto Drop Note Encrypted", fallback: "This file is encrypted, so “Decrypt” was selected")
  /// The contents are packed into one file
  internal static let cryptoDropNoteFolder = L10n.tr("Localizable", "Crypto Drop Note Folder", fallback: "The contents are packed into one file")
  /// Drop a file or folder here
  internal static let cryptoDropTitle = L10n.tr("Localizable", "Crypto Drop Title", fallback: "Drop a file or folder here")
  /// Encrypt
  internal static let cryptoEncrypt = L10n.tr("Localizable", "Crypto Encrypt", fallback: "Encrypt")
  /// Encrypting…
  internal static let cryptoEncrypting = L10n.tr("Localizable", "Crypto Encrypting", fallback: "Encrypting…")
  /// Enter a file name without “/”.
  internal static let cryptoErrorEmptyOutputName = L10n.tr("Localizable", "Crypto Error Empty Output Name", fallback: "Enter a file name without “/”.")
  /// Please enter a password.
  internal static let cryptoErrorEmptyPassword = L10n.tr("Localizable", "Crypto Error Empty Password", fallback: "Please enter a password.")
  /// Operation failed. Check the password or file and try again.
  internal static let cryptoErrorFailed = L10n.tr("Localizable", "Crypto Error Failed", fallback: "Operation failed. Check the password or file and try again.")
  /// Please choose a file or folder.
  internal static let cryptoErrorInputNotFound = L10n.tr("Localizable", "Crypto Error Input Not Found", fallback: "Please choose a file or folder.")
  /// A file with the same name already exists.
  internal static let cryptoErrorOutputExists = L10n.tr("Localizable", "Crypto Error Output Exists", fallback: "A file with the same name already exists.")
  /// Use fingerprint password
  internal static let cryptoFingerprint = L10n.tr("Localizable", "Crypto Fingerprint", fallback: "Use fingerprint password")
  /// Fingerprint password applied.
  internal static let cryptoFingerprintApplied = L10n.tr("Localizable", "Crypto Fingerprint Applied", fallback: "Fingerprint password applied.")
  /// Authentication failed.
  internal static let cryptoFingerprintFailed = L10n.tr("Localizable", "Crypto Fingerprint Failed", fallback: "Authentication failed.")
  /// Authenticate to use the fingerprint password
  internal static let cryptoFingerprintReason = L10n.tr("Localizable", "Crypto Fingerprint Reason", fallback: "Authenticate to use the fingerprint password")
  /// Password
  internal static let cryptoKey = L10n.tr("Localizable", "Crypto Key", fallback: "Password")
  /// Encryption password
  internal static let cryptoKeyPlaceholder = L10n.tr("Localizable", "Crypto Key Placeholder", fallback: "Encryption password")
  /// Manage Fingerprint Password…
  internal static let cryptoManageFingerprintPassword = L10n.tr("Localizable", "Crypto Manage Fingerprint Password", fallback: "Manage Fingerprint Password…")
  /// No fingerprint password is registered. Register one from the manager.
  internal static let cryptoNoFingerprintPassword = L10n.tr("Localizable", "Crypto No Fingerprint Password", fallback: "No fingerprint password is registered. Register one from the manager.")
  /// Save as
  internal static let cryptoOutputName = L10n.tr("Localizable", "Crypto Output Name", fallback: "Save as")
  /// Filled in when you choose a file
  internal static let cryptoOutputNamePlaceholder = L10n.tr("Localizable", "Crypto Output Name Placeholder", fallback: "Filled in when you choose a file")
  /// Received. Press “Register / Update” to save it on this Mac.
  internal static let cryptoQRScanned = L10n.tr("Localizable", "Crypto QR Scanned", fallback: "Received. Press “Register / Update” to save it on this Mac.")
  /// Command to decrypt without Thoth
  internal static let cryptoRecoveryTitle = L10n.tr("Localizable", "Crypto Recovery Title", fallback: "Command to decrypt without Thoth")
  /// Register / Update
  internal static let cryptoRegisterUpdate = L10n.tr("Localizable", "Crypto Register Update", fallback: "Register / Update")
  /// Show in Finder
  internal static let cryptoRevealInFinder = L10n.tr("Localizable", "Crypto Reveal In Finder", fallback: "Show in Finder")
  /// Delete Item
  internal static let deleteItem = L10n.tr("Localizable", "Delete Item", fallback: "Delete Item")
  /// Delete Item
  internal static let deleteSecureItem = L10n.tr("Localizable", "Delete Secure Item", fallback: "Delete Item")
  /// Don't Launch
  internal static let donTLaunch = L10n.tr("Localizable", "Don't Launch", fallback: "Don't Launch")
  /// Arrange for easy typing
  internal static let easyToTypePassword = L10n.tr("Localizable", "Easy To Type Password", fallback: "Arrange for easy typing")
  /// Edit Snippets...
  internal static let editSnippets = L10n.tr("Localizable", "Edit Snippets", fallback: "Edit Snippets...")
  /// Encrypt / Decrypt
  internal static let encryptDecrypt = L10n.tr("Localizable", "Encrypt Decrypt", fallback: "Encrypt / Decrypt")
  /// Copy history cannot be recorded because there is no encryption key. Thoth will restart to generate the encryption key.
  internal static let encryptionKeyMissingMessage = L10n.tr("Localizable", "Encryption Key Missing Message", fallback: "Copy history cannot be recorded because there is no encryption key. Thoth will restart to generate the encryption key.")
  /// Restart
  internal static let encryptionKeyMissingRestart = L10n.tr("Localizable", "Encryption Key Missing Restart", fallback: "Restart")
  /// Export...
  internal static let exportSecureItems = L10n.tr("Localizable", "Export Secure Items", fallback: "Export...")
  /// The encrypted file has been saved. You will need the password to open it.
  internal static let exportedSecureItems = L10n.tr("Localizable", "Exported Secure Items", fallback: "The encrypted file has been saved. You will need the password to open it.")
  /// Generate Password…
  internal static let fingerprintGenerate = L10n.tr("Localizable", "Fingerprint Generate", fallback: "Generate Password…")
  /// Manage Fingerprint Password
  internal static let fingerprintTitle = L10n.tr("Localizable", "Fingerprint Title", fallback: "Manage Fingerprint Password")
  /// Generate Password
  internal static let generateNewPassword = L10n.tr("Localizable", "Generate New Password", fallback: "Generate Password")
  /// History
  internal static let history = L10n.tr("Localizable", "History", fallback: "History")
  /// Search...
  internal static let historySearch = L10n.tr("Localizable", "History Search", fallback: "Search...")
  /// Search history...
  internal static let historySearchPlaceholder = L10n.tr("Localizable", "History Search Placeholder", fallback: "Search history...")
  /// Import...
  internal static let importSecureItems = L10n.tr("Localizable", "Import Secure Items", fallback: "Import...")
  /// Imported %d item(s).
  internal static func importedSecureItemsFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Imported Secure Items Format", p1, fallback: "Imported %d item(s).")
  }
  /// Close
  internal static let keyGuideClose = L10n.tr("Localizable", "Key Guide Close", fallback: "Close")
  /// Move
  internal static let keyGuideMove = L10n.tr("Localizable", "Key Guide Move", fallback: "Move")
  /// Open
  internal static let keyGuideOpen = L10n.tr("Localizable", "Key Guide Open", fallback: "Open")
  /// Paste
  internal static let keyGuidePaste = L10n.tr("Localizable", "Key Guide Paste", fallback: "Paste")
  /// Launch on system startup
  internal static let launchOnSystemStartup = L10n.tr("Localizable", "Launch on system startup", fallback: "Launch on system startup")
  /// Launch Thoth on system startup?
  internal static let launchThothOnSystemStartup = L10n.tr("Localizable", "Launch Thoth on system startup?", fallback: "Launch Thoth on system startup?")
  /// The clipboard history and snippets from v1.4.x or earlier have not been migrated yet, and this version can no longer read them. Nothing is written to disk while this app runs, and the old data is left as it is. Start Thoth v1.6.2 once to migrate the data, then update to this version again.
  internal static let libraryLegacyDataNotMigratedMessage = L10n.tr("Localizable", "Library Legacy Data Not Migrated Message", fallback: "The clipboard history and snippets from v1.4.x or earlier have not been migrated yet, and this version can no longer read them. Nothing is written to disk while this app runs, and the old data is left as it is. Start Thoth v1.6.2 once to migrate the data, then update to this version again.")
  /// Previous Data Has Not Been Migrated
  internal static let libraryLegacyDataNotMigratedTitle = L10n.tr("Localizable", "Library Legacy Data Not Migrated Title", fallback: "Previous Data Has Not Been Migrated")
  /// Thoth could not read its encryption key, so nothing is written to disk during this session: clipboard history is kept in memory only, and snippets cannot be shown or edited. Your saved data is left untouched. Unlock your login keychain (or allow access when asked) and start Thoth again.
  internal static let libraryUnavailableMessage = L10n.tr("Localizable", "Library Unavailable Message", fallback: "Thoth could not read its encryption key, so nothing is written to disk during this session: clipboard history is kept in memory only, and snippets cannot be shown or edited. Your saved data is left untouched. Unlock your login keychain (or allow access when asked) and start Thoth again.")
  /// Encryption key unavailable
  internal static let libraryUnavailableTitle = L10n.tr("Localizable", "Library Unavailable Title", fallback: "Encryption key unavailable")
  /// New Item
  internal static let newSecureItemTitle = L10n.tr("Localizable", "New Secure Item Title", fallback: "New Item")
  /// Add New Items Only
  internal static let onePasswordAddNewOnly = L10n.tr("Localizable", "OnePassword Add New Only", fallback: "Add New Items Only")
  /// Archived
  internal static let onePasswordArchived = L10n.tr("Localizable", "OnePassword Archived", fallback: "Archived")
  /// Attachment
  internal static let onePasswordAttachment = L10n.tr("Localizable", "OnePassword Attachment", fallback: "Attachment")
  /// 1Password Attachments
  internal static let onePasswordAttachmentsFolder = L10n.tr("Localizable", "OnePassword Attachments Folder", fallback: "1Password Attachments")
  /// Category
  internal static let onePasswordCategory = L10n.tr("Localizable", "OnePassword Category", fallback: "Category")
  /// The .1pux file is not encrypted. Delete it after checking the imported items.
  internal static let onePasswordDeleteExportFile = L10n.tr("Localizable", "OnePassword Delete Export File", fallback: "The .1pux file is not encrypted. Delete it after checking the imported items.")
  /// %d item(s) in this file have already been imported. Update them with the contents of this file? Fields you added in Thoth are kept.
  internal static func onePasswordExistingItemsFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "OnePassword Existing Items Format", p1, fallback: "%d item(s) in this file have already been imported. Update them with the contents of this file? Fields you added in Thoth are kept.")
  }
  /// Import from 1Password
  internal static let onePasswordImportTitle = L10n.tr("Localizable", "OnePassword Import Title", fallback: "Import from 1Password")
  /// This file could not be read as a 1Password export (.1pux).
  internal static let onePasswordInvalidFile = L10n.tr("Localizable", "OnePassword Invalid File", fallback: "This file could not be read as a 1Password export (.1pux).")
  /// %d attachment(s) were not included in the export file. Only their names were imported.
  internal static func onePasswordMissingAttachmentsFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "OnePassword Missing Attachments Format", p1, fallback: "%d attachment(s) were not included in the export file. Only their names were imported.")
  }
  /// 1Password export files do not include passkeys. Before you cancel 1Password, register new passkeys elsewhere, such as in the Passwords app, on the sites that use them.
  internal static let onePasswordPasskeysNotIncluded = L10n.tr("Localizable", "OnePassword Passkeys Not Included", fallback: "1Password export files do not include passkeys. Before you cancel 1Password, register new passkeys elsewhere, such as in the Passwords app, on the sites that use them.")
  /// Password History
  internal static let onePasswordPasswordHistory = L10n.tr("Localizable", "OnePassword Password History", fallback: "Password History")
  /// Reading the file...
  internal static let onePasswordReading = L10n.tr("Localizable", "OnePassword Reading", fallback: "Reading the file...")
  /// %d attachment(s) were encrypted and saved. They are in the Attachments section of each item.
  internal static func onePasswordSavedAttachmentsFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "OnePassword Saved Attachments Format", p1, fallback: "%d attachment(s) were encrypted and saved. They are in the Attachments section of each item.")
  }
  /// Encrypting and saving the attachments...
  internal static let onePasswordSavingAttachments = L10n.tr("Localizable", "OnePassword Saving Attachments", fallback: "Encrypting and saving the attachments...")
  /// State
  internal static let onePasswordState = L10n.tr("Localizable", "OnePassword State", fallback: "State")
  /// Tags
  internal static let onePasswordTags = L10n.tr("Localizable", "OnePassword Tags", fallback: "Tags")
  /// %d item(s) could not be read.
  internal static func onePasswordUnreadableItemsFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "OnePassword Unreadable Items Format", p1, fallback: "%d item(s) could not be read.")
  }
  /// Update Them Too
  internal static let onePasswordUpdateExisting = L10n.tr("Localizable", "OnePassword Update Existing", fallback: "Update Them Too")
  /// Username
  internal static let onePasswordUsername = L10n.tr("Localizable", "OnePassword Username", fallback: "Username")
  /// Vault
  internal static let onePasswordVault = L10n.tr("Localizable", "OnePassword Vault", fallback: "Vault")
  /// Open Secure Info...
  internal static let openSecureInfo = L10n.tr("Localizable", "Open Secure Info", fallback: "Open Secure Info...")
  /// Digits
  internal static let passwordDigits = L10n.tr("Localizable", "Password Digits", fallback: "Digits")
  /// Mix upper and lower case
  internal static let passwordDistinguishCase = L10n.tr("Localizable", "Password Distinguish Case", fallback: "Mix upper and lower case")
  /// Password Generator
  internal static let passwordGenerator = L10n.tr("Localizable", "Password Generator", fallback: "Password Generator")
  /// Length
  internal static let passwordLength = L10n.tr("Localizable", "Password Length", fallback: "Length")
  /// Letters
  internal static let passwordLetters = L10n.tr("Localizable", "Password Letters", fallback: "Letters")
  /// Generate again
  internal static let passwordRegenerate = L10n.tr("Localizable", "Password Regenerate", fallback: "Generate again")
  /// Symbols
  internal static let passwordSymbols = L10n.tr("Localizable", "Password Symbols", fallback: "Symbols")
  /// The value you choose still goes to the clipboard, so you can paste it by pressing ⌘V yourself.
  internal static let permissionGuideDeclineAnswer = L10n.tr("Localizable", "Permission Guide Decline Answer", fallback: "The value you choose still goes to the clipboard, so you can paste it by pressing ⌘V yourself.")
  /// What if I do not allow it?
  internal static let permissionGuideDeclineQuestion = L10n.tr("Localizable", "Permission Guide Decline Question", fallback: "What if I do not allow it?")
  /// Later
  internal static let permissionGuideLater = L10n.tr("Localizable", "Permission Guide Later", fallback: "Later")
  /// Yes. In step 3, press “Choose Apps” and add the apps you use. For apps set to “Ask First”, macOS asks when you paste, and your permission lasts until the next day.
  internal static let permissionGuideLimitAnswer = L10n.tr("Localizable", "Permission Guide Limit Answer", fallback: "Yes. In step 3, press “Choose Apps” and add the apps you use. For apps set to “Ask First”, macOS asks when you paste, and your permission lasts until the next day.")
  /// Can I limit it to the apps I use?
  internal static let permissionGuideLimitQuestion = L10n.tr("Localizable", "Permission Guide Limit Question", fallback: "Can I limit it to the apps I use?")
  /// The value you chose is on the clipboard. You can paste it now by pressing ⌘V yourself (secure items are cleared after about 30 seconds).
  internal static let permissionGuideManualPaste = L10n.tr("Localizable", "Permission Guide Manual Paste", fallback: "The value you chose is on the clipboard. You can paste it now by pressing ⌘V yourself (secure items are cleared after about 30 seconds).")
  /// Open System Settings
  internal static let permissionGuideOpenSettings = L10n.tr("Localizable", "Permission Guide Open Settings", fallback: "Open System Settings")
  /// Could not paste: permission is needed
  internal static let permissionGuidePasteBlockedTitle = L10n.tr("Localizable", "Permission Guide Paste Blocked Title", fallback: "Could not paste: permission is needed")
  /// Thoth pastes the history, snippets, and passwords you choose into the app you are using. macOS needs your permission for this.
  internal static let permissionGuidePurpose = L10n.tr("Localizable", "Permission Guide Purpose", fallback: "Thoth pastes the history, snippets, and passwords you choose into the app you are using. macOS needs your permission for this.")
  /// ✓ Done. Thoth can paste into any app.
  internal static let permissionGuideStatusAllApps = L10n.tr("Localizable", "Permission Guide Status All Apps", fallback: "✓ Done. Thoth can paste into any app.")
  /// ✓ Done. Thoth can paste into the apps you chose.
  internal static let permissionGuideStatusChosenApps = L10n.tr("Localizable", "Permission Guide Status Chosen Apps", fallback: "✓ Done. Thoth can paste into the apps you chose.")
  /// Not allowed yet. This changes automatically when you finish.
  internal static let permissionGuideStatusWaiting = L10n.tr("Localizable", "Permission Guide Status Waiting", fallback: "Not allowed yet. This changes automatically when you finish.")
  /// Press “+” below the list and choose %1$@. (If an old %1$@ is already listed, remove it with “−” first.)
  internal static func permissionGuideStepAdd(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Permission Guide Step Add", String(describing: p1), fallback: "Press “+” below the list and choose %1$@. (If an old %1$@ is already listed, remove it with “−” first.)")
  }
  /// Press “OK” for every item, then “Allow System & App Protection Override”. Enter your password if asked.
  internal static let permissionGuideStepConfirm = L10n.tr("Localizable", "Permission Guide Step Confirm", fallback: "Press “OK” for every item, then “Allow System & App Protection Override”. Enter your password if asked.")
  /// Press “Open System Settings” below. “System & App Protection Override” opens.
  internal static let permissionGuideStepOpen = L10n.tr("Localizable", "Permission Guide Step Open", fallback: "Press “Open System Settings” below. “System & App Protection Override” opens.")
  /// Press “Open System Settings” below and open Privacy & Security > Accessibility.
  internal static let permissionGuideStepOpenLegacy = L10n.tr("Localizable", "Permission Guide Step Open Legacy", fallback: "Press “Open System Settings” below and open Privacy & Security > Accessibility.")
  /// Press “Override System Protections” on the left (recommended). Thoth can then paste into any app.
  internal static let permissionGuideStepOverride = L10n.tr("Localizable", "Permission Guide Step Override", fallback: "Press “Override System Protections” on the left (recommended). Thoth can then paste into any app.")
  /// Turn on %@ in the list. Enter your password if asked.
  internal static func permissionGuideStepTurnOnLegacy(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Permission Guide Step Turn On Legacy", String(describing: p1), fallback: "Turn on %@ in the list. Enter your password if asked.")
  }
  /// Pasting into “%@” is now allowed
  internal static func permissionGuideTargetAllowedTitle(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Permission Guide Target Allowed Title", String(describing: p1), fallback: "Pasting into “%@” is now allowed")
  }
  /// %@ is set to paste only into the apps you chose, and this app is not one of them.
  internal static func permissionGuideTargetMessage(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Permission Guide Target Message", String(describing: p1), fallback: "%@ is set to paste only into the apps you chose, and this app is not one of them.")
  }
  /// To stop choosing apps one by one: remove %@ with “−” in System Settings, add it again with “+”, and press “Override System Protections”.
  internal static func permissionGuideTargetNoteAllApps(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Permission Guide Target Note All Apps", String(describing: p1), fallback: "To stop choosing apps one by one: remove %@ with “−” in System Settings, add it again with “+”, and press “Override System Protections”.")
  }
  /// Press ⓘ next to %1$@, allow “%2$@”, and press “Done”. (Add the app if it is not in the list)
  internal static func permissionGuideTargetStepAdd(_ p1: Any, _ p2: Any) -> String {
    return L10n.tr("Localizable", "Permission Guide Target Step Add", String(describing: p1), String(describing: p2), fallback: "Press ⓘ next to %1$@, allow “%2$@”, and press “Done”. (Add the app if it is not in the list)")
  }
  /// Pasting into “%@” is not allowed yet
  internal static func permissionGuideTargetTitle(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Permission Guide Target Title", String(describing: p1), fallback: "Pasting into “%@” is not allowed yet")
  }
  /// Set up pasting
  internal static let permissionGuideTitle = L10n.tr("Localizable", "Permission Guide Title", fallback: "Set up pasting")
  /// this app
  internal static let permissionGuideUnknownApp = L10n.tr("Localizable", "Permission Guide Unknown App", fallback: "this app")
  /// It sends ⌘V and keystrokes, checks which app will receive them, and uses the h/j/k/l keys while the snippet menu is open. It does not read your photos, messages, or browsing history, record your keystrokes, or send anything over the internet.
  internal static let permissionGuideUseAnswer = L10n.tr("Localizable", "Permission Guide Use Answer", fallback: "It sends ⌘V and keystrokes, checks which app will receive them, and uses the h/j/k/l keys while the snippet menu is open. It does not read your photos, messages, or browsing history, record your keystrokes, or send anything over the internet.")
  /// What does Thoth do with this permission?
  internal static let permissionGuideUseQuestion = L10n.tr("Localizable", "Permission Guide Use Question", fallback: "What does Thoth do with this permission?")
  /// Thoth needs it to paste into any app. macOS has no setting that allows only pasting, so the warning lists everything this permission makes possible. You cannot continue with only some of the items.
  internal static let permissionGuideWhyAnswer = L10n.tr("Localizable", "Permission Guide Why Answer", fallback: "Thoth needs it to paste into any app. macOS has no setting that allows only pasting, so the warning lists everything this permission makes possible. You cannot continue with only some of the items.")
  /// Why do I have to press “OK” for everything?
  internal static let permissionGuideWhyQuestion = L10n.tr("Localizable", "Permission Guide Why Question", fallback: "Why do I have to press “OK” for everything?")
  /// Please fill in the contents of the snippet
  internal static let pleaseFillInTheContentsOfTheSnippet = L10n.tr("Localizable", "Please fill in the contents of the snippet", fallback: "Please fill in the contents of the snippet")
  /// About Thoth
  internal static let prefAbout = L10n.tr("Localizable", "Pref About", fallback: "About Thoth")
  /// Appearance
  internal static let prefAppearance = L10n.tr("Localizable", "Pref Appearance", fallback: "Appearance")
  /// Behavior
  internal static let prefBehavior = L10n.tr("Localizable", "Pref Behavior", fallback: "Behavior")
  /// Beta
  internal static let prefBeta = L10n.tr("Localizable", "Pref Beta", fallback: "Beta")
  /// These settings may not carry over when Thoth is updated.
  internal static let prefBetaNote = L10n.tr("Localizable", "Pref Beta Note", fallback: "These settings may not carry over when Thoth is updated.")
  /// Clearing history
  internal static let prefClearSection = L10n.tr("Localizable", "Pref Clear Section", fallback: "Clearing history")
  /// Confirm before clearing
  internal static let prefConfirmClear = L10n.tr("Localizable", "Pref Confirm Clear", fallback: "Confirm before clearing")
  /// Delete from history
  internal static let prefDeleteHistory = L10n.tr("Localizable", "Pref Delete History", fallback: "Delete from history")
  /// Display language
  internal static let prefDisplayLanguage = L10n.tr("Localizable", "Pref Display Language", fallback: "Display language")
  /// When the same content is copied again
  internal static let prefDuplicate = L10n.tr("Localizable", "Pref Duplicate", fallback: "When the same content is copied again")
  /// Do not record
  internal static let prefDuplicateIgnore = L10n.tr("Localizable", "Pref Duplicate Ignore", fallback: "Do not record")
  /// Keep both
  internal static let prefDuplicateKeepBoth = L10n.tr("Localizable", "Pref Duplicate Keep Both", fallback: "Keep both")
  /// Move to top
  internal static let prefDuplicateMoveToTop = L10n.tr("Localizable", "Pref Duplicate Move To Top", fallback: "Move to top")
  /// Excluded Apps
  internal static let prefExclude = L10n.tr("Localizable", "Pref Exclude", fallback: "Excluded Apps")
  /// Content copied in these apps is not kept in history.
  internal static let prefExcludeNote = L10n.tr("Localizable", "Pref Exclude Note", fallback: "Content copied in these apps is not kept in history.")
  /// Remove
  internal static let prefExcludeRemove = L10n.tr("Localizable", "Pref Exclude Remove", fallback: "Remove")
  /// General
  internal static let prefGeneral = L10n.tr("Localizable", "Pref General", fallback: "General")
  /// Keys that work in any app
  internal static let prefGlobalKeys = L10n.tr("Localizable", "Pref Global Keys", fallback: "Keys that work in any app")
  /// Items per group
  internal static let prefGroupItems = L10n.tr("Localizable", "Pref Group Items", fallback: "Items per group")
  /// Sort by
  internal static let prefHistoryOrder = L10n.tr("Localizable", "Pref History Order", fallback: "Sort by")
  /// Number of items to keep
  internal static let prefHistorySize = L10n.tr("Localizable", "Pref History Size", fallback: "Number of items to keep")
  /// Filled
  internal static let prefIconFilled = L10n.tr("Localizable", "Pref Icon Filled", fallback: "Filled")
  /// None
  internal static let prefIconNone = L10n.tr("Localizable", "Pref Icon None", fallback: "None")
  /// Outline
  internal static let prefIconOutline = L10n.tr("Localizable", "Pref Icon Outline", fallback: "Outline")
  /// Items shown without grouping
  internal static let prefInlineItems = L10n.tr("Localizable", "Pref Inline Items", fallback: "Items shown without grouping")
  /// For investigation
  internal static let prefInvestigation = L10n.tr("Localizable", "Pref Investigation", fallback: "For investigation")
  /// Main menu
  internal static let prefKeyMain = L10n.tr("Localizable", "Pref Key Main", fallback: "Main menu")
  /// Secure menu
  internal static let prefKeySecure = L10n.tr("Localizable", "Pref Key Secure", fallback: "Secure menu")
  /// ⌘F Choose file   ⌘E Encrypt   ⌘D Decrypt   ⌘T Touch ID
  internal static let prefKeysCrypto = L10n.tr("Localizable", "Pref Keys Crypto", fallback: "⌘F Choose file   ⌘E Encrypt   ⌘D Decrypt   ⌘T Touch ID")
  /// Hold ⌘ in a window to see its keys on the buttons. Keys for snippet folders are set in the snippet editor.
  internal static let prefKeysHint = L10n.tr("Localizable", "Pref Keys Hint", fallback: "Hold ⌘ in a window to see its keys on the buttons. Keys for snippet folders are set in the snippet editor.")
  /// ↑↓ Move   → Open   ⏎ Paste   / Search
  internal static let prefKeysMenu = L10n.tr("Localizable", "Pref Keys Menu", fallback: "↑↓ Move   → Open   ⏎ Paste   / Search")
  /// ⏎ Regenerate   ⌘C Copy   ⌘K Give to another Mac
  internal static let prefKeysPassword = L10n.tr("Localizable", "Pref Keys Password", fallback: "⏎ Regenerate   ⌘C Copy   ⌘K Give to another Mac")
  /// ⌘1–9 Copy   ⌘Y Show   ⌘N Add   ⇧⌘N Add field   ⌘F Search
  internal static let prefKeysSecure = L10n.tr("Localizable", "Pref Keys Secure", fallback: "⌘1–9 Copy   ⌘Y Show   ⌘N Add   ⇧⌘N Add field   ⌘F Search")
  /// ⌘N Add   ⇧⌘N Add folder   ⌘⌫ Delete
  internal static let prefKeysSnippet = L10n.tr("Localizable", "Pref Keys Snippet", fallback: "⌘N Add   ⇧⌘N Add folder   ⌘⌫ Delete")
  /// Language
  internal static let prefLanguage = L10n.tr("Localizable", "Pref Language", fallback: "Language")
  /// Launch at login
  internal static let prefLaunchAtLogin = L10n.tr("Localizable", "Pref Launch At Login", fallback: "Launch at login")
  /// Links
  internal static let prefLinks = L10n.tr("Localizable", "Pref Links", fallback: "Links")
  /// List
  internal static let prefList = L10n.tr("Localizable", "Pref List", fallback: "List")
  /// Show numbers
  internal static let prefMarkNumbers = L10n.tr("Localizable", "Pref Mark Numbers", fallback: "Show numbers")
  /// Menu
  internal static let prefMenu = L10n.tr("Localizable", "Pref Menu", fallback: "Menu")
  /// Change what happens by holding a key while choosing
  internal static let prefModifierActions = L10n.tr("Localizable", "Pref Modifier Actions", fallback: "Change what happens by holding a key while choosing")
  /// Numbers and icons
  internal static let prefNumbersAndIcons = L10n.tr("Localizable", "Pref Numbers And Icons", fallback: "Numbers and icons")
  /// Choose with number keys
  internal static let prefNumericKeys = L10n.tr("Localizable", "Pref Numeric Keys", fallback: "Choose with number keys")
  /// Copied order
  internal static let prefOrderCreated = L10n.tr("Localizable", "Pref Order Created", fallback: "Copied order")
  /// Last used
  internal static let prefOrderLastUsed = L10n.tr("Localizable", "Pref Order Last Used", fallback: "Last used")
  /// Original Clipy repository
  internal static let prefOriginalRepository = L10n.tr("Localizable", "Pref Original Repository", fallback: "Original Clipy repository")
  /// Paste right after choosing
  internal static let prefPasteAfterSelection = L10n.tr("Localizable", "Pref Paste After Selection", fallback: "Paste right after choosing")
  /// When off, the item is only placed on the clipboard
  internal static let prefPasteAfterSelectionNote = L10n.tr("Localizable", "Pref Paste After Selection Note", fallback: "When off, the item is only placed on the clipboard")
  /// Paste, then delete from history
  internal static let prefPasteAndDelete = L10n.tr("Localizable", "Pref Paste And Delete", fallback: "Paste, then delete from history")
  /// Paste without formatting
  internal static let prefPastePlain = L10n.tr("Localizable", "Pref Paste Plain", fallback: "Paste without formatting")
  /// Preview
  internal static let prefPreview = L10n.tr("Localizable", "Pref Preview", fallback: "Preview")
  /// Gratitude to Clipy
  internal static let prefRespect = L10n.tr("Localizable", "Pref Respect", fallback: "Gratitude to Clipy")
  /// Save screenshots to history
  internal static let prefSaveScreenshots = L10n.tr("Localizable", "Pref Save Screenshots", fallback: "Save screenshots to history")
  /// Screenshots
  internal static let prefScreenshot = L10n.tr("Localizable", "Pref Screenshot", fallback: "Screenshots")
  /// Secure Info
  internal static let prefSecureInfo = L10n.tr("Localizable", "Pref Secure Info", fallback: "Secure Info")
  /// Shortcuts
  internal static let prefShortcuts = L10n.tr("Localizable", "Pref Shortcuts", fallback: "Shortcuts")
  /// Show "Clear History" in the menu
  internal static let prefShowClearItem = L10n.tr("Localizable", "Pref Show Clear Item", fallback: "Show \"Clear History\" in the menu")
  /// Show color for color codes
  internal static let prefShowColor = L10n.tr("Localizable", "Pref Show Color", fallback: "Show color for color codes")
  /// Show icons
  internal static let prefShowIcons = L10n.tr("Localizable", "Pref Show Icons", fallback: "Show icons")
  /// Show images
  internal static let prefShowImage = L10n.tr("Localizable", "Pref Show Image", fallback: "Show images")
  /// Show tool tips
  internal static let prefShowToolTip = L10n.tr("Localizable", "Pref Show Tool Tip", fallback: "Show tool tips")
  /// Start numbers at 0
  internal static let prefStartWithZero = L10n.tr("Localizable", "Pref Start With Zero", fallback: "Start numbers at 0")
  /// Menu bar icon
  internal static let prefStatusIcon = L10n.tr("Localizable", "Pref Status Icon", fallback: "Menu bar icon")
  /// Storage
  internal static let prefStorage = L10n.tr("Localizable", "Pref Storage", fallback: "Storage")
  /// Types to keep
  internal static let prefStoreTypes = L10n.tr("Localizable", "Pref Store Types", fallback: "Types to keep")
  /// Characters shown per item
  internal static let prefTitleLength = L10n.tr("Localizable", "Pref Title Length", fallback: "Characters shown per item")
  /// File names
  internal static let prefTypeFilenames = L10n.tr("Localizable", "Pref Type Filenames", fallback: "File names")
  /// Images
  internal static let prefTypeImage = L10n.tr("Localizable", "Pref Type Image", fallback: "Images")
  /// Rich Text (RTF)
  internal static let prefTypeRTF = L10n.tr("Localizable", "Pref Type RTF", fallback: "Rich Text (RTF)")
  /// Rich Text with attachments (RTFD)
  internal static let prefTypeRTFD = L10n.tr("Localizable", "Pref Type RTFD", fallback: "Rich Text with attachments (RTFD)")
  /// Text
  internal static let prefTypeText = L10n.tr("Localizable", "Pref Type Text", fallback: "Text")
  /// chars
  internal static let prefUnitChars = L10n.tr("Localizable", "Pref Unit Chars", fallback: "chars")
  /// items
  internal static let prefUnitItems = L10n.tr("Localizable", "Pref Unit Items", fallback: "items")
  /// Version %@
  internal static func prefVersionFormat(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Pref Version Format", String(describing: p1), fallback: "Version %@")
  }
  /// Keys inside each window (cannot be changed)
  internal static let prefWindowKeys = L10n.tr("Localizable", "Pref Window Keys", fallback: "Keys inside each window (cannot be changed)")
  /// Preferences
  internal static let prefWindowTitle = L10n.tr("Localizable", "Pref Window Title", fallback: "Preferences")
  /// Preferences...
  internal static let preferences = L10n.tr("Localizable", "Preferences", fallback: "Preferences...")
  /// Quit Thoth
  internal static let quitThoth = L10n.tr("Localizable", "Quit Thoth", fallback: "Quit Thoth")
  /// Copy History
  internal static let sectionCopyHistory = L10n.tr("Localizable", "Section Copy History", fallback: "Copy History")
  /// Settings
  internal static let sectionSettings = L10n.tr("Localizable", "Section Settings", fallback: "Settings")
  /// Attach
  internal static let secureAttachmentAttach = L10n.tr("Localizable", "Secure Attachment Attach", fallback: "Attach")
  /// Change...
  internal static let secureAttachmentChange = L10n.tr("Localizable", "Secure Attachment Change", fallback: "Change...")
  /// Delete Attachment
  internal static let secureAttachmentDelete = L10n.tr("Localizable", "Secure Attachment Delete", fallback: "Delete Attachment")
  /// Download...
  internal static let secureAttachmentDownload = L10n.tr("Localizable", "Secure Attachment Download", fallback: "Download...")
  /// Drag to the Finder to download
  internal static let secureAttachmentDragHint = L10n.tr("Localizable", "Secure Attachment Drag Hint", fallback: "Drag to the Finder to download")
  /// Edit Memo
  internal static let secureAttachmentEditNote = L10n.tr("Localizable", "Secure Attachment Edit Note", fallback: "Edit Memo")
  /// The attached file was not found in the attachment folder.
  internal static let secureAttachmentFileNotFound = L10n.tr("Localizable", "Secure Attachment File Not Found", fallback: "The attached file was not found in the attachment folder.")
  /// Location
  internal static let secureAttachmentFolder = L10n.tr("Localizable", "Secure Attachment Folder", fallback: "Location")
  /// Change Attachment Location
  internal static let secureAttachmentFolderChange = L10n.tr("Localizable", "Secure Attachment Folder Change", fallback: "Change Attachment Location")
  /// A folder named “%@” is created in the location you choose, and encrypted attachments are stored in it.
  internal static func secureAttachmentFolderChooseFormat(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Secure Attachment Folder Choose Format", String(describing: p1), fallback: "A folder named “%@” is created in the location you choose, and encrypted attachments are stored in it.")
  }
  /// Move
  internal static let secureAttachmentFolderMove = L10n.tr("Localizable", "Secure Attachment Folder Move", fallback: "Move")
  /// %d attachment(s) will be moved to the new location. Files in the previous location are deleted after the copies are verified.
  internal static func secureAttachmentFolderMoveFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Attachment Folder Move Format", p1, fallback: "%d attachment(s) will be moved to the new location. Files in the previous location are deleted after the copies are verified.")
  }
  /// The attachment folder was not found. Check that the disk is connected and the folder has not been moved.
  internal static let secureAttachmentFolderNotFound = L10n.tr("Localizable", "Secure Attachment Folder Not Found", fallback: "The attachment folder was not found. Check that the disk is connected and the folder has not been moved.")
  /// Switch Without Moving
  internal static let secureAttachmentFolderSwitchOnly = L10n.tr("Localizable", "Secure Attachment Folder Switch Only", fallback: "Switch Without Moving")
  /// This folder is synced, for example by iCloud Drive. The files are encrypted, but they are also stored on the sync server.
  internal static let secureAttachmentFolderSynced = L10n.tr("Localizable", "Secure Attachment Folder Synced", fallback: "This folder is synced, for example by iCloud Drive. The files are encrypted, but they are also stored on the sync server.")
  /// Use This Location
  internal static let secureAttachmentFolderUse = L10n.tr("Localizable", "Secure Attachment Folder Use", fallback: "Use This Location")
  /// Not found
  internal static let secureAttachmentMissing = L10n.tr("Localizable", "Secure Attachment Missing", fallback: "Not found")
  /// File Name
  internal static let secureAttachmentName = L10n.tr("Localizable", "Secure Attachment Name", fallback: "File Name")
  /// Folders cannot be attached. Combine the contents into a single file, such as a ZIP archive, first.
  internal static let secureAttachmentNotRegularFile = L10n.tr("Localizable", "Secure Attachment Not Regular File", fallback: "Folders cannot be attached. Combine the contents into a single file, such as a ZIP archive, first.")
  /// Could not be saved. Check that the item has not been changed or deleted, then attach the file again.
  internal static let secureAttachmentNotSaved = L10n.tr("Localizable", "Secure Attachment Not Saved", fallback: "Could not be saved. Check that the item has not been changed or deleted, then attach the file again.")
  /// Add a memo
  internal static let secureAttachmentNotePlaceholder = L10n.tr("Localizable", "Secure Attachment Note Placeholder", fallback: "Add a memo")
  /// Let Thoth create one (40 characters, recommended)
  internal static let secureAttachmentPasswordAutomatic = L10n.tr("Localizable", "Secure Attachment Password Automatic", fallback: "Let Thoth create one (40 characters, recommended)")
  /// Change Password
  internal static let secureAttachmentPasswordChange = L10n.tr("Localizable", "Secure Attachment Password Change", fallback: "Change Password")
  /// Older copies, such as those in backups, keep the previous password.
  internal static let secureAttachmentPasswordChangeNote = L10n.tr("Localizable", "Secure Attachment Password Change Note", fallback: "Older copies, such as those in backups, keep the previous password.")
  /// Use uppercase and lowercase letters, numbers and symbols.
  internal static let secureAttachmentPasswordKinds = L10n.tr("Localizable", "Secure Attachment Password Kinds", fallback: "Use uppercase and lowercase letters, numbers and symbols.")
  /// Choose my own (20 or more characters)
  internal static let secureAttachmentPasswordManual = L10n.tr("Localizable", "Secure Attachment Password Manual", fallback: "Choose my own (20 or more characters)")
  /// Thoth creates the password automatically when you attach the first file. All attachments use the same password.
  internal static let secureAttachmentPasswordNone = L10n.tr("Localizable", "Secure Attachment Password None", fallback: "Thoth creates the password automatically when you attach the first file. All attachments use the same password.")
  /// All attachments use the same password. Thoth remembers it, so you normally do not need to enter it. If you also keep a copy outside Thoth, you can open the attachments even if the keychain is lost.
  internal static let secureAttachmentPasswordNote = L10n.tr("Localizable", "Secure Attachment Password Note", fallback: "All attachments use the same password. Thoth remembers it, so you normally do not need to enter it. If you also keep a copy outside Thoth, you can open the attachments even if the keychain is lost.")
  /// %d attachment(s) will be re-encrypted with the new password.
  internal static func secureAttachmentPasswordReencryptFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Attachment Password Reencrypt Format", p1, fallback: "%d attachment(s) will be re-encrypted with the new password.")
  }
  /// Attachment Password
  internal static let secureAttachmentPasswordSection = L10n.tr("Localizable", "Secure Attachment Password Section", fallback: "Attachment Password")
  /// Rename
  internal static let secureAttachmentRename = L10n.tr("Localizable", "Secure Attachment Rename", fallback: "Rename")
  /// Replace File...
  internal static let secureAttachmentReplace = L10n.tr("Localizable", "Secure Attachment Replace", fallback: "Replace File...")
  /// Show Encrypted File in Finder
  internal static let secureAttachmentRevealEncrypted = L10n.tr("Localizable", "Secure Attachment Reveal Encrypted", fallback: "Show Encrypted File in Finder")
  /// Save Here
  internal static let secureAttachmentSaveHere = L10n.tr("Localizable", "Secure Attachment Save Here", fallback: "Save Here")
  /// Encrypting and saving...
  internal static let secureAttachmentSaving = L10n.tr("Localizable", "Secure Attachment Saving", fallback: "Encrypting and saving...")
  /// Show in Finder
  internal static let secureAttachmentShowInFinder = L10n.tr("Localizable", "Secure Attachment Show In Finder", fallback: "Show in Finder")
  /// Files larger than %d MB cannot be attached.
  internal static func secureAttachmentTooLargeFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Attachment Too Large Format", p1, fallback: "Files larger than %d MB cannot be attached.")
  }
  /// Date attached (updated when the file is replaced)
  internal static let secureAttachmentUpdatedAt = L10n.tr("Localizable", "Secure Attachment Updated At", fallback: "Date attached (updated when the file is replaced)")
  /// Use Default
  internal static let secureAttachmentUseDefaultFolder = L10n.tr("Localizable", "Secure Attachment Use Default Folder", fallback: "Use Default")
  /// Attachments
  internal static let secureAttachments = L10n.tr("Localizable", "Secure Attachments", fallback: "Attachments")
  /// Attach Files...
  internal static let secureAttachmentsAdd = L10n.tr("Localizable", "Secure Attachments Add", fallback: "Attach Files...")
  /// Attachments are being saved. Open the settings again when this is finished.
  internal static let secureAttachmentsBusy = L10n.tr("Localizable", "Secure Attachments Busy", fallback: "Attachments are being saved. Open the settings again when this is finished.")
  /// Attachments are being saved. Close the window again when this is finished.
  internal static let secureAttachmentsBusyClosing = L10n.tr("Localizable", "Secure Attachments Busy Closing", fallback: "Attachments are being saved. Close the window again when this is finished.")
  /// Download All...
  internal static let secureAttachmentsDownloadAll = L10n.tr("Localizable", "Secure Attachments Download All", fallback: "Download All...")
  /// %d file(s) could not be downloaded.
  internal static func secureAttachmentsDownloadFailedFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Attachments Download Failed Format", p1, fallback: "%d file(s) could not be downloaded.")
  }
  /// Decrypting and saving the files...
  internal static let secureAttachmentsDownloading = L10n.tr("Localizable", "Secure Attachments Downloading", fallback: "Decrypting and saving the files...")
  /// You can also drop files here. They do not appear in the Secure Menu.
  internal static let secureAttachmentsDropHint = L10n.tr("Localizable", "Secure Attachments Drop Hint", fallback: "You can also drop files here. They do not appear in the Secure Menu.")
  /// %d attachment(s) were not found in the previous folder and were not moved.
  internal static func secureAttachmentsMoveMissingFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Attachments Move Missing Format", p1, fallback: "%d attachment(s) were not found in the previous folder and were not moved.")
  }
  /// Moving the attachments...
  internal static let secureAttachmentsMoving = L10n.tr("Localizable", "Secure Attachments Moving", fallback: "Moving the attachments...")
  /// The %d attachment(s) are not included in this file. When moving to another Mac, copy the attachment folder too.
  internal static func secureAttachmentsNotExportedFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Attachments Not Exported Format", p1, fallback: "The %d attachment(s) are not included in this file. When moving to another Mac, copy the attachment folder too.")
  }
  /// Downloaded files are not encrypted. The original files you attached also stay where they were.
  internal static let secureAttachmentsPlaintextNote = L10n.tr("Localizable", "Secure Attachments Plaintext Note", fallback: "Downloaded files are not encrypted. The original files you attached also stay where they were.")
  /// %d attachment(s) could not be opened and keep the previous password. Thoth remembers it, so they work again once the files are found.
  internal static func secureAttachmentsReencryptSkippedFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Attachments Reencrypt Skipped Format", p1, fallback: "%d attachment(s) could not be opened and keep the previous password. Thoth remembers it, so they work again once the files are found.")
  }
  /// Re-encrypting the attachments...
  internal static let secureAttachmentsReencrypting = L10n.tr("Localizable", "Secure Attachments Reencrypting", fallback: "Re-encrypting the attachments...")
  /// Stored Files
  internal static let secureAttachmentsStored = L10n.tr("Localizable", "Secure Attachments Stored", fallback: "Stored Files")
  /// %1$d file(s), %2$@
  internal static func secureAttachmentsSummaryFormat(_ p1: Int, _ p2: Any) -> String {
    return L10n.tr("Localizable", "Secure Attachments Summary Format", p1, String(describing: p2), fallback: "%1$d file(s), %2$@")
  }
  /// Memo
  internal static let secureFieldDefaultLabelNote = L10n.tr("Localizable", "Secure Field Default Label Note", fallback: "Memo")
  /// Password
  internal static let secureFieldDefaultLabelPassword = L10n.tr("Localizable", "Secure Field Default Label Password", fallback: "Password")
  /// Secret Memo
  internal static let secureFieldDefaultLabelSecretNote = L10n.tr("Localizable", "Secure Field Default Label Secret Note", fallback: "Secret Memo")
  /// Text
  internal static let secureFieldDefaultLabelText = L10n.tr("Localizable", "Secure Field Default Label Text", fallback: "Text")
  /// URL
  internal static let secureFieldDefaultLabelURL = L10n.tr("Localizable", "Secure Field Default Label URL", fallback: "URL")
  /// Secure Info
  internal static let secureInfo = L10n.tr("Localizable", "Secure Info", fallback: "Secure Info")
  /// Add Item
  internal static let secureInfoActionAdd = L10n.tr("Localizable", "Secure Info Action Add", fallback: "Add Item")
  /// Attach File
  internal static let secureInfoActionAttach = L10n.tr("Localizable", "Secure Info Action Attach", fallback: "Attach File")
  /// Delete Item
  internal static let secureInfoActionDelete = L10n.tr("Localizable", "Secure Info Action Delete", fallback: "Delete Item")
  /// Edit
  internal static let secureInfoActionEdit = L10n.tr("Localizable", "Secure Info Action Edit", fallback: "Edit")
  /// Import
  internal static let secureInfoActionImport = L10n.tr("Localizable", "Secure Info Action Import", fallback: "Import")
  /// Reorder
  internal static let secureInfoActionReorder = L10n.tr("Localizable", "Secure Info Action Reorder", fallback: "Reorder")
  /// Add Field
  internal static let secureInfoAddField = L10n.tr("Localizable", "Secure Info Add Field", fallback: "Add Field")
  /// Always Hide the Value
  internal static let secureInfoAlwaysMask = L10n.tr("Localizable", "Secure Info Always Mask", fallback: "Always Hide the Value")
  /// View secure info
  internal static let secureInfoAuthenticationReason = L10n.tr("Localizable", "Secure Info Authentication Reason", fallback: "View secure info")
  /// Saved automatically
  internal static let secureInfoAutosaved = L10n.tr("Localizable", "Secure Info Autosaved", fallback: "Saved automatically")
  /// Your edits could not be saved. If you close now, they will be lost.
  internal static let secureInfoCloseUnsaved = L10n.tr("Localizable", "Secure Info Close Unsaved", fallback: "Your edits could not be saved. If you close now, they will be lost.")
  /// Copied
  internal static let secureInfoCopied = L10n.tr("Localizable", "Secure Info Copied", fallback: "Copied")
  /// Copy
  internal static let secureInfoCopyValue = L10n.tr("Localizable", "Secure Info Copy Value", fallback: "Copy")
  /// Discard and Close
  internal static let secureInfoDiscardAndClose = L10n.tr("Localizable", "Secure Info Discard And Close", fallback: "Discard and Close")
  /// Changed in another window.
  internal static let secureInfoExternalChange = L10n.tr("Localizable", "Secure Info External Change", fallback: "Changed in another window.")
  /// Hidden from the Secure Menu
  internal static let secureInfoHiddenInPicker = L10n.tr("Localizable", "Secure Info Hidden In Picker", fallback: "Hidden from the Secure Menu")
  /// 1Password import
  internal static let secureInfoHideInPicker = L10n.tr("Localizable", "Secure Info Hide In Picker", fallback: "Hide from Secure Menu")
  /// J / K Move   L Details
  internal static let secureInfoKeyGuide = L10n.tr("Localizable", "Secure Info Key Guide", fallback: "J / K Move   L Details")
  /// More actions
  internal static let secureInfoMoreActions = L10n.tr("Localizable", "Secure Info More Actions", fallback: "More actions")
  /// Move Down
  internal static let secureInfoMoveDown = L10n.tr("Localizable", "Secure Info Move Down", fallback: "Move Down")
  /// Drag to reorder
  internal static let secureInfoMoveField = L10n.tr("Localizable", "Secure Info Move Field", fallback: "Drag to reorder")
  /// Move Up
  internal static let secureInfoMoveUp = L10n.tr("Localizable", "Secure Info Move Up", fallback: "Move Up")
  /// Select an item to view its details.
  internal static let secureInfoNoSelection = L10n.tr("Localizable", "Secure Info No Selection", fallback: "Select an item to view its details.")
  /// Open in browser
  internal static let secureInfoOpenURL = L10n.tr("Localizable", "Secure Info Open URL", fallback: "Open in browser")
  /// Redo %@
  internal static func secureInfoRedoFormat(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Secure Info Redo Format", String(describing: p1), fallback: "Redo %@")
  }
  /// Reload
  internal static let secureInfoReload = L10n.tr("Localizable", "Secure Info Reload", fallback: "Reload")
  /// Remove Field
  internal static let secureInfoRemoveField = L10n.tr("Localizable", "Secure Info Remove Field", fallback: "Remove Field")
  /// Drag to change the height (double-click to reset)
  internal static let secureInfoResizeNote = L10n.tr("Localizable", "Secure Info Resize Note", fallback: "Drag to change the height (double-click to reset)")
  /// Hidden again in %d seconds
  internal static func secureInfoRevealNoteFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Info Reveal Note Format", p1, fallback: "Hidden again in %d seconds")
  }
  /// Show / hide the value
  internal static let secureInfoRevealValue = L10n.tr("Localizable", "Secure Info Reveal Value", fallback: "Show / hide the value")
  /// Failed to save to Keychain. Your edits are kept — press Command-S to try again. See Console.app for details (filter: SecureMenuService).
  internal static let secureInfoSaveFailed = L10n.tr("Localizable", "Secure Info Save Failed", fallback: "Failed to save to Keychain. Your edits are kept — press Command-S to try again. See Console.app for details (filter: SecureMenuService).")
  /// Secure Info Settings
  internal static let secureInfoSettings = L10n.tr("Localizable", "Secure Info Settings", fallback: "Secure Info Settings")
  /// Enter a title before saving. Your edits are kept.
  internal static let secureInfoTitleRequired = L10n.tr("Localizable", "Secure Info Title Required", fallback: "Enter a title before saving. Your edits are kept.")
  /// Menu
  internal static let secureInfoToolbarMenu = L10n.tr("Localizable", "Secure Info Toolbar Menu", fallback: "Menu")
  /// Settings...
  internal static let secureInfoToolbarSettings = L10n.tr("Localizable", "Secure Info Toolbar Settings", fallback: "Settings...")
  /// Undo %@
  internal static func secureInfoUndoFormat(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Secure Info Undo Format", String(describing: p1), fallback: "Undo %@")
  }
  /// Enter a value
  internal static let secureInfoValuePlaceholder = L10n.tr("Localizable", "Secure Info Value Placeholder", fallback: "Enter a value")
  /// Title (e.g. Gmail)
  internal static let secureItemTitlePlaceholder = L10n.tr("Localizable", "Secure Item Title Placeholder", fallback: "Title (e.g. Gmail)")
  /// Secure Items
  internal static let secureItems = L10n.tr("Localizable", "Secure Items", fallback: "Secure Items")
  /// The file is encrypted with the password you set here. Without the password, nobody can open it. Keep the password outside Thoth as well, for example in a password manager.
  internal static let secureItemsExportWarning = L10n.tr("Localizable", "Secure Items Export Warning", fallback: "The file is encrypted with the password you set here. Without the password, nobody can open it. Keep the password outside Thoth as well, for example in a password manager.")
  /// The imported data could not be saved to the Keychain. Please try again.
  internal static let secureItemsImportFailed = L10n.tr("Localizable", "Secure Items Import Failed", fallback: "The imported data could not be saved to the Keychain. Please try again.")
  /// This file contains a fingerprint password that differs from the one registered on this Mac. Importing replaces it, and files previously encrypted with the current password will no longer open with the stored password. Continue?
  internal static let secureItemsImportOverwritesCryptoPassword = L10n.tr("Localizable", "Secure Items Import Overwrites Crypto Password", fallback: "This file contains a fingerprint password that differs from the one registered on this Mac. Importing replaces it, and files previously encrypted with the current password will no longer open with the stored password. Continue?")
  /// This file is encrypted. Enter the password you set when exporting.
  internal static let secureItemsImportPassword = L10n.tr("Localizable", "Secure Items Import Password", fallback: "This file is encrypted. Enter the password you set when exporting.")
  /// The file could not be opened. Check the password and try again.
  internal static let secureItemsImportPasswordFailed = L10n.tr("Localizable", "Secure Items Import Password Failed", fallback: "The file could not be opened. Check the password and try again.")
  /// Failed to read secure items from Keychain. This can happen when the app binary has changed (e.g. after an update or rebuild). If macOS shows a keychain permission dialog, choose "Always Allow". Saving is disabled to protect the existing data.
  internal static let secureItemsKeychainAccessDenied = L10n.tr("Localizable", "Secure Items Keychain Access Denied", fallback: "Failed to read secure items from Keychain. This can happen when the app binary has changed (e.g. after an update or rebuild). If macOS shows a keychain permission dialog, choose \"Always Allow\". Saving is disabled to protect the existing data.")
  /// Password
  internal static let secureItemsPassword = L10n.tr("Localizable", "Secure Items Password", fallback: "Password")
  /// Password (again)
  internal static let secureItemsPasswordConfirm = L10n.tr("Localizable", "Secure Items Password Confirm", fallback: "Password (again)")
  /// The passwords do not match.
  internal static let secureItemsPasswordMismatch = L10n.tr("Localizable", "Secure Items Password Mismatch", fallback: "The passwords do not match.")
  /// Use at least %d characters.
  internal static func secureItemsPasswordTooShortFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "Secure Items Password Too Short Format", p1, fallback: "Use at least %d characters.")
  }
  /// Access Secure Menu
  internal static let secureMenuAuthenticationReason = L10n.tr("Localizable", "Secure Menu Authentication Reason", fallback: "Access Secure Menu")
  /// No matching items
  internal static let secureMenuNoResults = L10n.tr("Localizable", "Secure Menu No Results", fallback: "No matching items")
  /// Search...
  internal static let secureMenuSearchPlaceholder = L10n.tr("Localizable", "Secure Menu Search Placeholder", fallback: "Search...")
  /// Snippet Menu
  internal static let showSnippetMenu = L10n.tr("Localizable", "Show Snippet Menu", fallback: "Snippet Menu")
  /// Snippet
  internal static let snippet = L10n.tr("Localizable", "Snippet", fallback: "Snippet")
  /// Add Snippet
  internal static let snippetAdd = L10n.tr("Localizable", "Snippet Add", fallback: "Add Snippet")
  /// Add Folder
  internal static let snippetAddFolder = L10n.tr("Localizable", "Snippet Add Folder", fallback: "Add Folder")
  /// Snippets
  internal static let snippetEditorTitle = L10n.tr("Localizable", "Snippet Editor Title", fallback: "Snippets")
  /// Export...
  internal static let snippetExport = L10n.tr("Localizable", "Snippet Export", fallback: "Export...")
  /// The snippets were exported. Some control characters that the file format cannot hold were left out.
  internal static let snippetExportRemovedCharacters = L10n.tr("Localizable", "Snippet Export Removed Characters", fallback: "The snippets were exported. Some control characters that the file format cannot hold were left out.")
  /// Shortcut for this folder
  internal static let snippetFolderShortcut = L10n.tr("Localizable", "Snippet Folder Shortcut", fallback: "Shortcut for this folder")
  /// Opens only this folder's snippets, from any app
  internal static let snippetFolderShortcutNote = L10n.tr("Localizable", "Snippet Folder Shortcut Note", fallback: "Opens only this folder's snippets, from any app")
  /// Import...
  internal static let snippetImport = L10n.tr("Localizable", "Snippet Import", fallback: "Import...")
  /// Import / Export
  internal static let snippetMore = L10n.tr("Localizable", "Snippet More", fallback: "Import / Export")
  /// Name
  internal static let snippetNamePlaceholder = L10n.tr("Localizable", "Snippet Name Placeholder", fallback: "Name")
  /// Off
  internal static let snippetOff = L10n.tr("Localizable", "Snippet Off", fallback: "Off")
  /// Select the folder "%@" to set its shortcut
  internal static func snippetShortcutHint(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Snippet Shortcut Hint", String(describing: p1), fallback: "Select the folder \"%@\" to set its shortcut")
  }
  /// Show in menu
  internal static let snippetShowInMenu = L10n.tr("Localizable", "Snippet Show In Menu", fallback: "Show in menu")
  /// Snippets are unavailable
  internal static let snippetsUnavailable = L10n.tr("Localizable", "Snippets Unavailable", fallback: "Snippets are unavailable")
  /// Thoth could not read its encryption key, so snippets cannot be shown or edited during this session. Nothing has been deleted. Unlock your login keychain (or allow access when asked) and start Thoth again.
  internal static let snippetsUnavailableMessage = L10n.tr("Localizable", "Snippets Unavailable Message", fallback: "Thoth could not read its encryption key, so snippets cannot be shown or edited during this session. Nothing has been deleted. Unlock your login keychain (or allow access when asked) and start Thoth again.")
  /// Third Party Licenses
  internal static let thirdPartyLicenses = L10n.tr("Localizable", "Third Party Licenses", fallback: "Third Party Licenses")
  /// Failed to load the third-party licenses list.
  internal static let thirdPartyLicensesLoadFailed = L10n.tr("Localizable", "Third Party Licenses Load Failed", fallback: "Failed to load the third-party licenses list.")
  /// Tools
  internal static let tools = L10n.tr("Localizable", "Tools", fallback: "Tools")
  /// %@ · %d s left
  internal static func totpCodeAndRemainingFormat(_ p1: Any, _ p2: Int) -> String {
    return L10n.tr("Localizable", "TOTP Code And Remaining Format", String(describing: p1), p2, fallback: "%@ · %d s left")
  }
  /// One-Time Password (TOTP)
  internal static let totpDefaultFieldLabel = L10n.tr("Localizable", "TOTP Default Field Label", fallback: "One-Time Password (TOTP)")
  /// From Clipboard
  internal static let totpFromClipboard = L10n.tr("Localizable", "TOTP From Clipboard", fallback: "From Clipboard")
  /// Enter an otpauth:// URI or a secret, or read one from the clipboard or a QR code on screen.
  internal static let totpImportDescription = L10n.tr("Localizable", "TOTP Import Description", fallback: "Enter an otpauth:// URI or a secret, or read one from the clipboard or a QR code on screen.")
  /// otpauth://totp/... or Base32 secret
  internal static let totpImportPlaceholder = L10n.tr("Localizable", "TOTP Import Placeholder", fallback: "otpauth://totp/... or Base32 secret")
  /// Add One-Time Password (TOTP)
  internal static let totpImportTitle = L10n.tr("Localizable", "TOTP Import Title", fallback: "Add One-Time Password (TOTP)")
  /// Imported from the clipboard.
  internal static let totpImportedFromClipboard = L10n.tr("Localizable", "TOTP Imported From Clipboard", fallback: "Imported from the clipboard.")
  /// Enter a valid otpauth:// URI or secret.
  internal static let totpInvalidInput = L10n.tr("Localizable", "TOTP Invalid Input", fallback: "Enter a valid otpauth:// URI or secret.")
  /// No valid TOTP / QR code found in the clipboard.
  internal static let totpNotFoundInClipboard = L10n.tr("Localizable", "TOTP Not Found In Clipboard", fallback: "No valid TOTP / QR code found in the clipboard.")
  /// Could not read a QR code.
  internal static let totpReadQRFailed = L10n.tr("Localizable", "TOTP Read QR Failed", fallback: "Could not read a QR code.")
  /// Read QR on Screen
  internal static let totpReadQROnScreen = L10n.tr("Localizable", "TOTP Read QR On Screen", fallback: "Read QR on Screen")
  /// QR code has been read.
  internal static let totpReadQRSuccess = L10n.tr("Localizable", "TOTP Read QR Success", fallback: "QR code has been read.")
  /// Registered %@
  internal static func totpRegisteredAtFormat(_ p1: Any) -> String {
    return L10n.tr("Localizable", "TOTP Registered At Format", String(describing: p1), fallback: "Registered %@")
  }
  /// %d s left
  internal static func totpRemainingFormat(_ p1: Int) -> String {
    return L10n.tr("Localizable", "TOTP Remaining Format", p1, fallback: "%d s left")
  }
  /// A photo of a QR code carries the password over.
  internal static let transferCardNote = L10n.tr("Localizable", "Transfer Card Note", fallback: "A photo of a QR code carries the password over.")
  /// Use the same password on another Mac
  internal static let transferCardTitle = L10n.tr("Localizable", "Transfer Card Title", fallback: "Use the same password on another Mac")
  /// Give to Another Mac…
  internal static let transferGive = L10n.tr("Localizable", "Transfer Give", fallback: "Give to Another Mac…")
  /// Hide
  internal static let transferHide = L10n.tr("Localizable", "Transfer Hide", fallback: "Hide")
  /// Receive from Another Mac…
  internal static let transferReceive = L10n.tr("Localizable", "Transfer Receive", fallback: "Receive from Another Mac…")
  /// Take a photo of the QR code with your smartphone
  internal static let transferStep1 = L10n.tr("Localizable", "Transfer Step 1", fallback: "Take a photo of the QR code with your smartphone")
  /// On the other Mac, open “Manage Fingerprint Password” in Thoth
  internal static let transferStep2 = L10n.tr("Localizable", "Transfer Step 2", fallback: "On the other Mac, open “Manage Fingerprint Password” in Thoth")
  /// Click “Receive from Another Mac” and show the photo to its camera
  internal static let transferStep3 = L10n.tr("Localizable", "Transfer Step 3", fallback: "Click “Receive from Another Mac” and show the photo to its camera")
  /// Give to another Mac
  internal static let transferTitle = L10n.tr("Localizable", "Transfer Title", fallback: "Give to another Mac")
  /// This password is too long for a QR code.
  internal static let transferTooLong = L10n.tr("Localizable", "Transfer Too Long", fallback: "This password is too long for a QR code.")
  /// The photo contains your password. Delete it once the other Mac is set up.
  internal static let transferWarning = L10n.tr("Localizable", "Transfer Warning", fallback: "The photo contains your password. Delete it once the other Mac is set up.")
  /// This application is a fork of Clipy, the open-source clipboard extension for macOS. Deep respect and gratitude go to the developers of the original Clipy, and to naotaka, the author of its predecessor ClipMenu. This project stands on their great work.
  internal static let updatesRespectMessage = L10n.tr("Localizable", "Updates Respect Message", fallback: "This application is a fork of Clipy, the open-source clipboard extension for macOS. Deep respect and gratitude go to the developers of the original Clipy, and to naotaka, the author of its predecessor ClipMenu. This project stands on their great work.")
  /// Value history
  internal static let valueHistory = L10n.tr("Localizable", "Value History", fallback: "Value history")
  /// change the Secure Enclave protection
  internal static let vaultAuthenticationReason = L10n.tr("Localizable", "Vault Authentication Reason", fallback: "change the Secure Enclave protection")
  /// Check...
  internal static let vaultCheckAction = L10n.tr("Localizable", "Vault Check Action", fallback: "Check...")
  /// Continue
  internal static let vaultContinue = L10n.tr("Localizable", "Vault Continue", fallback: "Continue")
  /// Export First...
  internal static let vaultExportFirst = L10n.tr("Localizable", "Vault Export First", fallback: "Export First...")
  /// The change could not be made. Your secure info is unchanged.
  internal static let vaultFailed = L10n.tr("Localizable", "Vault Failed", fallback: "The change could not be made. Your secure info is unchanged.")
  /// Your secure info is encrypted with a key held in the Secure Enclave of this Mac. Even if someone steals the keychain file and learns your login password, it cannot be opened on another device.
  /// 
  /// • If the key of this Mac becomes unusable (hardware failure, a new Mac, reinstalling macOS), you need the recovery key shown next. Without the recovery key or an exported file, nobody can open your secure info.
  /// • While this is on, earlier versions of Thoth cannot open your secure info. Turning it off restores the original format.
  /// 
  /// We recommend exporting a backup first.
  internal static let vaultIntroduction = L10n.tr("Localizable", "Vault Introduction", fallback: "Your secure info is encrypted with a key held in the Secure Enclave of this Mac. Even if someone steals the keychain file and learns your login password, it cannot be opened on another device.\n\n• If the key of this Mac becomes unusable (hardware failure, a new Mac, reinstalling macOS), you need the recovery key shown next. Without the recovery key or an exported file, nobody can open your secure info.\n• While this is on, earlier versions of Thoth cannot open your secure info. Turning it off restores the original format.\n\nWe recommend exporting a backup first.")
  /// Protection is on, but an older copy in the original format could not be removed from the keychain. Find “com.clipy-app.Clipy.SecureMenu” in Keychain Access and delete it.
  internal static let vaultLeftovers = L10n.tr("Localizable", "Vault Leftovers", fallback: "Protection is on, but an older copy in the original format could not be removed from the keychain. Find “com.clipy-app.Clipy.SecureMenu” in Keychain Access and delete it.")
  /// Encrypts your secure info and fingerprint password with a key that works only on this Mac. The way you use Thoth and the number of authentications stay the same.
  internal static let vaultNote = L10n.tr("Localizable", "Vault Note", fallback: "Encrypts your secure info and fingerprint password with a key that works only on this Mac. The way you use Thoth and the number of authentications stay the same.")
  /// Your secure info is open. A new key was created for this Mac, so you will not need the recovery key next time. Keep it, because it remains valid.
  internal static let vaultRecovered = L10n.tr("Localizable", "Vault Recovered", fallback: "Your secure info is open. A new key was created for this Mac, so you will not need the recovery key next time. Keep it, because it remains valid.")
  /// Your secure info is open. Because the Secure Enclave is not available on this Mac, protection was turned off and the original format was restored.
  internal static let vaultRecoveredUnprotected = L10n.tr("Localizable", "Vault Recovered Unprotected", fallback: "Your secure info is open. Because the Secure Enclave is not available on this Mac, protection was turned off and the original format was restored.")
  /// Recovery Key
  internal static let vaultRecoveryKey = L10n.tr("Localizable", "Vault Recovery Key", fallback: "Recovery Key")
  /// Enter the recovery key you saved to check that it still works. Your secure info is not changed.
  internal static let vaultRecoveryKeyCheck = L10n.tr("Localizable", "Vault Recovery Key Check", fallback: "Enter the recovery key you saved to check that it still works. Your secure info is not changed.")
  /// Take the recovery key from where you saved it and enter it here. Protection is turned on after confirming that it was saved correctly.
  internal static let vaultRecoveryKeyConfirm = L10n.tr("Localizable", "Vault Recovery Key Confirm", fallback: "Take the recovery key from where you saved it and enter it here. Protection is turned on after confirming that it was saved correctly.")
  /// This recovery key works.
  internal static let vaultRecoveryKeyMatched = L10n.tr("Localizable", "Vault Recovery Key Matched", fallback: "This recovery key works.")
  /// This recovery key does not match. Check whether you have saved another one.
  internal static let vaultRecoveryKeyMismatch = L10n.tr("Localizable", "Vault Recovery Key Mismatch", fallback: "This recovery key does not match. Check whether you have saved another one.")
  /// There is a typing mistake. Check the characters.
  internal static let vaultRecoveryKeyMistyped = L10n.tr("Localizable", "Vault Recovery Key Mistyped", fallback: "There is a typing mistake. Check the characters.")
  /// Opens your secure info when the key becomes unusable, for example after a hardware failure or on a new Mac.
  internal static let vaultRecoveryKeyNote = L10n.tr("Localizable", "Vault Recovery Key Note", fallback: "Opens your secure info when the key becomes unusable, for example after a hardware failure or on a new Mac.")
  /// The key of this Mac cannot open your secure info. Enter the recovery key to open it and create a new key for this Mac. Your data has not been deleted.
  internal static let vaultRecoveryKeyRecover = L10n.tr("Localizable", "Vault Recovery Key Recover", fallback: "The key of this Mac cannot open your secure info. Enter the recovery key to open it and create a new key for this Mac. Your data has not been deleted.")
  /// Save this recovery key outside Thoth, for example in a password manager. Thoth does not keep it, so it cannot be shown again.
  /// 
  /// Do not keep the password or one-time password for that place only in Thoth. If Thoth cannot be opened, you would not be able to reach the recovery key either.
  internal static let vaultRecoveryKeyShow = L10n.tr("Localizable", "Vault Recovery Key Show", fallback: "Save this recovery key outside Thoth, for example in a password manager. Thoth does not keep it, so it cannot be shown again.\n\nDo not keep the password or one-time password for that place only in Thoth. If Thoth cannot be opened, you would not be able to reach the recovery key either.")
  /// Renew...
  internal static let vaultRenewAction = L10n.tr("Localizable", "Vault Renew Action", fallback: "Renew...")
  /// The change failed partway, and it could not be confirmed that the previous state was restored. Open the Secure Info window now and check its contents. If they are there, export them right away. Also keep the recovery key you just saved.
  internal static let vaultRollbackFailed = L10n.tr("Localizable", "Vault Rollback Failed", fallback: "The change failed partway, and it could not be confirmed that the previous state was restored. Open the Secure Info window now and check its contents. If they are there, export them right away. Also keep the recovery key you just saved.")
  /// Protection
  internal static let vaultSection = L10n.tr("Localizable", "Vault Section", fallback: "Protection")
  /// Secure Enclave での保護（SecureVault）
  internal static let vaultTitle = L10n.tr("Localizable", "Vault Title", fallback: "Protect with Secure Enclave")
  /// Turn Off...
  internal static let vaultTurnOffAction = L10n.tr("Localizable", "Vault Turn Off Action", fallback: "Turn Off...")
  /// Your secure info returns to the original format, which earlier versions can read. It will be protected only by the login keychain, and the current recovery key will no longer work.
  internal static let vaultTurnOffWarning = L10n.tr("Localizable", "Vault Turn Off Warning", fallback: "Your secure info returns to the original format, which earlier versions can read. It will be protected only by the login keychain, and the current recovery key will no longer work.")
  /// The original format has been restored.
  internal static let vaultTurnedOff = L10n.tr("Localizable", "Vault Turned Off", fallback: "The original format has been restored.")
  /// Your secure info is now protected with the Secure Enclave key. If you have an older recovery key, it no longer works; discard it.
  internal static let vaultTurnedOn = L10n.tr("Localizable", "Vault Turned On", fallback: "Your secure info is now protected with the Secure Enclave key. If you have an older recovery key, it no longer works; discard it.")
  /// Not available, because this Mac has no Secure Enclave.
  internal static let vaultUnavailable = L10n.tr("Localizable", "Vault Unavailable", fallback: "Not available, because this Mac has no Secure Enclave.")
  /// Release date: %@
  internal static func versionReleaseDate(_ p1: Any) -> String {
    return L10n.tr("Localizable", "Version Release Date", String(describing: p1), fallback: "Release date: %@")
  }
  /// You can change this setting in the Preferences if you want.
  internal static let youCanChangeThisSettingInThePreferencesIfYouWant = L10n.tr("Localizable", "You can change this setting in the Preferences if you want", fallback: "You can change this setting in the Preferences if you want.")
}
// swiftlint:enable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:enable nesting type_body_length type_name vertical_whitespace_opening_braces

// MARK: - Implementation Details

extension L10n {
  private static func tr(_ table: String, _ key: String, _ args: CVarArg..., fallback value: String) -> String {
    let format = BundleToken.bundle.localizedString(forKey: key, value: value, table: table)
    return String(format: format, locale: Locale.current, arguments: args)
  }
}

// swiftlint:disable convenience_type
private final class BundleToken {
  static let bundle: Bundle = {
    #if SWIFT_PACKAGE
    return Bundle.module
    #else
    return Bundle(for: BundleToken.self)
    #endif
  }()
}
// swiftlint:enable convenience_type
