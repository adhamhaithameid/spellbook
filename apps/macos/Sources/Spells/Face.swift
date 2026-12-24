import AppKit
import SpellbookEngine

extension Glyph {
  /// The macOS picture of a subject.
  public nonisolated var symbol: String {
    switch self {
    case .accessibility: "figure.arms.open"
    case .bug: "ladybug.fill"
    case .shield: "lock.shield.fill"
    case .scissors: "scissors"
    case .film: "film.fill"
    case .cube: "cube.fill"
    case .gauge: "gauge.with.needle.fill"
    case .flask: "testtube.2"
    case .list: "checklist"
    case .branch: "arrow.triangle.branch"
    case .search: "magnifyingglass"
    case .layout: "macwindow"
    case .palette: "paintpalette.fill"
    case .mail: "envelope.fill"
    case .megaphone: "megaphone.fill"
    case .pen: "pencil.and.outline"
    case .database: "cylinder.split.1x2.fill"
    case .cloud: "cloud.fill"
    case .chart: "chart.bar.fill"
    case .book: "book.fill"
    case .map: "map.fill"
    case .wand: "wand.and.stars"
    case .chat: "text.bubble.fill"
    case .stack: "square.stack.3d.up.fill"
    }
  }
}

extension Kind {
  /// The colour of the printed stock.
  nonisolated var stock: Ink {
    switch self {
    case .skill: 0x1f4e5f
    case .prompt: 0xb3472e
    case .combo: 0x38543a
    }
  }
}

/// The printed face of a card, 600 by 840 units from the top left.
/// The alpha of the picture marks the metal foil.
struct Face {
  static let width = 600.0
  static let height = 840.0

  let card: Card
  let style: CardStyle

  /// Red, green, blue and foil, 8 bits each.
  func pixels(scale: Double) -> (bytes: [UInt8], width: Int, height: Int) {
    let w = Int(Self.width * scale), h = Int(Self.height * scale)
    var print = [UInt8](repeating: 255, count: w * h * 4)
    var mask = [UInt8](repeating: 0, count: w * h * 4)
    draw(into: &print, w, h, scale) { self.paint() }
    draw(into: &mask, w, h, scale) { self.foil() }
    let grain = Double(style.look.grain)
    var seed: UInt32 = 7
    for i in stride(from: 0, to: print.count, by: 4) {
      // Fine grain keeps flat paper from looking like plastic.
      seed = seed &* 1_664_525 &+ 1_013_904_223
      let noise = (Double(seed >> 16) / 65535 - 0.5) * grain
      for c in 0..<3 { print[i + c] = UInt8(min(max(Double(print[i + c]) + noise, 0), 255)) }
      print[i + 3] = mask[i]
    }
    return (print, w, h)
  }

  private func draw(
    into bytes: inout [UInt8], _ w: Int, _ h: Int, _ scale: Double, _ body: () -> Void
  ) {
    bytes.withUnsafeMutableBytes { buffer in
      guard
        let context = CGContext(
          data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
          space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return }
      context.clear(CGRect(x: 0, y: 0, width: w, height: h))
      context.translateBy(x: 0, y: CGFloat(h))
      context.scaleBy(x: scale, y: -scale)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
      body()
      NSGraphicsContext.restoreGraphicsState()
    }
  }

  // MARK: The five styles

  private func paint() {
    let (w, h) = (Self.width, Self.height)
    switch style {
    case .ticket:
      fill(card.kind.stock, 0, 0, w, h * 0.77)
      fill(0xf3ecdf, 0, h * 0.77, w, h * 0.23)
      title(CGRect(x: 40, y: 34, width: w - 76, height: 184), .condensed, 84, 0xf3ecdf)
      symbol(0xf3ecdf, x: w / 2, y: h * 0.505, size: 250)
      text(CGRect(x: 40, y: h * 0.77 + 28, width: w - 76, height: 128), .condensed, 50, 0x23201b)
    case .trading:
      fill(0xf3ecdf, 0, 0, w, h)
      card.kind.stock.set()
      art.fill()
      symbol(0xf3ecdf, x: w / 2, y: 26 + h * 0.26, size: 240)
      let used = title(
        CGRect(x: 36, y: h * 0.52 + 50, width: w - 68, height: 150), .condensed, 74, 0x23201b)
      let top = h * 0.52 + 60 + used
      text(CGRect(x: 36, y: top, width: w - 68, height: h - top - 22), .condensed, 48, 0x575047)
    case .arcane:
      fill(0xdcc79c, 0, 0, w, h)
      line(0x5b4425, 34, width: 3)
      let used = title(
        CGRect(x: 58, y: 62, width: w - 116, height: 164), .serif, 68, 0x33230f, centred: true)
      symbol(0x6b3318, x: w / 2, y: 62 + used + 124, size: 190)
      let top = 62 + used + 244
      text(
        CGRect(x: 58, y: top, width: w - 116, height: h - top - 60), .serif, 46, 0x4b3820,
        centred: true)
    case .tarot:
      fill(0xefe6d2, 0, 0, w, h)
      let numeral = [Kind.skill: "I", .prompt: "II", .combo: "III"][card.kind] ?? ""
      write(
        numeral, CGRect(x: 60, y: 54, width: w - 120, height: 84), .didot, 66, 0x26343d,
        centred: true)
      symbol(0x26343d, x: w / 2, y: h * 0.44, size: 300)
      title(
        CGRect(x: 66, y: h - 226, width: w - 132, height: 160), .didot, 64, 0x26343d, centred: true)
    case .desk:
      fill(0xf7f3e8, 0, 0, w, h)
      fill(0xc0392b, 0, 148, w, 4)
      for y in stride(from: 212.0, to: h - 20, by: 60) { fill(0x8fb3c6, 0, y, w, 3) }
      title(CGRect(x: 36, y: 20, width: w - 160, height: 122), .typewriter, 56, 0x26231d)
      symbol(0x26231d, x: w - 72, y: 76, size: 76)
      text(
        CGRect(x: 36, y: 157, width: w - 66, height: 600), .typewriter, 46, 0x26231d, leading: 60)
    }
  }

