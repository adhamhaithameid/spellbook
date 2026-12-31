import AppKit
import SpellbookEngine
import Spells
import SwiftUI
import Testing

@testable import SpellbookApp

/// Draws each surface without a window on the screen. Set PICTURES to a folder to look at them.
@Suite(.serialized)
struct LookTests {
  /// Names that real people and real skills have.
  private func worst() throws -> Bench {
    let bench = try Bench(skills: [
      (
        "agentic-ux-design-relationship-centric-interfaces",
        "Shift from user interfaces to relationship-centric experiences that evolve across months of use."
      ),
      ("k2", ""), ("日本語のスキル", "とても長い説明文がここに入りますので折り返しを確認してください。"),
      ("tdd", "Test first"),
    ])
    for (title, body) in [
      ("Q", "ok"),
      (
        "Überprüfung der Zahlungsdienstleistungsvertragsbedingungen für bartholomew.fitzgerald@northwind-industries-holdings.example.com",
        "Line one\nLine two\n\nLine four with {{a very long blank name for the customer reference}}"
      ),
      ("مراجعة التغييرات قبل النشر", "راجع كل ملف ثم اكتب ملخصا قصيرا."),
    ] {
      bench.book.record([try bench.prompt(title, body)], app: "", method: "copy")
    }
    bench.book.record(["skill:agentic-ux-design-relationship-centric-interfaces"], app: "", method: "drag")
    bench.book.record(["skill:k2"], app: "", method: "drag")
    return bench
  }
  private func usual() throws -> Bench {
    let bench = try Bench(skills: [
      ("tdd", "Test-driven development with a red, green, refactor loop."),
      ("frontend-design", "Create distinctive, production-grade interfaces."),
      ("code-review", "Review the changes since a fixed point."),
      ("grilling", "Stress-test a plan with hard questions."),
      ("apple-design", "Fluid, Apple-style interfaces."),
      ("diagnosing-bugs", "A loop for hard bugs and slow code."),
    ])
    let prompts = bench.book.search("", .side(side: .prompts))
    for id in ["skill:tdd", prompts[2].id, "skill:code-review", prompts[4].id, "skill:frontend-design"] {
      bench.book.record([id], app: "", method: "copy")
    }
    return bench
  }

