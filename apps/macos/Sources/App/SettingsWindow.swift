import AppKit
import ServiceManagement
import SpellbookEngine
import Spells
import SwiftUI
import UniformTypeIdentifiers

extension Launcher {
  static let all: [Launcher] = [.window, .dock, .notch, .cards]
  var name: String {
    switch self {
    case .window: "Window"
    case .dock: "Dock"
    case .notch: "Notch"
    case .cards: "Cards"
    }
  }
  var idea: String {
    switch self {
    case .window: "A search window with your last five cards."
    case .dock: "Three icons at the edge of the screen. Point at one to open its list."
    case .notch: "Point at the notch. It opens into prompts and skills."
    case .cards: "The library, with two hands of 3D cards."
    }
  }
}

/// How Spellbook opens.
struct OpenSettings: View {
  let book: Book
  @State private var choosing = false

  var body: some View {
    let settings = book.settings
    Form {
      Section {
        HStack(spacing: 10) {
          ForEach(Launcher.all, id: \.self) { launcher in
            LauncherChoice(launcher: launcher, on: settings.launcher == launcher) {
              book.save { $0.launcher = launcher }
            }
          }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Open Spellbook as")
        Text(settings.launcher.idea).font(.system(size: 12)).foregroundStyle(.secondary)
      } header: {
        Text("Open Spellbook as")
      }
      Section {
        LabeledContent("Hotkey") { HotkeyField(book: book) }
        LoginToggle()
        DropPermission()
      } footer: {
        if !book.message.isEmpty {
          Text(book.message).font(.system(size: 12)).foregroundStyle(.secondary)
        }
      }
      if settings.launcher == .dock {
        Section("Dock") {
          Picker("Place", selection: bind(\.dockEdge)) {
            Text("Left").tag(Edge.left)
            Text("Right").tag(Edge.right)
            Text("Bottom").tag(Edge.bottom)
          }
          Picker("Show it", selection: bind(\.dockShows)) {
            Text("Only over some apps").tag(DockShows.apps)
            Text("Always").tag(DockShows.always)
          }
          if settings.dockShows == .apps { apps }
        }
      }
    }
    .formStyle(.grouped)
  }

  private func bind<T>(_ path: WritableKeyPath<Settings, T>) -> Binding<T> {
    Binding(get: { book.settings[keyPath: path] }, set: { new in book.save { $0[keyPath: path] = new } })
  }

  /// Only apps on this Mac. The other ones stay in the list, for when they are installed.
  @ViewBuilder private var apps: some View {
    ForEach(book.settings.dockApps.compactMap(InstalledApp.init), id: \.id) { app in
      HStack {
        Image(nsImage: app.icon).resizable().frame(width: 20, height: 20).accessibilityHidden(true)
        Text(app.name)
        Spacer()
        Button("Remove", systemImage: "minus.circle") {
          book.save { $0.dockApps.removeAll { $0 == app.id } }
        }
        .labelStyle(.iconOnly).buttonStyle(.borderless)
        .accessibilityLabel("Remove \(app.name)")
      }
    }
    Button("Add an App…") { choosing = true }
      .fileImporter(isPresented: $choosing, allowedContentTypes: [.application]) { result in
        guard let url = try? result.get(), let id = Bundle(url: url)?.bundleIdentifier else { return }
        book.save { if !$0.dockApps.contains(id) { $0.dockApps.append(id) } }
      }
      .fileDialogDefaultDirectory(URL(filePath: "/Applications"))
  }
}

struct InstalledApp {
  let id: String
  let name: String
  let icon: NSImage
  init?(_ id: String) {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
    self.id = id
    name = FileManager.default.displayName(atPath: url.path).replacing(/\.app$/, with: "")
    icon = NSWorkspace.shared.icon(forFile: url.path)
  }
}

/// A small drawing of the screen with the launcher in its place.
struct LauncherChoice: View {
  let launcher: Launcher
  let on: Bool
  let choose: () -> Void

