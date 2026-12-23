// Moves the real mouse: drag.swift x1 y1 x2 y2 (screen points, origin top left).
// Refuses to run while a person is using the Mac.
import CoreGraphics
import Foundation

let idle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
guard idle > 5 else { print("The Mac is in use. Stopped."); exit(2) }
let v = CommandLine.arguments.dropFirst().compactMap(Double.init)
let (a, b) = (CGPoint(x: v[0], y: v[1]), CGPoint(x: v[2], y: v[3]))
func post(_ type: CGEventType, _ p: CGPoint, _ wait: UInt32) {
  CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)!.post(tap: .cghidEventTap)
  usleep(wait)
}
post(.mouseMoved, a, 200_000)
post(.leftMouseDown, a, 200_000)
for i in 1...60 {
  let t = Double(i) / 60
  post(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), 20_000)
}
usleep(400_000)
post(.leftMouseUp, b, 300_000)
