import Metal
import SpellbookEngine
import simd

/// One 3D card. The cast animation moves only the parts inside `position` and `rotation`.
final class CardModel {
  /// Matches `Piece` in the shader.
  struct Material {
    var model = Matrix.identity
    var edge: Vec4
    var back = Vec4(0, 0, 0, 0.6)
    var foil = Vec4()
    var finish = Vec4()
  }
  struct Part {
    let mesh: (buffer: MTLBuffer, count: Int)
    var place = Matrix.identity
    var material: Material
    var printed = false
    var hidden = false
  }

  let card: Card
  let style: CardStyle
  let look: Look
  let print: MTLTexture
  var position = Vec3()
  var rotation = Vec3()
  var scale: Float = 1
  var visible = true
  private(set) var parts: [Part] = []
  private var stub: Int?
  private var hole: Int?
  private var inner = Matrix.identity
  private var burn: Float = 0

  init?(_ card: Card, _ style: CardStyle, detail: Double) {
    guard let gpu = GPU.shared, let print = gpu.print(card, style, scale: detail) else { return nil }
    (self.card, self.style, self.print, look) = (card, style, print, style.look)
    let look = look
    let stock = Material(
      edge: Vec4(look.edge.color.linear, look.edge.metal),
      back: Vec4(look.back.linear, look.roughness),
      foil: Vec4(look.foil.color.linear, look.foil.film),
      finish: Vec4(look.foil.light, look.coat, 0, 1))
    let (top, bottom) = (CardSize.height / 2, -CardSize.height / 2)
    let piece = { (from: Float, to: Float) in
      gpu.mesh("\(style) \(from) \(to)") { .card(look, top: from, bottom: to) }
    }
    if look.outline == .ticket {
      add(piece(top, CardSize.tear), stock, printed: true)
      stub = parts.count
      add(piece(CardSize.tear, bottom), stock, printed: true)
    } else {
      add(piece(top, bottom), stock, printed: true)
    }
    if card.kind == .combo {
      // A combo is a small pile, so it reads as more than one card.
      var plain = stock
      plain.finish.w = 0
      for i in [Float(1), 2] {
        let place =
          Matrix.move(Vec3(i * 0.05, i * 0.045, -i * (look.depth + 0.006)))
          * .turn(Vec3(0, 0, -i * 0.018))
        add(piece(top, bottom), plain, place)
      }
      switch look.join {
      case .clip: addClip(gpu)
      case .ribbon:
        let size = Vec3(CardSize.width + 0.05, 0.13, look.depth * 3 + 0.07)
        add(
          gpu.mesh("ribbon \(style)") { .box(size) }, colour(0x7b1f1a, metal: 0),
          .move(Vec3(0, -0.35, -look.depth * 2 - 0.035)))
      case .none: break
      }
    }
    if look.wax {
      let turn = card.title.count % 6
      add(
        gpu.mesh("wax \(turn)") { .wax(turn: Float(turn)) }, colour(0x8e1f16, metal: 0.25),
        .move(Vec3(CardSize.width / 2 - 0.26, bottom + 0.26, look.depth)))
    }
    if look.cast == .punch {
      hole = parts.count
      add(
        gpu.mesh("hole") { .disc(0.075) }, colour(0x3a332b, metal: 0),
        .move(Vec3(CardSize.width / 2 - 0.16, bottom + 0.16, look.depth + 0.003)))
      parts[parts.count - 1].hidden = true
    }
  }

  private func colour(_ ink: Ink, metal: Float) -> Material {
    Material(edge: Vec4(ink.linear, metal))
  }

  private func add(
    _ mesh: (MTLBuffer, Int)?, _ material: Material, _ place: Matrix = .identity,
    printed: Bool = false
  ) {
    guard let mesh else { return }
    parts.append(Part(mesh: mesh, place: place, material: material, printed: printed))
  }

