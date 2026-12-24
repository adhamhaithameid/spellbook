import AppKit
import Observation
import SpellbookEngine
import SwiftUI

/// Launcher 2: three icons at the edge of the screen. Each one opens a list next to it.
@Observable
final class DockState {
  enum Item: CaseIterable {
    case prompts, search, skills
    var name: String { ["Prompts", "Search", "Skills"][Self.allCases.firstIndex(of: self) ?? 0] }
    var symbol: String {
      switch self {
      case .prompts: Side.prompts.symbol
      case .search: "magnifyingglass"
      case .skills: Side.skills.symbol
      }
    }
    var side: Side? { self == .prompts ? .prompts : self == .skills ? .skills : nil }
  }
  var item: Item?
  var edge = Edge.right
  /// The list is on its way in or fully open.
  var shown = false
}

struct DockBar: View {
  static let length: CGFloat = 160, thickness: CGFloat = 56
  let state: DockState
  let open: (DockState.Item, _ click: Bool) -> Void

  var body: some View {
    let layout =
      state.edge == .bottom
      ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 4))
    layout {
      ForEach(DockState.Item.allCases, id: \.self) { item in
        let on = state.item == item && state.shown
        Image(systemName: item.symbol)
          .font(.system(size: 18, weight: .medium))
          .frame(width: 44, height: 44)
          .background(.primary.opacity(on ? 0.14 : 0), in: .rect(cornerRadius: 14))
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(item.name)
          .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
          .accessibilityAction { open(item, true) }
          .onIntent {
            open(item, false)
          } click: {
            open(item, true)
          }
          .help(item.name)
      }
    }
    .frame(
      width: state.edge == .bottom ? Self.length : Self.thickness,
      height: state.edge == .bottom ? Self.thickness : Self.length
    )
    .glass(20)
  }
}

struct DockList: View {
  static let size = CGSize(width: 360, height: 392)
  let picker: CardPicker
  let state: DockState
  let reduced: () -> Bool

  var body: some View {
    let anchor: UnitPoint = [.left: .leading, .right: .trailing, .bottom: .bottom][state.edge]!
    VStack(spacing: 8) {
      if state.item == .search {
        SearchField(picker: picker, size: 16).padding(.horizontal, 10).frame(height: 36)
      }
      if let card = picker.filling {
        FillForm(picker: picker, card: card, compact: true)
      } else {
        HStack {
          Text(picker.heading).font(.system(size: 12, weight: .semibold))
          Spacer()
          Text(picker.book.message).font(.system(size: 12)).lineLimit(1)
          LauncherTools(picker: picker)
        }
        .foregroundStyle(.secondary).padding(.leading, 10)
        PickerList(picker: picker, compact: state.item != .search)
      }
    }
    .padding(10)
    .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    .glass(22)
    // The list grows from the bar, and goes back to it faster.
    .scaleEffect(state.shown || reduced() ? 1 : 0.96, anchor: anchor)
    .opacity(state.shown ? 1 : 0)
    .animation(.easeOut(duration: state.shown ? 0.16 : 0.1), value: state.shown)
    .onChange(of: picker.book.revision) { picker.update() }
  }
}

final class Dock: LauncherWindow {
  let picker: CardPicker
  private let state = DockState()
  private let bar: SpellPanel
  private let list: SpellPanel
  private var watch: Task<Void, Never>?
  private var observer: NSObjectProtocol?
  /// The hotkey shows the dock over an app that is not in the list.
  private var called = false
  /// The person clicked or typed, so the pointer may leave.
  private var pinned = false

