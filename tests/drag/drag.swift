// Finds windows and moves the real mouse. Points use the top left origin.
//   drag window <app name> [w h]    prints x y width height of its front window, or of the one of that size
//   drag list <app name>            prints every window of the app that is on the screen
//   drag light <png> x y            prints the brightness of a screenshot at a point, 0 to 255
//   drag move x y
//   drag click x y
//   drag shake x y x y <times>      moves between two points, faster than a window opens or closes
//   drag key <code> [option] [command] [shift]
//   drag type <text>
//   drag drag x y [x y]... x y      stops for a moment at each point
import AppKit
import CoreGraphics
import Foundation

let args = CommandLine.arguments
func post(_ type: CGEventType, _ p: CGPoint, _ wait: UInt32) {
  CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)!
    .post(tap: .cghidEventTap)
  usleep(wait)
}

if args[1] == "window" {
  let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
  for case let w as [String: Any] in list! as NSArray {
    guard (w["kCGWindowOwnerName"] as? String)?.lowercased() == args[2].lowercased(),
      let b = w["kCGWindowBounds"] as? [String: Int]
    else { continue }
    if args.count > 4 {
      guard abs(b["Width"]! - Int(args[3])!) < 3, abs(b["Height"]! - Int(args[4])!) < 3 else { continue }
    } else if (w["kCGWindowLayer"] as! Int) >= 20 {
      continue
    }
    print(b["X"]!, b["Y"]!, b["Width"]!, b["Height"]!)
    exit(0)
  }
  exit(1)
}

if args[1] == "list" {
  let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], 0)
  for case let w as [String: Any] in list! as NSArray
  where (w["kCGWindowOwnerName"] as? String)?.lowercased() == args[2].lowercased() {
    print("window: layer", w["kCGWindowLayer"]!, "alpha", w["kCGWindowAlpha"]!, w["kCGWindowBounds"]!)
  }
  exit(0)
}

if args[1] == "light" {
  let image = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: args[2])))!
  let scale = Double(image.pixelsWide) / CGDisplayBounds(CGMainDisplayID()).width
  let color = image.colorAt(x: Int(Double(args[3])! * scale), y: Int(Double(args[4])! * scale))!
    .usingColorSpace(.deviceRGB)!
  print(Int((color.redComponent + color.greenComponent + color.blueComponent) / 3 * 255))
  exit(0)
}

if args[1] == "key" || args[1] == "type" {
  let source = CGEventSource(stateID: .hidSystemState)
  func press(_ code: CGKeyCode, _ flags: CGEventFlags = [], _ text: String? = nil) {
    for down in [true, false] {
      let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)!
      event.flags = flags
      if let text { event.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16)) }
      event.post(tap: .cghidEventTap)
      usleep(40_000)
    }
  }
  if args[1] == "type" {
    for letter in args[2] { press(0, [], String(letter)) }
  } else {
    let names: [String: CGEventFlags] = [
      "option": .maskAlternate, "command": .maskCommand, "shift": .maskShift,
    ]
    press(CGKeyCode(args[2])!, CGEventFlags(args.dropFirst(3).compactMap { names[$0] }))
  }
  exit(0)
}

let v = args.dropFirst(2).compactMap(Double.init)
// `shake` has one more number after its points.
let points = stride(from: 0, to: v.count - 1, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) }
if args[1] == "shake" {
  for i in 0..<Int(v[4]) {
    let p = points[i % 2]
    post(.mouseMoved, CGPoint(x: p.x - 3, y: p.y), 20_000)
    post(.mouseMoved, p, 130_000)
  }
  exit(0)
}
// Two movements: a window reacts to a pointer that moves over it, not to one that jumps in.
post(.mouseMoved, CGPoint(x: points[0].x - 3, y: points[0].y), 60_000)
post(.mouseMoved, points[0], 200_000)
if args[1] == "click" {
  post(.leftMouseDown, points[0], 60_000)
  post(.leftMouseUp, points[0], 200_000)
}
if args[1] == "drag" {
  post(.leftMouseDown, points[0], 200_000)
  for (a, b) in zip(points, points.dropFirst()) {
    for i in 1...40 {
      let t = Double(i) / 40
      post(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), 20_000)
    }
    usleep(500_000)
  }
  post(.leftMouseUp, points.last!, 500_000)
}
