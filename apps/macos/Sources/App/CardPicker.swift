import AppKit
import Observation
import SpellbookEngine
import SwiftUI

/// What a launcher shows: a search, one or two lists of cards, and a form for blanks.
@Observable
final class CardPicker {
  let book: Book
  @ObservationIgnored let caster: Caster
  /// The notch shows prompts and skills next to each other. Other launchers show one list.
  let split: Bool
  @ObservationIgnored var close: () -> Void = {}
  @ObservationIgnored var library: (_ card: String?) -> Void = { _ in }
  @ObservationIgnored var settings: () -> Void = {}

  var query = "" { didSet { if query != oldValue { update(top: true) } } }
  /// The open list. Nothing for the history.
  private(set) var side: Side?
  private(set) var columns: [[Card]] = [[]]
  private(set) var column = 0
  private(set) var index = 0
  /// The card that waits for its blanks.
  private(set) var filling: Card?
  private(set) var copied: String?
  /// Goes up when the search field must take the keyboard.
  private(set) var focus = 0
  /// The list follows the keys, not the pointer.
  private(set) var scroll: String?

  static let recent = 5
  private static let limit = 60

  init(_ book: Book, _ caster: Caster, split: Bool = false) {
    (self.book, self.caster, self.split) = (book, caster, split)
  }

  var selected: Card? {
    columns.indices.contains(column) && columns[column].indices.contains(index)
      ? columns[column][index] : nil
  }
  var heading: String {
    if !query.isEmpty { return "Results" }
    if let side { return side.name }
    return book.history(1).isEmpty ? "Try one of these" : "History"
  }

  // MARK: Changes

  func open(_ side: Side? = nil, keyboard: Bool) {
    (query, filling, copied, book.message) = ("", nil, nil, "")
    self.side = side
    update(top: true)
    if keyboard { focus += 1 }
    book.refresh()
  }

  func show(_ side: Side?) {
    guard side != self.side else { return }
    (self.side, filling) = (side, nil)
    update(top: true)
  }

  func update(top: Bool = false) {
    let before = selected?.id
    if split {
      columns = Side.both.map { found(.side(side: $0)) }
    } else if query.isEmpty, side == nil {
      let recent = book.history(Self.recent)
      columns = [recent.isEmpty ? Array(book.search("").prefix(Self.recent)) : recent]
    } else {
      columns = [found(side.map { .side(side: $0) } ?? .all)]
    }
    if top {
      (column, index) = (0, 0)
      if split, columns[0].isEmpty, !columns[1].isEmpty { column = 1 }
      scroll = selected?.id
    } else if let before {
      // The same card stays selected when the list changes below it.
      for (c, cards) in columns.enumerated() {
        if let i = cards.firstIndex(where: { $0.id == before }) { (column, index) = (c, i) }
      }
    }
    index = min(index, max(columns[min(column, columns.count - 1)].count - 1, 0))
  }
  private func found(_ filter: Filter) -> [Card] {
    Array(book.search(query, filter).prefix(Self.limit))
  }

  func select(_ card: Card) {
    for (c, cards) in columns.enumerated() {
      if let i = cards.firstIndex(of: card) { (column, index) = (c, i) }
    }
  }

  func choose(_ card: Card) {
    select(card)
    guard book.missing([card.id]).isEmpty else { return fill(card) }
    guard caster.copy([card.id]) else { return }
    copied = card.id
    // Long enough to read the tick.
    Task {
      try? await Task.sleep(for: .milliseconds(550))
      if copied == card.id { close() }
    }
  }

  func drag(_ card: Card, _ view: NSView, _ event: NSEvent) -> Bool {
    guard book.missing([card.id]).isEmpty else {
      fill(card)
      return false
    }
    return caster.drag([card.id], from: view, event)
  }

  private func fill(_ card: Card) { filling = card }
  func stopFilling() {
    filling = nil
    focus += 1
  }

  /// Returns true if the key did something here.
  func key(_ event: NSEvent) -> Bool {
    let command = event.modifierFlags.contains(.command)
    switch event.keyCode {
    case Key.comma where command: settings()
    case Key.escape:
      if filling != nil {
        stopFilling()
      } else if !query.isEmpty {
        query = ""
      } else if side != nil, !split {
        show(nil)
      } else {
        close()
      }
    case _ where filling != nil:
      guard Key.enter.contains(event.keyCode), let card = filling else { return false }
      if book.missing([card.id]).isEmpty { choose(card) } else { return false }
    case Key.up: move(-1)
    case Key.down: move(1)
    case Key.tab: next(back: event.modifierFlags.contains(.shift))
    case _ where Key.enter.contains(event.keyCode):
      guard let selected else { return true }
      if command { library(selected.id) } else { choose(selected) }
    default: return false
    }
    return true
  }

  private func move(_ by: Int) {
    let count = columns[column].count
    guard count > 0 else { return }
    index = min(max(index + by, 0), count - 1)
    scroll = selected?.id
  }

  /// Tab goes to the other half, or from history to prompts to skills.
  private func next(back: Bool) {
    if split {
      let other = 1 - column
      guard !columns[other].isEmpty else { return }
      (column, index) = (other, min(index, columns[other].count - 1))
      scroll = selected?.id
      return
    }
    let all: [Side?] = [nil, .prompts, .skills]
    let at = all.firstIndex(of: side) ?? 0
    show(all[(at + (back ? 2 : 1)) % 3])
  }
}

