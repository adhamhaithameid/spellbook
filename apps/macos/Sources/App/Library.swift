import AppKit
import Observation
import SpellbookEngine
import Spells
import SwiftUI

/// The big window: two hands of 3D cards, every card, the details and the skill directory.
@Observable
final class LibraryState {
  enum Section: Hashable {
    case hands, all, favourites, groups, kind(Kind), category(String), directory
  }

  let book: Book
  @ObservationIgnored let caster: Caster
  @ObservationIgnored let stage = Stage()
  var section: Section? = .hands { didSet { if section != oldValue { selected = nil } } }
  var query = ""
  var selected: String?
  /// The ids of the cards in the stack, top card first.
  var stack: [String] = []
  var editing: Prompt? { didSet { if editing != nil { inspecting = true } } }
  /// The details are open. They start closed, so that the hands have room for readable cards.
  var inspecting = false

  init(_ book: Book, _ caster: Caster) {
    (self.book, self.caster) = (book, caster)
    apply()
  }

  func apply() {
    stage.style = book.settings.cardStyle
    stage.reduced = book.reduced
    stage.sound.on = book.settings.sound
  }

  var inHand: Bool { (section ?? .hands) == .hands && query.isEmpty }
  var cards: [Card] {
    let filter: Filter =
      switch section ?? .hands {
      case .hands, .all, .groups, .directory: .all
      case .favourites: .favourites
      case .kind(let kind): .kind(kind: kind)
      case .category(let name): .category(name: name)
      }
    return book.search(query, filter)
  }
  /// Five cards for each hand: skills left, prompts right.
  func hand(_ side: Side) -> [Card] { Array(book.search("", .side(side: side)).prefix(5)) }

  /// Like Spotlight, the first card is selected until the person selects another one.
  var current: Card? {
    if let selected, let card = book.card(selected) { return card }
    return inHand ? hand(.skills).first ?? hand(.prompts).first : cards.first
  }

  func copy(_ ids: [String]) {
    guard caster.copy(ids) else { return showDetails(ids.first) }
    ids.forEach(stage.cast)
  }
  /// A card with an empty blank needs its form.
  private func showDetails(_ card: String?) { (selected, inspecting) = (card, true) }
  func drag(_ ids: [String], _ view: NSView, _ event: NSEvent) -> Bool {
    guard caster.drag(ids, from: view, event) else {
      showDetails(ids.first)
      return false
    }
    stage.lift(ids)
    return true
  }
  func add(_ card: Card) {
    guard !stack.contains(card.id) else { return }
    stack.append(card.id)
    stage.join(card.id)
  }
  func newPrompt() { editing = Prompt(id: "", title: "", body: "", category: "") }
}

struct LibraryView: View {
  static let size = CGSize(width: 1120, height: 700)
  @Bindable var state: LibraryState
  let settings: () -> Void

  var body: some View {
    NavigationSplitView {
      sidebar.navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
    } detail: {
      detail
        .navigationTitle(title)
        .toolbar {
          ToolbarItemGroup {
            Button("New Prompt", systemImage: "plus") { state.newPrompt() }
              .keyboardShortcut("n")
            Button("Settings", systemImage: "gearshape", action: settings)
            Button("Details", systemImage: "sidebar.trailing") { state.inspecting.toggle() }
          }
        }
        .inspector(isPresented: $state.inspecting) {
          inspector.inspectorColumnWidth(min: 260, ideal: 290, max: 360)
        }
    }
    .searchable(text: $state.query, placement: .toolbar, prompt: "Search cards")
    .onChange(of: state.query) { state.selected = nil }
    .onChange(of: state.book.message) {
      if !state.book.message.isEmpty {
        AccessibilityNotification.Announcement(state.book.message).post()
      }
    }
  }

  private var title: String {
    switch state.section ?? .hands {
    case .hands: "Your Hands"
    case .all: "All Cards"
    case .favourites: "Favourites"
    case .groups: "Groups"
    case .kind(let kind): kind == .skill ? "Skills" : kind == .prompt ? "Prompts" : "Combos"
    case .category(let name): name
    case .directory: "Get Skills"
    }
  }

