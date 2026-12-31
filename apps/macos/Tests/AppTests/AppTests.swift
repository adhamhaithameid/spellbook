import AppKit
import SpellbookEngine
import Spells
import SwiftUI
import Testing

@testable import SpellbookApp

/// An app on its own home folder, with its own clipboard and no window.
struct Bench {
  let book: Book
  let caster: Caster
  let home: URL

  init(
    skills: [(String, String)] = [
      ("tdd", "Test first, then code."), ("frontend-design", "Build interfaces."),
    ]
  ) throws {
    home = .temporaryDirectory.appending(path: "spellbook-\(UUID().uuidString)")
    for (name, text) in skills {
      let folder = home.appending(path: ".agents/skills/\(name)")
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try "---\ndescription: \(text)\n---\n# \(name)\nRead **this**."
        .write(to: folder.appending(path: "SKILL.md"), atomically: true, encoding: .utf8)
    }
    book = try Book(home: home, data: home.appending(path: "data"))
    caster = Caster(book)
    Caster.board = NSPasteboard(name: .init("spellbook-test"))
    book.save { $0.sound = false }
  }

  func prompt(_ title: String, _ body: String, category: String = "") throws -> String {
    try #require(
      book.change {
        try $0.savePrompt(prompt: Prompt(id: "", title: title, body: body, category: category))
      })
  }
  func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
        context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
        keyCode: code))
  }
}

@Suite(.serialized)
struct GroupTests {
  @Test func `a suggested group becomes one card with many skills`() throws {
    let bench = try Bench(skills: [("write-docs", "a"), ("write-pr", "b"), ("write-adr", "c")])
    let group = try #require(bench.book.groups(.name).first)
    #expect(group.title == "write")
    let saved = try #require(
      bench.book.change { try $0.saveCombo(name: group.title, cards: group.cards) })
    #expect(bench.book.card(saved)?.contents == group.cards)
    #expect(bench.book.groups(.name).isEmpty)
    #expect(bench.book.hasCombo(group.cards.reversed()))
    #expect(!bench.book.hasCombo(Array(group.cards.dropLast())))
  }

  @Test func `the search finds a group by its title or a skill`() throws {
    let bench = try Bench(skills: [("write-docs", "a"), ("write-pr", "b"), ("write-adr", "c")])
    let group = try #require(bench.book.groups(.name).first)
    let state = LibraryState(bench.book, bench.caster)
    let view = GroupsView(state: state)
    for (query, found) in [("", true), ("WRI", true), ("write-adr", true), ("nothing", false)] {
      state.query = query
      #expect(view.matches(group) == found, "\(query)")
    }
  }
}

@Suite(.serialized)
struct PickerTests {
  @Test func `a new person sees cards to try, then the last five casts`() throws {
    let bench = try Bench()
    let picker = CardPicker(bench.book, bench.caster)
    picker.open(keyboard: true)
    #expect(picker.heading == "Try one of these")
    #expect(picker.columns[0].count == 5)
    for i in 0..<7 {
      let id = try bench.prompt("Prompt \(i)", "text \(i)")
      bench.book.record([id], app: "", method: "copy")
    }
    picker.open(keyboard: true)
    #expect(picker.heading == "History")
    #expect(picker.columns[0].map(\.title) == (2..<7).reversed().map { "Prompt \($0)" })
  }

  @Test func `the keys move, change the list, copy and close`() throws {
    let bench = try Bench()
    let picker = CardPicker(bench.book, bench.caster)
    var closed = 0
    picker.close = { closed += 1 }
    picker.open(keyboard: true)
    #expect(picker.key(try bench.key(Key.tab)))
    #expect(picker.side == .prompts)
    #expect(picker.key(try bench.key(Key.tab)))
    #expect(picker.side == .skills)
    #expect(picker.columns[0].map(\.title) == ["frontend-design", "tdd"])
    _ = picker.key(try bench.key(Key.down))
    _ = picker.key(try bench.key(Key.down))
    #expect(picker.selected?.title == "tdd")
    _ = picker.key(try bench.key(36))
    #expect(Caster.board.string(forType: .string) == "Use the tdd skill.")
    #expect(picker.copied == "skill:tdd")
    #expect(bench.book.history(1).first?.id == "skill:tdd")
    // Escape goes back one step at a time.
    picker.query = "x"
    _ = picker.key(try bench.key(Key.escape))
    #expect(picker.query.isEmpty && picker.side == .skills && closed == 0)
    _ = picker.key(try bench.key(Key.escape))
    #expect(picker.side == nil && closed == 0)
    _ = picker.key(try bench.key(Key.escape))
    #expect(closed == 1)
  }

