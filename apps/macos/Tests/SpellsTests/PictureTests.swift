import AppKit
import SpellbookEngine
import Testing

@testable import Spells

let samples: [Card] = [
  card(.skill, .layout, "frontend-design", "Create distinctive, production-grade interfaces."),
  card(.prompt, .bug, "Find the root cause", "This fails: {{problem}}\n\nReproduce it first."),
  card(.combo, .stack, "Ship it", "tdd + Review my change"),
]
func card(_ kind: Kind, _ glyph: Glyph, _ title: String, _ text: String) -> Card {
  Card(
    id: "\(kind):\(title)", kind: kind, side: kind == .prompt ? .prompts : .skills, glyph: glyph,
    title: title, text: text, category: "", favourite: false, usedAt: nil, contents: [],
    locations: [])
}

/// Writes pictures to the folder in PICTURES, so that a person can look at them.
func save(_ image: CGImage, _ name: String) throws {
  guard let folder = ProcessInfo.processInfo.environment["PICTURES"] else { return }
  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
  try png?.write(to: URL(filePath: folder).appending(path: "\(name).png"))
}

/// The share of pixels that hold something, and their mean light.
func ink(_ image: CGImage) throws -> (cover: Double, light: Double) {
  let map = NSBitmapImageRep(cgImage: image)
  let bytes = try #require(map.bitmapData)
  var full = 0, light = 0, count = 0
  for i in stride(from: 0, to: map.bytesPerRow * map.pixelsHigh, by: 4 * 7) {
    count += 1
    if bytes[i + 3] > 8 { full += 1 }
    light += Int(bytes[i]) + Int(bytes[i + 1]) + Int(bytes[i + 2])
  }
  return (Double(full) / Double(count), Double(light) / Double(count * 3))
}

struct PictureTests {
  @Test(arguments: CardStyle.allCases)
  func `a hand of cards is drawn in each style`(style: CardStyle) throws {
    let stage = Stage()
    stage.style = style
    stage.sync(
      samples.enumerated().map { i, card in
        StageCard(card, box: CGRect(x: 60 + i * 230, y: 50, width: 190, height: 266))
      })
    stage.hover(samples[1].id, at: CGPoint(x: 420, y: 120))
    let image = try #require(stage.picture(size: CGSize(width: 780, height: 370), after: 1.6))
    try save(image, "style-\(style)")
    #expect(try ink(image).cover > 0.4)
  }

  @Test(arguments: CardStyle.allCases)
  func `a cast lights the screen and then ends`(style: CardStyle) throws {
    let overlay = Overlay()
    overlay.prepare([samples[0]], style)
    let size = CGSize(width: 1000, height: 760)
    let drag = try #require(overlay.picture(size: size, dragging: 1, after: 0))
    try save(drag, "drag-\(style)")
    let burst = try #require(overlay.picture(size: size, dragging: 0, after: 0.9))
    try save(burst, "cast-\(style)")
    #expect(try ink(burst).cover > ink(drag).cover)
    let end = try #require(overlay.picture(size: size, dragging: 5, after: 0))
    #expect(try ink(end).cover == 0)
  }

  @Test func `reduced motion shows a circle and no sparks`() throws {
    let overlay = Overlay()
    overlay.prepare([samples[0]], .ticket, reduced: true)
    _ = overlay.picture(size: CGSize(width: 400, height: 400), dragging: 0.5, after: 0)
    #expect(!overlay.world.sparks.busy)
    #expect(overlay.world.cards.isEmpty)
  }

  @Test func `a drag picture has a clear border`() throws {
    let photo = try #require(
      Stage.photo(samples, .trading, size: CGSize(width: 210, height: 260), cardWidth: 132))
    let image = try #require(photo.cgImage(forProposedRect: nil, context: nil, hints: nil))
    try save(image, "photo")
    let map = NSBitmapImageRep(cgImage: image)
    #expect(map.colorAt(x: 0, y: 0)?.alphaComponent == 0)
    #expect(try ink(image).cover > 0.3)
  }

  @Test func `springs reach their goal at any frame rate`() {
    for rate in [Float(10), 60, 120] {
      var spring = Spring()
      spring.goal = 100
      for _ in 0..<Int(rate * 2) { spring.step(1 / rate, stiffness: 340, damping: 27) }
      #expect(abs(spring.value - 100) < 0.1)
    }
  }

  @Test func `every subject has a picture on this system`() {
    let all: [Glyph] = [
      .accessibility, .bug, .shield, .scissors, .film, .cube, .gauge, .flask, .list, .branch,
      .search, .layout, .palette, .mail, .megaphone, .pen, .database, .cloud, .chart, .book, .map,
      .wand, .chat, .stack,
    ]
    for glyph in all {
      #expect(
        NSImage(systemSymbolName: glyph.symbol, accessibilityDescription: nil) != nil,
        "\(glyph.symbol)")
    }
  }
}
