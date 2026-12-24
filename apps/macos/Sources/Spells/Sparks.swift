import Metal
import simd

/// All sparks, embers, paper and stars in one draw call.
final class Sparks {
  enum Shape: Float { case spark = 0, ember, paper, glint, glow, word }

  struct Spark {
    var x: Float, y: Float
    var z: Float = 0
    var vx: Float = 0
    var vy: Float = 0
    var vz: Float = 0
    var color: Vec3
    var size: Float
    var life: Float
    var delay: Float = 0
    var look = Shape.spark
    /// Air resistance, per second.
    var drag: Float = 0
    /// Points per second squared, down.
    var gravity: Float = 0
  }
  /// Matches `Spark` in the shader.
  private struct Stored {
    var place = Vec4()
    var speed = Vec4()
    var tint = Vec4()
    var kind = Vec4()
  }

  static let count = 14_000
  let buffer: MTLBuffer?
  /// Seconds. It starts at zero, because the graphics card has 32-bit numbers.
  private(set) var now: Float = 0
  private var until: Float = 0
  private var next = 0

  init() {
    buffer = GPU.shared?.device.makeBuffer(
      length: Self.count * MemoryLayout<Stored>.stride, options: .storageModeShared)
  }

  var busy: Bool { now < until }

  func advance(_ dt: Float) {
    now += dt
    // Start again at zero while nothing is in flight, so that the numbers stay exact.
    if !busy, now > 600 { clear() }
  }

  func emit(_ s: Spark) {
    guard let buffer else { return }
    let stored = buffer.contents().bindMemory(to: Stored.self, capacity: Self.count)
    let birth = now + s.delay
    stored[next] = Stored(
      place: Vec4(s.x, s.y, s.z, birth), speed: Vec4(s.vx, s.vy, s.vz, s.life),
      tint: Vec4(s.color, s.size), kind: Vec4(s.look.rawValue, s.drag, s.gravity, 0))
    next = (next + 1) % Self.count
    until = max(until, birth + s.life)
  }

  func clear() {
    if let buffer { memset(buffer.contents(), 0, buffer.length) }
    (now, until, next) = (0, 0, 0)
  }
}
