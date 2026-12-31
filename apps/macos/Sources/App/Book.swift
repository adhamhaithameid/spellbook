import AppKit
import Observation
import SpellbookEngine
import Spells

/// The engine for the views. A view that reads cards draws again after a change.
@Observable
public final class Book {
  @ObservationIgnored let engine: Engine
  private(set) var settings: Settings
  /// What the person typed in blanks, by name.
  var values: [String: String] = [:]
  /// The last result or error, in words.
  var message = ""
  private(set) var busy = false
  /// Goes up after each change to the cards.
  private(set) var revision = 0
  /// Runs after new settings are saved.
  @ObservationIgnored var onSettings: (_ old: Settings) -> Void = { _ in }

  public init(home: URL, data: URL) throws {
    engine = try Engine(home: home.path, data: data.path)
    settings = try engine.settings()
  }

  // MARK: Reading

  func search(_ query: String, _ filter: Filter = .all) -> [Card] {
    _ = revision
    return engine.search(query: query, filter: filter)
  }
  func history(_ limit: Int) -> [Card] {
    _ = revision
    return engine.history(limit: UInt32(limit))
  }
  func card(_ id: String) -> Card? {
    _ = revision
    return engine.card(id: id)
  }
  func groups(_ basis: Basis) -> [SkillGroup] {
    _ = revision
    return engine.suggestGroups(basis: basis)
  }
  /// A combo with exactly these cards exists.
  func hasCombo(_ cards: [String]) -> Bool {
    let wanted = Set(cards)
    return search("", .kind(kind: .combo)).contains { Set($0.contents) == wanted }
  }
  var categories: [String] {
    _ = revision
    return engine.categories()
  }
  var agents: [Agent] { engine.agents().filter(\.installed) }

  /// The blanks in these cards, with the text for each one.
  func blanks(_ ids: [String]) -> [Blank] {
    _ = revision
    let known = (try? engine.blanks(ids: ids)) ?? []
    return known.map { Blank(name: $0.name, value: values[$0.name] ?? $0.value) }
  }
  func missing(_ ids: [String]) -> [Blank] {
    blanks(ids).filter { $0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  }
  func text(_ ids: [String], for app: String? = nil) -> String {
    _ = revision
    let filled = Dictionary(blanks(ids).map { ($0.name, $0.value) }) { first, _ in first }
    return (try? engine.compose(ids: ids, values: filled, app: app)) ?? ""
  }

  var reduced: Bool {
    switch settings.motion {
    case .full: false
    case .reduced: true
    case .system: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
  }

  // MARK: Changing

  /// Runs a quick change and shows its error.
  @discardableResult
  func change<T>(_ done: String = "", _ action: (Engine) throws -> T) -> T? {
    do {
      let result = try action(engine)
      message = done
      revision += 1
      return result
    } catch {
      message = Self.words(error)
      return nil
    }
  }

  /// Runs slow work, such as a download, away from the main thread.
  func work<T: Sendable>(
    _ done: String = "", _ action: @escaping @Sendable (Engine) throws -> T
  ) async -> T? {
    (busy, message) = (true, "Working…")
    defer { busy = false }
    do {
      let result = try await Self.away(engine, action)
      message = done
      revision += 1
      return result
    } catch {
      message = Self.words(error)
      return nil
    }
  }

  @concurrent private nonisolated static func away<T: Sendable>(
    _ engine: Engine, _ action: @Sendable (Engine) throws -> T
  ) async throws -> T { try action(engine) }

  /// Reads the skill folders again. Agents and people change them at any time.
  func refresh() {
    Task {
      do {
        try await Self.away(engine) { try $0.refresh() }
        revision += 1
      } catch { message = Self.words(error) }
    }
  }

  func save(_ change: (inout Settings) -> Void) {
    let old = settings
    var new = old
    change(&new)
    guard new != old, (self.change { try $0.saveSettings(settings: new) }) != nil else { return }
    settings = new
    onSettings(old)
  }

  /// Counts a cast and keeps the blanks for the next time.
  func record(_ ids: [String], app: String, method: String) {
    let blanks = blanks(ids)
    change { engine in
      if !blanks.isEmpty { try engine.remember(blanks: blanks) }
      try engine.record(ids: ids, app: app, method: method)
    }
  }

  static func words(_ error: Error) -> String {
    if case Failure.Message(let text) = error { text } else { error.localizedDescription }
  }
}

extension Card {
  /// When the card was cast, in words: “2 hr. ago”.
  func age(now: Date = .now) -> String {
    guard let usedAt else { return "" }
    let date = Date(timeIntervalSince1970: TimeInterval(usedAt))
    if now.timeIntervalSince(date) < 60 { return "Just now" }
    let format = RelativeDateTimeFormatter()
    format.unitsStyle = .short
    return format.localizedString(for: date, relativeTo: now)
  }
  /// The text on one line.
  var line: String {
    text.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }
}

extension Side {
  static let both: [Side] = [.prompts, .skills]
  var name: String { self == .prompts ? "Prompts" : "Skills" }
  var symbol: String { self == .prompts ? "text.bubble" : "wand.and.stars" }
}

// SwiftUI has types with the same names.
typealias Settings = SpellbookEngine.Settings
typealias Edge = SpellbookEngine.Edge
