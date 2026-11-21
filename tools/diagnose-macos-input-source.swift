import Foundation
import Carbon

func value(_ source: TISInputSource, _ key: CFString) -> String {
  guard let ptr = TISGetInputSourceProperty(source, key) else { return "<none>" }
  return String(describing: Unmanaged<CFTypeRef>.fromOpaque(ptr).takeUnretainedValue())
}

let sources = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource] ?? []
print("TIS source count: \(sources.count)")
let matches = sources.filter {
  value($0, kTISPropertyInputSourceID).localizedCaseInsensitiveContains("telexmini") ||
  value($0, kTISPropertyBundleID).localizedCaseInsensitiveContains("telexmini")
}
if matches.isEmpty {
  print("TelexMini: NOT REGISTERED in TIS")
} else {
  for item in matches {
    print("TelexMini: REGISTERED")
    print("  ID: \(value(item, kTISPropertyInputSourceID))")
    print("  bundle: \(value(item, kTISPropertyBundleID))")
    print("  enabled: \(value(item, kTISPropertyInputSourceIsEnabled))")
    print("  type: \(value(item, kTISPropertyInputSourceType))")
  }
}
