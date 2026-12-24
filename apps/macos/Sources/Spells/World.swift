import CoreGraphics
import Foundation
import Metal
import SpellbookEngine
import simd

/// A 3D space in a window. One unit is one point on the plane z = 0,
/// so a place in the window is also a place here.
final class World {
  struct Ring {
    var x: Float = 0
    var y: Float = 0
    var size: Float = 1
    var tilt: Float = 0
    var turn: Float = 0
    var power: Float = 0
    /// How much of the circle is written, 0 to 1.
    var drawn: Float = 1
  }
  struct Shade {
    var x: Float = 0
    var y: Float = 0
    var radius: Float = 1
    var power: Float = 0
  }
  struct Aura {
    var card: CardModel?
    var look = Look.ticket
    var power: Float = 0
    var time: Float = 0
  }
  /// These two match the shader.
  private struct Frame {
    var view: Matrix
    var eye: Vec4
    var sun: Vec4
    var tint: Vec4
    var clock: Vec4
  }
  private struct Flat {
    var model: Matrix
    var box: Vec4
    var color = Vec4()
    var second = Vec4()
    var state = Vec4()
  }

  let sparks = Sparks()
  var cards: [CardModel] = []
  var look = Look.ticket
  var ring = Ring()
  var shade = Shade()
  var aura = Aura()
  /// The card with the keyboard focus, and the colour of its ring.
  var focus: (card: CardModel, color: Vec3)?
  /// The cards lie over something. In the overlay they do not.
  var shadows = true
  /// 4 for smooth card edges, 1 for light over a whole screen.
  var samples = 4
  private(set) var width: Float = 1
  private(set) var height: Float = 1
  private static let field: Float = 26 * .pi / 180
  private static let sun = normalize(Vec3(-340, 460, 800))

  func resize(_ width: CGFloat, _ height: CGFloat) {
    self.width = max(Float(width), 1)
    self.height = max(Float(height), 1)
  }

  /// The distance from the camera to the plane of the window.
  var distance: Float { height / 2 / tan(Self.field / 2) }

  /// A place from the top left of the window, as a place in this space.
  func at(_ x: Float, _ y: Float) -> (x: Float, y: Float) { (x - width / 2, height / 2 - y) }

  private var view: Matrix {
    // A near plane close to the cards keeps the thin layers of a small card apart.
    let (near, far) = (distance * 0.4, distance * 3)
    let f = 1 / tan(Self.field / 2)
    let projection = Matrix(
      Vec4(f * height / width, 0, 0, 0), Vec4(0, f, 0, 0), Vec4(0, 0, far / (near - far), -1),
      Vec4(0, 0, near * far / (near - far), 0))
    return projection * .move(Vec3(0, 0, -distance))
  }

  // MARK: Drawing

  /// Draws this moment. `scale` is pixels per point.
  func draw(into texture: MTLTexture, scale: Float, _ commands: MTLCommandBuffer) {
    guard let gpu = GPU.shared else { return }
    let size = MTLSize(width: texture.width, height: texture.height, depth: 1)
    let pass = MTLRenderPassDescriptor()
    let color = pass.colorAttachments[0]!
    color.loadAction = .clear
    color.clearColor = MTLClearColor()
    if samples > 1 {
      color.texture = gpu.target(size, GPU.format, samples: samples)
      color.resolveTexture = texture
      color.storeAction = .multisampleResolve
    } else {
      color.texture = texture
      color.storeAction = .store
    }
    pass.depthAttachment.texture = gpu.target(size, .depth32Float, samples: samples)
    pass.depthAttachment.loadAction = .clear
    pass.depthAttachment.storeAction = .dontCare
    pass.depthAttachment.clearDepth = 1
    guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
    defer { encoder.endEncoding() }

    var frame = Frame(
      view: view, eye: Vec4(0, 0, distance, 1), sun: Vec4(Self.sun, look.sun.key),
      tint: Vec4(look.sun.color.linear, look.sun.fill), clock: Vec4(sparks.now, scale, 0, 0))
    encoder.setVertexBytes(&frame, length: MemoryLayout<Frame>.stride, index: 1)
    encoder.setFragmentBytes(&frame, length: MemoryLayout<Frame>.stride, index: 1)

    if !shadows { drawShade(encoder) }
    // Far cards first, so that each shadow falls on the cards below it.
    for card in cards.filter(\.visible).sorted(by: { $0.position.z < $1.position.z }) {
      if shadows { drawShadow(of: card, encoder) }
      let lit = aura.card === card && aura.power > 0.01
      if lit { drawAura(card, encoder, sheen: false) }
      draw(card, encoder)
      if lit { drawAura(card, encoder, sheen: true) }
      if let focus, focus.card === card { drawFocus(card, focus.color, encoder) }
    }
    if let card = aura.card, !card.visible, aura.power > 0.01 {
      drawAura(card, encoder, sheen: false)
    }
    if shadows { drawShade(encoder) }
    if ring.power > 0.004 {
      let model =
        Matrix.move(Vec3(ring.x, ring.y, 0)) * .turn(Vec3(ring.tilt, 0, 0)) * .scale(ring.size / 2)
      flat(
        "ringFragment", encoder,
        Flat(
          model: model, box: Vec4(1.05, 1.05, 0, 0), color: Vec4(look.ring.color.raw, 1),
          state: Vec4(ring.turn, ring.power, ring.drawn, look.ring.corners)))
    }
    if sparks.busy, let buffer = sparks.buffer,
      let pipeline = gpu.pipeline("sparkVertex", "sparkFragment", samples: samples)
    {
      encoder.setRenderPipelineState(pipeline)
      encoder.setDepthStencilState(gpu.flat)
      encoder.setVertexBuffer(buffer, offset: 0, index: 0)
      encoder.drawPrimitives(
        type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: Sparks.count)
    }
  }

