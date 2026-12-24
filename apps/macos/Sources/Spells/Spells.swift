import Foundation
import simd

/// Where a spell happens, in the space of the window. `top` is the highest visible point.
struct Spot {
  var x: Float
  var y: Float
  var top: Float
  /// The width of the card in points.
  var width: Float
}

private func random(_ from: Float, _ to: Float) -> Float { .random(in: from...to) }

/// Even directions on a ball, so that a firework opens in three dimensions.
private func ball(_ i: Int, _ count: Int) -> Vec3 {
  let y = 1 - 2 * (Float(i) + 0.5) / Float(count)
  let r = (1 - y * y).squareRoot(), a = Float(i) * 2.399963
  return Vec3(cos(a) * r, y, sin(a) * r)
}

extension Sparks {
  private func pick(_ look: Look) -> Vec3 { (look.sparks.randomElement() ?? 0xffffff).raw }

  /// The full spell of a style: what the card gives off, then the fireworks.
  func cast(_ look: Look, at spot: Spot, start: Float) {
    let s = spot.width / 132
    let color = { (i: Int) in look.sparks[i % look.sparks.count].raw }
    emit(
      Spark(
        x: spot.x, y: spot.y, color: color(0), size: 300 * s, life: 0.55, delay: start, look: .glow))
    for _ in 0..<90 {
      let a = random(0, 2 * .pi), speed = random(90, 520) * s
      for j in 0..<4 {
        emit(
          Spark(
            x: spot.x + cos(a) * 30 * s, y: spot.y + sin(a) * 42 * s, vx: cos(a) * speed,
            vy: sin(a) * speed + 60, vz: random(-80, 160), color: pick(look),
            size: 9 - Float(j) * 1.5, life: random(0.4, 0.9), delay: start + Float(j) * 0.016,
            drag: 3.2, gravity: 240))
      }
    }
    switch look.cast {
    case .embers:
      for _ in 0..<260 {
        emit(
          Spark(
            x: spot.x + random(-62, 62) * s, y: spot.y + random(-86, 86) * s, vx: random(-30, 30),
            vy: random(60, 300) * s, vz: random(-20, 90), color: pick(look), size: random(5, 15),
            life: random(0.7, 1.9), delay: random(0, 0.8), look: .ember, drag: 0.9, gravity: -30))
      }
    case .tear, .punch:
      for _ in 0..<130 {
        let a = random(0.15, 0.85) * .pi, speed = random(160, 620) * s
        emit(
          Spark(
            x: spot.x + random(-50, 50) * s, y: spot.y - 40 * s, vx: cos(a) * speed,
            vy: sin(a) * speed, vz: random(-120, 160), color: pick(look), size: random(9, 17),
            life: random(1.3, 2.4), delay: start, look: .paper, drag: 2.1, gravity: 300))
      }
    case .sweep, .flip:
      for i in 0..<90 {
        let part = Float(i) / 90, a = part * 2 * .pi, r = random(60, 130) * s
        emit(
          Spark(
            x: spot.x + cos(a) * r, y: spot.y + sin(a) * r, vx: cos(a + 1.4) * 90 * s,
            vy: sin(a + 1.4) * 90 * s, color: pick(look), size: random(16, 46),
            life: random(0.4, 0.9), delay: start * part + random(0, 0.5), look: .glint, drag: 1.4))
      }
    }
    // Three rockets. The gap between them keeps the light below three flashes per second.
    let slow = look.cast == .flip || look.cast == .embers
    let rockets: [(Float, Float, Float)] = [(-130, 190, 0.85), (150, 235, 1), (10, 300, 1.25)]
    for (i, (dx, dy, power)) in rockets.enumerated() {
      let x = spot.x + dx * s + random(-18, 18), y = min(spot.y + dy * s, spot.top - 90)
      let delay = start + Float(i) * 0.36
      rocket(from: spot, x: x, y: y, delay: delay, color: color(0))
      shell(
        x: x, y: y, delay: delay + 0.34, power: power * min(s, 1.2),
        colors: (color(i), color(i + 1)), willow: slow || i == 2)
    }
  }

  private func rocket(from: Spot, x: Float, y: Float, delay: Float, color: Vec3) {
    for i in 0..<26 {
      let t = Float(i) / 26
      // Fast at the start, slow at the top.
      let e = 1 - (1 - t) * (1 - t)
      emit(
        Spark(
          x: from.x + (x - from.x) * e + random(-1, 1), y: from.y + (y - from.y) * e,
          vx: random(-14, 14), vy: random(-50, -10), color: color, size: 9,
          life: random(0.25, 0.45), delay: delay + t * 0.34, gravity: 60))
    }
  }