  private var sidebar: some View {
    List(selection: $state.section) {
      Label("Your Hands", systemImage: "hand.raised").tag(LibraryState.Section.hands)
      Label("All Cards", systemImage: "square.grid.2x2").tag(LibraryState.Section.all)
      Label("Favourites", systemImage: "star").tag(LibraryState.Section.favourites)
      Label("Groups", systemImage: "rectangle.3.group").tag(LibraryState.Section.groups)
      Section("Types") {
        Label("Prompts", systemImage: Side.prompts.symbol).tag(LibraryState.Section.kind(.prompt))
        Label("Skills", systemImage: Side.skills.symbol).tag(LibraryState.Section.kind(.skill))
        Label("Combos", systemImage: "square.stack.3d.up").tag(LibraryState.Section.kind(.combo))
      }
      if !state.book.categories.isEmpty {
        Section("Categories") {
          ForEach(state.book.categories, id: \.self) {
            Label($0, systemImage: "tag").tag(LibraryState.Section.category($0))
          }
        }
      }
      Section("skills.sh") {
        Label("Get Skills", systemImage: "arrow.down.circle").tag(LibraryState.Section.directory)
      }
    }
  }

  @ViewBuilder private var detail: some View {
    if state.section == .directory {
      DirectoryView(state: state)
    } else {
      VStack(spacing: 0) {
        if state.section == .groups {
          GroupsView(state: state)
        } else if state.inHand {
          HandsView(state: state)
        } else {
          GridView(state: state)
        }
        if !state.stack.isEmpty { StackBar(state: state) }
        if !state.book.message.isEmpty {
          HStack {
            Text(state.book.message).font(.system(size: 12)).textSelection(.enabled)
            Spacer()
            ToolButton("Dismiss", "xmark") { state.book.message = "" }
          }
          .padding(.horizontal, 16).background(.bar)
        }
      }
    }
  }

  @ViewBuilder private var inspector: some View {
    if let editing = state.editing {
      PromptForm(state: state, prompt: editing).id(editing.id)
    } else if let card = state.current {
      DetailsView(state: state, card: card).id(card.id)
    } else {
      ContentUnavailableView("No card selected", systemImage: "rectangle.portrait")
    }
  }
}

// MARK: Cards

/// The control below a 3D card. It owns the focus, the keys and the name for VoiceOver.
struct CardControl: View {
  let state: LibraryState
  let card: Card
  let box: CGRect
  let focus: FocusState<String?>.Binding
  /// The card in a direction, for the arrow keys.
  let next: (KeyEquivalent) -> String?

  private var focused: Bool { focus.wrappedValue == card.id }

  var body: some View {
    Color.clear
      .contentShape(.rect)
      .focusable()
      .focused(focus, equals: card.id)
      .focusEffectDisabled()
      .onChange(of: focused) {
        if focused {
          state.selected = card.id
          state.stage.focus(card.id)
        } else {
          state.stage.unfocus(card.id)
        }
      }
      .onDisappear { state.stage.unfocus(card.id) }
      .onKeyPress(.return) {
        state.copy([card.id])
        return .handled
      }
      .onKeyPress(.space) {
        state.add(card)
        return .handled
      }
      .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
        if let id = next(press.key) { focus.wrappedValue = id }
        return .handled
      }
      .accessibilityElement()
      .accessibilityLabel(card.title)
      .accessibilityValue(
        [
          card.kind == .skill ? "Skill" : card.kind == .prompt ? "Prompt" : "Combo",
          card.favourite ? "Favourite" : "", card.line,
        ].filter { !$0.isEmpty }
          .joined(separator: ", ")
      )
      .accessibilityAddTraits(state.current?.id == card.id ? [.isButton, .isSelected] : .isButton)
      .accessibilityAction {
        state.selected = card.id
        state.inspecting = true
      }
      .accessibilityAction(named: "Copy") { state.copy([card.id]) }
      .accessibilityAction(named: "Add to stack") { state.add(card) }
      .overlay {
        CardMouse(
          hover: { point in
            state.stage.hover(
              point.map { _ in card.id },
              at: point.map { CGPoint(x: $0.x + box.minX, y: $0.y + box.minY) })
          },
          press: { state.stage.press($0 ? card.id : nil) },
          click: {
            state.selected = card.id
            state.editing = nil
            focus.wrappedValue = card.id
            state.inspecting = true
          },
          drag: { state.drag([card.id], $0, $1) })
      }
      .frame(width: box.width, height: box.height)
      .offset(x: box.minX, y: box.minY)
  }
}

/// The card that an arrow key reaches in rows of `columns`.
func neighbour(of i: Int, _ key: KeyEquivalent, count: Int, columns: Int) -> Int? {
  let to =
    switch key {
    case .leftArrow: i - 1
    case .rightArrow: i + 1
    case .upArrow: i - columns
    default: i + columns
    }
  return (0..<count).contains(to) ? to : nil
}

struct HandsView: View {
  let state: LibraryState
  @FocusState private var focus: String?

