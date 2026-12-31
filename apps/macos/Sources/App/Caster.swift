import AppKit
import SpellbookEngine
import Spells
import os

private let log = Logger(subsystem: "dev.spellbook.desktop", category: "cast")

/// Turns cards into a native text drag, or into text on the clipboard.
final class Caster: NSObject, NSDraggingSource {
  let book: Book
  let overlay = Overlay()
  /// Runs when a drag ends. `true` if an app took the text.
  var ended: (Bool) -> Void = { _ in }
  private(set) var dragging = false
  private var ids: [String] = []
  private var texts: [String: String] = [:]
  private var target: String?
  private var over: pid_t?
  private var written: String?
  private weak var origin: NSWindow?
  private var start = NSPoint.zero
  private var hadKeyboard = false

  /// The picture that the system drags: its size, and the card inside it.
  private static let photo = (size: CGSize(width: 210, height: 260), card: CGFloat(132))

  init(_ book: Book) {
    self.book = book
    super.init()
  }

  /// The first use of these system services is slow. Do it before the first drag.
  func warmUp() {
    _ = Self.app(at: NSEvent.mouseLocation)
    _ = NSPasteboard(name: .drag).changeCount
    if let card = book.search("").first { _ = picture([card]) }
  }

  private func picture(_ cards: [Card]) -> NSImage? {
    Stage.photo(cards, book.settings.cardStyle, size: Self.photo.size, cardWidth: Self.photo.card)
  }

  // MARK: Copy

  /// Returns false if a blank is empty or the cards are gone.
  func copy(_ ids: [String]) -> Bool {
    guard ready(ids) else { return false }
    let board = Self.board
    board.clearContents()
    board.setString(book.text(ids), forType: .string)
    book.record(ids, app: "", method: "copy")
    book.message = "Copied. Paste it into your agent."
    return true
  }

  /// A test uses its own clipboard, so that it does not change the person's.
  static var board: NSPasteboard = {
    ProcessInfo.processInfo.environment["SPELLBOOK_CLIPBOARD"]
      .map { NSPasteboard(name: .init($0)) } ?? .general
  }()

  private func ready(_ ids: [String]) -> Bool {
    if book.engine.flatten(ids: ids).isEmpty {
      book.message = "The cards in this combo no longer exist."
      return false
    }
    if let blank = book.missing(ids).first {
      book.message = "Fill in “\(blank.name)” first."
      return false
    }
    return true
  }

  // MARK: Drag

  /// Starts a drag from a view, with the mouse event that moved the card.
  func drag(_ ids: [String], from view: NSView, _ event: NSEvent) -> Bool {
    guard !dragging, ready(ids) else { return false }
    let faces = ids.count == 1 ? ids.compactMap(book.card) : book.engine.flatten(ids: ids)
    guard let image = picture(faces) else { return false }
    (self.ids, texts, target, written, origin) = (ids, [:], nil, nil, view.window)
    over = nil
    dragging = true
    start = NSEvent.mouseLocation
    hadKeyboard = view.window?.isKeyWindow ?? false
    let settings = book.settings
    overlay.begin(
      faces, settings.cardStyle, width: Self.photo.card, reduced: book.reduced,
      sound: settings.sound)
    let item = NSDraggingItem(pasteboardWriter: book.text(ids) as NSString)
    let at = view.convert(event.locationInWindow, from: nil), size = Self.photo.size
    item.setDraggingFrame(
      NSRect(
        x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height),
      contents: image)
    let session = view.beginDraggingSession(with: [item], event: event, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = !book.reduced
    return true
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    // A drop back on Spellbook does nothing.
    context == .outsideApplication ? .copy : []
  }
  // A held Command key would forbid the copy, and then no app takes the card.
  func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

  func draggingSession(_ session: NSDraggingSession, movedTo point: NSPoint) {
    overlay.move(point)
    // The window gets out of the way at once, because the target can be behind it.
    if let origin, origin.alphaValue > 0, hypot(point.x - start.x, point.y - start.y) > 24 {
      origin.alphaValue = 0
      origin.ignoresMouseEvents = true
    }
    // The text depends on the app below the pointer: a terminal gets one line.
    let below = Self.window(at: point)
    target = below?.bundle
    if let pid = below?.pid, pid != over {
      over = pid
      Paster.prepare(pid)
    }
    let key = target ?? ""
    let text = texts[key] ?? book.text(ids, for: target)
    texts[key] = text
    // Always write on the first move. Apps ignore a drag that has only the item's own text.
    if text != written {
      session.draggingPasteboard.clearContents()
      session.draggingPasteboard.setString(text, forType: .string)
      written = text
    }
  }

  func draggingSession(
    _ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation
  ) {
    let landed = operation != [] || paste(at: point)
    dragging = false
    if landed {
      overlay.drop(point)
      book.record(ids, app: target ?? "", method: "drag")
    } else {
      log.info("no app took the card: \(self.target ?? "none", privacy: .public)")
      overlay.cancel()
    }
    let window = origin
    ended(landed)
    // The window comes back, or it is closed now and must be visible the next time.
    window?.alphaValue = 1
    window?.ignoresMouseEvents = false
    if !landed, hadKeyboard, window?.isVisible == true { window?.makeKey() }
  }

  /// No app took the drop. On an app window, the text goes to that app's input field.
  private func paste(at point: NSPoint) -> Bool {
    // With Escape the mouse button is still down, and nothing happens.
    guard NSEvent.pressedMouseButtons & 1 == 0, let window = Self.window(at: point),
      Paster.takes(window.pid, window.bundle), let main = NSScreen.screens.first
    else { return false }
    target = window.bundle
    let text = book.text(ids, for: target)
    guard Paster.allowed else {
      Paster.keep(text)
      Paster.ask()
      book.message = "The text is on the clipboard. Allow Accessibility to add it for you."
      return false
    }
    return Paster.add(
      text, to: window.pid, at: CGPoint(x: point.x, y: main.frame.height - point.y))
  }

  /// The bundle id of the front app at a point. Needs no permission.
  static func app(at point: NSPoint) -> String? { window(at: point)?.bundle }

  private static func window(at point: NSPoint) -> (pid: pid_t, bundle: String?)? {
    guard
      let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
        as? [[CFString: Any]], let main = NSScreen.screens.first
    else { return nil }
    // This list counts from the top of the main screen.
    let place = CGPoint(x: point.x, y: main.frame.height - point.y)
    for window in list {
      // Higher layers hold the menu bar, the Dock and the dragged picture.
      guard let layer = window[kCGWindowLayer] as? Int, (0..<20).contains(layer),
        let alpha = window[kCGWindowAlpha] as? Double, alpha > 0,
        let bounds = window[kCGWindowBounds] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: bounds), frame.contains(place),
        let pid = window[kCGWindowOwnerPID] as? pid_t
      else { continue }
      return (pid, NSRunningApplication(processIdentifier: pid)?.bundleIdentifier)
    }
    return nil
  }
}