  private func foil() {
    let (w, h) = (Self.width, Self.height)
    switch style {
    case .ticket: symbol(0xffffff, x: w / 2, y: h * 0.505, size: 250)
    case .trading:
      NSColor.white.set()
      let frame = art
      frame.lineWidth = 8
      frame.stroke()
      symbol(0xffffff, x: w / 2, y: 26 + h * 0.26, size: 240)
    case .tarot:
      line(0xffffff, 30, width: 9)
      line(0xffffff, 46, width: 3)
    case .arcane, .desk: break
    }
  }

  private var art: NSBezierPath {
    let box = NSRect(x: 26, y: 26, width: Self.width - 52, height: Self.height * 0.52)
    return NSBezierPath(roundedRect: box, xRadius: 22, yRadius: 22)
  }

  // MARK: Drawing

  private enum Family { case condensed, serif, didot, typewriter }

  private func font(_ family: Family, _ size: Double, bold: Bool) -> NSFont {
    let name =
      switch family {
      case .condensed: bold ? "AvenirNextCondensed-Bold" : "AvenirNextCondensed-Medium"
      case .didot: "Didot-Bold"
      case .typewriter: bold ? "AmericanTypewriter-Semibold" : "AmericanTypewriter"
      case .serif: ""
      }
    let system = NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    if family == .serif, let serif = system.fontDescriptor.withDesign(.serif) {
      return NSFont(descriptor: serif, size: size) ?? system
    }
    return NSFont(name: name, size: size) ?? system
  }

  /// Writes the title as large as possible. A long name gets smaller type and more lines.
  @discardableResult
  private func title(
    _ box: CGRect, _ family: Family, _ largest: Double, _ color: Ink, centred: Bool = false
  ) -> Double {
    // A skill name such as `frontend-design` can break after its hyphen.
    let title = card.title.replacing("-", with: "-\u{200B}")
    var size = largest
    while size > 44 {
      let font = font(family, size, bold: true)
      let widest =
        title.split(whereSeparator: { $0 == " " || $0 == "\u{200B}" })
        .map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
      if widest <= box.width, height(title, box.width, font, size * 0.98) <= box.height { break }
      size -= 4
    }
    return write(title, box, family, size, color, bold: true, centred: centred, leading: size * 0.98)
  }

  private func text(
    _ box: CGRect, _ family: Family, _ size: Double, _ color: Ink, centred: Bool = false,
    leading: Double? = nil
  ) {
    // A card shows the start of a text only. Long prompts would slow the layout down.
    let start = String(card.text.prefix(500)).replacing(/\s+/, with: " ")
    write(start, box, family, size, color, centred: centred, leading: leading ?? size * 1.08)
  }

  private func height(_ text: String, _ width: Double, _ font: NSFont, _ leading: Double) -> Double {
    attributed(text, font, 0x000000, centred: false, leading: leading)
      .boundingRect(
        with: CGSize(width: width, height: 9999), options: .usesLineFragmentOrigin
      ).height
  }

  private func attributed(
    _ text: String, _ font: NSFont, _ color: Ink, centred: Bool, leading: Double?
  ) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = centred ? .center : .natural
    if let leading {
      paragraph.minimumLineHeight = leading
      paragraph.maximumLineHeight = leading
    }
    return NSAttributedString(
      string: text,
      attributes: [
        .font: font, .paragraphStyle: paragraph,
        .foregroundColor: NSColor(cgColor: color.cg) ?? .black,
      ])
  }

  @discardableResult
  private func write(
    _ string: String, _ box: CGRect, _ family: Family, _ size: Double, _ color: Ink,
    bold: Bool = false, centred: Bool = false, leading: Double? = nil
  ) -> Double {
    let font = font(family, size, bold: bold)
    let text = attributed(string, font, color, centred: centred, leading: leading)
    // Whole lines only, so that no line is cut in half.
    let line = leading ?? Double(font.ascender - font.descender)
    let room = max((box.height / line).rounded(.down), 1) * line + 1
    text.draw(
      with: CGRect(x: box.minX, y: box.minY, width: box.width, height: room),
      options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    return min(height(string, box.width, font, line), room)
  }

  private func fill(_ color: Ink, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
    color.set()
    NSRect(x: x, y: y, width: w, height: h).fill()
  }

  private func line(_ color: Ink, _ inset: Double, width: Double) {
    color.set()
    let path = NSBezierPath(
      rect: NSRect(x: 0, y: 0, width: Self.width, height: Self.height)
        .insetBy(dx: inset, dy: inset))
    path.lineWidth = width
    path.stroke()
  }

  private func symbol(_ color: Ink, x: Double, y: Double, size: Double) {
    let shape = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
      .applying(.init(paletteColors: [NSColor(cgColor: color.cg) ?? .black]))
    guard
      let image = NSImage(systemSymbolName: card.glyph.symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(shape)
    else { return }
    let scale = size / max(image.size.width, image.size.height)
    let (w, h) = (image.size.width * scale, image.size.height * scale)
    image.draw(
      in: NSRect(x: x - w / 2, y: y - h / 2, width: w, height: h), from: .zero,
      operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
  }
}

extension Ink {
  fileprivate func set() { NSColor(cgColor: cg)?.set() }
}