  private func shell(
    x: Float, y: Float, delay: Float, power: Float, colors: (Vec3, Vec3), willow: Bool
  ) {
    let count = Int(70 * min(power, 1.3)), life: Float = willow ? 1.7 : 1.05
    emit(Spark(x: x, y: y, color: colors.0, size: 230 * power, life: 0.4, delay: delay, look: .glow))
    for i in 0..<count {
      let inner = i % 3 == 0
      let v = ball(i, count) * (inner ? 230 : 420) * power * random(0.88, 1.1)
      // Later sparks on the same path are the tail of the first one.
      for j in 0..<(willow ? 9 : 6) {
        let tail = Float(j)
        emit(
          Spark(
            x: x, y: y, vx: v.x, vy: v.y, vz: v.z, color: inner ? colors.1 : colors.0,
            size: (j == 0 ? 11 : 8 - tail * 0.6) * min(power, 1.2),
            life: life * random(0.75, 1) * (1 - tail * 0.05), delay: delay + tail * 0.02,
            drag: willow ? 2.4 : 3.1, gravity: willow ? 210 : 130))
      }
    }
    // Crackle: small stars that open after the main burst.
    for i in 0..<26 {
      let at = ball(i, 26) * 125 * power * random(0.5, 1.15)
      emit(
        Spark(
          x: x + at.x, y: y + at.y - 14, vy: -20, color: colors.1, size: random(16, 34),
          life: random(0.18, 0.34), delay: delay + random(0.45, 1), look: .glint))
    }
  }

  /// The card turns into a block of text that settles at the pointer.
  func text(_ look: Look, at spot: Spot) {
    let s = spot.width / 132
    for row in 0..<9 {
      let y = (1 - Float(row) / 4) * 76 * s
      let end = (row == 8 ? 0.1 : 1) * 60 * s
      var x = -60 * s
      while x < end {
        let size = max(min(random(12, 38) * s, 62 * s - x), 4)
        emit(
          Spark(
            x: spot.x + x + size / 2, y: spot.y + y,
            // The rows close up from the size of a card to the size of a paragraph.
            vx: -x * 0.5, vy: -y * 2.2, color: look.sparks[row % 2].raw, size: size,
            life: random(0.75, 1), delay: Float(row) * 0.012, look: .word, drag: 4.5))
        x += size + 5 * s
      }
    }
  }

  /// Light that a moving card leaves behind.
  func trail(_ look: Look, x: Float, y: Float, vx: Float, vy: Float) {
    for i in 0..<3 {
      emit(
        Spark(
          x: x + random(-40, 40), y: y + random(-55, 55), vx: vx * 0.12 + random(-25, 25),
          vy: vy * 0.12 + random(-25, 25), color: pick(look),
          size: i == 0 ? random(14, 28) : random(5, 10), life: random(0.4, 0.9),
          look: i == 0 ? .glint : .spark, drag: 1.5, gravity: 70))
    }
  }

  /// A few sparks from the edge of a card.
  func shimmer(_ look: Look, x: Float, y: Float, width: Float, strong: Bool) {
    let height = width * CardSize.height / CardSize.width
    let side = Float.random(in: 0...1) < 0.6
    let u = random(-0.5, 0.5), v: Float = Bool.random() ? -0.5 : 0.5
    emit(
      Spark(
        x: x + (side ? v : u) * width, y: y + (side ? u : v) * height, vx: random(-10, 10),
        vy: random(14, 46), color: pick(look), size: strong ? random(6, 22) : random(4, 14),
        life: random(0.6, 1.3), look: Float.random(in: 0...1) < 0.4 ? .glint : .ember, gravity: -8))
  }

  /// Two cards become one stack.
  func join(_ look: Look, x: Float, y: Float) {
    for i in 0..<70 {
      let a = Float(i) / 70 * 2 * .pi
      for j in 0..<4 {
        emit(
          Spark(
            x: x, y: y, vx: cos(a) * 260, vy: sin(a) * 260, color: pick(look),
            size: 9 - Float(j) * 1.6, life: 0.6, delay: Float(j) * 0.018, drag: 3.4))
      }
    }
  }
}
