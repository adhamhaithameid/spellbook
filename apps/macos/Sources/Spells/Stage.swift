import AppKit
import SpellbookEngine
import SwiftUI

/// A card that lies on a control. The control owns the layout, the clicks, the focus
/// and the name for VoiceOver.
public struct StageCard: Equatable {
  public var card: Card
  /// The place of the control, from the top left of the stage.
  public var box: CGRect
  /// Place in a hand: 0 is the middle, negative is left. Nothing for a grid.
  public var fan: Double?
  public var side: Side?
  /// Another style than the stage has.
  public var style: CardStyle?

  public init(
    _ card: Card, box: CGRect, fan: Double? = nil, side: Side? = nil, style: CardStyle? = nil
  ) {
    (self.card, self.box, self.fan, self.side, self.style) = (card, box, fan, side, style)
  }
  var id: String { style.map { "\($0) \(card.id)" } ?? card.id }
}

/// Moves 3D cards on top of controls.
public final class Stage: Scene {
  private final class Actor {
    var on: StageCard
    var model: CardModel?
    var x = Spring(), y = Spring(), z = Spring()
    var turn = Spring(), pitch = Spring(), yaw = Spring()
    var size = Spring(1)
    var wait: Float = 0
    var casting: Float = -1
    var away = false
    var placed = false
    let phase = Float.random(in: 0...6)
    init(_ on: StageCard) { self.on = on }

    func each(_ body: (inout Spring) -> Void) {
      body(&x); body(&y); body(&z); body(&turn); body(&pitch); body(&yaw); body(&size)
    }
  }

  let world = World()
  var wake: () -> Void = {}
  public let sound = Sound()
  /// Stops every movement. The cards stay in 3D.
  public var reduced = false { didSet { if reduced != oldValue { wake() } } }
  public var style = CardStyle.ticket {
    didSet {
      guard style != oldValue else { return }
      actors.values.forEach { undress($0) }
      world.look = style.look
      deal()
    }
  }
  /// Only the part of the window where the cards can be seen builds its cards.
  public var visible = CGRect.infinite { didSet { if visible != oldValue { wake() } } }
  private var actors: [String: Actor] = [:]
  private var order: [String] = []
  private var cache: [String: CardModel] = [:]
  private var hovered: String?
  private var pressed: String?
  private var focused: String?
  private var pointer: CGPoint?
  private var energy = Spring()
  private var spell = (x: Float(0), y: Float(0), time: Float(99))
  private var time: Float = 0
  private var nextSpark: Float = 0

  public init() {}

  /// Shows exactly these cards.
  public func sync(_ cards: [StageCard]) {
    let first = actors.isEmpty
    var old = actors
    actors = [:]
    for on in cards {
      let actor = old.removeValue(forKey: on.id) ?? Actor(on)
      if actor.on.card.title != on.card.title || actor.on.card.text != on.card.text {
        undress(actor)
      }
      actor.on = on
      actors[on.id] = actor
    }
    old.values.forEach { undress($0) }
    order = cards.map(\.id)
    if first { deal() }
    wake()
  }

  /// Cards fly in from below, one after the other.
  public func deal() {
    for (i, id) in order.enumerated() {
      actors[id]?.placed = false
      actors[id]?.wait = 0.03 + Float(min(i, 14)) * 0.035
    }
    wake()
  }

  public func hover(_ id: String?, at point: CGPoint? = nil) {
    (hovered, pointer) = (id, point)
    wake()
  }
  public func press(_ id: String?) {
    pressed = id
    wake()
  }

  /// Draws the focus ring on this card, with the same angle as the card.
  public func focus(_ id: String?) {
    focused = id
    wake()
  }
  /// Takes the ring away, if the focus did not go to another card already.
  public func unfocus(_ id: String) {
    if focused == id { focus(nil) }
  }

  /// The system drags a picture of these cards now, so the cards are away.
  public func lift(_ ids: [String]) {
    ids.forEach { actors[$0]?.away = true }
    pressed = nil
    wake()
  }
  /// Every card comes back to its place.
  public func land() {
    for actor in actors.values where actor.away {
      actor.away = false
      if !reduced { (actor.z.value, actor.size.value) = (260, 0.9) }
    }
    wake()
  }