  @Test func `blanks are filled before a copy and kept for the next time`() throws {
    let bench = try Bench()
    let id = try bench.prompt("Look", "Look at {{file}}.")
    let picker = CardPicker(bench.book, bench.caster)
    picker.open(keyboard: true)
    let card = try #require(bench.book.card(id))
    picker.choose(card)
    #expect(picker.filling?.id == id)
    #expect(picker.copied == nil)
    #expect(!bench.caster.copy([id]))
    bench.book.values["file"] = "main.rs"
    picker.choose(card)
    #expect(Caster.board.string(forType: .string) == "Look at main.rs.")
    bench.book.values = [:]
    #expect(bench.book.missing([id]).isEmpty)
  }

  @Test func `the notch searches both halves and Tab changes the half`() throws {
    let bench = try Bench()
    let picker = CardPicker(bench.book, bench.caster, split: true)
    picker.open(keyboard: true)
    #expect(picker.columns.count == 2)
    #expect(picker.columns[0].allSatisfy { $0.side == .prompts })
    #expect(picker.columns[1].allSatisfy { $0.side == .skills })
    _ = picker.key(try bench.key(Key.tab))
    #expect(picker.selected?.side == .skills)
    picker.query = "tdd"
    // The only match is on the right, so it is selected there.
    #expect(picker.selected?.title == "tdd")
    picker.query = "no such card"
    #expect(picker.selected == nil)
    _ = picker.key(try bench.key(Key.down))
    _ = picker.key(try bench.key(36))
  }

  @Test func `a missing combo card is an error in words`() throws {
    let bench = try Bench()
    #expect(!bench.caster.copy(["combo:gone"]))
    #expect(bench.book.message == "The cards in this combo no longer exist.")
  }
}

struct RuleTests {
  @Test(arguments: [("Alt+Space", "⌥ Space"), ("Control+Shift+KeyK", "⌃ ⇧ K"), ("Super+Digit1", "⌘ 1")])
  func `a hotkey reads as macOS writes it`(stored: String, shown: String) throws {
    let shortcut = try #require(Shortcut(stored))
    #expect(shortcut.symbols == shown)
    #expect(shortcut.stored == stored)
  }

  @Test func `a hotkey needs a modifier that typing does not use`() throws {
    let bench = try Bench()
    #expect(Shortcut(try bench.key(49)) == nil)
    #expect(Shortcut(try bench.key(49, .shift)) == nil)
    #expect(Shortcut(try bench.key(49, .option))?.stored == "Alt+Space")
    #expect(Shortcut("Alt+Nothing") == nil)
  }

  @Test func `the dock shows over the chosen apps or always`() throws {
    var settings = try Bench().book.settings
    #expect(Dock.belongs("com.apple.Terminal", to: settings))
    #expect(!Dock.belongs("com.apple.finder", to: settings))
    #expect(!Dock.belongs(nil, to: settings))
    settings.dockShows = .always
    #expect(Dock.belongs("com.apple.finder", to: settings))
  }

  @Test(arguments: [SpellbookEngine.Edge.left, .right, .bottom])
  func `the dock and its list stay on the screen`(edge: SpellbookEngine.Edge) {
    let area = CGRect(x: -1280, y: 60, width: 1280, height: 700)
    let (bar, list) = Dock.frames(edge, area)
    #expect(area.contains(bar) && area.contains(list))
    #expect(!bar.intersects(list))
  }

  @Test func `ages are short`() throws {
    let bench = try Bench()
    var card = try #require(bench.book.card("skill:tdd"))
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(card.age(now: now) == "")
    card.usedAt = 1_000_000 - 20
    #expect(card.age(now: now) == "Just now")
    card.usedAt = 1_000_000 - 7200
    #expect(card.age(now: now).contains("2"))
  }