  var body: some View {
    Button(action: choose) {
      VStack(spacing: 6) {
        ZStack(alignment: alignment) {
          RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(0.08))
          drawing.foregroundStyle(.primary.opacity(0.75))
        }
        .frame(height: 72)
        .overlay {
          RoundedRectangle(cornerRadius: 8)
            .strokeBorder(on ? Color.accentColor : .primary.opacity(0.12), lineWidth: on ? 3 : 1)
        }
        Text(launcher.name).font(.system(size: 13, weight: on ? .semibold : .regular))
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(launcher.name).accessibilityHint(launcher.idea)
    .accessibilityAddTraits(on ? .isSelected : [])
  }

  private var alignment: Alignment {
    switch launcher {
    case .window, .cards: .center
    case .dock: .trailing
    case .notch: .top
    }
  }
  @ViewBuilder private var drawing: some View {
    switch launcher {
    case .window: RoundedRectangle(cornerRadius: 4).frame(width: 56, height: 34)
    case .dock:
      HStack(spacing: 3) {
        RoundedRectangle(cornerRadius: 3).frame(width: 30, height: 34).opacity(0.45)
        RoundedRectangle(cornerRadius: 3).frame(width: 9, height: 28)
      }
      .padding(.trailing, 5)
    case .notch:
      UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6)
        .frame(width: 62, height: 34)
    case .cards:
      HStack(spacing: 28) {
        ForEach(0..<2, id: \.self) { _ in
          ZStack {
            ForEach(-1..<2, id: \.self) { i in
              RoundedRectangle(cornerRadius: 2).frame(width: 15, height: 21)
                .opacity(i == 0 ? 1 : 0.5)
                .rotationEffect(.degrees(Double(i) * 14), anchor: .bottom)
                .offset(x: CGFloat(i) * 7)
            }
          }
        }
      }
    }
  }
}

/// The system keeps this setting, because a person can also change it in System Settings.
struct LoginToggle: View {
  @State private var status = SMAppService.mainApp.status
  @State private var problem = ""

  var body: some View {
    // Swift 6.3 crashes when `set` gets the method itself, so it gets a closure.
    Toggle(
      isOn: Binding(
        get: { status == .enabled || status == .requiresApproval }, set: { on in change(on) })
    ) {
      Text("Open at login")
      let note = problem.isEmpty ? Self.note(status) : problem
      if !note.isEmpty { Text(note) }
    }
    if status == .requiresApproval {
      Button("Open Login Items Settings…") { SMAppService.openSystemSettingsLoginItems() }
    }
  }

  static func note(_ status: SMAppService.Status) -> String {
    switch status {
    case .requiresApproval: "Allow Spellbook in System Settings, General, Login Items."
    case .notFound: "Move Spellbook to the Applications folder first."
    default: ""
    }
  }

  private func change(_ on: Bool) {
    problem = ""
    do {
      if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    } catch { problem = error.localizedDescription }
    status = SMAppService.mainApp.status
  }
}

/// macOS keeps this permission, so this only shows it and opens System Settings.
struct DropPermission: View {
  @State private var allowed = Paster.allowed
  private static let pane =
    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

  var body: some View {
    LabeledContent {
      if allowed {
        Text("Allowed")
      } else {
        Button("Allow…") {
          Paster.ask()
          if let url = URL(string: Self.pane) { NSWorkspace.shared.open(url) }
        }
      }
    } label: {
      Text("Add a card that you drop on a window")
      Text("Needs Accessibility. Spellbook pastes the text and never presses Enter.")
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
      allowed = Paster.allowed
    }
  }
}

struct HotkeyField: View {
  let book: Book
  @State private var monitor: Any?