// MARK: Views that the launchers share

struct SearchField: View {
  @Bindable var picker: CardPicker
  var size: CGFloat = 20
  @FocusState private var focused: Bool

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "magnifyingglass").font(.system(size: size * 0.85, weight: .medium))
        .foregroundStyle(.secondary).accessibilityHidden(true)
      TextField("Search", text: $picker.query, prompt: Text("Search prompts and skills"))
        .textFieldStyle(.plain)
        .font(.system(size: size))
        .focused($focused)
        .autocorrectionDisabled()
        .accessibilityLabel("Search prompts and skills")
    }
    .onChange(of: picker.focus, initial: true) { if picker.focus > 0 { focused = true } }
  }
}

/// The ways out of a launcher.
struct LauncherTools: View {
  let picker: CardPicker
  var body: some View {
    HStack(spacing: 0) {
      ToolButton("Library", "rectangle.on.rectangle.angled") { picker.library(nil) }
      ToolButton("Settings", "gearshape") { picker.settings() }
    }
  }
}

/// One list of cards.
struct PickerList: View {
  let picker: CardPicker
  var column = 0
  var compact = false

  private var cards: [Card] {
    picker.columns.indices.contains(column) ? picker.columns[column] : []
  }

  var body: some View {
    if cards.isEmpty {
      VStack(spacing: 4) {
        Text(empty.title).font(.system(size: 14, weight: .medium))
        Text(empty.text).font(.system(size: 12)).foregroundStyle(.secondary)
      }
      .multilineTextAlignment(.center)
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .accessibilityElement(children: .combine)
    } else {
      ScrollViewReader { reader in
        ScrollView {
          LazyVStack(spacing: 2) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
              CardRow(
                card: card, selected: picker.column == column && picker.index == i,
                compact: compact, copied: picker.copied == card.id,
                hover: { picker.select(card) }, click: { picker.choose(card) },
                drag: { picker.drag(card, $0, $1) }
              )
              .id(card.id)
            }
          }
        }
        .scrollIndicators(.automatic)
        .scrollBounceBehavior(.basedOnSize)
        .onChange(of: picker.scroll) {
          if let id = picker.scroll, cards.contains(where: { $0.id == id }) { reader.scrollTo(id) }
        }
      }
      .accessibilityLabel(picker.split ? Side.both[column].name : picker.heading)
    }
  }

  private var empty: (title: String, text: String) {
    if !picker.query.isEmpty { return ("No card matches", "Try another word.") }
    return ("No cards here", "Open the library to write a prompt or get a skill.")
  }
}

/// The form for the blanks in a prompt. The card can be dragged when every blank has text.
struct FillForm: View {
  let picker: CardPicker
  let card: Card
  var compact = false
  @FocusState private var focused: String?

  var body: some View {
    let ready = picker.book.missing([card.id]).isEmpty
    VStack(alignment: .leading, spacing: 10) {
      CardRow(card: card, compact: true, click: {}, drag: { picker.drag(card, $0, $1) })
        .background(.primary.opacity(0.06), in: .rect(cornerRadius: 12))
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(picker.book.blanks([card.id]), id: \.name) { blank in
            VStack(alignment: .leading, spacing: 4) {
              Text(blank.name).font(.system(size: 12, weight: .medium))
              TextField(blank.name, text: value(blank), prompt: Text("Type here"))
                .textFieldStyle(.roundedBorder).controlSize(.large)
                .focused($focused, equals: blank.name)
                .labelsHidden()
                .accessibilityLabel(blank.name)
            }
          }
        }
        .padding(2)
      }
      .scrollBounceBehavior(.basedOnSize)
      HStack {
        Text(ready ? "Drag the card, or copy it." : "Fill in each blank.")
          .font(.system(size: 12)).foregroundStyle(.secondary)
        Spacer()
        Button("Back") { picker.stopFilling() }
        Button("Copy") { picker.choose(card) }.buttonStyle(.borderedProminent).disabled(!ready)
      }
      .controlSize(compact ? .regular : .large)
    }
    .onAppear { focused = picker.book.missing([card.id]).first?.name }
  }

  private func value(_ blank: Blank) -> Binding<String> {
    Binding(get: { blank.value }, set: { picker.book.values[blank.name] = $0 })
  }
}

/// Waits a moment before it acts, so that a pointer that only passes by changes nothing.
struct HoverIntent: ViewModifier {
  let wait: Duration
  let action: () -> Void
  let click: () -> Void
  @State private var task: Task<Void, Never>?

  func body(content: Content) -> some View {
    content.overlay {
      CardMouse(
        hover: { point in
          guard point != nil else {
            task?.cancel()
            task = nil
            return
          }
          guard task == nil else { return }
          task = Task {
            try? await Task.sleep(for: wait)
            if !Task.isCancelled { action() }
          }
        },
        click: {
          task?.cancel()
          click()
        })
    }
  }
}
extension View {
  func onIntent(
    _ wait: Duration = .milliseconds(90), _ action: @escaping () -> Void,
    click: (() -> Void)? = nil
  ) -> some View {
    modifier(HoverIntent(wait: wait, action: action, click: click ?? action))
  }
}
