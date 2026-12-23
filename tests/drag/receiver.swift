// Test target: a plain macOS text view. Writes its text to the file given as argument 1.
import AppKit

let output = CommandLine.arguments[1]
final class Delegate: NSObject, NSApplicationDelegate, NSTextViewDelegate {
  var window: NSWindow!
  func applicationDidFinishLaunching(_ note: Notification) {
    let frame = NSRect(x: 0, y: 0, width: 400, height: 300)
    window = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.title = "Spellbook drop receiver"
    window.level = .floating
    let view = NSTextView(frame: frame)
    view.isRichText = false
    view.delegate = self
    window.contentView = view
    window.setFrameTopLeftPoint(NSPoint(x: 980, y: NSScreen.screens[0].frame.height - 200))
    window.orderFrontRegardless()
    print("ready"); fflush(stdout)
  }
  func textDidChange(_ note: Notification) {
    let text = (note.object as! NSTextView).string
    try! text.write(toFile: output, atomically: false, encoding: .utf8)
  }
}
let delegate = Delegate()
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
