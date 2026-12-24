import AppKit
import SpellbookEngine

/// The spell outside the app: energy and a trail while a card moves, fireworks where it lands.
/// Its window covers one screen and never takes the mouse or the keyboard.
public final class Overlay: Scene {
  private enum State { case idle, drag, drop }

  let world = World()
  var wake: () -> Void = {}
  private let sound = Sound()
  private var window: NSPanel?
  private var state = State.idle
  private var reduced = false
  private var width: Float = 132
  private var cards: [CardModel] = []
  private var at = (x: Float(0), y: Float(0))
  private var seen: (x: Float, y: Float, time: Double)?
  private var time: Float = 0
  private var turn: Float = 0
  private var size = Spring(), tilt = Spring(), power = Spring()

  public init() {
    world.shadows = false
    world.samples = 1
  }

  /// A drag starts. The cards are made now, so that the drop does not wait.
  public func begin(
    _ faces: [Card], _ style: CardStyle, width: CGFloat, reduced: Bool, sound on: Bool
  ) {
    sound.on = on
    sound.lift()
    prepare(faces, style, width: width, reduced: reduced)
    show()
  }

  func prepare(_ faces: [Card], _ style: CardStyle, width: CGFloat = 132, reduced: Bool = false) {
    clear()
    (self.width, self.reduced) = (Float(width), reduced)
    world.look = style.look
    (state, time, seen) = (.drag, 0, nil)
    size.jump(self.width * 1.1)
    tilt.jump(-1.1)
    power.jump(0)
    world.aura.look = style.look
    if !reduced {
      cards = faces.prefix(3).enumerated().compactMap { i, card in
        let model = CardModel(card, style, detail: 0.7)
        model?.scale = self.width / CardSize.width
        model?.rotation = Vec3(-0.1, 0.16, -0.05 - Float(i) * 0.035)
        model?.visible = false
        return model
      }
      world.cards = cards
    }
  }

  /// `point` is in screen points from the bottom left, as AppKit gives it.
  public func move(_ point: NSPoint) {
    guard state == .drag else { return }
    let new = place(point), now = CACurrentMediaTime()
    if let seen, !reduced {
      let dt = Float(max(now - seen.time, 0.008))
      let (vx, vy) = ((new.x - seen.x) / dt, (new.y - seen.y) / dt)
      if hypot(vx, vy) > 40 { world.sparks.trail(world.look, x: new.x, y: new.y, vx: vx, vy: vy) }
    }
    seen = (new.x, new.y, now)
    at = new
    wake()
  }

  /// An app took the card at this place.
  public func drop(_ point: NSPoint) {
    guard state == .drag else { return }
    at = place(point)
    (state, time) = (.drop, 0)
    sound.cast(world.look)
    if !reduced {
      for (i, model) in cards.enumerated() {
        model.position = Vec3(at.x + Float(i) * 7, at.y + Float(i) * 6, -Float(i) * 6)
      }
      let spot = Spot(x: at.x, y: at.y, top: world.height / 2, width: width)
      // The app has the text now, so the card becomes text at once.
      world.sparks.text(world.look, at: spot)
      world.sparks.cast(world.look, at: spot, start: 0.04)
    }
    show()
    wake()
  }

  /// Nothing took the card. The light goes out.
  public func cancel() {
    world.sparks.clear()
    finish()
  }

  // MARK: The window

  private func show() {
    let window = window ?? makeWindow()
    self.window = window
    let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? .main
    if let screen, window.frame != screen.frame { window.setFrame(screen.frame, display: true) }
    window.orderFrontRegardless()
  }

  private func makeWindow() -> NSPanel {
    let window = NSPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    window.title = "Spellbook effects"
    // Above the Dock, so that no app window hides the effects.
    window.level = .statusBar
    window.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.ignoresMouseEvents = true
    window.hidesOnDeactivate = false
    window.contentView = SpellView(self)
    return window
  }

  /// Follows the card to another screen.
  private func place(_ point: NSPoint) -> (x: Float, y: Float) {
    if let window, !window.frame.contains(point) { show() }
    let origin = window?.frame.origin ?? .zero
    return (
      Float(point.x - origin.x) - world.width / 2, Float(point.y - origin.y) - world.height / 2
    )
  }

  // MARK: Movement

  func step(_ dt: Float) -> Bool {
    guard state != .idle else { return false }
    time += dt
    let t = time, dropped = state == .drop
    if reduced {
      // No movement: a circle that comes and goes at the place of the drop.
      guard dropped else { return false }
      world.ring = World.Ring(
        x: at.x, y: at.y, size: width * 1.5, power: sin(min(t / 0.7, 1) * .pi) * 0.9)
      if t < 0.7 { return true }
      finish()
      return false
    }
    size.goal = width * (dropped ? 2.9 : 1.75)
    tilt.goal = dropped ? 0 : -1.1
    power.goal = dropped ? (t < 0.75 ? 1 : 0) : 0.75
    size.step(dt, stiffness: 120, damping: 15)
    tilt.step(dt, stiffness: 90, damping: 15)
    power.step(dt, stiffness: 60, damping: 15)
    turn += dt * (dropped ? 2.4 : 0.9)
    world.ring = World.Ring(
      x: at.x, y: at.y - (dropped ? 0 : width * 0.72), size: size.value, tilt: tilt.value,
      turn: turn, power: max(power.value, 0), drawn: dropped ? 1 : min(t / 0.7, 1))
    let dark = dropped ? max(dusk(t), 0.4 * max(1 - t * 3, 0)) : min(t / 0.7, 1) * 0.4
    world.shade = World.Shade(
      x: at.x, y: at.y + (dropped ? 120 : -60), radius: dropped ? 640 : 260,
      power: shadeNeeded * dark)
    // The system draws the card above this window. The energy shows around it.
    if let card = cards.first {
      card.position = Vec3(at.x, at.y, 0)
      world.aura.card = card
      world.aura.power =
        dropped ? max(1.6 - t * 5, 0) : min(t / 0.25, 1) * (1 + 0.12 * sin(turn * 9))
      world.aura.time = turn * 1.6
    }
    guard dropped else { return true }
    cards.forEach { $0.visible = t < 0.07 }
    if t < 2.5 || world.sparks.busy { return true }
    finish()
    return false
  }

  private func clear() {
    cards = []
    world.cards = []
    world.aura = World.Aura()
    world.ring.power = 0
    world.shade.power = 0
    state = .idle
  }

  private func finish() {
    clear()
    // One empty frame, so that the next spell does not start with an old picture.
    wake()
    window?.orderOut(nil)
  }

  /// A picture of the spell some seconds after the drop, for a test without a window.
  public func picture(size: CGSize, dragging: Double, after seconds: Double) -> CGImage? {
    world.resize(size.width, size.height)
    let advance = { (time: Double) in
      for _ in 0..<Int(time * 60) {
        _ = self.step(1 / 60)
        self.world.sparks.advance(1 / 60)
      }
    }
    advance(dragging)
    if seconds > 0 {
      (state, time) = (.drop, 0)
      let spot = Spot(x: at.x, y: at.y, top: world.height / 2, width: width)
      world.sparks.text(world.look, at: spot)
      world.sparks.cast(world.look, at: spot, start: 0.04)
      advance(seconds)
    }
    return world.picture(scale: 1)
  }
}
