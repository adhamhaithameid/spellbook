import AppKit
import Carbon.HIToolbox

/// One key combination that works in every app. It needs no permission.
/// It is stored as `Alt+Space`, with the key names of the web, which are the same on every system.
struct Shortcut: Equatable {
  var modifiers: NSEvent.ModifierFlags
  var key: String

  private static let flags: [(name: String, flag: NSEvent.ModifierFlags, symbol: String, carbon: Int)] =
    [
      ("Control", .control, "⌃", controlKey), ("Alt", .option, "⌥", optionKey),
      ("Shift", .shift, "⇧", shiftKey), ("Super", .command, "⌘", cmdKey),
    ]
  private static let codes: [String: Int] = {
    var codes = [
      "Space": kVK_Space, "Enter": kVK_Return, "Tab": kVK_Tab, "Minus": kVK_ANSI_Minus,
      "Equal": kVK_ANSI_Equal, "Comma": kVK_ANSI_Comma, "Period": kVK_ANSI_Period,
      "Slash": kVK_ANSI_Slash, "Semicolon": kVK_ANSI_Semicolon, "Quote": kVK_ANSI_Quote,
      "BracketLeft": kVK_ANSI_LeftBracket, "BracketRight": kVK_ANSI_RightBracket,
      "Backslash": kVK_ANSI_Backslash, "Backquote": kVK_ANSI_Grave,
      "ArrowUp": kVK_UpArrow, "ArrowDown": kVK_DownArrow, "ArrowLeft": kVK_LeftArrow,
      "ArrowRight": kVK_RightArrow,
    ]
    let letters = [
      kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
      kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
      kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
      kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z,
    ]
    for (letter, code) in zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ", letters) { codes["Key\(letter)"] = code }
    let digits = [
      kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
      kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]
    for (i, code) in digits.enumerated() { codes["Digit\(i)"] = code }
    let functions = [
      kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11,
      kVK_F12,
    ]
    for (i, code) in functions.enumerated() { codes["F\(i + 1)"] = code }
    return codes
  }()

  init?(_ text: String) {
    let parts = text.split(separator: "+").map(String.init)
    guard let key = parts.last, Self.codes[key] != nil else { return nil }
    var modifiers: NSEvent.ModifierFlags = []
    for part in parts.dropLast() {
      guard let found = Self.flags.first(where: { $0.name == part }) else { return nil }
      modifiers.insert(found.flag)
    }
    (self.modifiers, self.key) = (modifiers, key)
  }

  /// Nothing if the keys would block normal typing in every app.
  init?(_ event: NSEvent) {
    let modifiers = event.modifierFlags.intersection([.control, .option, .shift, .command])
    guard let key = Self.codes.first(where: { $0.value == Int(event.keyCode) })?.key,
      !modifiers.subtracting(.shift).isEmpty
    else { return nil }
    (self.modifiers, self.key) = (modifiers, key)
  }

  var stored: String {
    (Self.flags.filter { modifiers.contains($0.flag) }.map(\.name) + [key]).joined(separator: "+")
  }
  /// As macOS writes it: ⌥ Space.
  var symbols: String {
    let name =
      ["ArrowUp": "↑", "ArrowDown": "↓", "ArrowLeft": "←", "ArrowRight": "→", "Enter": "↩"][key]
      ?? key.replacing(/^(Key|Digit)/, with: "")
    return (Self.flags.filter { modifiers.contains($0.flag) }.map(\.symbol) + [name])
      .joined(separator: " ")
  }

  fileprivate var code: UInt32 { UInt32(Self.codes[key] ?? 0) }
  fileprivate var carbon: UInt32 {
    UInt32(Self.flags.filter { modifiers.contains($0.flag) }.map(\.carbon).reduce(0, |))
  }
}

final class Hotkey {
  static let shared = Hotkey()
  var pressed: () -> Void = {}
  private var reference: EventHotKeyRef?
  private var handler: EventHandlerRef?

  /// Returns false if another app owns the keys. Then the old keys stay.
  func register(_ shortcut: Shortcut) -> Bool {
    if handler == nil {
      var kind = EventTypeSpec(
        eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      InstallEventHandler(
        GetApplicationEventTarget(),
        { _, _, _ in
          MainActor.assumeIsolated { Hotkey.shared.pressed() }
          return noErr
        }, 1, &kind, nil, &handler)
    }
    var new: EventHotKeyRef?
    let id = EventHotKeyID(signature: 0x5350_4C4C, id: 1)
    let status = RegisterEventHotKey(
      shortcut.code, shortcut.carbon, id, GetApplicationEventTarget(), 0, &new)
    guard status == noErr else { return false }
    if let reference { UnregisterEventHotKey(reference) }
    reference = new
    return true
  }
}