  private func addClip(_ gpu: GPU) {
    let group = Matrix.move(Vec3(0, CardSize.height / 2 * 0.45, 0)) * .scale(0.55)
    let side: [SIMD2<Float>] = [[0, -0.05], [0.17, 0.02], [0.17, 0.05], [0, 0.24], [-0.02, 0.24]]
    // Turned so that the wedge lies across the top edge.
    let across = Matrix(
      simd_quatf(angle: .pi / 2, axis: Vec3(0, 0, 1)) * simd_quatf(angle: .pi / 2, axis: Vec3(0, 1, 0)))
    add(
      gpu.mesh("clip") { .solid(side, depth: 0.52) }, colour(0x22211f, metal: 0.6),
      group * .move(Vec3(0.26, CardSize.height / 2 - 0.07, 0.05)) * across)
    let loop: [Vec3] = [
      [-0.15, 0, 0], [-0.1, -0.28, 0], [-0.12, -0.42, 0], [0, -0.5, 0], [0.12, -0.42, 0],
      [0.1, -0.28, 0], [0.15, 0, 0],
    ]
    // The handle folds up, so that the title below stays readable.
    add(
      gpu.mesh("loop") { .wire(loop, radius: 0.014) }, colour(0xd5d3cd, metal: 1),
      group * .move(Vec3(0, CardSize.height / 2 + 0.08, 0.14)) * .turn(Vec3(0, 0, .pi)) * .scale(0.5))
  }

  /// The place of the whole card.
  var frame: Matrix { .move(position) * .turn(rotation) * .scale(scale) }

  /// What to draw now.
  func pieces() -> [(Part, Material)] {
    let outer = frame * inner
    return parts.filter { !$0.hidden }.map { part in
      var material = part.material
      material.model = outer * part.place
      material.finish.z = burn
      return (part, material)
    }
  }

  /// Shows the cast at `t` seconds. Returns true when the card is gone.
  func cast(_ t: Float) -> Bool {
    func set(_ move: Vec3, _ turn: Vec3, gone: Float) {
      inner = .move(move) * .turn(turn) * .scale(max(1 - gone, 0.001))
    }
    switch look.cast {
    case .embers:
      burn = smoothstep(t, 0, 0.9)
      return t > 0.9
    case .sweep:
      let go = smoothstep(t, 0.12, 0.55)
      set(Vec3(0, go * 0.6, 0), Vec3(0, smoothstep(t, 0, 0.55) * .pi * 2.5, 0), gone: go)
      return t > 0.55
    case .flip:
      let turn = smoothstep(t, 0, 0.6)
      set(
        Vec3(0, 0, sin(turn * .pi) * 0.8), Vec3(0, turn * .pi * 3, 0),
        gone: smoothstep(t, 0.5, 0.75))
      return t > 0.75
    case .punch:
      if t > 0.09, let hole { parts[hole].hidden = false }
      set(
        Vec3(0, 0, -sin(smoothstep(t, 0, 0.18) * .pi) * 0.5),
        Vec3(smoothstep(t, 0.22, 0.6) * -1.2, 0, 0), gone: smoothstep(t, 0.3, 0.6))
      return t > 0.6
    case .tear:
      let open = smoothstep(t, 0, 0.18), fall = max(0, t - 0.16)
      if let stub {
        // Turn around the right end of the tear line, as a hand tears paper.
        let a = open * -0.42 - fall * 1.6
        let (px, tear) = (CardSize.width / 2, CardSize.tear)
        parts[stub].place =
          .move(
            Vec3(
              px - (px * cos(a) - tear * sin(a)) + fall * 0.5,
              tear - (px * sin(a) + tear * cos(a)) - fall * fall * 9,
              open * 0.12 + fall * 0.4)) * .turn(Vec3(fall * 2.2, 0, a))
      }
      let go = smoothstep(t, 0.3, 0.75)
      set(Vec3(0, go * 0.5, 0), Vec3(0, go * 2.4, 0), gone: go)
      return t > 0.75
    }
  }

  /// Puts the card back as it was before the cast.
  func mend() {
    burn = 0
    inner = .identity
    if let stub { parts[stub].place = .identity }
    if let hole { parts[hole].hidden = true }
  }
}