  private func shoot(
    _ name: String, _ size: CGSize, dark: Bool = false, colours: Int = 5, _ view: some View
  ) throws {
    let host = NSHostingView(
      rootView: view.background(dark ? Color(white: 0.16) : Color(white: 0.96)).environment(\.flatGlass, true)
    )
    host.sizingOptions = []
    let window = NSWindow(
      contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: .now + 0.25)
    let map = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: map)
    let image = try #require(map.cgImage)
    // A blank picture has one colour only.
    var colors: Set<NSColor> = []
    for x in stride(from: 4, to: map.pixelsWide, by: 9) {
      for y in stride(from: 4, to: map.pixelsHigh, by: 9) {
        map.colorAt(x: x, y: y).map { _ = colors.insert($0) }
      }
    }
    #expect(colors.count >= colours, "\(name) is blank")
    guard let folder = ProcessInfo.processInfo.environment["PICTURES"] else { return }
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
      .write(to: URL(filePath: folder).appending(path: "\(name).png"))
  }

  @Test(arguments: [false, true]) func window(dark: Bool) throws {
    let bench = try usual()
    let picker = CardPicker(bench.book, bench.caster)
    picker.open(keyboard: false)
    let mode = dark ? "dark" : "light"
    try shoot("window-\(mode)", FloatingView.size, dark: dark, FloatingView(picker: picker))
    picker.show(.skills)
    try shoot("window-skills-\(mode)", FloatingView.size, dark: dark, FloatingView(picker: picker))
  }

  @Test func `window with worst case data`() throws {
    let bench = try worst()
    let picker = CardPicker(bench.book, bench.caster)
    picker.open(keyboard: false)
    try shoot("window-worst", FloatingView.size, FloatingView(picker: picker))
    let card = try #require(picker.columns[0].first { $0.text.contains("{{") })
    picker.choose(card)
    try shoot("window-fill", FloatingView.size, FloatingView(picker: picker))
    picker.stopFilling()
    picker.query = "nothing has this name"
    try shoot("window-none", FloatingView.size, FloatingView(picker: picker))
  }

  @Test(arguments: [false, true]) func dock(dark: Bool) throws {
    let bench = try usual()
    let picker = CardPicker(bench.book, bench.caster)
    picker.open(.prompts, keyboard: false)
    let state = DockState()
    (state.item, state.shown) = (.prompts, true)
    let view = HStack(spacing: 8) {
      DockList(picker: picker, state: state, reduced: { true })
      DockBar(state: state) { _, _ in }
    }
    let size = CGSize(width: 440, height: 400)
    let mode = dark ? "dark" : "light"
    try shoot("dock-\(mode)", size, dark: dark, view)
    state.item = .search
    picker.open(keyboard: false)
    try shoot("dock-search-\(mode)", size, dark: dark, view)
  }

  @Test func notch() throws {
    for (name, bench) in [("notch", try usual()), ("notch-worst", try worst())] {
      let picker = CardPicker(bench.book, bench.caster, split: true)
      picker.open(keyboard: false)
      let state = NotchState()
      (state.open, state.instant) = (true, true)
      let size = CGSize(width: 720, height: 412)
      try shoot(name, size, NotchView(picker: picker, state: state) {})
      state.open = false
      state.real = false
      if name == "notch" {
        try shoot(
          "notch-closed", CGSize(width: 180, height: 32), colours: 2,
          NotchView(picker: picker, state: state) {})
      }
    }
  }

  @Test(arguments: [false, true]) func library(dark: Bool) throws {
    let bench = try usual()
    let state = LibraryState(bench.book, bench.caster)
    let mode = dark ? "dark" : "light"
    let card = try #require(bench.book.card("skill:tdd"))
    try shoot(
      "details-\(mode)", CGSize(width: 300, height: 640), dark: dark, DetailsView(state: state, card: card))
    let prompt = try #require(bench.book.search("root cause").first)
    try shoot(
      "details-prompt-\(mode)", CGSize(width: 300, height: 640), dark: dark,
      DetailsView(state: state, card: prompt))
    state.stack = ["skill:tdd", prompt.id]
    try shoot("stack-\(mode)", CGSize(width: 640, height: 60), dark: dark, StackBar(state: state))
  }

  @Test(arguments: [false, true]) func groups(dark: Bool) throws {
    let bench = try Bench(skills: [
      ("write-docs", "Make a documentation page."), ("write-pr", "Write a pull request body."),
      ("write-adr", "Record a decision."), ("tdd", "Test first"),
    ])
    let state = LibraryState(bench.book, bench.caster)
    state.section = .groups
    let mode = dark ? "dark" : "light"
    let group = try #require(bench.book.groups(.name).first)
    try shoot(
      "groups-row-\(mode)", CGSize(width: 640, height: 80), dark: dark, colours: 3,
      List { GroupRow(state: state, group: group) })
    try shoot(
      "groups-\(mode)", CGSize(width: 640, height: 320), dark: dark, colours: 3, GroupsView(state: state))
  }

  @Test func intro() throws {
    let state = IntroState()
    state.dimmed = true
    let stage = Stage()
    stage.sync(IntroView.cards())
    let size = CGSize(width: 900, height: 700)
    try shoot(
      "intro-first", size, colours: 3, IntroView(state: state, reduced: true, stage: stage) {})
    // The canvas is Metal, so the stage draws its own picture.
    let cards = try #require(stage.picture(size: CGSize(width: 520, height: 260), after: 2))
    if let folder = ProcessInfo.processInfo.environment["PICTURES"] {
      try NSBitmapImageRep(cgImage: cards).representation(using: .png, properties: [:])?
        .write(to: URL(filePath: folder).appending(path: "intro-cards.png"))
    }
    (0..<9).forEach { _ in state.next() }
    #expect(state.last)
    try shoot(
      "intro-last", size, colours: 3, IntroView(state: state, reduced: true, stage: stage) {})
  }

  @Test(arguments: [false, true]) func settings(dark: Bool) throws {
    let bench = try usual()
    let mode = dark ? "dark" : "light"
    bench.book.save { $0.launcher = .dock }
    try shoot(
      "settings-open-\(mode)", CGSize(width: 640, height: 620), dark: dark, OpenSettings(book: bench.book))
    try shoot(
      "settings-cards-\(mode)", CGSize(width: 640, height: 440), dark: dark, CardSettings(book: bench.book))
    try shoot(
      "settings-text-\(mode)", CGSize(width: 640, height: 340), dark: dark, TextSettings(book: bench.book))
  }

  @Test(arguments: [
    CGSize(width: 1120, height: 700), CGSize(width: 1024, height: 677), CGSize(width: 820, height: 520),
  ])
  func `the library window has its three parts`(size: CGSize) throws {
    let bench = try usual()
    let state = LibraryState(bench.book, bench.caster)
    let panel = LibraryWindow(state) {}.panel
    panel.setFrame(CGRect(origin: .zero, size: size), display: false)
    panel.layoutIfNeeded()
    RunLoop.main.run(until: .now + 0.6)
    let view = try #require(panel.contentView)
    let map = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: map)
    if let folder = ProcessInfo.processInfo.environment["PICTURES"] {
      try map.representation(using: .png, properties: [:])?
        .write(to: URL(filePath: folder).appending(path: "library.png"))
    }
    func names(_ view: NSView, _ depth: Int = 0) -> [String] {
      ["\(String(repeating: " ", count: depth))\(type(of: view)) \(view.frame)"]
        + view.subviews.flatMap { names($0, depth + 1) }
    }
    if ProcessInfo.processInfo.environment["TREE"] != nil { print(names(view).joined(separator: "\n")) }
  }

  @Test func `hands on the stage`() throws {
    let bench = try usual()
    let state = LibraryState(bench.book, bench.caster)
    let size = CGSize(width: 834, height: 560)
    let on =
      HandsView.layout(state.hand(.skills), .skills, size)
      + HandsView.layout(state.hand(.prompts), .prompts, size)
    state.stage.reduced = false
    state.stage.sync(on)
    state.stage.focus(on[0].card.id)
    let image = try #require(state.stage.picture(size: size, after: 2))
    guard let folder = ProcessInfo.processInfo.environment["PICTURES"] else { return }
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
      .write(to: URL(filePath: folder).appending(path: "hands.png"))
  }
}
