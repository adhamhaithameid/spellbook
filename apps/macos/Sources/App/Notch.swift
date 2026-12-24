import AppKit
import Observation
import SpellbookEngine
import SwiftUI

/// Launcher 3: the notch opens into two halves, prompts and skills, with a search field above.
@Observable
final class NotchState {
  var open = false
  /// The keyboard opened it, so nothing moves.
  var instant = false
  var notch = CGSize(width: 180, height: 32)
  /// A screen without a notch shows a small black tab in its place.
  var real = true
}

/// A black shape that hangs from the top edge, with the small outer curves of a real notch.
nonisolated struct NotchShape: Shape {
  var radius: CGFloat
  var flare: CGFloat
  var animatableData: AnimatablePair<CGFloat, CGFloat> {
    get { .init(radius, flare) }
    set { (radius, flare) = (newValue.first, newValue.second) }
  }
  func path(in r: CGRect) -> Path {
    var p = Path()
    let (left, right) = (r.minX + flare, r.maxX - flare)
    p.move(to: CGPoint(x: r.minX, y: r.minY))
    p.addQuadCurve(to: CGPoint(x: left, y: r.minY + flare), control: CGPoint(x: left, y: r.minY))
    p.addLine(to: CGPoint(x: left, y: r.maxY - radius))
    p.addQuadCurve(
      to: CGPoint(x: left + radius, y: r.maxY), control: CGPoint(x: left, y: r.maxY))
    p.addLine(to: CGPoint(x: right - radius, y: r.maxY))
    p.addQuadCurve(
      to: CGPoint(x: right, y: r.maxY - radius), control: CGPoint(x: right, y: r.maxY))
    p.addLine(to: CGPoint(x: right, y: r.minY + flare))
    p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: right, y: r.minY))
    p.closeSubpath()
    return p
  }
}

struct NotchView: View {
  static let size = CGSize(width: 660, height: 372)
  let picker: CardPicker
  let state: NotchState
  let enter: () -> Void

  private var closed: CGSize {
    state.real ? state.notch : CGSize(width: 132, height: 6)
  }

  var body: some View {
    let size = state.open ? Self.size : closed
    let motion: Animation? =
      state.instant
      ? nil
      : picker.book.reduced
        ? .easeOut(duration: 0.15)
        : .spring(duration: state.open ? 0.38 : 0.28, bounce: state.open ? 0.16 : 0)
    ZStack(alignment: .top) {
      NotchShape(radius: state.open ? 26 : state.real ? 10 : 3, flare: state.open ? 10 : 0)
        .fill(.black)
        .frame(width: size.width, height: size.height)
        .shadow(color: .black.opacity(state.open ? 0.35 : 0), radius: 18, y: 8)
      content
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .opacity(state.open ? 1 : 0)
        .blur(radius: state.open || picker.book.reduced ? 0 : 6)
        .mask(alignment: .top) {
          NotchShape(radius: state.open ? 26 : 10, flare: state.open ? 10 : 0)
            .frame(width: size.width, height: size.height)
        }
        .allowsHitTesting(state.open)
        .accessibilityHidden(!state.open)
      if !state.open {
        Color.clear.frame(width: state.notch.width, height: state.notch.height)
          .accessibilityElement().accessibilityLabel("Spellbook")
          .accessibilityAddTraits(.isButton).accessibilityAction(.default, enter)
          .onIntent(.milliseconds(70), enter)
      }
    }
    .animation(motion, value: state.open)
    // The closed window is smaller than the content. A minimum of zero keeps the top in view.
    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
    // The notch is black, so the text on it is always light.
    .environment(\.colorScheme, .dark)
    .onChange(of: picker.book.revision) { picker.update() }
  }

