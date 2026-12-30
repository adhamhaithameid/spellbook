import AppKit
import Observation
import SpellbookEngine
import Spells
import SwiftUI

/// What Spellbook is for, in four steps over a dimmed screen.
@Observable
final class IntroState {
  static let steps: [(title: String, text: String)] = [
    (
      "You type the same words again and again",
      "Long prompts, and skill names that you half remember. They sit in folders that you never open."
    ),
    (
      "A skill teaches your agent one job",
      "It is a folder of instructions. Your coding agent loads it when you type its name."
    ),
    (
      "A prompt is text that you reuse",
      "A blank such as {{file}} waits for you to fill it in before you use the prompt."
    ),
    (
      "Spellbook holds both as cards",
      "Drag a card into an app and its text is in the box. Nothing is sent until you press Enter."
    ),
  ]

  private(set) var step = 0
  /// The screen goes dark after the window is up.
  var dimmed = false
  var last: Bool { step == Self.steps.count - 1 }

  func next() { step = min(step + 1, Self.steps.count - 1) }
  func back() { step = max(step - 1, 0) }
}

struct IntroView: View {
  let state: IntroState
  let reduced: Bool
  let stage: Stage
  let done: () -> Void

  var body: some View {
    let step = IntroState.steps[state.step]
    ZStack {
      Color.black.opacity(state.dimmed ? 0.72 : 0)
      VStack(spacing: 20) {
        StageCanvas(stage).frame(width: 520, height: 260)
          .opacity(state.last ? 1 : 0)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        VStack(spacing: 12) {
          Text(step.title).font(.system(size: 34, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
          Text(step.text).font(.system(size: 17)).foregroundStyle(.white.opacity(0.8))
            .lineSpacing(4)
        }
        .multilineTextAlignment(.center)
        .frame(width: 620, height: 150, alignment: .top)
        .id(state.step)
        // Words come up a little. With motion off they only fade.
        .transition(
          reduced
            ? .opacity : .asymmetric(insertion: .offset(y: 12).combined(with: .opacity), removal: .opacity))
        HStack(spacing: 12) {
          Button("Skip", action: done).keyboardShortcut(.cancelAction)
          Button("Back") { state.back() }.disabled(state.step == 0)
          Button(state.last ? "Open Spellbook" : "Next") {
            if state.last { done() } else { state.next() }
          }
          .keyboardShortcut(.defaultAction)
          .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        Text("Step \(state.step + 1) of \(IntroState.steps.count)")
          .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
      }
      .foregroundStyle(.white)
      .opacity(state.dimmed ? 1 : 0)
    }
    .environment(\.colorScheme, .dark)
    .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.3), value: state.step)
    // Seen once, so the room can take its time to go dark.
    .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.6), value: state.dimmed)
  }

  /// Three example cards for the last step.
  static func cards() -> [StageCard] {
    let examples: [(Kind, Glyph, String, String)] = [
      (.skill, .flask, "tdd", "Test first, then code."),
      (.prompt, .bug, "Find the root cause", "Reproduce it, prove it, fix it."),
      (.combo, .stack, "Ship a change", "tdd + Review my change"),
    ]
    return examples.enumerated().map { i, example in
      let (kind, glyph, title, text) = example
      let card = Card(
        id: "intro-\(i)", kind: kind, side: kind == .prompt ? .prompts : .skills, glyph: glyph,
        title: title, text: text, category: "", maker: "", favourite: false, usedAt: nil,
        contents: [], locations: [])
      let width = 140.0, fan = Double(i - 1)
      return StageCard(
        card,
        box: CGRect(
          x: 260 + fan * 150 - width / 2, y: 130 - Stage.height(width: width) / 2, width: width,
          height: Stage.height(width: width)), fan: fan, side: .skills)
    }
  }
}

final class IntroWindow {
  private let state = IntroState()
  private let stage = Stage()
  private var panel: SpellPanel?
  private let book: Book
  private let done: () -> Void

  init(_ book: Book, done: @escaping () -> Void) {
    (self.book, self.done) = (book, done)
    stage.style = book.settings.cardStyle
    stage.reduced = book.reduced
    stage.sound.on = book.settings.sound
  }

  func open() {
    let frame = NSScreen.under(NSEvent.mouseLocation).frame
    let view = IntroView(state: state, reduced: book.reduced, stage: stage) { [weak self] in
      self?.close()
    }
    let panel = SpellPanel(view, size: frame.size, level: .modalPanel, shadow: false)
    panel.setFrame(frame, display: true)
    self.panel = panel
    stage.sync(IntroView.cards())
    panel.makeKeyAndOrderFront(nil)
    stage.sound.intro()
    Task { state.dimmed = true }
  }

  func close() {
    panel?.orderOut(nil)
    panel = nil
    done()
  }
}
