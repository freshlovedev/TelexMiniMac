import AppKit
import Carbon
import InputMethodKit

/// Native macOS Input Source modes: a single InputMethodKit bundle with
/// separate compact V/E icons in the system input menu.
private enum TelexMiniInputMode {
    static let vietnamese = "com.telexmini.inputmethod.vietnamese.vi"
    static let english = "com.telexmini.inputmethod.vietnamese.en"

    static func selectedID() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
            return nil
        }
        return Unmanaged<CFTypeRef>.fromOpaque(raw).takeUnretainedValue() as? String
    }

    static func isVietnamese() -> Bool? {
        switch selectedID() {
        case vietnamese: return true
        case english: return false
        default: return nil
        }
    }

    @discardableResult
    static func select(vietnameseEnabled: Bool) -> Bool {
        let wanted = vietnameseEnabled ? vietnamese : english
        let sources = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource] ?? []
        for source in sources {
            guard let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID),
                  (Unmanaged<CFTypeRef>.fromOpaque(raw).takeUnretainedValue() as? String) == wanted
            else { continue }
            let enableStatus = TISEnableInputSource(source)
            guard enableStatus == noErr else {
                NSLog("TelexMini: enable mode %@ failed: %d", wanted, enableStatus)
                return false
            }
            let status = TISSelectInputSource(source)
            if status != noErr {
                NSLog("TelexMini: switch to mode %@ failed: %d", wanted, status)
            }
            return status == noErr
        }
        NSLog("TelexMini: input mode %@ is not registered", wanted)
        return false
    }
}

/// System input source; no global keyboard hooks or Accessibility permissions.
@objc(TelexInputController)
final class TelexInputController: IMKInputController {
    private let composer=TelexComposer()
    private var renderedWord=""
    private var renderedCaret:Int?
    private var literalSnippetMode=false
    private var vietnameseEnabled=true
    private var terminalEnglish=false
    private static let terminalAppIds:Set<String> = [
        "com.apple.terminal", "com.googlecode.iterm2",
        "dev.warp.warp-stable", "dev.warp.warp",
        "net.kovidgoyal.kitty", "org.alacritty",
        "com.mitchellh.ghostty"
    ]
    private var shortcut="Ctrl + Shift + Space"
    private var snippetRules=[String:String]()
    private var profileRules=[String:String]()
    private var productivityLastChecked=Date.distantPast
    private var productivitySignature=""
    private var snippetsEnabled=false
    private var profilesEnabled=false
    private var profileMode="Default"
    private var lastReloadCheck=Date.distantPast
    private var lastReloadModification=Date.distantPast

    private func preferences() {
        let defaults=UserDefaults(suiteName:"com.telexmini.mac") ?? .standard
        snippetsEnabled=defaults.bool(forKey:"snippetsEnabled")
        profilesEnabled=defaults.bool(forKey:"profilesEnabled")
        terminalEnglish=defaults.bool(forKey:"terminalEnglish")
        if let sharedMode=defaults.object(forKey:"vietnameseEnabled") as? Bool {
            vietnameseEnabled=sharedMode
        }
        if Date().timeIntervalSince(productivityLastChecked)>2 {
            productivityLastChecked=Date()
            let paths=["snippets.tsv","profiles.tsv"].map {ProductivityCore.folder.appendingPathComponent($0)}
            let signature=paths.map {String((try? $0.resourceValues(forKeys:[.contentModificationDateKey])
                .contentModificationDate?.timeIntervalSince1970) ?? 0)}.joined(separator:"|")
            if signature != productivitySignature {
                productivitySignature=signature
                snippetRules=ProductivityCore.validateSnippets(ProductivityCore.read("snippets.tsv")) ?? [:]
                profileRules=ProductivityCore.validateProfiles(ProductivityCore.read("profiles.tsv")) ?? [:]
            }
        }
        var language=defaults.string(forKey:"languagePriority") ?? "Balanced"
        profileMode="Default"
        if profilesEnabled {
            let app=NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            profileMode=ProductivityCore.profile(for:app,rules:profileRules)
            if profileMode != "Default" {language=profileMode}
        }
        composer.smartEnglish=((defaults.object(forKey:"smartEnglish") as? Bool ?? true) ||
            language == "English") && language != "Vietnamese"
        composer.preferEnglishExact=language == "English"
        composer.restoreInvalid=defaults.object(forKey:"restoreInvalid") as? Bool ?? true
        composer.useVni=defaults.string(forKey:"inputMethod")=="VNI"
        shortcut=defaults.string(forKey:"hotkey") ?? "Ctrl + Shift + Space"
        if Date().timeIntervalSince(lastReloadCheck)>2 {
            lastReloadCheck=Date()
            let flag=FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/TelexMini/dictionary-reload.flag")
            let timestamp=(try? flag.resourceValues(forKeys:[.contentModificationDateKey])
                .contentModificationDate) ?? Date.distantPast
            if timestamp>lastReloadModification && composer.raw.isEmpty {
                lastReloadModification=timestamp
                TelexComposer.reloadLexicon()
            }
        }
    }

