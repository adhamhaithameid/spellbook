import AppKit
import ApplicationServices

/// Adds text to the input field of another app, when a card is dropped on its window and nothing
/// took it. macOS asks the person for Accessibility first. It only pastes: it never presses Enter.
enum Paster {
  struct Field {
    var role: String
    var subrole = ""
    var focused = false
    var frame: CGRect
  }

  private static let roles = ["AXTextArea", "AXTextField", "AXComboBox"]
  private static let secure = "AXSecureTextField"

  static var allowed: Bool { AXIsProcessTrusted() }

  /// The system shows its request. It does this only the first time.
  static func ask() {
    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
  }

  /// Never Spellbook itself, and never the Finder, where a paste can copy files.
  static func takes(_ pid: pid_t, _ bundle: String?) -> Bool {
    pid != ProcessInfo.processInfo.processIdentifier && bundle != "com.apple.finder"
  }

  /// The field with the cursor, or else the lowest one, where a chat box is.
  static func choose(_ fields: [Field]) -> Int? {
    let usable = fields.indices.filter { i in
      let field = fields[i]
      return roles.contains(field.role) && ![secure, "AXSearchField"].contains(field.subrole)
        && field.frame.width >= 40 && field.frame.height >= 10
    }
    return usable.first { fields[$0].focused }
      ?? usable.max { fields[$0].frame.maxY < fields[$1].frame.maxY }
  }

  /// Electron apps build their accessibility tree only after a program asks.
  static func prepare(_ pid: pid_t) {
    guard allowed else { return }
    AXUIElementSetAttributeValue(
      AXUIElementCreateApplication(pid), "AXManualAccessibility" as CFString, kCFBooleanTrue)
  }

  static func keep(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }

  /// Brings the window at `point` forward, puts the cursor in its field and pastes.
  /// `point` counts from the top of the main screen. Returns false if it did not paste.
  static func add(_ text: String, to pid: pid_t, at point: CGPoint) -> Bool {
    let app = AXUIElementCreateApplication(pid)
    // A busy app must not stop Spellbook.
    AXUIElementSetMessagingTimeout(app, 0.25)
    let window =
      (value(app, kAXWindowsAttribute) as? [AXUIElement])?.first { frame($0).contains(point) }
      ?? element(app, kAXFocusedWindowAttribute)
    let cursor = element(app, kAXFocusedUIElementAttribute)
    let found = window.map { fields(in: $0, cursor: cursor) } ?? []
    let choice = choose(found.map(\.field)).map { found[$0].element }
    if choice == nil, let cursor, value(cursor, kAXSubroleAttribute) as? String == secure {
      keep(text)
      return false
    }
    AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    if let window { AXUIElementPerformAction(window, kAXRaiseAction as CFString) }
    if let choice {
      AXUIElementSetAttributeValue(choice, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    }
    // The app needs a moment to come forward before it reads keys. If no field was found, the text
    // stays on the clipboard, so that the person can paste it.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
      paste(text, to: pid, restore: choice != nil)
    }
    return true
  }

  private static func paste(_ text: String, to pid: pid_t, restore: Bool) {
    let board = NSPasteboard.general
    let old = (board.pasteboardItems ?? []).map { item in
      let copy = NSPasteboardItem()
      for type in item.types {
        if let data = item.data(forType: type) { copy.setData(data, forType: type) }
      }
      return copy
    }
    keep(text)
    let mine = board.changeCount
    let source = CGEventSource(stateID: .combinedSessionState)
    for down in [true, false] {
      // Key code 9 is V.
      // ponytail: a Dvorak layout has another letter there. Look the code up if a person has one.
      let event = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: down)
      event?.flags = .maskCommand
      event?.postToPid(pid)
    }
    guard restore else { return }
    // The app reads the clipboard after it gets the keys.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
      guard board.changeCount == mine else { return }
      board.clearContents()
      board.writeObjects(old)
    }
  }

  /// The text fields of a window. The search stops early in a very large page.
  private static func fields(
    in window: AXUIElement, cursor: AXUIElement?
  ) -> [(element: AXUIElement, field: Field)] {
    var found: [(element: AXUIElement, field: Field)] = []
    var queue = [window]
    var next = 0
    let end = Date().addingTimeInterval(0.5)
    while next < queue.count, next < 4000, Date() < end {
      let node = queue[next]
      next += 1
      let role = value(node, kAXRoleAttribute) as? String ?? ""
      guard roles.contains(role) else {
        queue += value(node, kAXChildrenAttribute) as? [AXUIElement] ?? []
        continue
      }
      let field = Field(
        role: role, subrole: value(node, kAXSubroleAttribute) as? String ?? "",
        focused: cursor.map { CFEqual($0, node) } ?? false, frame: frame(node))
      found.append((node, field))
    }
    return found
  }

  private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
  }

  private static func element(_ element: AXUIElement, _ name: String) -> AXUIElement? {
    guard let found = value(element, name), CFGetTypeID(found) == AXUIElementGetTypeID() else {
      return nil
    }
    return (found as! AXUIElement)
  }

  private static func frame(_ element: AXUIElement) -> CGRect {
    var frame = CGRect.zero
    if let origin = value(element, kAXPositionAttribute) {
      AXValueGetValue(origin as! AXValue, .cgPoint, &frame.origin)
    }
    if let size = value(element, kAXSizeAttribute) {
      AXValueGetValue(size as! AXValue, .cgSize, &frame.size)
    }
    return frame
  }
}
