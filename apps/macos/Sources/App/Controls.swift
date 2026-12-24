import AppKit
import SpellbookEngine
import SwiftUI

/// A window that takes the keyboard without making Spellbook the active app,
/// so the app that gets the card stays in front.
class SpellPanel: NSPanel {
  /// Sees each key before the text field. Return true to stop it.
  var onKey: (NSEvent) -> Bool = { _ in false }
  var onResign: () -> Void = {}

  /// The style must be right from the start. A window that gets its title bar later
  /// draws its background over the content.
  init(size: CGSize, style: NSWindow.StyleMask = .borderless, level: NSWindow.Level = .floating) {
    super.init(
      contentRect: CGRect(origin: .zero, size: size), styleMask: style.union(.nonactivatingPanel),
      backing: .buffered, defer: false)
    self.level = level
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    animationBehavior = .none
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
  }

  /// A window that is only its content, with any shape.
  convenience init(
    _ content: some View, size: CGSize, level: NSWindow.Level = .floating, shadow: Bool = true
  ) {
    self.init(size: size, level: level)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = shadow
    let host = NSHostingView(rootView: content)
    // The window has a fixed size. Without this, the content could resize it.
    host.sizingOptions = []
    contentView = host
  }
  override var canBecomeKey: Bool { true }

  override func sendEvent(_ event: NSEvent) {
    // Japanese and Chinese input use Return and the arrows for their own list.
    let writing = (firstResponder as? NSTextView)?.hasMarkedText() ?? false
    if event.type == .keyDown, !writing, onKey(event) { return }
    super.sendEvent(event)
  }
  override func resignKey() {
    super.resignKey()
    onResign()
  }
}

enum Key {
  static let up: UInt16 = 126, down: UInt16 = 125, tab: UInt16 = 48, escape: UInt16 = 53
  static let comma: UInt16 = 43
  static let enter: [UInt16] = [36, 76]
}

/// The mouse on a card: hover, click and drag. It works in a window that is not active,
/// where SwiftUI gestures do not. The view below keeps the name for VoiceOver.
struct CardMouse: NSViewRepresentable {
  var hover: (CGPoint?) -> Void = { _ in }
  var press: (Bool) -> Void = { _ in }
  var click: () -> Void
  /// Returns true if a drag started.
  var drag: (NSView, NSEvent) -> Bool = { _, _ in false }

  func makeNSView(context: Context) -> Area { Area() }
  func updateNSView(_ view: Area, context: Context) { view.actions = self }

  final class Area: NSView {
    var actions: CardMouse?
    private var down: NSPoint?

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    // A click on a card must not take the keyboard from the search field.
    override var acceptsFirstResponder: Bool { false }
    override func isAccessibilityElement() -> Bool { false }

    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      trackingAreas.forEach(removeTrackingArea)
      addTrackingArea(
        NSTrackingArea(
          rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
          owner: self))
    }
    private func place(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    // Only a real movement counts. A window that opens below a still pointer must not
    // change its selection.
    override func mouseMoved(with event: NSEvent) { actions?.hover(place(event)) }
    override func mouseExited(with event: NSEvent) { actions?.hover(nil) }
    override func mouseDown(with event: NSEvent) {
      down = event.locationInWindow
      actions?.press(true)
    }
    override func mouseDragged(with event: NSEvent) {
      guard let down else { return }
      let now = event.locationInWindow
      guard hypot(now.x - down.x, now.y - down.y) > 4 else { return }
      self.down = nil
      actions?.press(false)
      _ = actions?.drag(self, event)
    }
    override func mouseUp(with event: NSEvent) {
      guard down != nil else { return }
      down = nil
      actions?.press(false)
      if bounds.contains(place(event)) { actions?.click() }
    }
  }
}

/// The picture of a card in a list, in the colour of its printed stock.
struct Tile: View {
  let card: Card
  var size: CGFloat = 32

  var body: some View {
    Image(systemName: card.glyph.symbol)
      .font(.system(size: size * 0.44, weight: .semibold))
      .foregroundStyle(Color(red: 0.95, green: 0.93, blue: 0.87))
      .frame(width: size, height: size)
      .background(color, in: .rect(cornerRadius: size * 0.25))
      .accessibilityHidden(true)
  }
  private var color: Color {
    switch card.kind {
    case .skill: Color(red: 0.12, green: 0.31, blue: 0.37)
    case .prompt: Color(red: 0.70, green: 0.28, blue: 0.18)
    case .combo: Color(red: 0.22, green: 0.33, blue: 0.23)
    }
  }
}

/// One card in a list: picture, title, description and the time of the last cast.
struct CardRow: View {
  let card: Card
  var selected = false
  var compact = false
  var copied = false
  var hover: () -> Void = {}
  let click: () -> Void
  let drag: (NSView, NSEvent) -> Bool
  @State private var pressed = false

  static let height: CGFloat = 52

  var body: some View {
    HStack(spacing: 12) {
      Tile(card: card, size: compact ? 28 : 32)
      VStack(alignment: .leading, spacing: 1) {
        Text(card.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
        if !card.line.isEmpty {
          Text(card.line).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
        }
      }
      Spacer(minLength: 0)
      if copied {
        Label("Copied", systemImage: "checkmark").font(.system(size: 12, weight: .medium))
      } else if !compact, card.usedAt != nil {
        Text(card.age()).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
          .fixedSize()
      }
    }
    .padding(.horizontal, 10)
    .frame(height: compact ? 46 : Self.height)
    .frame(maxWidth: .infinity)
    .background(.primary.opacity(selected ? 0.1 : 0), in: .rect(cornerRadius: 12))
    .scaleEffect(pressed ? 0.98 : 1)
    .animation(.easeOut(duration: 0.12), value: pressed)
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(card.title)
    .accessibilityValue([card.line, card.age()].filter { !$0.isEmpty }.joined(separator: ", "))
    .accessibilityHint("Copies the text")
    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    .accessibilityAction(.default, click)
    .overlay {
      CardMouse(
        hover: { if $0 != nil { hover() } }, press: { pressed = $0 }, click: click, drag: drag)
    }
    .help(card.title.count > 36 ? card.title : "")
  }
}

/// The material of a floating window: Liquid Glass, or the system material before macOS 26.
struct Glass<S: InsettableShape>: ViewModifier {
  let shape: S
  @Environment(\.flatGlass) private var flat
  func body(content: Content) -> some View {
    if #available(macOS 26, *), !flat {
      content.glassEffect(.regular, in: shape)
    } else {
      content.background(.regularMaterial, in: shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
    }
  }
}
extension EnvironmentValues {
  /// Only the window server can draw glass, so a picture without a window uses the material.
  @Entry var flatGlass = false
}
extension View {
  func glass(_ radius: CGFloat) -> some View {
    modifier(Glass(shape: RoundedRectangle(cornerRadius: radius, style: .continuous)))
  }
}