  /// Plays the spell at the card's place.
  public func cast(_ id: String) {
    guard let actor = actors[id], let model = actor.model, actor.casting < 0 else { return }
    sound.cast(model.look)
    if reduced { return }
    actor.casting = 0
    let width = Float(actor.on.box.width)
    spell = (model.position.x, model.position.y, 0)
    world.sparks.cast(
      model.look, at: Spot(x: spell.x, y: spell.y, top: world.height / 2, width: width),
      start: model.look.impact)
    wake()
  }

  /// The card joins a stack.
  public func join(_ id: String) {
    guard let actor = actors[id] else { return }
    sound.join()
    guard !reduced, let model = actor.model else { return }
    actor.z.velocity = 900
    world.sparks.join(model.look, x: model.position.x, y: model.position.y)
    wake()
  }

  // MARK: Movement

  private func dress(_ actor: Actor) {
    let style = actor.on.style ?? style
    let key = key(actor.on.card, style)
    actor.model = cache.removeValue(forKey: key) ?? CardModel(actor.on.card, style, detail: 0.7)
    actor.model.map { world.cards.append($0) }
  }

  private func undress(_ actor: Actor) {
    guard let model = actor.model else { return }
    model.mend()
    world.cards.removeAll { $0 === model }
    if world.aura.card === model { world.aura.card = nil }
    if cache.count > 40 { cache.removeAll() }
    cache[key(model.card, model.style)] = model
    (actor.model, actor.casting) = (nil, -1)
  }

  private func key(_ card: Card, _ style: CardStyle) -> String {
    "\(style)\n\(card.kind)\n\(card.title)\n\(card.text)"
  }

  func step(_ dt: Float) -> Bool {
    time += dt
    spell.time += dt
    world.shade = World.Shade(
      x: spell.x, y: spell.y + 80, radius: 560, power: reduced ? 0 : dusk(spell.time) * shadeNeeded)
    let ready = hovered.flatMap { actors[$0]?.on }
    let clip = visible.insetBy(dx: -40, dy: -40)
    var built = 0, waiting = false

    for id in order {
      guard let actor = actors[id] else { continue }
      let inside = clip.intersects(actor.on.box)
      if inside, actor.model == nil {
        // A few cards per frame, so that typing stays smooth.
        if built < 4 { dress(actor) } else { waiting = true }
        built += 1
      }
      guard let model = actor.model else { continue }
      model.visible = inside && !actor.away
      aim(actor, over: id == hovered && !actor.away, down: id == pressed, ready)
      settle(actor, dt, model.look.spring)
      place(actor, model)
      if actor.casting >= 0 {
        actor.casting += dt
        if model.cast(actor.casting) {
          model.mend()
          (actor.casting, actor.placed, actor.wait) = (-1, false, 0.25)
        }
      }
    }
    light(dt)
    world.focus = focused.flatMap { actors[$0]?.model }.map { ($0, Self.accent) }
    return waiting || (!reduced && !actors.isEmpty)
  }

  private func aim(_ actor: Actor, over: Bool, down: Bool, _ ready: StageCard?) {
    let on = actor.on, box = on.box
    let fan = Float(on.fan ?? 0)
    actor.x.goal = Float(box.midX)
    actor.y.goal = Float(box.midY)
    actor.z.goal = over ? 90 : fan * 11
    // Two hands lean to each other.
    let lean: Float = on.side == .skills ? 0.07 : on.side == .prompts ? -0.07 : 0
    actor.turn.goal = over ? 0 : fan * -0.075 + lean
    actor.size.goal = down ? 0.96 : 1
    (actor.pitch.goal, actor.yaw.goal) = (0, 0)
    if on.fan != nil {
      actor.y.goal += over ? -16 : fan * fan * 4.5 + fan * lean * -Float(box.width) * 0.45
      // The neighbours make room.
      if !over, let ready, let other = ready.fan, ready.side == on.side, Double(fan) != other {
        actor.x.goal += Double(fan) > other ? 14 : -14
      }
    }
    if over, let pointer, !reduced {
      // The card leans to the pointer, so the light moves over its surface.
      actor.yaw.goal = Float((pointer.x - box.minX) / box.width - 0.5) * 0.75
      actor.pitch.goal = Float((pointer.y - box.minY) / box.height - 0.5) * 0.6
    }
  }

