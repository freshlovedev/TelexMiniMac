import Cocoa
import FlutterMacOS
import ServiceManagement
import Carbon

private func telexMiniCurrentInputMode() -> Bool? {
  guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
        let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID),
        let id = Unmanaged<CFTypeRef>.fromOpaque(pointer).takeUnretainedValue() as? String
  else { return nil }
  switch id {
  case "com.telexmini.inputmethod.vietnamese.vi": return true
  case "com.telexmini.inputmethod.vietnamese.en": return false
  default: return nil
  }
}

private func telexMiniSelectInputMode(_ vietnameseEnabled: Bool) -> Bool {
  let target = vietnameseEnabled
    ? "com.telexmini.inputmethod.vietnamese.vi"
    : "com.telexmini.inputmethod.vietnamese.en"
  let sources = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource] ?? []
  for source in sources {
    guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID),
          (Unmanaged<CFTypeRef>.fromOpaque(pointer).takeUnretainedValue() as? String) == target
    else { continue }
    let enableStatus = TISEnableInputSource(source)
    guard enableStatus == noErr else { return false }
    return TISSelectInputSource(source) == noErr
  }
  return false
}

private func telexMiniInputSourceIsRegistered() -> Bool {
  let sources = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource] ?? []
  return sources.contains { source in
    let bundleID = TISGetInputSourceProperty(source, kTISPropertyBundleID)
      .map { Unmanaged<CFTypeRef>.fromOpaque($0).takeUnretainedValue() as? String ?? "" } ?? ""
    let sourceID = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
      .map { Unmanaged<CFTypeRef>.fromOpaque($0).takeUnretainedValue() as? String ?? "" } ?? ""
    return bundleID == "com.telexmini.inputmethod.vietnamese" ||
      sourceID == "com.telexmini.inputmethod.vietnamese" ||
      sourceID == "com.telexmini.inputmethod.vietnamese.vi"
  }
}

