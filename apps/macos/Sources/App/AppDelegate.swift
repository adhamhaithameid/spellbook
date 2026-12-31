import AppKit
import SpellbookEngine
import os

private let log = Logger(subsystem: "dev.spellbook.desktop", category: "app")

public final class AppDelegate: NSObject, NSApplicationDelegate {
  static let id = "dev.spellbook.desktop"
  private static let opened = Notification.Name("dev.spellbook.desktop.open")
  private var book: Book!
  private var caster: Caster!
  private var library: LibraryWindow!
  private var settings: SettingsWindow?
  private var launcher: LauncherWindow!
  private var item: NSStatusItem?
  private var intro: IntroWindow?

  /// Runs the app until the person quits it.
  public static func run() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    // No Dock icon: Spellbook must not take the focus from the app that gets the card.
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }

  public func applicationDidFinishLaunching(_ note: Notification) {
    let environment = ProcessInfo.processInfo.environment
    // Tests set SPELLBOOK_HOME, so that they never touch real skills or data.
    let test = environment["SPELLBOOK_HOME"].map { URL(filePath: $0) }
    guard isFirst(test) else { return NSApp.terminate(nil) }
    let home = test ?? .homeDirectory
    let data =
      test?.appending(path: "spellbook") ?? .applicationSupportDirectory.appending(path: Self.id)
    do { book = try Book(home: home, data: data) } catch {
      let alert = NSAlert()
      alert.messageText = "Spellbook cannot open its library."
      alert.informativeText = Book.words(error)
      alert.runModal()
      return NSApp.terminate(nil)
    }
    caster = Caster(book)
    let state = LibraryState(book, caster)
    library = LibraryWindow(state) { [unowned self] in openSettings() }
    launcher = make(book.settings.launcher)
    caster.ended = { [unowned self] landed in
      state.stage.land()
      guard landed else { return }
      library.close()
      launcher.close()
    }
    book.onSettings = { [unowned self] old in
      state.apply()
      let new = book.settings
      let dock = (old.dockEdge, old.dockShows) != (new.dockEdge, new.dockShows)
      if old.launcher != new.launcher || dock || old.dockApps != new.dockApps {
        launcher.remove()
        launcher = make(new.launcher)
      }
    }
    makeMenus()
    Hotkey.shared.pressed = { [unowned self] in
      endIntro()
      launcher.toggle(keyboard: true)
    }
    if let shortcut = Shortcut(book.settings.hotkey), !Hotkey.shared.register(shortcut) {
      // Another app owns the hotkey. The menu bar icon still works.
      log.error("could not register the hotkey")
    }
    caster.warmUp()
    // The first start shows what the app is. Tests go to the launcher at once.
    if test == nil, !book.settings.introSeen {
      showIntro()
    } else {
      launcher.open(keyboard: true)
    }
  }

  @objc private func showIntro() {
    guard intro == nil else { return }
    // Nothing of Spellbook may work behind the dimmed screen. The dock and notch open on hover.
    launcher.remove()
    library.close()
    intro = IntroWindow(book) { [unowned self] in openLauncher() }
    intro?.open()
  }

  /// The introduction covers the screen, so any other way into the app ends it first.
  private func endIntro() {
    guard let shown = intro else { return }
    intro = nil
    shown.close()
    book.save { $0.introSeen = true }
    launcher = make(book.settings.launcher)
  }

  /// A second start opens the first one and ends.
  private func isFirst(_ test: URL?) -> Bool {
    let place = test?.path ?? ""
    let mine = ProcessInfo.processInfo.processIdentifier
    let center = DistributedNotificationCenter.default()
    let lock = (test ?? .applicationSupportDirectory).appending(path: ".spellbook.pid")
    if let text = try? String(contentsOf: lock, encoding: .utf8), let other = pid_t(text),
      other != mine, let app = NSRunningApplication(processIdentifier: other),
      app.executableURL?.lastPathComponent == Bundle.main.executableURL?.lastPathComponent
    {
      center.postNotificationName(Self.opened, object: place, deliverImmediately: true)
      return false
    }
    try? "\(mine)".write(to: lock, atomically: true, encoding: .utf8)
    center.addObserver(forName: Self.opened, object: place, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.openLauncher() }
    }
    return true
  }

  /// Opening the app in Finder again shows it.
  public func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
    if launcher != nil { openLauncher() }
    return false
  }

  private func make(_ kind: Launcher) -> LauncherWindow {
    let picker = CardPicker(book, caster, split: kind == .notch)
    let window: LauncherWindow =
      switch kind {
      case .window: FloatingWindow(picker)
      case .dock: Dock(picker)
      case .notch: Notch(picker)
      case .cards: LibraryLauncher(picker, library)
      }
    picker.close = { [weak window] in window?.close() }
    picker.library = { [weak self, weak window] card in
      window?.close()
      self?.library.open(card)
    }
    picker.settings = { [weak self, weak window] in
      window?.close()
      self?.openSettings()
    }
    return window
  }

  // MARK: Menus

  private func makeMenus() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(
      systemSymbolName: "wand.and.stars", accessibilityDescription: "Spellbook")
    item.button?.target = self
    item.button?.action = #selector(clicked)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    self.item = item

    // A menu bar app shows no main menu, but copy, paste and undo need one.
    let main = NSMenu()
    let app = NSMenu(), edit = NSMenu(title: "Edit"), window = NSMenu(title: "Window")
    app.addItem(entry("Settings…", #selector(openSettings), ","))
    app.addItem(entry("Quit Spellbook", #selector(NSApplication.terminate), "q", target: NSApp))
    for (title, action, key) in [
      ("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"),
      ("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
      ("Paste", #selector(NSText.paste), "v"), ("Select All", #selector(NSText.selectAll), "a"),
    ] { edit.addItem(withTitle: title, action: action, keyEquivalent: key) }
    window.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
    for menu in [app, edit, window] {
      let top = NSMenuItem()
      top.submenu = menu
      main.addItem(top)
    }
    NSApp.mainMenu = main
  }

  private func entry(
    _ title: String, _ action: Selector, _ key: String = "", target: AnyObject? = nil
  ) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    item.target = target ?? self
    return item
  }

  @objc private func clicked() {
    let event = NSApp.currentEvent
    guard event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true else {
      endIntro()
      return launcher.toggle(keyboard: false)
    }
    let menu = NSMenu()
    menu.addItem(entry("Open Spellbook", #selector(openLauncher)))
    menu.addItem(entry("Library", #selector(openLibrary)))
    menu.addItem(entry("Settings…", #selector(openSettings), ","))
    menu.addItem(entry("Introduction", #selector(showIntro)))
    menu.addItem(.separator())
    menu.addItem(entry("Quit Spellbook", #selector(NSApplication.terminate), "q", target: NSApp))
    item?.menu = menu
    item?.button?.performClick(nil)
    // Without this, the next left click would open the menu too.
    item?.menu = nil
  }

  @objc private func openLauncher() {
    endIntro()
    launcher.open(keyboard: true)
  }
  @objc private func openLibrary() {
    endIntro()
    library.open()
  }
  @objc private func openSettings() {
    endIntro()
    book.message = ""
    let window = settings ?? SettingsWindow(book)
    settings = window
    window.open()
  }
}
