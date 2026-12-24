import AppKit
import SpellbookEngine
import SwiftUI

/// What opens with the hotkey or the menu bar icon.
protocol LauncherWindow: AnyObject {
  var picker: CardPicker { get }
  /// `keyboard` is true for the hotkey. Then nothing animates and the search has the focus.
  func open(keyboard: Bool)
  func close()
  var isOpen: Bool { get }
  /// Removes everything from the screen, because another launcher takes over.
  func remove()
}
extension LauncherWindow {
  func toggle(keyboard: Bool) { if isOpen { close() } else { open(keyboard: keyboard) } }
}

/// Launcher 1: search, two choices and the last five cards.
struct FloatingView: View {
  static let size = CGSize(width: 640, height: 444)
  let picker: CardPicker

  var body: some View {
    VStack(spacing: 8) {
      HStack(spacing: 6) {
        SearchField(picker: picker, size: 22)
        ToolButton("Library", "rectangle.on.rectangle.angled") { picker.library(nil) }
      }
      .padding(.leading, 10)
      .frame(height: 44)
      if let card = picker.filling {
        FillForm(picker: picker, card: card).padding(.top, 4)
      } else {
        HStack(spacing: 8) { ForEach(Side.both, id: \.self, content: choice) }
        HStack(alignment: .firstTextBaseline) {
          Text(picker.heading).font(.system(size: 12, weight: .semibold))
          Spacer()
          Text(picker.book.message).font(.system(size: 12)).lineLimit(1)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10).padding(.top, 6)
        PickerList(picker: picker)
      }
    }
    .padding(12)
    .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    .glass(26)
    .onChange(of: picker.book.revision) { picker.update() }
  }

  private func choice(_ side: Side) -> some View {
    let on = picker.side == side
    return HStack(spacing: 8) {
      Image(systemName: side.symbol).foregroundStyle(on ? .primary : .secondary)
      Text(side.name)
    }
    .font(.system(size: 14, weight: .medium))
    .frame(maxWidth: .infinity).frame(height: 40)
    .background(.primary.opacity(on ? 0.14 : 0.06), in: .rect(cornerRadius: 12))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(side.name)
    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    .accessibilityAction { picker.show(on ? nil : side) }
    // A second click goes back to the history.
    .onIntent {
      picker.show(side)
    } click: {
      picker.show(on ? nil : side)
    }
  }
}

/// A small button with only a picture.
struct ToolButton: View {
  let name: String
  let symbol: String
  let action: () -> Void
  init(_ name: String, _ symbol: String, _ action: @escaping () -> Void) {
    (self.name, self.symbol, self.action) = (name, symbol, action)
  }
  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 14, weight: .medium))
        .frame(width: 32, height: 32).contentShape(.rect)
    }
    .buttonStyle(.plain).foregroundStyle(.secondary)
    .help(name).accessibilityLabel(name)
  }
}

final class FloatingWindow: LauncherWindow {
  let picker: CardPicker
  private let panel: SpellPanel

  init(_ picker: CardPicker) {
    self.picker = picker
    panel = SpellPanel(FloatingView(picker: picker), size: FloatingView.size)
    panel.title = "Spellbook"
    panel.onKey = { [unowned picker] in picker.key($0) }
    // A click on another app closes it, but a card that is dragged there does not.
    panel.onResign = { [weak self] in
      guard let self, !picker.caster.dragging else { return }
      close()
    }
  }

  var isOpen: Bool { panel.isVisible }

  func open(keyboard: Bool) {
    // This launcher starts with the keyboard, also after a click on the menu bar icon.
    picker.open(keyboard: true)
    let screen = NSScreen.under(NSEvent.mouseLocation)
    let area = screen.visibleFrame, size = FloatingView.size
    // A little above the middle, where the eyes are.
    panel.setFrame(
      CGRect(
        x: area.midX - size.width / 2, y: area.midY - size.height / 2 + area.height * 0.1,
        width: size.width, height: size.height
      ).inside(area), display: true)
    panel.makeKeyAndOrderFront(nil)
  }
  func close() { panel.orderOut(nil) }
  func remove() { close() }
}

extension NSScreen {
  static func under(_ point: NSPoint) -> NSScreen {
    screens.first { $0.frame.contains(point) } ?? main ?? screens[0]
  }
}
extension CGRect {
  /// Moves the rectangle so that it stays on the screen.
  func inside(_ area: CGRect, gap: CGFloat = 8) -> CGRect {
    var r = self
    r.origin.x = min(max(minX, area.minX + gap), max(area.maxX - width - gap, area.minX + gap))
    r.origin.y = min(max(minY, area.minY + gap), max(area.maxY - height - gap, area.minY + gap))
    return r
  }
}