  init(_ picker: CardPicker) {
    self.picker = picker
    var open: (DockState.Item, Bool) -> Void = { _, _ in }
    bar = SpellPanel(
      DockBar(state: state) { open($0, $1) },
      size: CGSize(width: DockBar.thickness, height: DockBar.length))
    list = SpellPanel(
      DockList(picker: picker, state: state, reduced: { picker.book.reduced }), size: DockList.size)
    bar.title = "Spellbook dock"
    list.title = "Spellbook"
    open = { [unowned self] in show($0, pin: $1) }
    list.onKey = { [unowned picker] in picker.key($0) }
    list.onResign = { [weak self] in
      guard let self, pinned, !picker.caster.dragging else { return }
      close()
    }
    observer = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [weak self] _ in MainActor.assumeIsolated { self?.follow() } }
    follow()
  }

  var isOpen: Bool { state.shown }

  static func belongs(_ app: String?, to settings: Settings) -> Bool {
    settings.dockShows == .always || app.map(settings.dockApps.contains) ?? false
  }

  /// Shows the bar over the right apps only.
  private func follow() {
    let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    if front == Bundle.main.bundleIdentifier { return }
    if called || Self.belongs(front, to: picker.book.settings) {
      arrange()
      bar.orderFrontRegardless()
    } else if !picker.caster.dragging {
      close()
      bar.orderOut(nil)
    }
  }

  private func arrange() {
    state.edge = picker.book.settings.dockEdge
    let area = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
    let frames = Self.frames(state.edge, area)
    bar.setFrame(frames.bar, display: true)
    list.setFrame(frames.list, display: true)
  }

  static func frames(_ edge: Edge, _ area: CGRect) -> (bar: CGRect, list: CGRect) {
    let (long, thin, size) = (DockBar.length, DockBar.thickness, DockList.size)
    let gap: CGFloat = 8
    let bar =
      switch edge {
      case .left: CGRect(x: area.minX + gap, y: area.midY - long / 2, width: thin, height: long)
      case .right:
        CGRect(x: area.maxX - thin - gap, y: area.midY - long / 2, width: thin, height: long)
      case .bottom: CGRect(x: area.midX - long / 2, y: area.minY + gap, width: long, height: thin)
      }
    let origin =
      switch edge {
      case .left: CGPoint(x: bar.maxX + gap, y: bar.midY - size.height / 2)
      case .right: CGPoint(x: bar.minX - gap - size.width, y: bar.midY - size.height / 2)
      case .bottom: CGPoint(x: bar.midX - size.width / 2, y: bar.maxY + gap)
      }
    return (bar, CGRect(origin: origin, size: size))
  }

  private func show(_ item: DockState.Item, pin: Bool) {
    if state.shown, state.item == item {
      // A click on the open icon closes it, if the first click already kept it open.
      if pin, pinned { return close() }
      pinned = pinned || pin
    } else {
      state.item = item
      pinned = pin
      picker.open(item.side, keyboard: item == .search && pin)
    }
    arrange()
    state.shown = true
    if pin { list.makeKeyAndOrderFront(nil) } else { list.orderFrontRegardless() }
    leave()
  }

  /// Closes the list a moment after the pointer left both windows.
  private func leave() {
    watch?.cancel()
    watch = Task { [weak self] in
      var away = 0
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(70))
        guard let self, !Task.isCancelled else { return }
        let point = NSEvent.mouseLocation
        let near = [bar.frame, list.frame].contains { $0.insetBy(dx: -12, dy: -12).contains(point) }
        away = near || pinned || picker.filling != nil || picker.caster.dragging ? 0 : away + 1
        if away >= 4 { return close() }
      }
    }
  }

  func open(keyboard: Bool) {
    called = true
    arrange()
    bar.orderFrontRegardless()
    show(.search, pin: true)
  }

  func close() {
    watch?.cancel()
    (state.shown, pinned) = (false, false)
    Task {
      try? await Task.sleep(for: .milliseconds(110))
      // It can be open again by now.
      if !state.shown { list.orderOut(nil) }
    }
    if called {
      called = false
      follow()
    }
  }

  func remove() {
    watch?.cancel()
    observer.map(NSWorkspace.shared.notificationCenter.removeObserver)
    observer = nil
    bar.orderOut(nil)
    list.orderOut(nil)
  }
}