  var body: some View {
    let left = state.hand(.skills), right = state.hand(.prompts)
    GeometryReader { area in
      let on = Self.layout(left, .skills, area.size) + Self.layout(right, .prompts, area.size)
      ZStack(alignment: .topLeading) {
        if on.isEmpty { empty }
        ForEach(Array(on.enumerated()), id: \.element.card.id) { i, place in
          CardControl(state: state, card: place.card, box: place.box, focus: $focus) { key in
            neighbour(of: i, key, count: on.count, columns: on.count).map { on[$0].card.id }
          }
        }
        StageCanvas(state.stage).allowsHitTesting(false)
        HStack(spacing: 0) {
          label("Skills", "Skills, and combos with a skill", count: left.count)
          label("Prompts", "Prompts, and combos of prompts", count: right.count)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 20)
      }
      .onChange(of: on, initial: true) {
        state.stage.visible = .infinite
        state.stage.sync(on)
      }
    }
  }

  private func label(_ title: String, _ hint: String, count: Int) -> some View {
    VStack(spacing: 2) {
      Text(title).font(.system(size: 15, weight: .semibold))
      Text(count == 0 ? "No cards yet" : hint).font(.system(size: 12)).foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }

  private var empty: some View {
    ContentUnavailableView {
      Label("Your spellbook is empty", systemImage: "book.closed")
    } description: {
      Text("Write a prompt, or get a skill from skills.sh.")
    } actions: {
      Button("New Prompt") { state.newPrompt() }
      Button("Get Skills") { state.section = .directory }
    }
  }

  /// A fan of up to five cards in one half of the area.
  static func layout(_ cards: [Card], _ side: Side, _ area: CGSize) -> [StageCard] {
    let half = area.width / 2
    // Each card shows 0.6 of the card below it, which is the start of its title.
    // A tilted card needs a little more room at both ends.
    let gaps = CGFloat(max(cards.count - 1, 0))
    let width = min(170, (half - 16) / (1.3 + gaps * 0.6), max(area.height - 150, 60) / 1.5)
    let height = Stage.height(width: width)
    let step = width * 0.6
    let centre = CGPoint(
      x: side == .skills ? half / 2 + 6 : half * 1.5 - 6, y: (area.height - 60) / 2)
    return cards.enumerated().map { i, card in
      let fan = Double(i) - Double(cards.count - 1) / 2
      return StageCard(
        card,
        box: CGRect(
          x: centre.x + fan * step - width / 2, y: centre.y - height / 2, width: width,
          height: height), fan: fan, side: side)
    }
  }
}

struct GridView: View {
  static let limit = 60
  let state: LibraryState
  @FocusState private var focus: String?
  @State private var offset: CGFloat = 0

  var body: some View {
    let found = state.cards
    let cards = Array(found.prefix(Self.limit))
    if cards.isEmpty {
      ContentUnavailableView.search(text: state.query).frame(maxHeight: .infinity)
    } else {
      GeometryReader { area in
        let boxes = Self.layout(cards.count, area.size.width)
        let height = (boxes.last?.maxY ?? 0) + (found.count > cards.count ? 60 : 24)
        ScrollView {
          ZStack(alignment: .topLeading) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
              // The box on the stage moves with the scroll. The control scrolls by itself.
              CardControl(state: state, card: card, box: boxes[i], focus: $focus) { key in
                neighbour(
                  of: i, key, count: cards.count, columns: Self.columns(area.size.width)
                ).map { cards[$0].id }
              }
            }
            if found.count > cards.count {
              Text("\(found.count - cards.count) more. Type to narrow the list.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).offset(y: height - 40)
            }
          }
          .frame(width: area.size.width, height: height, alignment: .topLeading)
          .background {
            GeometryReader { inner in
              Color.clear.onChange(of: inner.frame(in: .named("grid")).minY, initial: true) {
                offset = $1
              }
            }
          }
        }
        .coordinateSpace(.named("grid"))
        .overlay { StageCanvas(state.stage).allowsHitTesting(false).clipped() }
        .onChange(of: Place(cards, boxes, offset, area.size), initial: true) { _, place in
          state.stage.visible = CGRect(origin: .zero, size: place.size)
          state.stage.sync(
            zip(place.cards, place.boxes).map {
              StageCard($0, box: $1.offsetBy(dx: 0, dy: place.offset))
            })
        }
      }
    }
  }

  private struct Place: Equatable {
    let cards: [Card], boxes: [CGRect], offset: CGFloat, size: CGSize
    init(_ cards: [Card], _ boxes: [CGRect], _ offset: CGFloat, _ size: CGSize) {
      (self.cards, self.boxes, self.offset, self.size) = (cards, boxes, offset, size)
    }
  }