private func installAndRegisterTelexMiniInputSource() {
  let fileManager = FileManager.default
  let embedded = Bundle.main.bundleURL
    .appendingPathComponent("Contents/Library/Input Methods/TelexMini.app", isDirectory: true)
  let home = fileManager.homeDirectoryForCurrentUser
  let inputMethods = home.appendingPathComponent("Library/Input Methods", isDirectory: true)
  let installed = inputMethods.appendingPathComponent("TelexMini.app", isDirectory: true)
  // Keep backup and staging bundles outside ~/Library/Input Methods.
  // macOS can index additional .app bundles in that directory as duplicate
  // input sources with the same bundle identifier.
  let installWork = home.appendingPathComponent(
    "Library/Application Support/TelexMini/InputMethodInstall", isDirectory: true)
  let staged = installWork.appendingPathComponent("TelexMini.staging.app", isDirectory: true)
  let backup = installWork.appendingPathComponent("TelexMini.previous.app", isDirectory: true)

  do {
    guard let embeddedBundle = Bundle(url: embedded),
          embeddedBundle.bundleIdentifier == "com.telexmini.inputmethod.vietnamese" else {
      NSLog("TelexMini: embedded InputMethodKit bundle is missing or invalid at %@", embedded.path)
      return
    }
    let embeddedExecutable = embedded.appendingPathComponent("Contents/MacOS/TelexMiniInput")
    let installedExecutable = installed.appendingPathComponent("Contents/MacOS/TelexMiniInput")
    guard fileManager.isExecutableFile(atPath: embeddedExecutable.path) else {
      NSLog("TelexMini: embedded input engine executable is missing")
      return
    }

    try fileManager.createDirectory(at: inputMethods, withIntermediateDirectories: true)
    try fileManager.createDirectory(at: installWork, withIntermediateDirectories: true)
    let embeddedInfo = embedded.appendingPathComponent("Contents/Info.plist")
    let installedInfo = installed.appendingPathComponent("Contents/Info.plist")
    let embeddedLexicon = embedded.appendingPathComponent("Contents/Resources/english-core.txt")
    let installedLexicon = installed.appendingPathComponent("Contents/Resources/english-core.txt")
    let embeddedIcon = embedded.appendingPathComponent("Contents/Resources/TelexMini.icns")
    let installedIcon = installed.appendingPathComponent("Contents/Resources/TelexMini.icns")
    let sameEngine: Bool
    if fileManager.fileExists(atPath: installedExecutable.path),
       let sourceData = try? Data(contentsOf: embeddedExecutable),
       let installedData = try? Data(contentsOf: installedExecutable),
       let sourceInfo = try? Data(contentsOf: embeddedInfo),
       let installedInfoData = try? Data(contentsOf: installedInfo),
       let sourceLexicon = try? Data(contentsOf: embeddedLexicon),
       let installedLexiconData = try? Data(contentsOf: installedLexicon),
       let sourceIcon = try? Data(contentsOf: embeddedIcon),
       let installedIconData = try? Data(contentsOf: installedIcon) {
      sameEngine = sourceData == installedData &&
        sourceInfo == installedInfoData &&
        sourceLexicon == installedLexiconData &&
        sourceIcon == installedIconData
    } else {
      sameEngine = false
    }

    if !sameEngine {
      if fileManager.fileExists(atPath: staged.path) {
        try fileManager.removeItem(at: staged)
      }
      try fileManager.copyItem(at: embedded, to: staged)
      if fileManager.fileExists(atPath: backup.path) {
        try fileManager.removeItem(at: backup)
      }
      if fileManager.fileExists(atPath: installed.path) {
        try fileManager.moveItem(at: installed, to: backup)
      }
      do {
        try fileManager.moveItem(at: staged, to: installed)
      } catch {
        if fileManager.fileExists(atPath: backup.path) &&
           !fileManager.fileExists(atPath: installed.path) {
          try? fileManager.moveItem(at: backup, to: installed)
        }
        throw error
      }
    }

    let status = TISRegisterInputSource(installed as CFURL)
    guard status == noErr else {
      NSLog("TelexMini InputMethodKit registration failed: %d", status)
      return
    }

    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
      if telexMiniInputSourceIsRegistered() {
        NSLog("TelexMini InputMethodKit source is present in TIS (updated: %@)",
              sameEngine ? "no" : "yes")
        if fileManager.fileExists(atPath: backup.path) {
          try? fileManager.removeItem(at: backup)
        }
      } else {
        NSLog("TelexMini: macOS accepted registration (%d), but this new input-source ID is not visible in the current login session. Sign out of macOS and sign back in, then add TelexMini Vietnamese in Keyboard > Text Input > Edit.", status)
      }
    }
  } catch {
    NSLog("TelexMini: unable to install/register the embedded input engine: %@", error.localizedDescription)
  }
}

class MainFlutterWindow: NSWindow {
  private let suite = UserDefaults(suiteName: "com.telexmini.mac") ?? .standard

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.title = "TelexMini"
    self.setContentSize(NSSize(width: 1080, height: 680))
    self.minSize = NSSize(width: 960, height: 680)
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerTelexMiniBridge(with: flutterViewController)

