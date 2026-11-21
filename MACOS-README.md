# TelexMini — macOS Preview

## Phases 2–4 preview (2026-11-14)

The macOS Settings app now offers user-enabled snippet expansion, per-app
bundle-ID profiles, a manual symbol picker, an explicit on-demand local
spelling suggestion control, and manual configuration transfer compatible
with Windows via `telexmini-sync.tsv`. The local `snippets.tsv` file
supports `{date}` and `{time}` macros. Snippet and app-profile features
default OFF. They do not upload typed text or modify other apps without an
explicit user choice.

The **Check releases** control opens GitHub; it is not an unattended
updater. Use `bash tools/package-preview.sh` to build an ad-hoc signed
preview ZIP plus SHA-256 checksum. The zip cannot substitute for Apple
Developer ID signing/notarization. The app still requires input-source
activation in macOS before end-to-end typing can be tested.

See `PHASES-2-4-REPORT.md` for verification, blockers and feature scope.

## Build status
- Native InputMethodKit engine built as universal `arm64 + x86_64` and embedded inside the single Flutter desktop app.
- One visible `TelexMini.app` contains both the Flutter settings UI and the native input-method bundle. First launch copies the embedded engine to `~/Library/Input Methods/TelexMini.app` and registers it for the current user.
- Phase 1 composer: **8,152 automated checks passed**, with zero failures.
- Flutter macOS UI: analyzer clean and **34 widget tests passed**.
- Outer app and embedded InputMethodKit bundle pass `plutil` and deep ad-hoc codesign verification. Release entitlements no longer enable App Sandbox because first-launch setup must write the user-owned Input Methods folder without admin rights.
- Smoke test confirmed that opening the one app copies the embedded native executable byte-for-byte into `~/Library/Input Methods`.
- **2026-11-18 macOS 27.2.1 blocker:** The user has restarted macOS, but TelexMini remains absent from the Keyboard > Text Input > Edit > + list. The notarized engine is installed, its signature is valid, and its Info.plist matches the embedded bundle. `TISRegisterInputSource` returns 0, but the TIS list still contains 331 entries without TelexMini, even after re-registration and Launch Services registration. This is not resolved by asking the user to restart again.
- Two stale `.app` backup bundles with the same identifier were found inside `~/Library/Input Methods` and **moved, not deleted**, to `~/Documents/AppleSigningBackups/TelexMini/InputMethodKit-legacy-bundles-20261118`. This did not resolve the missing TIS entry. Future installer staging/backup paths are under `~/Library/Application Support/TelexMini/InputMethodInstall` to avoid duplicates in the watched input-source directory.
- Run `bash tools/diagnose-macos-input-source.sh` for a read-only bundle, signature, and TIS diagnostic. The app's Diagnostics status now distinguishes registration failure from first-login guidance. A clean-account login test is still required to separate per-user registration cache behavior from a system-wide macOS 27 issue; do not claim the input source is working until it appears in TIS.
- **2026-11-21 deeper root-cause analysis:** macOS Launch Services holds **seven registrations** for old `com.telexmini.mac.input`, including development/preview paths. The installed standalone IMK bundle passes `spctl -a -t execute` as Notarized Developer ID; its Objective-C runtime name is `TelexInputController`, matching `InputMethodServerControllerClass`. This rules out a simple class-name mismatch and a present Gatekeeper refusal. Earlier ad-hoc IMK installs used the same bundle ID, which may have cached a negative registration result. This is a hypothesis rather than a proven Apple API behavior. Third-party IME research also reports that bundle IDs lacking an `inputmethod` segment sometimes fail registration.
- **Prepared only in source, NOT built, signed, installed or notarized:** a new unregistered input bundle ID `com.telexmini.inputmethod.vietnamese`, mode `com.telexmini.inputmethod.vietnamese.vi`, and connection `com.telexmini.inputmethod.vietnamese_Connection`. Changed the input mode script to `smRoman` and added localized `InfoPlist.strings`. Launch Services contains **zero** records of the new ID. Preserve this clean identity: make the first installation a correctly Developer-ID-signed, notarized and stapled release, never an ad-hoc build. The visible settings app ID and `UserDefaults` suite remain unchanged.
- **Input-source activation is NOT certified.** TextEdit/Chrome/password-field typing cannot be signed off. Keep the notarized ZIP internal; do not publish as a working macOS release.