  private static let card: CGFloat = 118, gap: CGFloat = 24
  static func columns(_ width: CGFloat) -> Int { max(Int((width - gap) / (card + gap)), 1) }
  static func layout(_ count: Int, _ width: CGFloat) -> [CGRect] {
    let height = Stage.height(width: card), columns = columns(width)
    let left = (width - CGFloat(columns) * (card + gap) + gap) / 2
    return (0..<count).map { i in
      CGRect(
        x: left + CGFloat(i % columns) * (card + gap), y: gap + CGFloat(i / columns) * (height + gap),
        width: card, height: height)
    }
  }
}

// MARK: The stack

/// Cards that are cast together, in this order.
struct StackBar: View {
  let state: LibraryState
  @State private var name = ""

  var body: some View {
    let cards = state.stack.compactMap(state.book.card)
    HStack(spacing: 10) {
      Image(systemName: "square.stack.3d.up.fill").foregroundStyle(.secondary)
        .frame(width: 32, height: 32)
        .overlay { CardMouse(click: {}, drag: { state.drag(state.stack, $0, $1) }) }
        .help("Drag the stack into an app").accessibilityHidden(true)
      ScrollView(.horizontal) {
        HStack(spacing: 6) {
          ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
            Menu {
              Button("Move Up", systemImage: "arrow.left") { move(i, -1) }.disabled(i == 0)
              Button("Move Down", systemImage: "arrow.right") { move(i, 1) }
                .disabled(i == cards.count - 1)
              Divider()
              Button("Remove", systemImage: "minus.circle") {
                state.stack.removeAll { $0 == card.id }
              }
            } label: {
              Text("\(i + 1). \(card.title)").lineLimit(1)
            }
            .fixedSize()
          }
        }
      }
      .scrollIndicators(.never)
      TextField("Combo name", text: $name).frame(width: 130).onSubmit(save)
        .accessibilityLabel("Combo name")
      Button("Save", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
      Button("Copy") { state.copy(state.stack) }.buttonStyle(.borderedProminent)
      ToolButton("Clear the stack", "xmark") { state.stack = [] }
    }
    .padding(.horizontal, 16).padding(.vertical, 10)
    .background(.bar)
    .accessibilityElement(children: .contain).accessibilityLabel("Stack")
  }

  private func move(_ i: Int, _ by: Int) { state.stack.swapAt(i, i + by) }
  private func save() {
    let saved = state.book.change("Saved.") {
      try $0.saveCombo(name: name, cards: state.stack)
    }
    guard let saved else { return }
    (state.stack, state.selected, name) = ([], saved, "")
  }
}

// MARK: The window

final class LibraryWindow {
  let state: LibraryState
  let panel: SpellPanel

  init(_ state: LibraryState, settings: @escaping () -> Void) {
    self.state = state
    let host = NSHostingController(rootView: LibraryView(state: state, settings: settings))
    host.sceneBridgingOptions = [.toolbars, .title]
    host.sizingOptions = []
    panel = SpellPanel(
      size: LibraryView.size, style: [.titled, .closable, .resizable, .fullSizeContentView])
    panel.title = "Spellbook library"
    panel.contentViewController = host
    panel.setContentSize(LibraryView.size)
    panel.contentMinSize = CGSize(width: 960, height: 560)
    panel.onKey = { [unowned self] event in
      guard event.keyCode == Key.escape else { return false }
      if state.editing != nil {
        state.editing = nil
      } else if !state.query.isEmpty {
        state.query = ""
      } else {
        close()
      }
      return true
    }
  }

  var isOpen: Bool { panel.isVisible }

  func open(_ card: String? = nil) {
    state.book.message = ""
    state.book.refresh()
    if let card {
      (state.section, state.query, state.selected, state.inspecting) = (.all, "", card, true)
    }
    let area = NSScreen.under(NSEvent.mouseLocation).visibleFrame
    if !panel.isVisible {
      let size = CGSize(
        width: min(panel.frame.width, area.width - 16), height: min(panel.frame.height, area.height - 16))
      panel.setFrame(
        CGRect(
          x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width,
          height: size.height
        ).inside(area), display: true)
      state.stage.deal()
    }
    panel.makeKeyAndOrderFront(nil)
  }
  func close() { panel.orderOut(nil) }
}

/// The library as the fourth choice for the hotkey.
final class LibraryLauncher: LauncherWindow {
  let picker: CardPicker
  private let window: LibraryWindow
  init(_ picker: CardPicker, _ window: LibraryWindow) { (self.picker, self.window) = (picker, window) }
  var isOpen: Bool { window.isOpen }
  func open(keyboard: Bool) { window.open() }
  func close() { window.close() }
  func remove() {}
}
