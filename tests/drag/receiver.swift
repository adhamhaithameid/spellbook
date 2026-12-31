// Test target: a plain macOS text view. Writes each drop to the file given as argument 1,
// then clears the view. Logs what it sees of a drag.
import AppKit

let output = CommandLine.arguments[1]
let started = Date()
func log(_ text: String) {
  print("receiver \(Int(Date().timeIntervalSince(started) * 1000)) ms: \(text)")
  fflush(stdout)
}
func describe(_ drag: NSDraggingInfo) -> String {
  let types = drag.draggingPasteboard.types?.map(\.rawValue) ?? []
  let keys = NSEvent.modifierFlags.rawValue
  return "source allows \(drag.draggingSourceOperationMask.rawValue), keys \(keys), types \(types)"
}
final class View: NSTextView {
  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    let answer = super.draggingEntered(sender)
    log("entered, answer \(answer.rawValue), \(describe(sender))")
    return answer
  }
  override func draggingExited(_ sender: NSDraggingInfo?) {
    log("exited")
    super.draggingExited(sender)
  }
  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    let done = super.performDragOperation(sender)
    log("dropped, done \(done), \(describe(sender))")
    return done
  }
}
final class Delegate: NSObject, NSApplicationDelegate, NSTextViewDelegate {
  var window: NSWindow!
  func applicationDidFinishLaunching(_ note: Notification) {
    let frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    window = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.title = "Spellbook drop receiver"
    window.level = .floating
    let view = View(frame: frame)
    view.isRichText = false
    view.delegate = self
    window.contentView = view
    // A paste arrives as Command and V, and only a menu gives that key a meaning.
    let menu = NSMenu(), edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    let top = NSMenuItem()
    top.submenu = edit
    menu.addItem(top)
    NSApp.mainMenu = menu
    window.setFrameTopLeftPoint(NSPoint(x: 20, y: NSScreen.screens[0].frame.height - 60))
    window.orderFrontRegardless()
    print("ready"); fflush(stdout)
  }
  func textDidChange(_ note: Notification) {
    let view = note.object as! NSTextView
    let text = view.string
    if text.isEmpty { return }
    DispatchQueue.main.async { view.string = "" }
    try! text.write(toFile: output, atomically: false, encoding: .utf8)
  }
}
let delegate = Delegate()
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