  private func draw(_ card: CardModel, _ encoder: MTLRenderCommandEncoder) {
    guard let gpu = GPU.shared,
      let pipeline = gpu.pipeline("cardVertex", "cardFragment", samples: samples)
    else { return }
    encoder.setRenderPipelineState(pipeline)
    encoder.setDepthStencilState(gpu.solid)
    for (part, material) in card.pieces() {
      var material = material
      let length = MemoryLayout<CardModel.Material>.stride
      encoder.setVertexBuffer(part.mesh.buffer, offset: 0, index: 0)
      encoder.setVertexBytes(&material, length: length, index: 2)
      encoder.setFragmentBytes(&material, length: length, index: 2)
      encoder.setFragmentTexture(part.printed ? card.print : gpu.blank, index: 0)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: part.mesh.count)
    }
  }

  private func flat(_ fragment: String, _ encoder: MTLRenderCommandEncoder, _ value: Flat) {
    guard let gpu = GPU.shared,
      let pipeline = gpu.pipeline("flatVertex", fragment, samples: samples)
    else { return }
    var value = value
    encoder.setRenderPipelineState(pipeline)
    encoder.setDepthStencilState(gpu.flat)
    encoder.setVertexBytes(&value, length: MemoryLayout<Flat>.stride, index: 2)
    encoder.setFragmentBytes(&value, length: MemoryLayout<Flat>.stride, index: 2)
    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
  }

  /// A raised card has a wider, softer shadow that lies further away.
  private func drawShadow(of card: CardModel, _ encoder: MTLRenderCommandEncoder) {
    let lift = max(card.position.z, 0) + 14
    let away = Vec3(-Self.sun.x, -Self.sun.y, 0) * lift * 0.55
    let soft = (7 + lift * 0.16) / card.scale
    let box = Vec4(CardSize.width / 2 + soft * 1.1, CardSize.height / 2 + soft * 1.1, 0, 0)
    let power = 0.34 / (1 + lift * 0.009) * smoothstep(card.scale, 0, 40)
    flat(
      "shadowFragment", encoder,
      Flat(model: .move(away) * card.frame, box: box, state: Vec4(soft, power, 0, 0)))
  }

  private func drawAura(_ card: CardModel, _ encoder: MTLRenderCommandEncoder, sheen: Bool) {
    let room: Float = sheen ? 0 : 0.65
    flat(
      sheen ? "sheenFragment" : "glowFragment", encoder,
      Flat(
        model: card.frame,
        box: Vec4(CardSize.width / 2 + room, CardSize.height / 2 + room, 0, 0),
        color: Vec4(aura.look.sparks[0].raw, 1), second: Vec4(aura.look.sparks[1].raw, 1),
        state: Vec4(aura.time, aura.power, 0, 0)))
  }

  private func drawFocus(_ card: CardModel, _ color: Vec3, _ encoder: MTLRenderCommandEncoder) {
    let (gap, line) = (2 / card.scale, 3 / card.scale)
    let room = gap + line * 2
    flat(
      "focusFragment", encoder,
      Flat(
        model: card.frame,
        box: Vec4(CardSize.width / 2 + room, CardSize.height / 2 + room, 0, 0),
        color: Vec4(color, 1), state: Vec4(gap, line, 0, 0)))
  }

  private func drawShade(_ encoder: MTLRenderCommandEncoder) {
    guard shade.power > 0.004 else { return }
    flat(
      "shadeFragment", encoder,
      Flat(
        model: .move(Vec3(shade.x, shade.y, 0)) * .scale(shade.radius), box: Vec4(1, 1, 0, 0),
        state: Vec4(0, shade.power, 0, 0)))
  }

  // MARK: Pictures

  /// A picture of this moment, without a window.
  func picture(scale: Float) -> CGImage? {
    guard let gpu = GPU.shared else { return nil }
    let (w, h) = (Int(width * scale), Int(height * scale))
    let description = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: GPU.format, width: w, height: h, mipmapped: false)
    description.usage = .renderTarget
    description.storageMode = .shared
    guard let texture = gpu.device.makeTexture(descriptor: description),
      let commands = gpu.queue.makeCommandBuffer()
    else { return nil }
    draw(into: texture, scale: scale, commands)
    commands.commit()
    commands.waitUntilCompleted()
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    texture.getBytes(
      &bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    guard let data = CGDataProvider(data: Data(bytes) as CFData),
      let space = CGColorSpace(name: CGColorSpace.sRGB)
    else { return nil }
    let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
    return CGImage(
      width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
      bitmapInfo: CGBitmapInfo(rawValue: layout), provider: data, decode: nil,
      shouldInterpolate: false, intent: .defaultIntent)
  }
}

/// 0 to 1 and back to 0 during a spell, without a sudden change in brightness.
func dusk(_ t: Float, length: Float = 2.5) -> Float {
  smoothstep(t, 0, 0.3) * (1 - smoothstep(t, length - 1, length))
}
