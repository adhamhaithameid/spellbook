import Metal
import QuartzCore
import SpellbookEngine

/// The graphics card, the compiled shaders and the shapes that all cards share.
final class GPU {
  static let shared = GPU()
  static let format = MTLPixelFormat.bgra8Unorm

  let device: MTLDevice
  let queue: MTLCommandQueue
  let solid: MTLDepthStencilState
  let flat: MTLDepthStencilState
  let blank: MTLTexture
  private let library: MTLLibrary
  private var pipelines: [String: MTLRenderPipelineState] = [:]
  private var meshes: [String: (MTLBuffer, Int)] = [:]
  private var targets: [String: MTLTexture] = [:]

  private init?() {
    guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
      let blank = Self.texture(device, 1, 1, [255, 255, 255, 0])
    else { return nil }
    do { library = try device.makeLibrary(source: shaderSource, options: nil) } catch {
      assertionFailure("The shaders do not compile: \(error)")
      return nil
    }
    let depth = { (on: Bool) -> MTLDepthStencilState? in
      let state = MTLDepthStencilDescriptor()
      state.depthCompareFunction = on ? .lessEqual : .always
      state.isDepthWriteEnabled = on
      return device.makeDepthStencilState(descriptor: state)
    }
    guard let solid = depth(true), let flat = depth(false) else { return nil }
    (self.device, self.queue, self.blank, self.solid, self.flat) = (device, queue, blank, solid, flat)
  }

  /// `samples` is 4 for smooth card edges, and 1 for light over a whole screen.
  func pipeline(_ vertex: String, _ fragment: String, samples: Int) -> MTLRenderPipelineState? {
    let key = "\(fragment) \(samples)"
    if let found = pipelines[key] { return found }
    let description = MTLRenderPipelineDescriptor()
    description.vertexFunction = library.makeFunction(name: vertex)
    description.fragmentFunction = library.makeFunction(name: fragment)
    description.rasterSampleCount = samples
    description.depthAttachmentPixelFormat = .depth32Float
    let color = description.colorAttachments[0]!
    color.pixelFormat = Self.format
    color.isBlendingEnabled = true
    color.sourceRGBBlendFactor = .one
    color.sourceAlphaBlendFactor = .one
    color.destinationRGBBlendFactor = .oneMinusSourceAlpha
    color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
    pipelines[key] = try? device.makeRenderPipelineState(descriptor: description)
    return pipelines[key]
  }

  func mesh(_ key: String, _ make: () -> Mesh) -> (MTLBuffer, Int)? {
    if let found = meshes[key] { return found }
    meshes[key] = make().buffer(device)
    return meshes[key]
  }

  /// The pictures behind a render pass that nobody sees. One of each size is enough.
  func target(_ size: MTLSize, _ format: MTLPixelFormat, samples: Int) -> MTLTexture? {
    let key = "\(size.width) \(size.height) \(format.rawValue) \(samples)"
    if let found = targets[key] { return found }
    let description = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: format, width: size.width, height: size.height, mipmapped: false)
    description.textureType = samples > 1 ? .type2DMultisample : .type2D
    description.sampleCount = samples
    description.usage = .renderTarget
    // Apple graphics keep these in tile memory, so they use no RAM.
    description.storageMode = device.supportsFamily(.apple1) ? .memoryless : .private
    if targets.count > 12 { targets.removeAll() }
    targets[key] = device.makeTexture(descriptor: description)
    return targets[key]
  }

  /// A printed face with smaller copies, so that a small card stays clear.
  func print(_ card: Card, _ style: CardStyle, scale: Double) -> MTLTexture? {
    let (bytes, width, height) = Face(card: card, style: style).pixels(scale: scale)
    return Self.texture(device, width, height, bytes, queue)
  }

  private static func texture(
    _ device: MTLDevice, _ width: Int, _ height: Int, _ bytes: [UInt8],
    _ queue: MTLCommandQueue? = nil
  ) -> MTLTexture? {
    let description = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .rgba8Unorm_srgb, width: width, height: height, mipmapped: queue != nil)
    guard let texture = device.makeTexture(descriptor: description) else { return nil }
    texture.replace(
      region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes,
      bytesPerRow: width * 4)
    if let commands = queue?.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder() {
      blit.generateMipmaps(for: texture)
      blit.endEncoding()
      commands.commit()
    }
    return texture
  }
}
