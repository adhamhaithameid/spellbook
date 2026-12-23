// Finds windows and moves the real mouse. Points use the top left origin.
//   drag window <app name>          prints x y width height of its front window
//   drag list <app name>            prints every window of the app that is on the screen
//   drag light <png> x y            prints the brightness of a screenshot at a point, 0 to 255
//   drag move x y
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
      (w["kCGWindowLayer"] as! Int) < 20, let b = w["kCGWindowBounds"] as? [String: Int]
    else { continue }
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

let v = args.dropFirst(2).compactMap(Double.init)
let points = stride(from: 0, to: v.count, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) }
post(.mouseMoved, points[0], 200_000)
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