  /// The space for the hands: the window without the sidebar, and without open details.
  @Test(arguments: [1024.0, 1120, 1440, 2560])
  func `both hands fit and show the start of each title`(window: Double) throws {
    let bench = try Bench()
    let cards = Array(bench.book.search("").prefix(5))
    let area = CGSize(width: window - 190, height: 600)
    let left = HandsView.layout(cards, .skills, area), right = HandsView.layout(cards, .prompts, area)
    // A tilted card is wider than its box.
    let tilt = left[0].box.height * 0.055
    #expect(left.allSatisfy { $0.box.minX >= tilt && $0.box.maxX + tilt <= area.width / 2 })
    #expect(right.allSatisfy { $0.box.minX - tilt >= area.width / 2 && $0.box.maxX + tilt <= area.width })
    // Eight letters of the title need 0.55 of the width of a ticket.
    for (a, b) in zip(left, left.dropFirst()) {
      #expect(b.box.minX - a.box.minX >= a.box.width * 0.55)
      #expect(a.box.width > 100)
    }
  }

  @Test func `Command and comma opens Settings, a comma alone does not`() throws {
    let bench = try Bench()
    let picker = CardPicker(bench.book, bench.caster)
    var opened = 0
    picker.settings = { opened += 1 }
    #expect(!picker.key(try bench.key(Key.comma)))
    #expect(picker.key(try bench.key(Key.comma, .command)))
    #expect(opened == 1)
  }

  @Test func `each Settings tab fits in its window`() throws {
    let window = SettingsWindow(try Bench().book).window
    let tabs = try #require(window.contentViewController as? NSTabViewController)
    for index in tabs.tabViewItems.indices {
      tabs.selectedTabViewItemIndex = index
      window.layoutIfNeeded()
      #expect(window.contentLayoutRect.width == 640, "\(tabs.tabViewItems[index].label)")
      #expect(tabs.tabView.frame.width == 640)
    }
  }
  @Test func `the login switch says what to do`() {
    #expect(LoginToggle.note(.enabled).isEmpty)
    #expect(LoginToggle.note(.notRegistered).isEmpty)
    #expect(LoginToggle.note(.requiresApproval).contains("System Settings"))
    #expect(LoginToggle.note(.notFound).contains("Applications"))
  }

  @Test func `a prompt file comes back once`() throws {
    let bench = try Bench()
    let file = bench.home.appending(path: "prompts.json")
    try bench.book.engine.exportPrompts().write(to: file, atomically: true, encoding: .utf8)
    TextSettings.load(file, bench.book)
    #expect(bench.book.message == "0 new prompts. 8 already here.")
    try "hello".write(to: file, atomically: true, encoding: .utf8)
    TextSettings.load(file, bench.book)
    #expect(bench.book.message.hasPrefix("This is not a Spellbook prompt file"))
  }

  @Test func `skill text keeps its lines and opens no links`() {
    let text = DetailsView.markdown("# A\n\n**b** [c](https://example.com)")
    #expect(String(text.characters) == "# A\n\nb c")
  }
}

@Suite
struct PasterTests {
  private func field(_ role: String, y: CGFloat, subrole: String = "", focused: Bool = false)
    -> Paster.Field
  {
    Paster.Field(
      role: role, subrole: subrole, focused: focused,
      frame: CGRect(x: 0, y: y, width: 300, height: 40))
  }

  @Test func `a dropped card goes to the field with the cursor, or to the lowest one`() {
    let title = field("AXTextField", y: 10)
    let chat = field("AXTextArea", y: 600)
    #expect(Paster.choose([title, chat]) == 1)
    #expect(Paster.choose([field("AXTextField", y: 10, focused: true), chat]) == 0)
  }

  @Test func `a password or search field never takes a card`() {
    let password = field("AXTextField", y: 600, subrole: "AXSecureTextField", focused: true)
    let search = field("AXTextField", y: 10, subrole: "AXSearchField")
    #expect(Paster.choose([password, search, field("AXButton", y: 700)]) == nil)
  }

  @Test func `Spellbook and the Finder take no paste`() {
    #expect(!Paster.takes(ProcessInfo.processInfo.processIdentifier, nil))
    #expect(!Paster.takes(1, "com.apple.finder"))
    #expect(Paster.takes(1, "com.apple.Terminal"))
  }
}
