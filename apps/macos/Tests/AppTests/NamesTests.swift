import AppKit
import SpellbookEngine
import Spells
import SwiftUI
import Testing

@testable import SpellbookApp

/// Reads the same tree that VoiceOver reads.
@Suite(.serialized)
struct NamesTests {
  struct Item: CustomStringConvertible {
    let role: String
    let name: String
    var description: String { "\(role): \(name)" }
  }
  private static let controls: Set<NSAccessibility.Role> = [
    .button, .checkBox, .radioButton, .popUpButton, .menuButton, .textField, .textArea, .disclosureTriangle,
  ]

  private func items(_ size: CGSize, _ view: some View) -> [Item] {
    // VoiceOver sets this. Without it, SwiftUI makes no tree.
    NSApplication.shared.perform(
      NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true, with: "AXEnhancedUserInterface"
    )
    let host = NSHostingView(rootView: view)
    host.sizingOptions = []
    let window = NSWindow(
      contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: .now + 0.3)
    var found: [Item] = []
    var seen: Set<ObjectIdentifier> = []
    // SwiftUI's nodes answer the accessibility messages without the Swift protocol.
    func ask(_ node: NSObject, _ question: String) -> Any? {
      let selector = NSSelectorFromString(question)
      return node.responds(to: selector) ? node.perform(selector)?.takeUnretainedValue() : nil
    }
    func walk(_ element: Any, _ depth: Int) {
      guard depth < 40, let node = element as? NSObject, seen.insert(ObjectIdentifier(node)).inserted
      else { return }
      if let role = ask(node, "accessibilityRole") as? String,
        Self.controls.contains(NSAccessibility.Role(rawValue: role))
      {
        let label = ask(node, "accessibilityTitleUIElement") as? NSObject
        let names = [
          ask(node, "accessibilityLabel"), ask(node, "accessibilityTitle"),
          label.flatMap { ask($0, "accessibilityValue") },
        ]
        found.append(
          Item(
            role: role,
            name: names.compactMap { $0 as? String ?? ($0 as? NSAttributedString)?.string }.first {
              !$0.isEmpty
            } ?? ""))
      }
      // The arrows of a scroll bar belong to the system.
      if ask(node, "accessibilityRole") as? String == NSAccessibility.Role.scrollBar.rawValue { return }
      for child in ask(node, "accessibilityChildren") as? [Any] ?? [] { walk(child, depth + 1) }
    }
    walk(host, 0)
    if ProcessInfo.processInfo.environment["TREE"] != nil { print(found) }
    return found
  }

  private func check(_ found: [Item], _ expected: [String]) {
    #expect(found.allSatisfy { !$0.name.isEmpty }, "a control has no name: \(found)")
    for name in expected {
      let count = found.count { $0.name == name }
      #expect(count == 1, "\(name) is not there once: \(found)")
    }
  }

  @Test func `the window`() throws {
    let bench = try Bench()
    let picker = CardPicker(bench.book, bench.caster)
    picker.open(.skills, keyboard: false)
    check(
      items(FloatingView.size, FloatingView(picker: picker)),
      ["Search prompts and skills", "Prompts", "Skills", "Library", "Settings", "tdd", "frontend-design"])
    let id = try bench.prompt("Look", "Look at {{file}}.")
    picker.choose(try #require(bench.book.card(id)))
    check(items(FloatingView.size, FloatingView(picker: picker)), ["file", "Back", "Copy"])
  }

  @Test func `the dock`() throws {
    let bench = try Bench()
    let picker = CardPicker(bench.book, bench.caster)
    picker.open(.skills, keyboard: false)
    let state = DockState()
    check(
      items(CGSize(width: 60, height: 170), DockBar(state: state) { _, _ in }),
      ["Prompts", "Search", "Skills"])
    (state.item, state.shown) = (.search, true)
    check(
      items(DockList.size, DockList(picker: picker, state: state, reduced: { true })),
      ["Search prompts and skills", "Library", "Settings", "tdd"])
  }

  @Test func `the notch hides its content while it is closed`() throws {
    let bench = try Bench()
    let picker = CardPicker(bench.book, bench.caster, split: true)
    picker.open(keyboard: false)
    let state = NotchState()
    let size = CGSize(width: 720, height: 412)
    let closed = items(size, NotchView(picker: picker, state: state) {})
    check(closed, ["Spellbook"])
    #expect(closed.count == 1)
    (state.open, state.instant) = (true, true)
    check(
      items(size, NotchView(picker: picker, state: state) {}),
      ["Search prompts and skills", "Library", "Settings", "tdd", "Find the root cause"])
  }

  @Test func `the library`() throws {
    let bench = try Bench()
    let state = LibraryState(bench.book, bench.caster)
    check(items(CGSize(width: 834, height: 600), HandsView(state: state)), ["tdd", "frontend-design"])
    let card = try #require(bench.book.card("skill:tdd"))
    check(
      items(CGSize(width: 300, height: 700), DetailsView(state: state, card: card)),
      ["Add to favourites", "Copy", "Add to Stack", "Move to Trash…"])
    state.stack = ["skill:tdd"]
    check(
      items(CGSize(width: 700, height: 60), StackBar(state: state)),
      ["1. tdd", "Combo name", "Save", "Copy", "Clear the stack"])
  }

  @Test func `Settings`() throws {
    let bench = try Bench()
    check(
      items(CGSize(width: 640, height: 900), OpenSettings(book: bench.book)),
      ["Window", "Dock", "Notch", "Cards", "Hotkey", "Open at login"])
    check(
      items(CGSize(width: 640, height: 440), CardSettings(book: bench.book)),
      ["Spell ticket", "Trading card", "Arcane", "Tarot", "Paper desk", "Motion", "Spell sounds"])
    check(items(CGSize(width: 640, height: 340), TextSettings(book: bench.book)), ["Import…", "Export…"])
  }
}