  var body: some View {
    Button(
      monitor == nil ? Shortcut(book.settings.hotkey)?.symbols ?? "None" : "Press the new keys…"
    ) { monitor == nil ? listen() : stop() }
    .accessibilityLabel("Hotkey")
    .accessibilityValue(Shortcut(book.settings.hotkey)?.symbols ?? "None")
    .onDisappear(perform: stop)
  }

  private func listen() {
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      if event.keyCode == Key.escape {
        stop()
      } else if let shortcut = Shortcut(event) {
        stop()
        if Hotkey.shared.register(shortcut) {
          book.save { $0.hotkey = shortcut.stored }
        } else {
          book.message = "Another app uses \(shortcut.symbols). Try other keys."
        }
      }
      return nil
    }
  }
  private func stop() {
    monitor.map(NSEvent.removeMonitor)
    monitor = nil
  }
}

/// How the cards look, move and sound.
struct CardSettings: View {
  let book: Book
  @State private var stage = Stage()

  var body: some View {
    Form {
      Section("Style") {
        VStack(spacing: 10) {
          GeometryReader { area in
            let boxes = Self.boxes(area.size)
            ZStack(alignment: .topLeading) {
              ForEach(Array(CardStyle.allCases.enumerated()), id: \.element) { i, style in
                choice(style, boxes[i])
              }
              StageCanvas(stage).allowsHitTesting(false)
            }
            .onChange(of: boxes, initial: true) {
              stage.reduced = book.reduced
              stage.sound.on = book.settings.sound
              stage.sync(
                zip(CardStyle.allCases, boxes).map {
                  StageCard(Self.example($0), box: $1, style: $0)
                })
            }
          }
          .frame(height: 176)
          Text(book.settings.cardStyle.look.idea).font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Card style")
      }
      Section("Magic") {
        Picker(
          "Motion",
          selection: Binding(get: { book.settings.motion }, set: { new in save { $0.motion = new } })
        ) {
          Text("Same as macOS").tag(Motion.system)
          Text("Full").tag(Motion.full)
          Text("Reduced").tag(Motion.reduced)
        }
        Toggle(
          "Spell sounds",
          isOn: Binding(get: { book.settings.sound }, set: { new in save { $0.sound = new } }))
      }
    }
    .formStyle(.grouped)
  }

  private func save(_ change: (inout Settings) -> Void) {
    book.save(change)
    stage.reduced = book.reduced
    stage.sound.on = book.settings.sound
  }

  private func choice(_ style: CardStyle, _ box: CGRect) -> some View {
    let on = book.settings.cardStyle == style
    let id = "\(style) \(Self.example(style).id)"
    return VStack(spacing: 0) {
      Color.clear.frame(height: box.height)
      Text(style.look.name).font(.system(size: 12, weight: on ? .semibold : .regular))
        .foregroundStyle(on ? .primary : .secondary).lineLimit(1).fixedSize()
        .frame(height: 30, alignment: .bottom)
    }
    .frame(width: box.width)
    .overlay(alignment: .top) {
      if on {
        RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 3)
          .padding(-6).frame(height: box.height)
      }
    }
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(style.look.name).accessibilityHint(style.look.idea)
    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    .accessibilityAction { save { $0.cardStyle = style } }
    .overlay {
      CardMouse(
        hover: { point in
          stage.hover(
            point.map { _ in id },
            at: point.map { CGPoint(x: $0.x + box.minX, y: $0.y + box.minY) })
        },
        click: {
          save { $0.cardStyle = style }
          // Shows what a cast of this style looks like.
          stage.cast(id)
        })
    }
    .offset(x: box.minX, y: box.minY)
  }

  private static func boxes(_ area: CGSize) -> [CGRect] {
    let count = CGFloat(CardStyle.allCases.count), width: CGFloat = 92
    let step = area.width / count
    return CardStyle.allCases.indices.map { i in
      CGRect(
        x: step * (CGFloat(i) + 0.5) - width / 2, y: 8, width: width,
        height: Stage.height(width: width))
    }
  }