  private func settle(_ actor: Actor, _ dt: Float, _ spring: (stiffness: Float, damping: Float)) {
    if !actor.placed {
      actor.each { $0.jump() }
      actor.placed = true
      if !reduced, actor.wait > 0 {
        actor.y.value += min(Float(world.height), 420)
        (actor.z.value, actor.turn.value, actor.yaw.value) = (240, 0.5, -1.4)
      } else if !reduced {
        actor.size.value = 0.94
      }
    }
    if reduced {
      actor.each { $0.jump() }
    } else if actor.wait > 0 {
      actor.wait -= dt
    } else {
      actor.each { $0.step(dt, stiffness: spring.stiffness, damping: spring.damping) }
    }
  }

  private func place(_ actor: Actor, _ model: CardModel) {
    let bob = reduced ? 0 : sin(time * 1.7 + actor.phase)
    let sway = reduced ? 0 : sin(time * 1.1 + actor.phase) * 0.035
    let (x, y) = world.at(actor.x.value, actor.y.value)
    // A raised card stays above its control. Without this, perspective moves it out.
    let near = 1 - actor.z.value / world.distance
    model.position = Vec3(x * near, (y + bob * 1.6) * near, actor.z.value)
    model.rotation = Vec3(actor.pitch.value + bob * 0.012, actor.yaw.value + sway, actor.turn.value)
    model.scale = Float(actor.on.box.width) / CardSize.width * actor.size.value
  }

  /// The card that is ready, or that is cast now, has energy around it.
  private func light(_ dt: Float) {
    let casting = actors.values.first { $0.casting >= 0 }
    let lit = casting ?? hovered.flatMap { actors[$0] }
    var on = false
    if let lit, let model = lit.model, !lit.away, lit.wait <= 0 {
      on = true
      (world.aura.card, world.aura.look) = (model, model.look)
    }
    energy.goal = on ? (casting != nil ? 1.5 : 1) : 0
    if reduced { energy.jump() } else { energy.step(dt, stiffness: 180, damping: 22) }
    world.aura.power = max(energy.value, 0)
    world.aura.time = reduced ? 0.4 : time

    guard !reduced, time > nextSpark else { return }
    let over = hovered.flatMap { actors[$0] }
    let shown = actors.values.filter { $0.model?.visible == true && $0.wait <= 0 && $0.casting < 0 }
    if let at = over ?? shown.randomElement(), let model = at.model, model.visible {
      world.sparks.shimmer(
        model.look, x: model.position.x, y: model.position.y, width: Float(at.on.box.width),
        strong: at === over)
    }
    nextSpark = time + (over == nil ? 0.16 : 0.03)
  }

  private static var accent: Vec3 {
    guard let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) else { return Vec3(0, 0.48, 1) }
    return Vec3(Float(color.redComponent), Float(color.greenComponent), Float(color.blueComponent))
  }

  // MARK: Pictures

  /// A picture of up to three stacked cards, for the system to drag.
  public static func photo(
    _ cards: [Card], _ style: CardStyle, size: CGSize, cardWidth: CGFloat, scale: CGFloat = 2
  ) -> NSImage? {
    let world = World()
    world.look = style.look
    world.resize(size.width, size.height)
    world.cards = cards.prefix(3).enumerated().compactMap { i, card in
      let model = CardModel(card, style, detail: 0.7)
      let i = Float(i)
      model?.scale = Float(cardWidth) / CardSize.width
      model?.position = Vec3(i * 7, i * 6, -i * 6)
      model?.rotation = Vec3(-0.1, 0.16, -0.05 - i * 0.035)
      return model
    }
    return world.picture(scale: Float(scale)).map { NSImage(cgImage: $0, size: size) }
  }

  /// A picture of the stage after some seconds, for a test or a preview without a window.
  public func picture(size: CGSize, after seconds: Double, scale: CGFloat = 2) -> CGImage? {
    world.resize(size.width, size.height)
    for _ in 0..<Int(seconds * 60) {
      _ = step(1 / 60)
      world.sparks.advance(1 / 60)
    }
    return world.picture(scale: Float(scale))
  }

  public static func height(width: CGFloat) -> CGFloat {
    width * CGFloat(CardSize.height / CardSize.width)
  }
}

/// A dark desktop needs less shade behind the light.
var shadeNeeded: Float {
  NSApp?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? 0.35 : 0.82
}

/// The canvas for a stage. Put it over the controls that own the cards.
public struct StageCanvas: NSViewRepresentable {
  let stage: Stage
  public init(_ stage: Stage) { self.stage = stage }
  public func makeNSView(context: Context) -> NSView { SpellView(stage) }
  public func updateNSView(_ view: NSView, context: Context) {}
}
