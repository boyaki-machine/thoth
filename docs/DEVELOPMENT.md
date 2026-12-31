# Developer Guide

This document covers the development environment, project structure, testing, and build procedures.
For how to use the app, see [../README.md](../README.md). For data formats, cryptographic specifications, and design policy, see [DESIGN.md](DESIGN.md).

> 日本語版は [DEVELOPMENT_JP.md](DEVELOPMENT_JP.md) を参照してください。

---

## 1. Environment, Requirements, and Libraries

### Requirements

| Item | Value |
|---|---|
| Supported OS | macOS 15.0 or later |
| Architecture | Apple Silicon (arm64) only |
| Deployment target | `MACOSX_DEPLOYMENT_TARGET = 15.0` |

macOS 15.0 is the minimum requirement so that the app only runs on macOS versions that still receive Apple's security updates (raised from macOS 11.0 in v1.4.0; macOS 13 is out of support and 14 is close to it). Because the app handles passwords and TOTP secrets, running it on an OS that no longer gets vulnerability fixes is not supported. The build is arm64-only for Apple Silicon; Intel Macs are not supported (macOS 15 itself still runs on some Intel Macs, so it is the `ARCHS = arm64` setting that excludes them).

### Development Environment (verified)

| Tool | Version |
|---|---|
| macOS | 27 series (Apple Silicon) |
| Xcode | 27 series (verified with 27.0) |
| Swift | 5.0 (the project's Swift version setting) |
| SwiftLint / SwiftGen / BartyCrouch | 0.65.1 / 6.6.3 / 4.15.0 (fetched by `scripts/tool.sh`; no separate installation needed) |

### Main Libraries (Swift Package Manager)

| Library | Purpose |
|---|---|
| RxSwift / RxCocoa | Reactive event handling and settings observation |
| Magnet / KeyHolder | Global hotkey registration and display |
| Sauce | Keyboard-layout-independent key code resolution |
| AEXML | Snippet XML import/export |
| LetsMove | Prompt to move to the Applications folder on first launch (vendored as the local package `Packages/LetsMove`) |
| SwiftHEXColors | HEX color preview |
| Quick / Nimble | Unit testing (BDD style) |

The development tools (SwiftLint / SwiftGen / BartyCrouch) are not packages: `scripts/tool.sh` downloads the official release zips, pinned by version and SHA-256, into `.tools/` (not tracked by git). They handle code style, code generation (L10n / assets) and syncing the strings of `MainMenu.xib` (BartyCrouch is configured in `.bartycrouch.toml`).

### Managing Dependencies

v1.5.1 moved from CocoaPods to Swift Package Manager (the CocoaPods spec repository becomes read-only on 2026-12-02). Ruby and `pod install` are no longer needed.

- **Versions are pinned exactly (Exact Version).** The pinned versions are recorded in `Thoth.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`, which is committed. Xcode fetches the packages when it opens the project and when it builds.
- **After adding a package or changing a version, run `scripts/update-acknowledgements.swift` to regenerate the third-party license list (`Thoth/Resources/Acknowledgements.md` and `NOTICE`) and commit it.** If you forget, `AcknowledgementsSpec` fails. Packages used only by tests are left out of the list (`testOnlyPackages` at the top of the script). The list starts with `LICENSE` and `LICENSE_CLIPMENU` of Clipy and ClipMenu, which Thoth is derived from; for each package it carries, besides `LICENSE`, any `NOTICE` / `THIRD-PARTY-NOTICES` and the licenses of third-party code the package includes (`vendoredLicenses`; jsonsl in realm-core up to v1.6.2, none now).
- **There are no dynamic frameworks** (everything is linked statically). Up to v1.6.2 only RealmSwift was dynamic, registered in the app's "Embed Frameworks" phase so that it shipped inside the `.app`. Adding a dynamic product needs the same registration (without it the product is missing from the `.app` and the distributed build crashes at launch).
- **LetsMove does not support SPM upstream, so version 1.25 is vendored in `Packages/LetsMove`.** See `Packages/LetsMove/README.md` for the changes (such as which bundle the translations are read from).
- CocoaPods frameworks implicitly pulled in AppKit and friends, so some files from that era were missing `import Cocoa` / `import Foundation`. SPM does not do this, so import the frameworks each file uses explicitly.

### Checking Dependencies for Vulnerabilities

**GitHub does not alert on known vulnerabilities in the Swift packages.** The dependency graph (which Dependabot alerts are based on) does not read an Xcode project's `Package.resolved`, and Dependabot version updates require a `Package.swift`. Check by hand, for example before a release.

```sh
# Swift advisories in the GitHub Advisory Database (package names and affected versions)
gh api "/advisories?ecosystem=swift&per_page=100" \
  --jq '.[] | .ghsa_id+" "+(.vulnerabilities|map(.package.name+" "+(.vulnerable_version_range//""))|join("; "))'
# Published advisories and the latest version of each dependency (each location in Package.resolved)
gh api repos/<owner>/<repo>/security-advisories --jq 'length'
gh api repos/<owner>/<repo>/tags --jq '.[0].name'
```

The GitHub Actions used by the workflows are pinned to commit SHAs and updated by Dependabot (`.github/dependabot.yml`).

### Architectural Assumptions

- **Dependency injection**: services (`Environment`) are accessed via `AppEnvironment.current`. In tests, `AppEnvironment.push/popLast` swap in a mock environment.
- **Code generation**: `L10n.*` (localized strings) and `Asset.*` (images) are generated by SwiftGen at build time. To add strings/assets, edit the source files (e.g. `Thoth/Resources/*.lproj/Localizable.strings`); `Thoth/Generated/` is regenerated at build time (no manual editing of generated files needed). The SwiftGen and BartyCrouch build phases run before compilation, so a newly added string can be used in the very next build.

---

## 2. Project Structure

```
(repository root)
├── Thoth/
│   ├── Sources/
│   │   ├── AppDelegate.swift        App entry point; orchestrates the launch sequence
│   │   ├── Constants.swift          Constants such as UserDefaults keys and pasteboard types
│   │   ├── Enums/                   MenuType, etc.
│   │   ├── Environments/            DI container (Environment / AppEnvironment)
│   │   ├── Extensions/              Swift/Cocoa extensions (NSAlert+Thoth, etc.)
│   │   ├── Managers/                MenuManager (split into +MenuBuilding / +Popup)
│   │   ├── Models/                  Storage-layer record types (LibraryRecords), CPYClipData,
│   │   │                            SecureMenuItem, SecureUserData
│   │   ├── Preferences/             Preferences window and its panels
│   │   ├── Services/                Business logic (see table below)
│   │   ├── Snippets/                Snippet editor
│   │   ├── Utility/                 CPYUtilities / ClipDataStore / ClipThumbnail /
│   │   │                            storage layer (LibraryStore / SwiftDataLibraryStore /
│   │   │                            FieldCipher / LibraryProvider / LibraryMigrator)
│   │   └── Views/                   Windows and panels (encryption, password
│   │       │                        generation, secure picker, etc.)
│   │       └── SecureInfo/          Secure Info window (two-pane)
│   ├── Resources/                   *.lproj (localization), image assets
│   ├── Xibs/                        MainMenu.xib
│   ├── Generated/                   SwiftGen output (L10n / Asset)
│   └── Supporting Files/            Info.plist, etc.
├── ThothTests/                      Unit tests (Quick + Nimble)
├── Packages/LetsMove/               Local package vendoring LetsMove
├── Makefile                         make dmg (builds the signed and notarized distribution DMG)
├── scripts/                         tool.sh (runs the development tools), update-acknowledgements.swift
│                                    (generates the license list), make_dmg.sh (builds the distribution DMG),
│                                    make-dmg-background.swift (draws the DMG window background)
├── NOTICE                           Third-party license list (same content as Acknowledgements.md)
├── swiftgen.yml                     SwiftGen configuration
├── .swiftlint.yml                   Code style configuration
├── README.md                        User-facing overview
└── docs/
    ├── DEVELOPMENT.md               This file
    └── DESIGN.md                    Data formats, crypto specs, design policy
```

### Services Layer (`Thoth/Sources/Services/`)

Business logic is concentrated in the services layer. Stateful services are obtained from `AppEnvironment.current.xxxService`; stateless ones (`SecureItemSearch`, `SecureItemsTransfer`, `QRDecodeService`, `CryptoPasswordQRCodec`, `LoginItemService`) are called as static methods on the type itself.

| Service | Responsibility |
|---|---|
| `ClipService` | Monitors the clipboard (100 ms polling) and saves/deletes history |
| `PasteService` | Paste operations (three paths: regular copy / concealed copy / direct keystroke). After pasting a secret, puts the clipboard back to its previous content (`PasteboardSnapshot`) |
| `CallerAppActivator` | Before pasting a value chosen in a panel, brings the target app (the frontmost app when the hotkey was pressed) back to the front and sends only once it is confirmed frontmost |
| `ScreenshotWatcher` | The "Save screenshots to history" beta feature. Watches the screenshot folder with FSEvents and identifies screenshots by the `kMDItemIsScreenCapture` extended attribute (no Spotlight) |
| `SecureMenuService` | Keychain management of secure items and the fingerprint password, plus biometric auth |
| `SecureItemSearch` | Filtering of secure items (search rules shared by the Secure Info window and the picker panel) |
| `SecureVault` / `SecureEnclaveKeyProvider` / `RecoveryKey` | Storage format, Mac key and recovery key of the Secure Enclave protection (switching lives in `SecureMenuService+Vault.swift`) |
| `SecureItemsTransfer` | Import / export of secure items (JSON encrypted with a password) |
| `OnePasswordImporter` / `OnePasswordItemBuilder` | Conversion of 1Password export files (1PUX) |
| `SecureAttachmentStore` | Encrypted storage of attached files, changing their location and password |
| `ZipArchiveReader` | ZIP reading (without extracting to disk) |
| `ClipFullTextIndexer` | Full-text index and search filter for the clip history |
| `CryptoPasswordQRCodec` | QR encoding / decoding of the fingerprint password |
| `CryptoService` | File/folder encryption and decryption (in-process implementation) |
| `TOTPService` | TOTP code generation and otpauth URI / Base32 parsing |
| `QRDecodeService` | Import otpauth URIs from QR codes (uses Vision) |
| `PasswordGenerateService` | Conditional random password generation |
| `HotKeyService` | Global hotkey registration |
| `DataCleanService` | Periodic history cleanup (over-limit / orphan file deletion) |
| `ExcludeAppService` | Management of excluded applications |
| `AccessibilityService` | Checks the pasting permission and guides the user (shown by `PermissionGuidePanel`, worded by `PermissionGuide`) |
| `LoginItemService` | Keeps the login item (launch at login) in line with the setting via `SMAppService` (does nothing when already in line; never overrides an item the user turned off in System Settings) |
| `CodeSignService` | Self-signature stabilization at launch (see below) |

Auxiliary persistence utilities (`Thoth/Sources/Utility/`):

- `LibraryStore` — Protocols of the storage layer for history and snippets (`HistoryStore` / `SnippetStore`). UI and services only handle value types (`ClipRecord` / `SnippetFolderRecord` / `SnippetRecord`) and never touch the backing store directly. Obtained from `AppEnvironment.current.historyStore` / `snippetStore`
- `SwiftDataLibraryStore` / `LibraryStoreSchema` — The production implementation (SwiftData) and its schema. The `ModelContext` is used only inside a dedicated serial queue
- `FieldCipher` — Per-field encryption (AES-256-GCM) and the content key (HMAC) for the storage layer; keys are derived from the `.data` key with HKDF
- `LibraryProvider` — Prepares the storage layer at launch (creates the store on a fresh install, handles an unavailable key, deletes the old Realm files once migrated)
- `LibraryMigrator` — Creates the store (verifies what was written, then writes the completion marker). Up to v1.6.2 it also migrated from Realm
- `ClipThumbnail` — Thumbnail generation (downscaled PNG), display, and regeneration after migration
- `AppKeyStore` — App-generated key (app-keys) management. Reads the `.data` key (from which the storage-layer keys are derived); do not change the Keychain format
- `ClipDataStore` — Encrypted read/write of clip payloads (`.data` files)

---

## 3. Testing (CLI)

Unit tests (`ThothTests` target / Quick + Nimble) are run via the scheme's Test action (Debug configuration).

```bash
SKIP_SWIFTLINT=1 xcodebuild -project Thoth.xcodeproj -scheme Thoth \
  -configuration Debug test -destination 'platform=macOS,arch=arm64' ENABLE_TESTABILITY=YES
```

Success is indicated by `** TEST SUCCEEDED **` at the end (or **Product → Test** (⌘U) in Xcode).

### Test Assumptions

- Tests use an in-memory storage layer (SwiftData), UserDefaults, and the Keychain (a test-only service `io.github.boyaki-machine.ThothTests.SecureMenu` that never touches production data), so no extra setup is required.
- `ThothTests` uses `@testable import Thoth`, so `ENABLE_TESTABILITY=YES` is required when running outside the Test action (Debug configuration).
- The encryption and clip-data encryption tests skip Keychain key generation while testing (when the `XCTestConfigurationFilePath` environment variable is present).

### Main Test Specs (`ThothTests/`)

| Category | Specs |
|---|---|
| Clipboard | `DraggedDataSpec` (safe decoding of drag data, reordering), `ClipboardConcealSpec`, `ConcealedPasteRestoreSpec` (restoring the clipboard after pasting a secret), `CallerAppActivatorSpec` (returning to the target app), `ScreenshotWatcherSpec` (screenshot detection) |
| Models | `SecureMenuItemSpec` |
| Storage layer | `SwiftDataLibraryStoreSpec` (the storage contract `LibraryStoreContract`; no plaintext appears in the files), `DataCleanServiceSpec` (which clips are removed when over the limit) |
| Encryption (storage layer) | `FieldCipherSpec` (key derivation, ciphertext format, tamper and mix-up detection; pinned against values computed independently of the Swift implementation) |
| Startup decisions | `LibraryMigrationSpec` (store creation and verification, startup decisions, deleting the old Realm files once migrated and keeping them otherwise), `LibraryUnavailableSpec` (behavior when the encryption key is unavailable) |
| Thumbnails | `ClipThumbnailSpec` (actual downscaling, round-trip through the storage layer, regeneration after migration) |
| Secure items | `SecureMenuServiceSpec`, `SecureItemsTransferSpec` (import / export), `OnePasswordImporterSpec` / `OnePasswordImportFlowSpec` / `ZipArchiveReaderSpec` (import from 1Password), `SecureItemSearchSpec` (shared filtering rules; both screens agree), `SecureVaultSpec` / `SecureVaultServiceSpec` / `RecoveryKeyPromptSpec` (Secure Enclave protection: format, switching, recovery, sheets) |
| Secure picker panel | `CPYSecurePickerPanelSpec` (filtering, row composition, sub-panel, paging, the `s` shortcut) |
| History panel | `CPYHistoryPickerPanelSpec` (row structure / settings / sub-panel key handling), `ClipFullTextIndexerSpec` (full-text index and search filter) |
| Preferences window | `PreferencesLayoutSpec` (layout of every section in every language: nothing sticks out, nothing overlaps, text fits), `CPYPreferencesWindowControllerSpec` (key mapping, reading and writing settings) |
| Snippet editor | `SnippetEditorSpec` (key mapping, where edits are saved, switching between folders and snippets) |
| Key hints | `ShortcutHintSpec` (position and visibility of the badges shown while ⌘ is held) |
| History exclusion | `ClipboardConcealSpec` (concealed markers), `ExcludeAppServiceSpec` (excluded-app detection / persistence) |
| Secure Info window | `SecureInfoEditorSpec` (list filtering / editing state), `SecureInfoViewSpec` (row rendering / editability), `SecureInfoCommitFlowSpec` (save flow through the real Keychain), `SecureInfoKeyActionSpec` (key mapping), `SecureInfoUndoSpec` / `SecureInfoUndoFlowSpec` (undo), `SecureFieldRowInteractionSpec` (row layout / reorder grip / the ⋯ and context menu), `SecureInfoDragReorderSpec` (drag-and-drop reordering), `SecureInfoActionMenuSpec` (actions at the top), `SecureAttachmentSpec` / `SecureAttachmentStoreSpec` / `SecureAttachmentFlowSpec` (attachments: format, storage, window flow and settings), `SecureInfoHistorySpec` (value history), `SecureFieldRowLifecycleSpec` (stale-row write-back guard) |
| TOTP | `TOTPServiceSpec`, `TOTPRegistrationFlowSpec`, `PasteServiceTOTPSpec` |
| Encryption | `CryptoServiceSpec`, `CryptoServiceDataSpec` (in-memory encryption, iteration-count compatibility), `ClipDataStoreSpec`, `CryptoPasswordQRCodecSpec` (fingerprint-password QR sharing), `CryptoWindowSpec` (input rules, keys and completion of the encryption window), `PasswordTransferSpec` (masking in the password generator / fingerprint password manager, and automatic removal of the QR code) |
| Dependencies | `AcknowledgementsSpec` (the bundled license list matches `Package.resolved`, is identical to `NOTICE`, and includes the notices of Clipy / ClipMenu), `LetsMoveBundleSpec` (LetsMove reads its translations from the module bundle) |
| Picker presentation / storage | `PickerPanelPresentationSpec` (the panels can be shown and take key input without bringing Thoth to the front), `StorageSeparationSpec` (the Debug build never touches the data of the Release build, and the Release storage names do not change) |
| Others | `DebugLogSpec` (debug information is recorded only when turned on, only as string-free events; permissions; deletion), `HotKeyServiceSpec`, `PasswordGenerateServiceSpec`, `LoginItemServiceSpec` (login item sync decision) |

To run a single spec, use e.g. `-only-testing:ThothTests/CryptoServiceSpec`.

### Investigating on a user's machine (debug information)

Bringing the target app back to the front, sending ⌘V, and showing the menus (hotkey → authentication → panel) are flows whose bugs tend to be hard to reproduce locally. `DebugLog` (`Thoth/Sources/Utility/DebugLog.swift`) records those steps to `~/Library/Logs/Thoth/debug.log`, **only while the user has turned on Preferences > Beta > "Save debug information"**. To investigate, ask the user to turn it on, reproduce the problem, and share the file (the "Show" button in Preferences reveals it in Finder).

As an open-source app that handles secure information, Thoth never records what the user does without them knowing:

- **Off by default, and nothing is written while it is off** (neither to the file nor to the macOS unified log). Turning it off deletes the saved files (and anything left over is deleted at launch if it is off)
- Only the events listed in `DebugEvent`, with booleans, numbers and timestamps, can be written. **No case takes a string**, so copied content, secure item values or names, and the names or bundle IDs of the apps used cannot get in by construction (`DebugLogSpec` checks that no case carries a string)
- What is and is not saved is stated in the description next to the switch
- The file is readable only by the user (folder 0700, file 0600); past 512 KB it keeps one previous generation and starts a new file

### Reading a test failure

A failure prints three things to stdout. The log is long, so `grep -E "error:|Failing tests" -A 20` is the fastest way in.

1. **Where it failed, expected vs actual** — file:line / spec / describe / it / expected / actual:

   ```
   /Users/…/ThothTests/SecureItemSearchSpec.swift:188: error: -[ThothTests.SecureItemSearchSpec 絞り込み, マスクを掛けた値では探せない] : expected to be empty, got <[GitHub, AWS Console, 社内ポータル]>
   ```

2. **The list of failing tests** (end of the log):

   ```
   Failing tests:
       SecureItemSearchSpec.絞り込み, マスクを掛けた値では探せない()
   ```

3. **The tally** — `Executed 728 tests, with 1 failure (0 unexpected)` followed by `** TEST FAILED **`

### Conventions for writing specs

How useful the output above is comes down almost entirely to how the spec is written.

- **Name each `it` as "condition → expected result"**, so the failure list alone tells you what broke.
  Good: "マスクを掛けた値では探せない", "Fails to decrypt with a wrong password".
  Avoid: "検索", "Save key combos" — names that only identify the subject.
- **Fail loudly when a precondition breaks.** `guard let x = … else { return }` makes the test go **green without verifying anything**; use `fail(…)` before returning.
- **Assert on contents, not booleans.** `expect(items.isEmpty) == true` prints only `expected to equal <true>, got <false>`; `expect(items).to(beEmpty())` prints the actual contents
  (keep the boolean form, `expect(x?.isEmpty) == false`, when the subject is Optional — `beEmpty()` treats nil as "not empty").
- **Inside loops, pass `description:`** so the failing input is named (see "画面間で条件が揃っていること" in `SecureItemSearchSpec`).
- **Put a header comment on every spec file**: what it pins down and under what assumptions. If it touches shared state (UserDefaults, keychain, temporary folders), state the cleanup contract there too.
- **Before committing a new test, revert the implementation and confirm it fails.** This is what keeps tests that detect nothing out of the suite.
- **Check screen layout with invariants, not literal coordinates.** For the Preferences window, `PreferencesLayoutSpec` checks "nothing sticks out, nothing overlaps, text fits" in every language at once. A new section is covered as soon as it is added to `PreferencePane`. If a translation does not fit, widen the frame or shorten the translation.
- **Build windows in code with constraints, not in Xibs.** `MainMenu.xib` is the only one left. Add strings to `Localizable.strings` in all 7 languages.

---

## 4. Building (CLI)

### 4-0. First-time Setup

1. **Install Xcode itself (27 series).** `xcodebuild` needs the full Xcode; the Command Line Tools alone are not enough.
2. **Select that Xcode and finish its first-launch setup.**

   ```bash
   # Check which Xcode is selected (/Applications/Xcode.app/Contents/Developer is what you want)
   xcode-select -p
   # If the Command Line Tools are selected, switch to the full Xcode
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   # Accept the license and install additional components (launching Xcode once does the same)
   sudo xcodebuild -license accept
   xcodebuild -runFirstLaunch
   ```

3. **Do the first build while online.** Xcode and `xcodebuild` fetch the dependencies (Swift packages), and `scripts/tool.sh` fetches the development tools (SwiftLint / SwiftGen / BartyCrouch), automatically during the build. To fetch them ahead of time:

   ```bash
   xcodebuild -resolvePackageDependencies -project Thoth.xcodeproj -scheme Thoth   # Swift packages
   scripts/tool.sh --install                                                     # development tools
   ```

Homebrew, Ruby and CocoaPods (`bundle exec pod install`) are not needed. Open `Thoth.xcodeproj` in Xcode (there is no `Thoth.xcworkspace`).

> **Switching an existing working copy from the CocoaPods era (up to v1.5.0):** the leftover `Pods/`, `vendor/` and `.bundle/` are no longer used (none of them are tracked by git, so you may delete them; building a commit from v1.5.0 or earlier again needs `bundle exec pod install` once more). If a `Thoth.xcworkspace` folder is still there, don't open it; open `Thoth.xcodeproj` instead.

### 4-1. Unit Tests (pre-build check)

Run the command in "3. Testing" above and confirm `** TEST SUCCEEDED **`.

### 4-2. Code Style Check

Run SwiftLint (config: `.swiftlint.yml`, targets: `Thoth/Sources` and `ThothTests`).

```bash
scripts/tool.sh swiftlint   # run from the project root
```

It ends with `Done linting! Found <count> violations, <count> serious in <count> files.`

- **There must be no violations.** v1.6.2 cleared all existing warnings (70) and set `strict: true` in `.swiftlint.yml`, so **warnings are treated as errors**. A single violation counts as `serious` and makes the build script phase fail.
- Where a rule genuinely cannot be followed, add `// swiftlint:disable:this <rule>` on that line and explain why in a comment just before it (e.g. `nesting` for `SecureMenuItem.Field.Kind`, which stays nested because it is part of the storage format). When a file or type grows too long, split it by concern into extension files instead of loosening the limits (e.g. `SecureMenuService+Keychain.swift`, `SecureMenuServiceSpec+Storage.swift`).

> **Note:** The Xcode build script phase runs the same SwiftLint (0.65.1, fetched by `scripts/tool.sh`). The build script phase can be skipped with the `SKIP_SWIFTLINT=1` environment variable (e.g. for faster builds).

Key style values (`.swiftlint.yml`):

| Item | Limit |
|---|---|
| Line length | 300 chars max |
| File length | 500 lines (warning) / 1000 lines (error) |
| Type body length | 300 lines (warning) / 400 lines (error) |
| Function body length | 100 lines (warning) / 200 lines (error) |

### 4-3. Build (Debug / Release)

Linting runs during the build; add `SKIP_SWIFTLINT=1` to skip it for faster CLI builds. SwiftGen (generating `Thoth/Generated/`) and BartyCrouch (syncing the strings of `MainMenu.xib`) also run on every build, before compilation.

```bash
# Clean (as needed)
SKIP_SWIFTLINT=1 xcodebuild -project Thoth.xcodeproj -scheme Thoth -configuration Debug clean
SKIP_SWIFTLINT=1 xcodebuild -project Thoth.xcodeproj -scheme Thoth -configuration Release clean
# For a fully clean state, also delete DerivedData
# (this also removes the fetched Swift packages, which the next build fetches again; needs network)
rm -rf ~/Library/Developer/Xcode/DerivedData/Thoth-*
# Output of -derivedDataPath build/DerivedData below and of make_dmg.sh lives under build/
rm -rf build

# Debug build
SKIP_SWIFTLINT=1 xcodebuild -project Thoth.xcodeproj -scheme Thoth -configuration Debug build

# Release build
SKIP_SWIFTLINT=1 xcodebuild -project Thoth.xcodeproj -scheme Thoth -configuration Release build
```

To specify the output location:

```bash
SKIP_SWIFTLINT=1 xcodebuild -project Thoth.xcodeproj -scheme Thoth \
  -configuration Release build -derivedDataPath build/DerivedData ARCHS=arm64
# → produced at build/DerivedData/Build/Products/Release/Thoth.app
```

Passed on the command line, `ARCHS=arm64` also applies to the Swift package targets, so the packages are built for arm64 only too (the project's `ARCHS` is not inherited by packages; same as `make_dmg.sh`).

Launch / install the built app:

```bash
open build/DerivedData/Build/Products/Release/Thoth.app

# or install into Applications (quit the running Thoth and delete the old app before copying)
osascript -e 'quit app "Thoth"'
rm -rf /Applications/Thoth.app
cp -R build/DerivedData/Build/Products/Release/Thoth.app /Applications/
```

> **Why delete the old app first:** `cp -R` does not replace an existing `Thoth.app`; it merges into it. A `Thoth.app` from v1.5.0 or earlier (CocoaPods) has frameworks in `Contents/Frameworks/` that are no longer used, and leaving them there breaks the app's signature. Deleting the app does not delete history, snippets or secure items (`~/Library/Application Support/` and the keychain).

#### Running a Debug build next to the Thoth you use every day

The Debug build never touches the data of the Release build. Everything is stored separately (the keychain and log names come from `Constants.Storage`; the rest follows the bundle ID).

To launch it on its own, build with `ENABLE_DEBUG_DYLIB=NO`. Without it, the main code is split into `Thoth.debug.dylib`, and after Thoth re-signs itself on first launch, macOS refuses to load that file and the app cannot start.

```bash
SKIP_SWIFTLINT=1 xcodebuild -project Thoth.xcodeproj -scheme Thoth -configuration Debug build \
  -derivedDataPath build/DerivedData-trial ENABLE_DEBUG_DYLIB=NO
open build/DerivedData-trial/Build/Products/Debug/Thoth.app
```

| Storage | Release | Debug |
|---|---|---|
| Preferences (UserDefaults) | `io.github.boyaki-machine.Thoth` | `io.github.boyaki-machine.Thoth.debug` |
| History and snippets (`~/Library/Application Support/`) | `io.github.boyaki-machine.Thoth`, `Thoth` | `io.github.boyaki-machine.Thoth.debug`, `ThothDEBUG` |
| Secure items and encryption keys (keychain service) | `io.github.boyaki-machine.Thoth.SecureMenu`, `.Database` | `io.github.boyaki-machine.Thoth.debug.SecureMenu`, `.Database` |
| Debug information (`~/Library/Logs/`) | `Thoth` | `ThothDEBUG` |

These are still shared:

- **The clipboard and the hotkeys.** While both are running, copied content goes into both histories and both react to the same hotkey. Quit the Release version while trying the Debug build.
- **The signing certificate "Thoth Local Signing".** The same one is reused. Keychain items are protected by "bundle ID + certificate", so the Debug build does not gain unprompted access to the items of the Release version.

The Debug build needs its own pasting permission ("System & App Protection Override" on macOS 27.3 and later, "Accessibility" on earlier versions).

### 4-4. Building a Distribution DMG

A script builds the Release app and packages a DMG in one command.

```bash
make dmg                # for distribution: Developer ID signature + notarization + Gatekeeper check
./scripts/make_dmg.sh   # for yourself / family: ad-hoc signed (no certificate needed)
```

**What it does:**

1. Prepares the development tools (`scripts/tool.sh --install`; does nothing if already fetched)
2. Fetches the Swift packages into `build/SourcePackages` and regenerates the third-party license list (`scripts/update-acknowledgements.swift`; warns you to commit it if the list changed)
3. Builds the `Release` configuration (output under `build/DerivedData`; passes `ARCHS=arm64` so the packages are also built for arm64 only)
4. Stages `Thoth.app`, a symlink to `/Applications`, and the window background (`scripts/make-dmg-background.swift` draws the arrow and the instructions at normal and Retina resolution; they are combined into one TIFF)
5. Creates a writable DMG with `hdiutil`, mounts it, and has Finder (AppleScript) set the window: size 560 × 370 (tall enough that the bar macOS 27 Finder shows at the bottom does not cover the instructions), no toolbar, 128 pt icons, `Thoth.app` on the left of the arrow and `Applications` on the right. Finder writes this into the DMG's `.DS_Store`. Finder sometimes leaves its default (wide) window size there, so the script checks the recorded size and tries up to 3 times. If it is still wrong, `make dmg` stops with an error, while an ad-hoc signed build warns and continues
6. Converts it to a compressed DMG (UDZO)

The first run asks for permission for the terminal to control Finder (System Settings > Privacy & Security > Automation). If it is refused or fails, a DMG without the window layout is created (the contents are the same). To adjust only the look, `./scripts/make_dmg.sh --dmg-only` rebuilds the DMG from an existing `build/DerivedData/.../Release/Thoth.app` without building. On macOS 27, `hdiutil` prints deprecation warnings, but it works.

**Output:** `build/Thoth-<version>.dmg` (the version is read automatically from `CFBundleShortVersionString` in `Info.plist`; `build/` is in `.gitignore`, so it is not committed)

**Release date:** the release date shown in Preferences > About Thoth is derived automatically
from the date the version tag `v.<version>` (e.g. `v.1.5.1`) was applied on `main` (the annotated tag's
tagger date). `make_dmg.sh` reads that date and injects it via the `THOTH_RELEASE_DATE`
build setting into `Info.plist`'s `ThothReleaseDate` (no manual update needed). Therefore,
build the DMG **after merging `develop` into `main` and creating the tag**. A
development build without a tag leaves it empty, and the release date is not shown.

**Requirements:**

- macOS + the full Xcode (27.3 or later for builds you distribute; `xcodebuild`; complete the setup in 4-0 first). `hdiutil` and `osascript` ship with macOS, so no extra install is needed
- Network access the first time (to fetch the development tools into `.tools/` and the Swift packages into `build/SourcePackages`)
- Apple Silicon (arm64)-only build
- Ad-hoc signing (no notarization) unless `--developer-id` is given

**Usage:** quit the running Thoth, then open the produced DMG and drag `Thoth.app` into `Applications` (if it is already there, choose "Replace"; Finder's replace swaps the whole app, so nothing gets merged the way `cp -R` does).

#### Developer ID Signing and Notarization (`make dmg`)

Produces a DMG that Gatekeeper does not block on other Macs (it runs `make_dmg.sh --developer-id`). Three things are added to the steps above:

- `Thoth.app` and the DMG are signed with a Developer ID (with the Hardened Runtime and the entitlements)
- The DMG is sent to Apple for notarization, and the result is stapled to the DMG
- The finished DMG is mounted, and the signatures of the DMG and the app in it are checked, along with the Gatekeeper verdict (`spctl`; the app must be `Notarized Developer ID`)

If any of this fails, `build/Thoth-<version>.dmg` is not created.

**Setup (once per Mac):**

1. Join the Apple Developer Program and create a "Developer ID Application" certificate in Xcode (Settings > Accounts > Manage Certificates)
2. Create an app-specific password at [Apple Account](https://account.apple.com/)
3. Store the notarization credentials in the keychain. Enter the Apple Account, the app-specific password, and the Team ID interactively (passed as command arguments, they would stay in the shell history)

   ```bash
   xcrun notarytool store-credentials thoth-notary
   ```

**Settings (not needed with the defaults):** write them in `Signing.local.xcconfig` at the repository root (ignored by git). An environment variable of the same name takes precedence.

```
// Example: use a profile already stored for another app (it can be shared within the same team)
THOTH_NOTARY_PROFILE = <profile name>
```

| Setting | Purpose |
|---|---|
| `THOTH_SIGN_IDENTITY` | Name or SHA-1 of the certificate. Needed only when there are several Developer ID Application certificates (see `security find-identity -v -p codesigning`) |
| `THOTH_NOTARY_PROFILE` | Name of the credential profile. Defaults to `thoth-notary` |

If only the notarization failed, for example, `make dmg DMG_OPTIONS=--dmg-only` skips the build and starts over from signing. `make dmg DMG_OPTIONS=--skip-notarize` skips notarization (for local checks only; Gatekeeper blocks the result, so do not distribute it).

> **About the certificate name:** for an individual membership, the certificate name contains the developer's real name, and anyone can read it from the signature of the distributed app. It is not written in the repository, and the script does not print it.

> **Switching from a self-signed version:** the app's signature changes, so users have to allow keychain access and grant the pasting permission once (see "5. Code Signing and the Pasting Permission").

> **Note (first launch of an ad-hoc-signed DMG on the target Mac):** because the build is ad-hoc-signed,
> Gatekeeper blocks it. On the target Mac, either right-click → **Open** to allow it
> once, or strip the quarantine attribute:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/Thoth.app
> ```

---

## 5. Code Signing and the Pasting Permission

### Automatic Re-signing (`CodeSignService`)

Secure items are stored in the macOS login keychain, and a keychain item's ACL is bound to the code signature of the app that created it. With ad-hoc signing (a local build without a certificate), the binary hash changes on every rebuild, so the keychain treats it as a "different app" and existing items become unreadable.

To avoid this, the app checks its own signature at launch and automatically re-signs itself with a device-specific certificate named **Thoth Local Signing**.

1. On launch, checks whether it is already signed with this certificate or a Developer ID, with the Hardened Runtime (does nothing if so)
2. If unsigned (ad-hoc), looks for the certificate in the login keychain (reuses it if generated in a past launch; otherwise generates a self-signed code-signing certificate and stores it — once per device)
3. Re-signs its own `.app` bundle (adding the Hardened Runtime with `--options runtime` and keeping the build's entitlements with `--preserve-metadata=entitlements`) and relaunches automatically

Because the same device always signs with the same certificate, the keychain ACL matches even across versions.

#### Distributed Versions Signed with a Developer ID

Versions built with `make dmg` are not re-signed. The Developer ID designated requirement (identifier + Team ID) stays the same across versions and certificate renewals, and overwriting it with the self-signed certificate would invalidate the notarization. The check uses a code requirement, not the certificate name (`CodeSignService.developerIDRequirement`).

To the keychain, the self-signed and the Developer ID versions are different apps. No data is lost, but switching between them needs the following:

- **Self-signed → Developer ID:** on the first launch, macOS shows a permission dialog for each keychain item. Enter the login password and choose "Always Allow". If you deny it, the items are not overwritten, and you can allow access after relaunching. The pasting permission must be granted again as well.
- **Developer ID → self-signed (going back to an older version):** the same dialog appears for items newly created by the Developer ID version. Items created by the self-signed version remain readable.

Notes:

- A macOS confirmation dialog (certificate trust, signing-key usage) may appear on the **first launch only** on a device. Choose "Always Allow".
- Because the signature changes, you must **re-grant the pasting permission** after the first re-signing (not needed on later version updates).
- To disable re-signing, launch with the `--thoth-skip-resign` argument.
- **Hardened Runtime (v1.6.6 and later).** Without the Hardened Runtime, any other process running as the same user can inject code into Thoth (for example with `DYLD_INSERT_LIBRARIES`), and the injected code can read the secure items from the keychain as Thoth without any prompt. The app target therefore sets `ENABLE_HARDENED_RUNTIME = YES`, and Release sets `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO` (so `get-task-allow`, which allows a debugger to attach, is not included). The entitlements are in `Thoth/Supporting Files/Thoth.entitlements` (camera only); declare there any new capability needed under the Hardened Runtime (Apple Events, microphone, and so on). Apps re-signed by v1.6.5 or earlier get the Hardened Runtime on their next launch. The designated requirement (identifier + certificate) does not change, so keychain access and the pasting permission carry over.
- If any step fails, the app continues to run ad-hoc-signed (search `CodeSignService` in Console.app for logs). In that case, generation of the database / clip encryption keys is deferred until the next stably-signed launch (see [DESIGN.md](DESIGN.md)).

### The Pasting Permission ("System & App Protection Override" on macOS 27.3 and Later)

In macOS 27.3, "Accessibility" became "System & App Protection Override" for apps that are not assistive technologies, and users can allow either everything (Override System Protections) or individual apps (Choose Apps).

- `AXIsProcessTrusted()` returns **true if even one app is allowed**. Before pasting, Thoth checks the actual target with `kAXTrustedCheckOptionTargetBundleIdentifier` (`AccessibilityService.pastePermission(for:)`). If it is not allowed, Thoth sends nothing and shows the guide.
- For apps set to "Ask First", an AX query makes macOS show its own prompt. No API distinguishes this from a denied app, so Thoth checks for a window of the macOS app that shows the prompt (`universalAccessAuthWarn`) and does not show its guide on top of it.
- Asking for access to an app that is not allowed with `kAXTrustedCheckOptionPrompt` does not make macOS show a prompt (checked on 27.3.1), so the guide gives the steps in System Settings instead.
- This constant exists only in the macOS 27.3 SDK. It is wrapped in `#if compiler(>=6.4.4)` so that older versions of Xcode can still build Thoth, but such builds do not check each target. **Use Xcode 27.3 or later for builds you distribute.**
- The debug information (a beta feature) records only whether permission was granted, never app names.
- macOS 27.3 shows the use of this permission in the menu bar. A CGEvent tap counts as **"accessing" for as long as it exists, even while disabled**, so Thoth creates it only while the snippet menu is open (`MenuKeyTap`). The "accessed" history that remains afterwards is kept by macOS. It stays even after the app quits and is cleared when the screen is locked (logged as `Clearing the usage history: lock`). We have found no way for an app to clear it. To see what macOS recorded, run `log show --predicate 'process == "AXVisualSupportAgent"'` (checked on 27.3.1).

### About Permission Entry Duplication

macOS permission management (TCC) identifies an app by "bundle ID + signing requirement", so repeatedly building ad-hoc-signed adds duplicate Thoth entries in System Settings.

This app performs the permission check **only after** re-signing completes (the pre-re-sign ad-hoc binary is never registered with TCC), so once you grant permission while signed with "Thoth Local Signing", the same entry is reused across later versions.

Old entries accumulated from past builds cannot be removed automatically, so reset them once with the following, then re-grant permission to the newly launched Thoth.

```bash
tccutil reset Accessibility io.github.boyaki-machine.Thoth
```

Also, because a changed launch location (path) can make entries appear separate, it is recommended to always place and launch the app from the same location (e.g. `/Applications` or `~/Applications`).