    private func clientText(_ sender: Any?) -> IMKTextInput? {
        return sender as? IMKTextInput
    }
    // Write only committed text. setMarkedText creates the macOS underline
    // (a composition range) even when the user is not choosing candidates.
    // We may edit ONLY text we inserted ourselves, at the original caret.
    private func replacementRange(_ client: IMKTextInput) -> NSRange? {
        let selection=client.selectedRange()
        let preceding:String?
        if let range=DirectCommitPlan.precedingRange(
            rendered:renderedWord,selection:selection,expectedCaret:renderedCaret) {
            preceding=client.attributedSubstring(from:range)?.string
        } else {
            preceding=nil
        }
        return DirectCommitPlan.range(
            rendered:renderedWord,expectedCaret:renderedCaret,
            selection:selection,previousText:preceding)
    }
    @discardableResult
    private func commit(_ newValue:String, to sender:Any?) -> Bool {
        guard let client=clientText(sender),
              let range=replacementRange(client) else { return false }
        if newValue == renderedWord { return true }
        let selection=client.selectedRange()
        let mutation=DirectCommitPlan.mutation(
            old:renderedWord,new:newValue,replacement:range,selection:selection)
        client.insertText(mutation.inserted,replacementRange:mutation.range)
        // Exact caret location after insertion is necessary for subsequent edits.
        // If a client ignores the replacement range, stop editing immediately.
        let updated=client.selectedRange()
        let expectedEnd=mutation.range.location + (mutation.inserted as NSString).length
        renderedWord=newValue
        renderedCaret=updated.length == 0 && updated.location == expectedEnd
            ? expectedEnd : nil
        return true
    }
    private func resetComposition() {
        composer.reset()
        renderedWord=""
        renderedCaret=nil
        literalSnippetMode=false
    }
    private func finish(_ sender: Any?) {
        if !renderedWord.isEmpty {
            let original=composer.raw
            let final=literalSnippetMode ? original : composer.finish()
            let expanded=ProductivityCore.expand(
                original,rules:snippetRules,enabled:snippetsEnabled,
                clipboardProvider: { NSPasteboard.general.string(forType:.string) })
            let result=expanded ?? final
            if result != renderedWord { _ = commit(result,to:sender) }
        }
        resetComposition()
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard event.type == .keyDown else { return false }
        preferences()
        if let active=NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() {
            let defaults=UserDefaults(suiteName:"com.telexmini.mac") ?? .standard
            let excluded=(defaults.string(forKey:"excludedApps") ?? "")
                .split(separator:",").map {String($0).trimmingCharacters(in:.whitespaces).lowercased()}
            if excluded.contains(active) {finish(sender);return false}
        }
        let modifiers=event.modifierFlags.intersection([.control,.option,.shift,.command])
        let toggle=(shortcut=="Ctrl + Shift + Space" && event.keyCode==49 &&
                    modifiers.contains(.control) && modifiers.contains(.shift)) ||
                   (shortcut=="Ctrl + Option + V" && event.keyCode==9 &&
                    modifiers.contains(.control) && modifiers.contains(.option))
        if toggle {
            finish(sender)
            let next = !vietnameseEnabled
            // Defer switching input sources until after the current IMK event
            // returns. Selecting synchronously may deactivate this controller.
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                if TelexMiniInputMode.select(vietnameseEnabled: next) {
                    self.vietnameseEnabled = next
                    (UserDefaults(suiteName:"com.telexmini.mac") ?? .standard)
                        .set(next,forKey:"vietnameseEnabled")
                }
            }
            return true
        }
        let currentApp=NSWorkspace.shared.frontmostApplication?
            .bundleIdentifier?.lowercased() ?? ""
        let literalMode = !vietnameseEnabled || profileMode=="English" ||
                          (terminalEnglish && Self.terminalAppIds.contains(currentApp))
        if literalMode && !snippetsEnabled {finish(sender);return false}
        // Secure fields are normally handled by the system's Roman input source.
        // Never inspect the receiving application's existing text.
        if event.modifierFlags.intersection([.command,.control,.option]).isEmpty == false {
            finish(sender)
            return false
        }
        // Delete can arrive without printable characters. Handle it by keyCode
        // before checking event.characters, or the IMK client may backspace
        // independently and leave our committed-word buffer stale.
        if event.keyCode == 51 { // Backspace: change only our own committed word.
            guard !renderedWord.isEmpty else { return false }
            guard let client=clientText(sender), replacementRange(client) != nil else {
                resetComposition()
                return false
            }
            composer.backspace()
            let next=literalSnippetMode ? composer.raw : composer.text
            if commit(next,to:sender) {
                if next.isEmpty { resetComposition() }
                return true
            }
            resetComposition()
            return false
        }
        if event.keyCode == 53 { finish(sender); return false }
        guard let key=event.characters, !key.isEmpty else {
            finish(sender); return false
        }
        if event.keyCode == 36 || event.keyCode == 48 || event.keyCode == 49 ||
           (key.unicodeScalars.first?.value ?? 0) < 0x20 {
            finish(sender)
            return false
        }
        if key.count == 1, let char=key.first,
           ((char >= "a" && char <= "z") || (char >= "A" && char <= "Z") ||
            (composer.useVni && char >= "1" && char <= "9")) {
            if composer.raw.count >= 63 { finish(sender); return false }
            if !renderedWord.isEmpty && literalSnippetMode != literalMode { finish(sender) }
            // Check the edit target BEFORE mutating the composition state.
            // If the caret moved or the client can't report its text, let
            // the application receive the original key untouched.
            guard let client=clientText(sender), replacementRange(client) != nil else {
                resetComposition()
                return false
            }
            _ = composer.push(char)
            literalSnippetMode=literalMode
            let next=literalMode ? composer.raw : composer.text
            if commit(next,to:sender) { return true }
            resetComposition()
            return false
        }
        finish(sender)
        return false
    }

    override func commitComposition(_ sender: Any!) { finish(sender) }

    override func activateServer(_ sender: Any!) {
        resetComposition()
        let defaults = UserDefaults(suiteName:"com.telexmini.mac") ?? .standard
        vietnameseEnabled = TelexMiniInputMode.isVietnamese()
            ?? (defaults.object(forKey:"vietnameseEnabled") as? Bool ?? true)
        defaults.set(vietnameseEnabled,forKey:"vietnameseEnabled")
        TelexComposer.reloadLexicon()
        preferences()
    }
    override func deactivateServer(_ sender: Any!) {
        finish(sender)
    }
}

@main
enum TelexMiniInputMain {
    static func main() {
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let server=IMKServer(name:"com.telexmini.inputmethod.vietnamese_Connection",
                             bundleIdentifier:"com.telexmini.inputmethod.vietnamese")
        guard server != nil else {
            fputs("TelexMini: failed to initialize IMKServer\n",stderr)
            exit(1)
        }
        app.run()
    }
}
