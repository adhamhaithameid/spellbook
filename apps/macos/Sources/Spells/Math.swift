import CoreGraphics
import simd

typealias Vec3 = SIMD3<Float>
typealias Vec4 = SIMD4<Float>
typealias Matrix = simd_float4x4

nonisolated extension Matrix {
  static let identity = matrix_identity_float4x4

  static func move(_ v: Vec3) -> Matrix {
    var m = identity
    m.columns.3 = Vec4(v, 1)
    return m
  }
  static func scale(_ s: Float) -> Matrix { Matrix(diagonal: Vec4(s, s, s, 1)) }

  /// Turns around x, then y, then z, as `Rz` is applied first to the card.
  static func turn(_ r: Vec3) -> Matrix {
    let axis = { (angle: Float, axis: Vec3) in Matrix(simd_quatf(angle: angle, axis: axis)) }
    return axis(r.x, Vec3(1, 0, 0)) * axis(r.y, Vec3(0, 1, 0)) * axis(r.z, Vec3(0, 0, 1))
  }
}

nonisolated func smoothstep(_ x: Float, _ from: Float, _ to: Float) -> Float {
  let t = min(max((x - from) / (to - from), 0), 1)
  return t * t * (3 - 2 * t)
}

/// A damped spring. `goal` can change at any time and the speed carries over.
nonisolated struct Spring {
  var value: Float
  var goal: Float
  var velocity: Float = 0

  init(_ value: Float = 0) {
    self.value = value
    goal = value
  }

  mutating func jump(_ to: Float? = nil) {
    goal = to ?? goal
    value = goal
    velocity = 0
  }

  mutating func step(_ dt: Float, stiffness: Float, damping: Float) {
    // Fixed small steps keep a stiff spring stable at every frame rate.
    let steps = max(1, Int((dt / 0.004).rounded(.up)))
    let part = dt / Float(steps)
    for _ in 0..<steps {
      velocity += (stiffness * (goal - value) - damping * velocity) * part
      value += velocity * part
    }
  }

  var resting: Bool { abs(goal - value) < 0.002 && abs(velocity) < 0.01 }
}

/// A colour as in a design tool: `0x1f4e5f`.
nonisolated struct Ink: Sendable, Hashable, ExpressibleByIntegerLiteral {
  let hex: UInt32
  init(integerLiteral value: UInt32) { hex = value }

  /// For light effects, which are drawn without colour management.
  var raw: Vec3 {
    Vec3(Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255)) / 255
  }
  /// For the light calculation on a card.
  var linear: Vec3 {
    let c = raw
    return Vec3(Self.linear(c.x), Self.linear(c.y), Self.linear(c.z))
  }
  var cg: CGColor {
    let c = raw
    return CGColor(srgbRed: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
  }
  private static func linear(_ c: Float) -> Float {
    c <= 0.04045 ? c / 12.92 : powf((c + 0.055) / 1.055, 2.4)
  }
}
