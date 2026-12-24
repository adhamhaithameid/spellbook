import Foundation
import Metal
import simd

/// Triangles with a normal for each corner. `position.w` tells the shader which side it is.
struct Mesh {
  struct Vertex {
    var position: Vec4
    var normal: Vec4
  }
  enum Part: Float { case edge = 0, face = 1, back = 2 }

  private(set) var vertices: [Vertex] = []

  mutating func triangle(_ p: [Vec3], _ n: [Vec3], _ part: Part = .edge) {
    for i in 0..<3 {
      vertices.append(Vertex(position: Vec4(p[i], part.rawValue), normal: Vec4(n[i], 0)))
    }
  }
  mutating func quad(_ p: [Vec3], _ n: [Vec3], _ part: Part = .edge) {
    triangle([p[0], p[1], p[2]], [n[0], n[1], n[2]], part)
    triangle([p[0], p[2], p[3]], [n[0], n[2], n[3]], part)
  }

  func buffer(_ device: MTLDevice) -> (MTLBuffer, Int)? {
    device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<Vertex>.stride)
      .map { ($0, vertices.count) }
  }

  // MARK: Cards

  /// The outline between two heights, against the clock.
  /// A ticket cut at its tear line gets half of each notch.
  static func outline(_ kind: Look.Outline, top: Float, bottom: Float) -> [SIMD2<Float>] {
    let radius: Float = [.card: 0.09, .ticket: 0.08, .index: 0.025][kind] ?? 0.08
    let x = CardSize.width / 2
    let cutTop = top != CardSize.height / 2, cutBottom = bottom != -CardSize.height / 2
    let notch: Float = 0.065
    var points: [SIMD2<Float>] = []
    func arc(_ cx: Float, _ cy: Float, _ r: Float, _ from: Float, _ to: Float) {
      for i in 0...10 {
        let a = (from + (to - from) * Float(i) / 10) * .pi / 2
        points.append([cx + cos(a) * r, cy + sin(a) * r])
      }
    }
    if cutBottom { arc(x, bottom, notch, 2, 1) } else { arc(x - radius, bottom + radius, radius, -1, 0) }
    if cutTop { arc(x, top, notch, -1, -2) } else { arc(x - radius, top - radius, radius, 0, 1) }
    if cutTop { arc(-x, top, notch, 0, -1) } else { arc(-x + radius, top - radius, radius, 1, 2) }
    if cutBottom { arc(-x, bottom, notch, 1, 0) } else { arc(-x + radius, bottom + radius, radius, 2, 3) }
    return points
  }

  static func card(_ look: Look, top: Float, bottom: Float) -> Mesh {
    solid(outline(look.outline, top: top, bottom: bottom), depth: look.depth)
  }

  /// A flat shape with thickness and a small bevel that catches the light.
  static func solid(_ outline: [SIMD2<Float>], depth: Float) -> Mesh {
    var mesh = Mesh()
    let count = outline.count
    let bevel = min(depth * 0.3, 0.012)
    let normals = outline.indices.map { i -> SIMD2<Float> in
      let d = outline[(i + 1) % count] - outline[(i + count - 1) % count]
      return length(d) > 0 ? normalize(SIMD2(d.y, -d.x)) : [0, 0]
    }
    let inner = zip(outline, normals).map { $0 - $1 * bevel }
    let low = outline.reduce(outline[0], min), high = outline.reduce(outline[0], max)
    let centre = (low + high) / 2
    let front = Vec3(0, 0, 1), rear = Vec3(0, 0, -1)
    for i in outline.indices {
      let j = (i + 1) % count
      mesh.triangle(
        [Vec3(centre, depth), Vec3(inner[i], depth), Vec3(inner[j], depth)],
        [front, front, front], .face)
      mesh.triangle(
        [Vec3(centre, 0), Vec3(inner[j], 0), Vec3(inner[i], 0)], [rear, rear, rear], .back)
      let (a, b) = (Vec3(normals[i], 0), Vec3(normals[j], 0))
      mesh.quad(
        [
          Vec3(outline[i], bevel), Vec3(outline[j], bevel), Vec3(outline[j], depth - bevel),
          Vec3(outline[i], depth - bevel),
        ], [a, b, b, a])
      let (af, bf) = (normalize(a + front), normalize(b + front))
      mesh.quad(
        [
          Vec3(outline[i], depth - bevel), Vec3(outline[j], depth - bevel), Vec3(inner[j], depth),
          Vec3(inner[i], depth),
        ], [af, bf, bf, af])
    }
    return mesh
  }

  // MARK: Things on a card

  static func box(_ size: Vec3) -> Mesh {
    let half = size / 2
    return solid(
      [[half.x, -half.y], [half.x, half.y], [-half.x, half.y], [-half.x, -half.y]], depth: size.z)
  }

  static func disc(_ radius: Float) -> Mesh {
    var mesh = Mesh()
    let n = Vec3(0, 0, 1)
    let at = { (i: Int) in
      let a = Float(i) / 32 * 2 * .pi
      return Vec3(cos(a) * radius, sin(a) * radius, 0)
    }
    for i in 0..<32 { mesh.triangle([.zero, at(i), at(i + 1)], [n, n, n]) }
    return mesh
  }

  /// A drop of wax with a stamp in it. `turn` makes each seal a little different.
  static func wax(turn: Float) -> Mesh {
    surface(rows: 20, columns: 48) { u, v in
      let r = 0.17 * sin(u * .pi / 2), a = v * 2 * .pi
      let wobble = 1 + 0.09 * sin(a * 3 + turn) + 0.05 * sin(a * 7)
      // A stamp leaves a flat centre with a raised rim.
      let press = 1 - 0.4 * (1 - smoothstep(r, 0.085, 0.115))
      return Vec3(cos(a) * r * wobble, sin(a) * r * wobble, 0.052 * cos(u * .pi / 2) * press)
    }
  }

  /// A round wire along a closed set of points.
  static func wire(_ points: [Vec3], radius: Float) -> Mesh {
    let path = { (t: Float) -> Vec3 in
      // Catmull-Rom: a smooth line through every point.
      let f = min(max(t, 0), 1) * Float(points.count - 1)
      let i = min(Int(f), points.count - 2), s = f - Float(i)
      let p = (-1...2).map { points[min(max(i + $0, 0), points.count - 1)] }
      let a = 2 * p[1], b = p[2] - p[0]
      let c = 2 * p[0] - 5 * p[1] + 4 * p[2] - p[3], d = 3 * p[1] - p[0] - 3 * p[2] + p[3]
      return 0.5 * (a + b * s + c * s * s + d * s * s * s)
    }
    return surface(rows: 50, columns: 8) { u, v in
      let along = normalize(path(u + 0.01) - path(u - 0.01))
      let side = normalize(cross(along, Vec3(0, 0, 1))), up = cross(side, along)
      let a = v * 2 * .pi
      return path(u) + (side * cos(a) + up * sin(a)) * radius
    }
  }

  private static func surface(
    rows: Int, columns: Int, _ point: (Float, Float) -> Vec3
  ) -> Mesh {
    var mesh = Mesh()
    func at(_ r: Int, _ c: Int) -> Vec3 {
      point(Float(r) / Float(rows), Float(c) / Float(columns))
    }
    func normal(_ r: Int, _ c: Int) -> Vec3 {
      let (u, v, e) = (Float(r) / Float(rows), Float(c) / Float(columns), Float(0.004))
      let n = cross(point(u + e, v) - point(u - e, v), point(u, v + e) - point(u, v - e))
      return length(n) > 1e-9 ? normalize(n) : Vec3(0, 0, 1)
    }
    for r in 0..<rows {
      for c in 0..<columns {
        mesh.quad(
          [at(r, c), at(r + 1, c), at(r + 1, c + 1), at(r, c + 1)],
          [normal(r, c), normal(r + 1, c), normal(r + 1, c + 1), normal(r, c + 1)])
      }
    }
    return mesh
  }
}
