import AppKit
import Metal
import QuartzCore

/// Something that moves in a `World`.
protocol Scene: AnyObject {
  var world: World { get }
  /// Runs when something changed and the scene must draw again.
  var wake: () -> Void { get set }
  /// Moves everything. Returns true while something still moves.
  func step(_ dt: Float) -> Bool
}

/// Shows a scene. It draws only while something moves, and never takes the mouse.
final class SpellView: NSView {
  let scene: Scene
  private let metal = CAMetalLayer()
  private var link: CADisplayLink?
  private var last = 0.0
  private var slow = (frames: 0, time: -0.5)
  private var detail: CGFloat = 2

  init(_ scene: Scene) {
    self.scene = scene
    super.init(frame: .zero)
    metal.device = GPU.shared?.device
    metal.pixelFormat = GPU.format
    metal.isOpaque = false
    // The desktop or the window shows through.
    metal.backgroundColor = nil
    layer = metal
    wantsLayer = true
    scene.wake = { [weak self] in self?.wake() }
    setAccessibilityElement(false)
  }
  required init?(coder: NSCoder) { fatalError("not in a storyboard") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func layout() {
    super.layout()
    resize()
  }
  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    resize()
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    link?.invalidate()
    link = nil
    guard window != nil else { return }
    link = displayLink(target: self, selector: #selector(tick))
    link?.add(to: .main, forMode: .common)
    resize()
  }

  private var scale: CGFloat { min(window?.backingScaleFactor ?? 2, detail) }

  private func resize() {
    guard bounds.width > 0, bounds.height > 0 else { return }
    metal.contentsScale = scale
    metal.drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    scene.world.resize(bounds.width, bounds.height)
    wake()
  }

  private func wake() {
    guard let link, link.isPaused || last == 0 else { return }
    last = CACurrentMediaTime()
    slow = (0, -0.5)
    link.isPaused = false
  }

  @objc private func tick() {
    let now = CACurrentMediaTime()
    // A long limit keeps the right speed on a slow computer.
    let dt = min(max(now - last, 0), 0.4)
    last = now
    measure(dt)
    let moving = scene.step(Float(dt))
    scene.world.sparks.advance(Float(dt))
    draw()
    if !moving, !scene.world.sparks.busy { link?.isPaused = true }
  }

  private func draw() {
    guard metal.drawableSize.width > 1, let drawable = metal.nextDrawable(),
      let commands = GPU.shared?.queue.makeCommandBuffer()
    else { return }
    scene.world.draw(into: drawable.texture, scale: Float(scale), commands)
    commands.present(drawable)
    commands.commit()
  }

  /// A slow computer gets fewer pixels. The first half second loads the shaders.
  private func measure(_ dt: Double) {
    slow.time += dt
    guard slow.time > 0, detail > 1 else { return }
    slow.frames += 1
    guard slow.time > 1 else { return }
    if Double(slow.frames) / slow.time < 24 {
      detail = 1
      resize()
    }
    slow = (0, 0)
  }
}