    super.awakeFromNib()
    installAndRegisterTelexMiniInputSource()
  }

  private func registerTelexMiniBridge(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.telexmini/control",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "WINDOW_CLOSED", message: "Settings window is unavailable.", details: nil))
        return
      }
      do {
        switch call.method {
        case "getStatus":
          result([
            "vietnameseEnabled": telexMiniCurrentInputMode()
              ?? (self.suite.object(forKey: "vietnameseEnabled") as? Bool ?? true),
            "automaticMode": true,
            "languagePriority": self.suite.string(forKey: "languagePriority") ?? "Balanced",
            "autoStart": self.loginItemEnabled,
            "inputSourceRegistered": telexMiniInputSourceIsRegistered()
          ])
        case "setMode":
          guard let args = call.arguments as? [String: Any],
                let enabled = args["vietnameseEnabled"] as? Bool else {
            result(FlutterError(code: "BAD_ARGUMENT", message: "Missing Vietnamese mode state.", details: nil))
            return
          }
          guard telexMiniSelectInputMode(enabled) else {
            result(FlutterError(
              code: "INPUT_MODE_UNAVAILABLE",
              message: "macOS has not registered the selected TelexMini V/E input mode.",
              details: nil))
            return
          }
          self.suite.set(enabled, forKey: "vietnameseEnabled")
          result(nil)
        case "applyPreferences":
          guard let args = call.arguments as? [String: Any] else {
            result(FlutterError(code: "BAD_ARGUMENT", message: "Expected a preferences map.", details: nil))
            return
          }
          try self.applyPreferences(args)
          result(nil)
        case "closeUi":
          result(nil)
          DispatchQueue.main.async { [weak self] in self?.close() }
        case "chooseExecutable":
          let panel = NSOpenPanel()
          panel.canChooseDirectories = true
          panel.canChooseFiles = false
          panel.allowsMultipleSelection = false
          panel.message = "Choose a macOS .app bundle"
          if panel.runModal() == .OK, let url = panel.url,
             url.pathExtension.lowercased() == "app",
             let identifier = Bundle(url: url)?.bundleIdentifier {
            result(identifier)
          } else {
            result(nil)
          }
        case "listProcesses":
          let identifiers = NSWorkspace.shared.runningApplications
            .compactMap { $0.bundleIdentifier }
            .filter { !$0.isEmpty }
          result(Array(Set(identifiers)).sorted())
        case "loadSnippets":
          result(Self.readLocalFile("snippets.tsv"))
        case "saveSnippets":
          guard let args = call.arguments as? [String: Any],
                let text = args["text"] as? String,
                let validated = Self.validatedSnippetText(text) else {
            result(FlutterError(code: "BAD_ARGUMENT", message: "Invalid snippets.", details: nil))
            return
          }
          try Self.writeLocalFile(validated, named: "snippets.tsv")
          try self.signalEngineReload()
          result(nil)
        case "loadProfiles":
          result(self.readProfiles())
        case "saveProfiles":
          guard let args = call.arguments as? [String: Any],
                let text = args["text"] as? String,
                Self.validatedProfiles(text) else {
            result(FlutterError(code: "BAD_ARGUMENT", message: "Invalid application profiles.", details: nil))
            return
          }
          try Self.writeLocalFile(text, named: "profiles.tsv")
          try self.signalEngineReload()
          result(nil)
        case "loadDictionary":
          guard let args = call.arguments as? [String: Any],
                let vietnamese = args["vietnamese"] as? Bool else {
            result(FlutterError(code: "BAD_ARGUMENT", message: "Missing dictionary language.", details: nil))
            return
          }
          result(self.readDictionary(vietnamese: vietnamese))
        case "saveDictionary":
          guard let args = call.arguments as? [String: Any],
                let vietnamese = args["vietnamese"] as? Bool,
                let words = args["words"] as? [String] else {
            result(FlutterError(code: "BAD_ARGUMENT", message: "Expected dictionary language and words.", details: nil))
            return
          }
          try self.writeDictionary(words, vietnamese: vietnamese)
          result(nil)
        case "reloadEngine":
          try self.signalEngineReload()
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      } catch {
        result(FlutterError(code: "LOCAL_STORAGE", message: error.localizedDescription, details: nil))
      }
    }
  }

  private var loginItemEnabled: Bool {
    if #available(macOS 13.0, *) {
      return SMAppService.mainApp.status == .enabled
    }
    return false
  }

  private func applyPreferences(_ values: [String: Any]) throws {
    // User-owned Login Items; do not silently store a preference that is inert.
    if let enabled = values["autoStart"] as? Bool {
      if #available(macOS 13.0, *) {
        let service = SMAppService.mainApp
        if enabled && service.status != .enabled &&
           service.status != .requiresApproval {
          try service.register()
        } else if !enabled && (service.status == .enabled ||
                               service.status == .requiresApproval) {
          try service.unregister()
        }
      } else if enabled {
        throw NSError(domain: "TelexMini", code: 13,
                      userInfo: [NSLocalizedDescriptionKey:
                        "Login Items require macOS 13 or later."])
      }
    }
    let booleanKeys = [
      "smartEnglish", "restoreInvalid", "darkMode",
      "snippetsEnabled", "profilesEnabled", "vietnameseEnabled",
      "instantRepairEnabled", "adaptiveLearningEnabled", "smartPunctuationEnabled",
      "terminalEnglish"
    ]
    for key in booleanKeys {
      if let value = values[key] as? Bool {
        suite.set(value, forKey: key)
      }
    }
    // Saving unrelated preferences must never switch the active macOS
    // keyboard source. Only the explicit V/E action selects another TIS mode.
    let stringKeys = ["inputMethod", "languagePriority", "excludedApps"]
    for key in stringKeys {
      if let value = values[key] as? String {
        suite.set(value, forKey: key)
      }
    }
    if let shortcut = values["hotkey"] as? String {
      let nativeShortcut = shortcut.replacingOccurrences(of: "Ctrl + Alt + V", with: "Ctrl + Option + V")
      suite.set(nativeShortcut, forKey: "hotkey")
    }
    if let englishUI = values["englishUI"] as? Bool {
      suite.set(englishUI ? "en" : "vi", forKey: "uiLanguage")
    }
    // Snippet data is only changed by saveSnippets, never by an
    // unrelated preference write (which may contain stale Flutter JSON).
    try? signalEngineReload()
  }

  private static func readLocalFile(_ filename: String) -> String {
    let file = FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support/TelexMini", isDirectory: true)
      .appendingPathComponent(filename)
    return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
  }

  private func readProfiles() -> String {
    let file = FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support/TelexMini/profiles.tsv")
    return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
  }

  private static func validatedProfiles(_ source: String) -> Bool {
    if source.utf8.count > 65536 { return false }
    var seen = Set<String>()
    for line in source.split(whereSeparator: \.isNewline) {
      let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
      guard parts.count == 2,
            parts[0].range(of: "^[a-zA-Z0-9][a-zA-Z0-9._-]{0,254}$",
                           options: .regularExpression) != nil,
            ["English","Vietnamese","Balanced"].contains(String(parts[1])),
            seen.insert(String(parts[0]).lowercased()).inserted else { return false }
    }
    return true
  }

  private func readDictionary(vietnamese: Bool) -> [String] {
    let name = vietnamese ? "VietnameseOverrides.txt" : "EnglishWords.txt"
    let directory = FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support/TelexMini", isDirectory: true)
    let file = directory.appendingPathComponent(name)
    guard let contents = try? String(contentsOf: file, encoding: .utf8) else { return [] }
    return contents.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { $0.range(of: "^[a-z]{1,64}$", options: .regularExpression) != nil }
  }

  private func writeDictionary(_ words: [String], vietnamese: Bool) throws {
    let valid = words.map { $0.lowercased() }
      .filter { $0.range(of: "^[a-z]{1,64}$", options: .regularExpression) != nil }
      .sorted()
    let name = vietnamese ? "VietnameseOverrides.txt" : "EnglishWords.txt"
    try Self.writeLocalFile(valid.joined(separator: "\n") + (valid.isEmpty ? "" : "\n"), named: name)
    try signalEngineReload()
  }

  private func signalEngineReload() throws {
    try Self.writeLocalFile(Date().description, named: "dictionary-reload.flag")
  }

  private static func validatedSnippetText(_ source: String) -> String? {
    let lines = source.split(whereSeparator: \.isNewline)
    var output = [String]()
    for line in lines {
      let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
      guard parts.count == 2 else { return nil }
      let key = String(parts[0])
      let value = String(parts[1])
      guard key.range(of: "^[a-z]{2,48}$", options: .regularExpression) != nil,
            !value.isEmpty, value.count <= 1024 else { return nil }
      output.append(key + "\t" + value)
    }
    return output.joined(separator: "\n") + (output.isEmpty ? "" : "\n")
  }

  private static func writeLocalFile(_ contents: String, named name: String) throws {
    let directory = FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support/TelexMini", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let destination = directory.appendingPathComponent(name)
    try contents.write(to: destination, atomically: true, encoding: .utf8)
  }
}