  private var content: some View {
    VStack(spacing: 10) {
      HStack(spacing: 6) {
        SearchField(picker: picker, size: 16)
        Text(picker.book.message).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
        ToolButton("Library", "rectangle.on.rectangle.angled") { picker.library(nil) }
      }
      .padding(.leading, 12).padding(.trailing, 4)
      .frame(height: 38)
      .background(.white.opacity(0.1), in: .rect(cornerRadius: 12))
      if let card = picker.filling {
        FillForm(picker: picker, card: card).padding(.horizontal, 80)
      } else {
        HStack(alignment: .top, spacing: 0) {
          half(0)
          Rectangle().fill(.white.opacity(0.14)).frame(width: 1).padding(.vertical, 6)
          half(1)
        }
      }
    }
    .padding(.top, max(state.notch.height, 24) + 8)
    .padding([.horizontal, .bottom], 22)
  }

  private func half(_ column: Int) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Label(Side.both[column].name, systemImage: Side.both[column].symbol)
        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
        .padding(.horizontal, 10)
      PickerList(picker: picker, column: column, compact: true)
    }
    .padding(.horizontal, 8)
    .frame(maxWidth: .infinity)
  }
}

final class NotchPanel: SpellPanel {
  // The system moves windows down from the menu bar. This one belongs there.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

final class Notch: LauncherWindow {
  let picker: CardPicker
  private let state = NotchState()
  private let panel: NotchPanel
  private var watch: Task<Void, Never>?
  private var observer: NSObjectProtocol?
  private var pinned = false

  init(_ picker: CardPicker) {
    self.picker = picker
    var enter: () -> Void = {}
    panel = NotchPanel(
      NotchView(picker: picker, state: state) { enter() }, size: NotchView.size,
      level: .statusBar, shadow: false)
    panel.title = "Spellbook notch"
    panel.collectionBehavior.insert(.stationary)
    enter = { [unowned self] in expand(keyboard: false) }
    panel.onKey = { [unowned self] in
      // Typing keeps it open when the pointer leaves.
      pinned = true
      return picker.key($0)
    }
    panel.onResign = { [weak self] in
      guard let self, !picker.caster.dragging else { return }
      close()
    }
    observer = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
    ) { [weak self] _ in MainActor.assumeIsolated { self?.arrange() } }
    arrange()
    panel.orderFrontRegardless()
  }

  var isOpen: Bool { state.open }

  /// The size of the notch, or of the place where it would be.
  static func notch(_ screen: NSScreen) -> (size: CGSize, real: Bool) {
    let top = screen.safeAreaInsets.top
    if top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
      return (CGSize(width: screen.frame.width - left.width - right.width, height: top), true)
    }
    let bar = max(screen.frame.maxY - screen.visibleFrame.maxY, 24)
    return (CGSize(width: 180, height: min(bar, 40)), false)
  }

  /// A closed panel covers only the notch, so it blocks nothing else.
  private func arrange() {
    guard
      let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first
    else { return }
    let found = Self.notch(screen)
    (state.notch, state.real) = found
    let size =
      state.open
      ? CGSize(width: NotchView.size.width + 60, height: NotchView.size.height + 40) : found.size
    panel.setFrame(
      CGRect(
        x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height,
        width: size.width, height: size.height), display: true)
  }

  private func expand(keyboard: Bool) {
    guard !state.open else { return }
    picker.open(keyboard: keyboard)
    (state.instant, pinned) = (keyboard, keyboard)
    state.open = true
    arrange()
    if keyboard { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
    watch?.cancel()
    watch = Task { [weak self] in
      var away = 0
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(70))
        guard let self, !Task.isCancelled else { return }
        let near = panel.frame.insetBy(dx: 10, dy: 0).contains(NSEvent.mouseLocation)
        let busy = pinned || picker.filling != nil || picker.caster.dragging || !picker.query.isEmpty
        away = near || busy ? 0 : away + 1
        if away >= 4 { return close() }
      }
    }
  }

  func open(keyboard: Bool) { expand(keyboard: true) }

  func close() {
    watch?.cancel()
    guard state.open else { return }
    pinned = false
    state.open = false
    Task {
      // The window gets small after the shape is closed.
      try? await Task.sleep(for: .milliseconds(state.instant ? 0 : 320))
      if !state.open { arrange() }
    }
  }

  func remove() {
    watch?.cancel()
    observer.map(NotificationCenter.default.removeObserver)
    observer = nil
    panel.orderOut(nil)
  }
}