  private static func example(_ style: CardStyle) -> Card {
    Card(
      id: "example", kind: .prompt, side: .prompts, glyph: .wand, title: "Cast me",
      text: "Click to see this style in action.", category: "", maker: "", favourite: false, usedAt: nil,
      contents: [], locations: [])
  }
}

/// What a cast inserts, and the prompt file.
struct TextSettings: View {
  let book: Book
  @State private var opening = false

  var body: some View {
    Form {
      Section("Casting") {
        Picker(
          "A skill card inserts",
          selection: Binding(
            get: { book.settings.skillFormat }, set: { new in book.save { $0.skillFormat = new } })
        ) {
          Text("/name in coding agents").tag(SkillFormat.auto)
          Text("Always /name").tag(SkillFormat.slash)
          Text("Always a sentence").tag(SkillFormat.sentence)
        }
        Toggle(
          isOn: Binding(
            get: { book.settings.terminalLineBreaks },
            set: { new in book.save { $0.terminalLineBreaks = new } })
        ) {
          Text("Keep line breaks in terminals")
          Text("Caution: a plain shell then runs each line as a command.")
        }
      }
      Section {
        LabeledContent("Your prompts as a file") {
          Button("Import…") { opening = true }
          Button("Export…", action: export)
        }
      } footer: {
        Text(
          book.message.isEmpty
            ? "An import never changes a prompt that you have." : book.message
        )
        .font(.system(size: 12)).foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .fileImporter(isPresented: $opening, allowedContentTypes: [.json]) { result in
      if let url = try? result.get() { Self.load(url, book) }
    }
  }

  static func load(_ url: URL, _ book: Book) {
    let result = book.change { engine in
      let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
      guard size < 20_000_000 else {
        throw Failure.Message(text: "This file is too large for a prompt file.")
      }
      return try engine.importPrompts(json: String(contentsOf: url, encoding: .utf8))
    }
    guard let result else { return }
    let new = result.added == 1 ? "1 new prompt" : "\(result.added) new prompts"
    book.message = "\(new). \(result.skipped) already here."
  }

  private func export() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "Spellbook prompts.json"
    panel.allowedContentTypes = [.json]
    let save = { (answer: NSApplication.ModalResponse) in
      guard answer == .OK, let url = panel.url else { return }
      book.change("Your prompts are saved.") {
        try $0.exportPrompts().write(to: url, atomically: true, encoding: .utf8)
      }
    }
    // A sheet stays with Settings. A window of its own could open behind another app.
    if let window = NSApp.keyWindow {
      panel.beginSheetModal(for: window) { save($0) }
    } else {
      panel.begin { save($0) }
    }
  }
}

/// A panel, because the system does not let an app from the background bring a normal window
/// in front of the app that a person uses.
final class SettingsWindow {
  let window: SpellPanel

  init(_ book: Book) {
    let tabs = NSTabViewController()
    tabs.tabStyle = .toolbar
    func add(_ title: String, _ symbol: String, _ height: CGFloat, _ view: some View) {
      let size = CGSize(width: 640, height: height)
      let host = NSHostingController(rootView: view.frame(width: size.width, height: size.height))
      // The window takes this size from the open tab.
      host.sizingOptions = []
      host.preferredContentSize = size
      host.title = title
      let item = NSTabViewItem(viewController: host)
      item.label = title
      item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      tabs.addTabViewItem(item)
    }
    add("Open", "macwindow.on.rectangle", 520, OpenSettings(book: book))
    add("Cards", "rectangle.portrait.on.rectangle.portrait.angled", 440, CardSettings(book: book))
    add("Text", "text.cursor", 340, TextSettings(book: book))
    window = SpellPanel(size: CGSize(width: 640, height: 520), style: [.titled, .closable])
    window.toolbarStyle = .preference
    window.contentViewController = tabs
  }

  func open() {
    if !window.isVisible { window.center() }
    window.makeKeyAndOrderFront(nil)
  }
}