## Paths

```
TelexMiniMac/build/TelexMini.app
TelexMiniMac/build/TelexMini.app/Contents/Library/Input Methods/TelexMini.app
TelexMiniMac/Sources/TelexComposer.swift
TelexMiniMac/Sources/InputMain.swift
```

The Flutter settings interface is the visible `TelexMini.app`. The native
InputMethodKit engine is embedded inside it and is installed automatically
to the current user's `~/Library/Input Methods` on first launch. Users only
install and open one application.

## Build

From `/Volumes/Kodak/projects/ExampleDesign`:

```sh
bash TelexMiniMac/tools/build.sh
```

Requires Xcode + Command Line Tools.

## Install & enable (single-app workflow)

1. Drag the single `TelexMini.app` into `/Applications` (or `~/Applications`).
2. Open `TelexMini.app` once. It copies its embedded InputMethodKit engine to
   `~/Library/Input Methods/TelexMini.app` and calls `TISRegisterInputSource`.
3. After the first install, sign out of your macOS account and sign back in.
   macOS 27 may accept registration but defer a brand-new input-source ID
   until the next login session.
4. Open **System Settings → Keyboard → Text Input → Edit → +**; locate
   **TelexMini Vietnamese** under Vietnamese and add it if it is not enabled.
5. Select TelexMini from the macOS input menu. Keep ABC/English as a fallback.
6. Reopen `TelexMini.app` whenever you want to edit dictionaries, snippets,
   language priority, Telex/VNI or other settings.
7. To uninstall the input source, sign out or switch away from TelexMini, then
   run the bundled `Uninstall TelexMini.command`; afterwards delete
   `TelexMini.app` from Applications.
8. If TelexMini is not listed after re-login, treat registration as a blocker
   and do not publish commercially yet.

## Important implementation differences from Windows

Windows uses keyboard hooks and Unicode replacement; macOS uses InputMethodKit committed text insertion (not `setMarkedText`). This removes the standard IMK composition underline and only replaces words previously inserted by TelexMini when the caret and document text match. If a client cannot expose the required selection/document range, TelexMini fails safe by passing through the original key. This source change is unit-tested but still requires hands-on TextEdit, Chrome/Safari, Slack, VS Code, Office and password-field testing after the owner signs and notarizes a new build.

No globally installed keyboard hook or Accessibility permission is required by the macOS input source. The app does not collect user typing or send it over a network. Only a single in-progress composition remains in memory.

Settings use `UserDefaults(suiteName: "com.telexmini.mac")`. The advanced panel supports Telex/VNI, native IMK-local shortcut presets, exact bundle-id exclusions, login item registration through ServiceManagement (for TelexMini), import/export of local dictionary/config, and editing dictionaries without a separate text editor. User dictionaries are local at `~/Library/Application Support/TelexMini/EnglishWords.txt` and `VietnameseOverrides.txt`. Activate the input source again to refresh the lexicon.

## Shipping requirements (NOT done)

- **New source changes require a new Developer ID Application signature, notarization and stapling.** Earlier signed releases passed Apple notarization, but do not contain the unmarked input fix. The owner performs all signing/notarization operations manually; never install an unsigned/ad-hoc intermediate build as the new InputMethodKit source.
- Integration tests after logging back in (TextEdit, Chrome/Safari, Slack, VS Code, Office) and secure fields.
- End-to-end host-app testing on both Apple Silicon and Intel Macs; the current package contains universal arm64/x86_64 binaries.
- Production-grade update/version migration, installer polish, localization, documented privacy policy and user consent for any analytics. A basic user-level input-source uninstall command is included in the preview archive.
- Accessibility and keyboard-only testing, dark/light modes, screen readers, visual UI review.
