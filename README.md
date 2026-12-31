<div align="center">
  <img src="./Resources/thoth_logo.png" width="400">
</div>

<br>

**Thoth** is a clipboard extension app for macOS. It is a personal, feature-extended fork of the original [Clipy](https://github.com/Clipy/Clipy), adding secure item management, password generation, and file encryption.

**Requirements:** macOS 15.0 (Sequoia) or later · Macs with Apple silicon (M-series) only (does not run on Intel Macs)

> 日本語版は [README_JP.md](README_JP.md) を参照してください。

---

## Table of Contents

- [1. About This App](#1-about-this-app)
- [2. Features](#2-features)
- [3. Installation & Running](#3-installation--running)
- [4. Settings](#4-settings)
- [License](#license)
- [Special Thanks](#special-thanks)

---

## 1. About This App

This project is a fork of **[Clipy](https://github.com/Clipy/Clipy)** (MIT licensed), an open-source clipboard extension app for macOS, extended with additional features.

It keeps the clipboard history and snippet features of the original Clipy, and adds:

- **Secure item management** — paste passwords, TOTP, and other sensitive values directly without leaving them on the clipboard. Related URLs and memos can be kept alongside them
- **Password generation** — generate random passwords with configurable rules
- **File encryption / decryption** — encrypt files and folders in an openssl-compatible format

### About the Name "Thoth"

This app started as a fork of Clipy, but as its own features grew and the differences became substantial — and out of respect for the original developers' wish that derivatives not use the Clipy name — it was renamed **Thoth**.

Thoth is the ancient Egyptian god of **scribes, records, and wisdom**. The name of the god who writes down every word and guards secret knowledge felt fitting for an app that records your clipboard and manages your secrets. In Japanese, "Thoth" also happens to sound exactly like "tote (bag)" — a bag you can toss anything into. In the hieroglyph display mode (a joke feature), the app name is written as 𓍹𓆓𓎛𓅱𓏏𓇋𓍺, the spelling of Djehuty, Thoth's ancient Egyptian name.

### Acknowledgements

Deep thanks to the developers of Clipy for publishing such a great app as open source, and to [@naotaka](https://github.com/naotaka) who published its origin, [ClipMenu](https://github.com/naotaka/ClipMenu). This project stands on the shoulders of these predecessors.

This app is provided under the MIT license. The attribution and original developers' credits are preserved as-is in the source code and commit history.

> For developer information (environment, build steps), see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
> For data formats, cryptographic specifications, and design policy, see [docs/DESIGN.md](docs/DESIGN.md).

### A Note from the Developer

All new implementation in this application was written by an AI Agent. The only thing the developer actually wrote is this sentence — everything else was implemented by the AI Agent based on the developer's specifications. Testing and security checks were done with care, but please use this app at your own risk.

---

## 2. Features

### 2-1. Clipboard History & Snippets (from the original Clipy)

Keeps a history of copied content that you can re-paste from a menu. Frequently used boilerplate text can be registered as snippets.

**How to use:**

- Content you copy (⌘C) is automatically accumulated in the history
- Open a menu with a hotkey and select an item to paste it into the frontmost app

| Menu | Default hotkey |
|---|---|
| Main menu (search + history + snippets + tools + settings) | **⌘⇧V** |
| Copy history window (search + history only) | **⌘⌃V** |
| Snippet menu | **⌘⇧B** |

- The main menu and the copy history window appear as panels with a search box at the top (clicking the status bar icon also opens the main menu)
- Right-clicking (or Control-clicking) the status bar icon opens a menu with "Preferences..." and "Quit Thoth"
- Sections are separated by a line and a bold heading, with the hotkey that opens that menu directly shown on the right (it follows the setting in Preferences)
- Copy history is shown in groups of 10 (`1 - 10`, `11 - 20`, ...); hovering over a group shows its items in a submenu, where the number keys `1`–`9` and `0` (the 10th) select an item directly (numbering can also start at 0 in Preferences)
- Press `/` to move to the search box and narrow the history down incrementally. The search covers not only titles but the **full text of the copied content**, and hits stay in their original groups
- Inside menus you can navigate with arrow keys or vim-style `hjkl` keys
- Hold **⌘** while choosing a history item to paste it without formatting. You can change the key or turn this off under **Beta** in Preferences
- The maximum history size, display format, excluded apps, etc. can be adjusted in Preferences (see [4. Settings](#4-settings))

**Editing snippets:**

Choose **Edit Snippets...** from the main menu. Pick an entry in the list on the left, then edit its name and content on the right. Changes are saved automatically.

| Action | Key |
|---|---|
| Add a snippet / add a folder | `⌘N` / `⇧⌘N` |
| Delete the selected entry (while in the list) | `⌘⌫` |
| Finish typing and return to the list / close | `Esc` |

- Turn off **Show in menu** to take an entry out of the menu without deleting it
- Select a folder to assign a hotkey that opens only that folder's snippets
- Import and export are under **⋯** below the list

### 2-2. Secure Items

Paste passwords, TOTP, and other sensitive values directly into any app **without leaving them in the copy history** (TOTP does not go through the clipboard at all, unless it cannot be typed because permission is missing; other values are on the clipboard only for the moment of pasting, and the previous content is put back right after). Items are stored encrypted in the macOS Keychain and protected by Touch ID / password authentication every time the menu is opened.

**How to use:**

- Press the hotkey to authenticate, then pick a parent item and a field to paste it directly into the frontmost app

| Menu | Default hotkey |
|---|---|
| Secure menu | **⌘⇧.** |

- Inside the menu you can navigate with arrow keys or vim-style `hjkl` keys
- More than 10 items are split into pages. Press `Ctrl+l` or `Ctrl+→` for the next page, `Ctrl+h` or `Ctrl+←` for the previous one
- Press `/` to move to the search box and narrow items down incrementally. The search covers titles and labels plus **unmasked values (text, URL and secret memo), memo bodies, and the names and memos of attachments** (masked values and TOTP secrets are excluded). The Secure Info window's search uses the same rules
- The hotkey can be changed in **Preferences → Shortcuts → Secure menu**

| Feature | Detail |
|---|---|
| **Keychain storage** | All values are stored encrypted in the macOS login keychain and never synced to iCloud. The login keychain is protected by your login password, so choose one that is hard to guess. Turning on [Secure Enclave protection](#secure-enclave-protection-optional) adds encryption with a key that works only on this Mac |
| **Biometric lock** | Touch ID (or login password) is required before the menu appears. Within 30 seconds of a successful authentication, re-authentication is skipped so you can pick ID / password / TOTP in a row |
| **Two-level menu** | Select a parent item (e.g. "GitHub"), then a specific field (e.g. "Password") |
| **Direct paste** | The selected value is pasted straight into the app you were using when you pressed the hotkey. It stays out of Thoth's copy history, and once the paste is done the clipboard goes back to what it held before. TOTP is typed as keystrokes directly, leaving no trace in any history |
| **Continue-paste mode** | Re-opening the menu within 30 seconds highlights the previously selected field automatically |
| **TOTP support** | Register from an otpauth URI / QR code; a one-time code is generated and typed at selection time |

**Field kinds:**

An item can hold several fields, each of one of these kinds.

| Kind | Purpose | In the picker panel (⌘⇧.) |
|---|---|---|
| **Text** | Ordinary values such as an ID | Shown, can be pasted |
| **Password** | Values that should be masked | Shown as `••••••••`, can be pasted |
| **URL** | The login address | Shown with `🔗`, can be pasted. Can be opened in a browser from the Secure Info window |
| **Memo** | Information you only look up and never paste, such as a contract number, support contact, or what the credential is for. Can have multiple lines | **Not shown** (too long for the panel — Secure Info window only), but its body is still searchable |
| **Secret Memo** | Multi-line values that should be masked, such as an SSH private key or recovery codes | Shown as `••••••••`, can be pasted |
| **TOTP** | One-time password | Current code and remaining seconds are shown; typed on selection |

Fields of other kinds can also be taken out of the picker panel by turning on **Hide from Secure Menu** in the row's **⋯** menu. Hidden fields have a small mark next to the label.

Multi-line fields grow with their contents. Drag the grip at the bottom to set the height yourself, or double-click it to go back to automatic.

**Step 1 — Register your credentials**

Choose **Secure Info** from the main menu (**⌘⇧V**, also launchable with the `s` key while the menu is open). After a Touch ID / password prompt, the **Secure Info window** opens. The same window also opens from **Open Secure Info...** (`s` key) at the bottom of the secure item picker panel (**⌘⇧.**).

Pick an item in the left pane and edit its contents in the right pane.

1. Click **+** at the bottom left to add an item, then enter its **title** (e.g. "GitHub", "AWS Console")
2. Use **Add Field** at the bottom right to choose a kind (Text / Password / URL / Memo / Secret Memo)
3. Fill in the **label** (e.g. "Password") and the **value**
4. To add TOTP, use **Add TOTP...** at the bottom of the **Add Field** menu to import an otpauth URI / QR code
5. Use **Password Generator...** (**⌘G**) to create a password, then **Copy** it and paste it into the value field (reveal a masked field with 👁 first)
6. Edits are saved automatically (**⌘S** saves explicitly)

Settings and import / export are in the **☰** menu at the top right, next to the undo / redo buttons.

| Action | Key |
|---|---|
| Move the item selection | `j` / `k` |
| Reorder items / fields | `Ctrl+j` / `Ctrl+k` |
| Move to the right pane / back to the list | `l`, `→`, `Return` / `h`, `←` |
| Search | `/` or `⌘F` |
| Add / delete an item | `⌘N` / `⌘⌫` |
| Copy the 1st–9th value from the top | `⌘1`–`⌘9` |
| Show / hide a value | `⌘Y` |
| Add a field | `⇧⌘N` |
| Attach files | `⇧⌘A` |
| Generate a password | `⌘G` |
| Undo / redo | `⌘Z` / `⌘⇧Z` |
| Secure Info settings | `⌘,` |
| Save / close the window | `⌘S` / `⌘W`, `Esc` |

**Hold ⌘ to see the keys available in the current window on its buttons.** This works in Secure Info as well as in the Preferences, snippet editor, encryption and password generation windows.

The **⋯** on each row holds reordering, value history, deletion, and **Always Hide the Value** (which masks a text or URL value the same way as a password).

**Attach files**

Files such as contracts or key files can be added to **Attachments** at the bottom of an item. Click **Attach Files...** or drag files onto the window. Attachments do not appear in the secure menu.

- **Download**: click ⬇, or drag the row to the Finder. Downloaded files are not encrypted. The original files you attached also stay where they were. **Download All...** saves all of them at once
- Each file can have a **memo** (Return starts a new line, Tab finishes). The date it was attached is recorded automatically
- Use the row's **⋯** to replace, rename or delete a file. `⌘Z` undoes a mistake. Stored files that are no longer used are moved (still encrypted) to the macOS Trash when you close the window
- Up to 200 MB per file. Combine a folder into a single file, such as a ZIP archive, before attaching it

Thoth stores the files encrypted. **Settings...** in the **☰** menu (`⌘,`) lets you change the following.

- **Location**: the default is `~/Library/Application Support/Thoth/Attachments`. If you choose another place, a `Thoth Attachments` folder is created in it and the stored files are moved
- **Password**: all attachments use the same one. A 40-character password mixing uppercase, lowercase, digits and symbols is created automatically when you attach the first file, so you normally never enter it. **If you also keep a copy outside Thoth, you can open the attachments even if the keychain is lost** (in the Encrypt / Decrypt window or with `openssl`). Changing it re-encrypts every file (your own password needs 20 or more characters with all four kinds)

**Step 2 — Paste a credential**

1. Click into the input field of the target app
2. Press the hotkey (default: **⌘⇧.**) — a Touch ID / password prompt appears
3. After authentication, the two-level menu opens
4. Select the parent item, then the field to paste

**Security characteristics:**

- Values are read from Keychain only at the moment of authentication
- Pasting a regular field temporarily uses the clipboard, but with a marker that keeps it out of history (`org.nspasteboard.ConcealedType`), and **about 2 seconds after the paste the clipboard is restored to its previous content** (so the pasted value cannot be pasted again with ⌘V; if you copy something else in the meantime, that is kept)
- When Thoth cannot paste for you (the “Paste right after choosing” preference is off, or the pasting permission is missing), the value is left on the clipboard so you can paste it yourself, and cleared after 30 seconds
- TOTP does not go through the clipboard; it is typed as keystrokes directly. Only when it cannot be typed because the pasting permission is missing is the code put on the clipboard, with the same marker, and cleared after 30 seconds
- The Secure Info window shows values in plaintext, so it is protected as follows:
  - Touch ID / password authentication is required before it opens
  - Passwords are always masked. 👁 reveals a value temporarily, but it is **re-masked automatically after 30 seconds**, and immediately when the window becomes inactive
  - TOTP secrets are never shown — only the current code is
  - The window is **excluded from screen sharing and screen recording** (so it cannot leak into a shared screen; as a trade-off it does not appear in screenshots either)
  - Screen lock and sleep close the window automatically (even with a dialog open), and its in-memory contents are discarded on close
  - Copying a value also uses the history-excluding marker and clears the clipboard after a short delay

#### Secure Enclave protection (optional)

This setting encrypts your secure info and fingerprint password with a key held in the Secure Enclave of this Mac (off by default). Turn it on with **Protect with Secure Enclave** under Preferences → **Secure Info**. The number of authentications and the way you use Thoth stay the same.

| What might happen | Off | On |
|---|---|---|
| Someone steals the keychain file or a backup and also learns your login password | Can be opened | Cannot be opened on another device |
| Malware reads the keychain contents while you use the Mac | Plaintext may be read | Only ciphertext is read; using the key requires Touch ID or the login password |
| Someone steals the Mac itself and knows your login password | Can be opened | Can be opened |
| Malware reads the memory of Thoth right after you authenticate | May be read | May be read |

- Save the **recovery key** shown when you turn it on in a password manager (such as Passwords on iPhone or Google Password Manager on Android). You need it when the key becomes unusable because of a hardware failure, a new Mac, or reinstalling macOS.
- **Without the recovery key or an [exported file](#4-settings), nobody can open your secure info.** The recovery key alone is not enough either: the encrypted secure info left in the keychain of the Mac is also needed. Export a backup as well, in case you lose the whole Mac.
- Do not keep the password or one-time password for the place where you saved the recovery key only in Thoth.
- On the same screen you can check that the recovery key still works, or renew it.
- While it is on, Thoth v1.6.6 and earlier cannot open your secure info (nothing is deleted). Turn it off before going back to an earlier version.
- Backups made before you turned it on (such as Time Machine) still contain your secure info in the previous format.
- When turned on under macOS 26 or later, a method that is hard to break even with a quantum computer (ML-KEM) is used as well.

### 2-3. Password Generation

Generates a random password with configurable rules. Randomness comes from the OS CSPRNG (`SecRandomCopyBytes`).

**How to use:**

Choose **Generate Password** from the main menu (also launchable with the `p` key while the menu is open) to open the generator window.

- **Length**: set with a slider or a numeric field
- **Character types**: any combination of letters / digits / symbols / mix upper and lower case
- **Arrange for easy typing**: a mode that groups characters by type to reduce keyboard-type switching (e.g. on smartphones)
- **⟳** next to the password (`⏎`) generates another one
- **Copy** (`⌘C`) puts the result on the clipboard (with a concealed marker; auto-cleared after a while)
- **Give to Another Mac...** (`⌘K`) shows a QR code you can photograph with your smartphone and take to another Mac (see ["Passing the fingerprint password via QR code" in 2-4](#passing-the-fingerprint-password-via-qr-code))

Password generation can also be invoked from the Secure Info window (**Password Generator...** / **⌘G**) and the fingerprint-password management window. The window is the same wherever it is opened from; you take the result with **Copy**.

### 2-4. File Encryption / Decryption

Encrypts and decrypts files and folders with a password. Encryption is done entirely in-process (passwords are never passed to an external command), and uses an **openssl-compatible container format**, so files can be decrypted with only the `openssl` command even on a machine where Thoth is not installed.

**How to use:**

Choose **Encrypt / Decrypt** from the main menu (also launchable with the `e` key while the menu is open) to open the window.

1. Drop one file or folder on the frame, or pick it with **Choose...** (⌘F). Choosing an `.enc` file switches to **Decrypt** automatically
2. Check the output name and enter a password (**Touch ID** (⌘T) recalls a registered fixed password)
3. Press **Encrypt** (⌘E) or **Decrypt** (⌘D) at the bottom right
4. After encryption, the window offers **Show in Finder** and the openssl command that decrypts the file without Thoth (**Copy** to grab it)

- You can also choose **Encrypt** or **Decrypt** yourself at the top. Pressing the key of the other one (⌘E / ⌘D) switches to it

- Encrypted files use the `.enc` extension
- Folders are packed into a tar archive before encryption and unpacked automatically on decryption

#### Passing the Fingerprint Password via QR Code

This feature hands the fingerprint password (the fixed password recalled via Touch ID) over to another machine using a QR code, so you never have to send the password itself through plaintext e-mail or chat when exchanging encrypted files across machines.

**How to use (sender → receiver):**

1. Open **Manage Fingerprint Password...** from the Encrypt / Decrypt window and authenticate with Touch ID
2. Press **Give to Another Mac...** (⌘K) and **take a photo of the QR code with your smartphone**
3. On the receiving Mac, open the same **Manage Fingerprint Password** and press **Receive from Another Mac...** (⌘R; camera access permission is required on first use)
4. Show the photo to the Mac's camera — the password fills the field
5. Press **Register / Update** to save it (nothing is saved until you do)

- The password is masked. 👁 (⌘Y) reveals it, and it is masked again after 30 seconds or when you leave Thoth
- The QR code also appears only when you ask for it, and disappears after 30 seconds or when you leave Thoth
- These windows and the password generator are kept out of screen sharing and screen recording (including screenshots)
- The QR code embeds the password with a `thoth-cpw:v1:` prefix that is validated on reading, so unrelated QR codes (such as TOTP otpauth codes) are never imported by mistake
- The password generator window ([2-3](#2-3-password-generation)) can show a QR code in the same format, enabling a "generate → photograph → read on another machine" flow for distributing a new shared password

> **Note:** The QR code represents the password itself. Handle the photo carefully (cloud sync, sharing, etc.) and delete it once the transfer is done.

#### Decrypting with openssl (recovery without Thoth)

An encrypted file is a 45-byte custom header followed by a standard `openssl enc` body. **Strip the 45-byte header first** before passing it to openssl (passing it directly causes a `bad magic number` error).

```sh
# Decrypt a file (use -iter 200000 for files encrypted with v1.6.6 or earlier)
tail -c +46 secret.txt.enc | openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 \
  -pass pass:YOUR_PASSWORD -out secret.txt

# For a folder, the output is a tar archive
tail -c +46 myfolder.enc | openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 \
  -pass pass:YOUR_PASSWORD -out myfolder.tar && tar -xf myfolder.tar
```

The iteration count for `-iter` is stored in the file. If you do not know which version encrypted it, check with:

```sh
printf '%d\n' 0x$(xxd -s 9 -l 4 -p secret.txt.enc)
```

#### Decrypting an openssl-encrypted file in this app

This app can also read standard files produced by `openssl enc` (it auto-detects them as a legacy format even without the app's custom header). A file encrypted with openssl as below can be opened via "Decrypt".

```sh
# Encrypt with openssl (a format this app can decrypt)
openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt \
  -in secret.txt -out secret.txt.enc -pass pass:YOUR_PASSWORD
```

> **Notes:**
> - In-app decryption verifies the header's HMAC-SHA256 tag before decrypting (Encrypt-then-MAC), reliably detecting tampering and wrong passwords. The openssl CLI path skips this verification (most wrong passwords are still caught by CBC padding errors).
> - The detailed encryption container specification is in [docs/DESIGN.md](docs/DESIGN.md).

---

## 3. Installation & Running

Download the DMG from [Releases](https://github.com/boyaki-machine/Thoth/releases). DMGs from v1.7.0 on are signed with a Developer ID and notarized by Apple. You can also build from source.

### Requirements

| Item | Requirement |
|---|---|
| **macOS** | **15.0 (Sequoia) or later** (verified on macOS 27) |
| **CPU** | **Apple silicon (M1 or later M-series) only.** The app is built for arm64 only, so it does not launch on Intel Macs (Rosetta 2 runs Intel apps on Apple silicon, not the other way round) |
| **Build environment** (when building from source) | Xcode 27 (see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)) |

> v1.4.0 raised the minimum to macOS 15.0. v1.3.1 and earlier support macOS 11.0 or later (also Apple silicon only).
> When updating from v1.4.x or earlier, launch any of v1.5.1–v1.6.2 once first to migrate the history and snippets (v1.6.3 and later cannot read the storage format of v1.4.x and earlier).

**Install from the DMG:**

1. Download `Thoth-<version>.dmg` from [Releases](https://github.com/boyaki-machine/Thoth/releases) and open it
2. Drag `Thoth.app` to the `Applications` folder and launch it

**Build from source** (see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for details)**:**

1. Clone the repository
2. Build (open `Thoth.xcodeproj` in Xcode, or use `xcodebuild` from the CLI; dependencies and development tools are fetched automatically during the build)
3. Place the built `Thoth.app` in `/Applications` and launch it

**First-launch notes:**

- An app you built yourself, or one from a DMG that is not notarized by Apple (v1.6.6 or earlier), triggers a Gatekeeper block ("cannot verify the developer", etc.) when copied to another Mac and launched. See "Handling the Gatekeeper alert on first launch" below to allow it (first launch only).
- On launch, such an app re-signs itself with a device-specific certificate and then relaunches (so that secure items remain readable across versions). A macOS confirmation dialog may appear on the first launch only — choose "Always Allow".
- An app from a Developer ID signed and notarized DMG (v1.7.0 or later) is neither blocked nor re-signed. However, **the first time you update from a self-signed version**, macOS asks for permission to use each keychain item. Enter your login password and choose "Always Allow" (your saved data stays as it is).
- After the first launch (and after updating from a self-signed version), you must grant **the pasting permission** (no need to re-grant on later version updates). Thoth shows the steps; follow them (see "Setting up the pasting permission" below).
- See "Code Signing and the Pasting Permission" in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for details.

**Permissions the app requests:**

| Permission | Required? | Purpose |
|---|---|---|
| **System & App Protection Override** (macOS 27.3 and later)<br>Accessibility (earlier) | Required | Used for pasting (sending ⌘V / typing keystrokes), checking which app will receive the paste, and the `hjkl` keys in the snippet menu |
| **Desktop folder** | **Optional** | Requested only when the "Save screenshots to history" beta feature is enabled. Needed to read files added to the screenshot location (the Desktop by default). Not requested if you save screenshots somewhere other than the Desktop, Documents, or Downloads (e.g. `~/Pictures`) |

**Setting up the pasting permission (macOS 27.3 and later):**

1. Open System Settings > Privacy & Security > **System & App Protection Override** ("Open System Settings" in Thoth's guide also opens it)
2. Press "+" below the list and choose Thoth (if it is already listed, remove it with "−" first)
3. Press "**Override System Protections**" (recommended)
4. Press "OK" for every item, then "Allow System & App Protection Override"

| Choice in step 3 | What it allows |
|---|---|
| **Override System Protections** (recommended) | Thoth can paste into any app. macOS shows a strong warning because this permission covers control of the whole Mac |
| Choose Apps | Thoth can paste only into the apps you choose, and you need to add each new app you use. If you paste into an app that is not allowed, Thoth shows the reason and what to do, and leaves the value on the clipboard |

In step 4, macOS gives a strong warning that it can no longer protect your data.

- **Why every item needs "OK":** Thoth needs it to paste into any app. macOS has no setting that allows only pasting, so the warning lists everything this permission makes possible.
- **What Thoth does:** it uses the permission only for the purposes in the table above. It does not read your photos, messages, or browsing history, record your keystrokes, or send anything over the internet.
- **How to limit it:** press "Choose Apps" and add only the apps you use. For apps set to "Ask First", macOS asks when you paste, and your permission lasts until the next day.
- **If you do not allow it:** the value you choose still goes to the clipboard, so you can paste it by pressing ⌘V yourself.

On macOS earlier than 27.3, turn on Thoth in Privacy & Security > Accessibility. If you granted the permission before updating to 27.3, it stays in effect.

> **About the access indicator in the menu bar:** macOS 27.3 and later shows apps that have used this permission in the menu bar. For Thoth, it appears when you paste and when you open the snippet menu (for the `hjkl` keys). macOS keeps these entries as a history, so they stay after Thoth has finished, and even after you quit Thoth. They are cleared when you lock the screen.

> Desktop folder access is requested **only if you enable the "Save screenshots to history" feature** (disabled by default). If you don't use it, you can deny the request — clipboard history, snippets, secure items, encryption, password generation, and all other features work unaffected.

> **About "Save screenshots to history":** Thoth watches the screenshot folder directly (it also follows a location changed under ⌘⇧5 → Options → Save to) and adds each screenshot to the history as soon as it is saved (since v1.6.1; earlier versions waited for the Spotlight index, so screenshots appeared seconds to tens of seconds late or were missed).
> While macOS's "**Show Floating Thumbnail**" is on (the default), however, macOS does not write the file until the thumbnail in the bottom-right corner goes away, so the history entry also appears about 5 seconds late. To have it added right away, turn that option off under ⌘⇧5 → Options.
> Screenshots taken before the feature was enabled, and files moved into the folder later, are not added.

### Handling the Gatekeeper Alert on First Launch

When you launch a copy of Thoth that is not notarized for the first time on another Mac, you may see an alert such as "Thoth Not Opened" / "Apple could not verify Thoth is free of malware…" that only offers "Move to Trash" and "Done" (on recent macOS). This is the default block for un-notarized apps. Allow it once with either of the methods below and it will launch normally from then on.

First, dismiss the alert with **"Done"** (not "Move to Trash").

**Method A: GUI (System Settings)**

1. Apple menu → **System Settings** → **Privacy & Security**
2. Scroll down until you see **"Thoth was blocked to protect your Mac"** with an **"Open Anyway"** button, and click it
3. Authenticate with Touch ID or your password
4. If a confirmation dialog appears, choose **"Open"**

**Method B: CLI (Terminal)**

Remove the quarantine attribute from the app. The example assumes it is in `/Applications` (adjust the path to where you placed it).

```sh
xattr -dr com.apple.quarantine /Applications/Thoth.app
```

Then double-click `Thoth.app` to launch it normally. To check whether the attribute is present (nothing printed means it is not):

```sh
xattr -p com.apple.quarantine /Applications/Thoth.app 2>/dev/null
```

> **Note:** These steps are needed only because the app is not notarized. They are not needed for an app installed from a Developer ID signed and notarized DMG.

---

## 4. Settings

The Preferences window (menu bar icon → "Preferences") lets you adjust:

| Section | Main settings |
|---|---|
| **General** | Launch at login, paste right after choosing, menu bar icon |
| **History** | Number of items to keep (1 or more) and their order, what to do when the same content is copied again, types to keep (text / RTF / PDF / images / file names / URL, etc.) |
| **Menu** | Number of items listed, characters shown, numbers and icons, images / colors / tool tips, clearing history |
| **Shortcuts** | Hotkeys that open each menu (main / history / snippet / secure menu), a hotkey that clears the history, and a list of the keys used inside each window |
| **Excluded Apps** | Apps whose copies are not kept in history |
| **Secure Info** | Turning [Secure Enclave protection](#secure-enclave-protection-optional) on or off, checking and renewing the recovery key |
| **Beta** | Actions while holding a key, saving screenshots to history, display language, debug information |
| **About Thoth** | Version, tribute to the original Clipy with a link to its repository, third-party licenses |

Pick a section in the list on the left, or press `⌘1`–`⌘8`.

- **Excluded apps**: register apps whose content you don't want in history (e.g. password managers). Also, copies carrying a concealed marker such as `org.nspasteboard.ConcealedType` (e.g. copies from other password managers) are automatically kept out of history regardless of the exclude list.
- **Save debug information (beta)**: turn this on only when helping to investigate a problem (off by default). While it is on, the steps of pasting and of showing the menus (such as "hotkey received", "authentication succeeded" or "the target app came to the front") are saved with timestamps to `~/Library/Logs/Thoth/debug.log`. **Copied content, secure item values or names, and the names of the apps you use are never saved.** "Show" lets you check the contents at any time, and turning it off deletes the file. Nothing is recorded while it is off.
- **Secure item Export / Import**: from the **☰** menu in the Secure Info window, you can export/import secure items and the fingerprint password as a file. This is useful for backups and for using the same information across multiple machines.
  - The exported file (`.json.enc`) is encrypted with a password you set at that moment (12 characters or more). **If you forget the password, nobody can open the file.** Keep it outside Thoth as well, for example in a password manager.
  - **Password Generator...** (`⌘G`) below the password fields creates one for you. **Copy** it, keep a record, and paste it into both fields.
  - The format is the same as for file encryption, so you can turn it back into JSON with the [openssl command](#decrypting-with-openssl-recovery-without-thoth) even without Thoth. The JSON schema is described in [docs/DESIGN.md](docs/DESIGN.md).
  - **Attached files are not included.** When moving to another Mac, copy the attachment folder too, and choose it in **Settings** on the new Mac.
  - Plaintext JSON files exported by v1.6.6 or earlier can still be imported. Delete plaintext files you no longer need.
  - To import into Thoth v1.6.6 or earlier, decrypt the file in the Encrypt / Decrypt window first.
  - Existing items go back to what the file says. Fields added after the export (such as TOTP) and value history are kept, not deleted.
- **Importing from 1Password**: the same **Import...** also reads a 1Password export file (`.1pux`). In 1Password, choose **File → Export** and pick the 1PUX format (CSV is not supported).
  - Items of every category are imported. Information you do not paste, such as tags, dates and leftover web form fields, is imported as hidden from the secure menu.
  - Attachments are encrypted and added to **Attachments** of each item.
  - **Passkeys are not included in the export file.** Before you cancel 1Password, register new passkeys elsewhere, such as in the Passwords app, on the sites that use them.
  - When you import the same file again, you can add only the new items or also update the ones already imported.
  - **A `.1pux` file is not encrypted.** Delete it after checking the imported items.

---

## License

This app is provided under the MIT license. See the LICENSE file for details. Icons are copyrighted by their respective authors.

The copyright notices of Clipy and ClipMenu, which Thoth is derived from ([LICENSE](LICENSE), [LICENSE_CLIPMENU](LICENSE_CLIPMENU)), and the third-party library licenses are listed in [NOTICE](NOTICE) (also viewable in-app via Preferences > About Thoth > Third Party Licenses; the distributed `Thoth.app` carries the same list).

Every bundled dependency is under the MIT License (LetsMove is in the public domain), compatible with distributing Thoth under the MIT License. Moving from CocoaPods to Swift Package Manager in v1.5.1 does not change Thoth's license. v1.6.1–v1.6.2 also bundled Realm (Apache-2.0, including Intel's decimal floating-point library, JSON for Modern C++, and other third-party code), which v1.6.3 removed.

## Special Thanks

**Thanks to [@naotaka](https://github.com/naotaka) for publishing [ClipMenu](https://github.com/naotaka/ClipMenu) as open source, and to the developers of [Clipy](https://github.com/Clipy/Clipy).**
