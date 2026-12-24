import SpellbookEngine

/// The size of a card in its own space.
nonisolated enum CardSize {
  static let width: Float = 1.5
  static let height: Float = 2.1
  /// The height of a ticket's tear line, from the centre of the card.
  static let tear = height / 2 - height * 0.77
}

/// How a style looks and what a card of that style does when it is cast.
public nonisolated struct Look: Sendable {
  enum Outline { case card, ticket, index }
  enum Join { case none, ribbon, clip }
  enum Move { case embers, sweep, flip, punch, tear }

  public let name: String
  public let idea: String
  let sun: (color: Ink, key: Float, fill: Float)
  let depth: Float
  let edge: (color: Ink, metal: Float)
  let back: Ink
  let roughness: Float
  let coat: Float
  /// Colour, iridescence and own light of the metal foil.
  let foil: (color: Ink, film: Float, light: Float)
  let outline: Outline
  let join: Join
  let wax: Bool
  let cast: Move
  let spring: (stiffness: Float, damping: Float)
  /// How strong the paper grain is.
  let grain: Float
  /// Colours of sparks and fireworks, main colour first.
  let sparks: [Ink]
  /// The circle of light under a card: its corners and its colour.
  let ring: (corners: Float, color: Ink)
  /// Seconds between the drop and the first firework.
  let impact: Float
}

nonisolated extension CardStyle: CaseIterable {
  public static let allCases: [CardStyle] = [.ticket, .trading, .arcane, .tarot, .desk]

  public var look: Look {
    switch self {
    case .ticket: .ticket
    case .trading: .trading
    case .arcane: .arcane
    case .tarot: .tarot
    case .desk: .desk
    }
  }
}

nonisolated extension Look {
  static let ticket = Look(
    name: "Spell ticket", idea: "Tear the stub to cast.",
    sun: (0xfff6e8, 2.6, 0.55), depth: 0.04, edge: (0xf3ecdf, 0), back: 0x23302f,
    roughness: 0.5, coat: 0.5, foil: (0xf2d9a6, 0.45, 0.16), outline: .ticket, join: .clip,
    wax: false, cast: .tear, spring: (260, 24), grain: 8,
    sparks: [0xffcf5c, 0xff8a4c, 0xfff3d1, 0x4fb8a8], ring: (4, 0xffcf5c), impact: 0.16)

  static let trading = Look(
    name: "Trading card", idea: "Thick stock with holographic foil.",
    sun: (0xfff6e8, 2.6, 0.55), depth: 0.05, edge: (0xf3ecdf, 0), back: 0x23302f,
    roughness: 0.42, coat: 0.8, foil: (0xffffff, 0.9, 0.06), outline: .card, join: .none,
    wax: false, cast: .sweep, spring: (260, 24), grain: 8,
    sparks: [0x58d6c9, 0xffd166, 0xff7a59, 0xf4f1ea], ring: (6, 0x58d6c9), impact: 0.3)

  static let arcane = Look(
    name: "Arcane", idea: "Old paper and wax that burn to embers.",
    sun: (0xffe4bf, 2.7, 0.5), depth: 0.02, edge: (0xb69a6b, 0), back: 0x4a2f1d,
    roughness: 0.92, coat: 0, foil: (0xffffff, 0, 0), outline: .card, join: .ribbon,
    wax: true, cast: .embers, spring: (170, 19), grain: 26,
    sparks: [0xff9a3c, 0xffd98a, 0xff5a1f, 0xfff1cf], ring: (3, 0xff9a3c), impact: 0.15)

  static let tarot = Look(
    name: "Tarot", idea: "A gold frame and one emblem. It turns to cast.",
    sun: (0xfff3df, 2.8, 0.5), depth: 0.028, edge: (0xc9a45c, 1), back: 0x7c2a22,
    roughness: 0.7, coat: 0.15, foil: (0xd8b25f, 0, 0.08), outline: .card, join: .none,
    wax: false, cast: .flip, spring: (150, 22), grain: 12,
    sparks: [0xf0cf7a, 0xfdf6e3, 0x6fb7d6, 0xd8a03c], ring: (12, 0xf0cf7a), impact: 0.5)

  static let desk = Look(
    name: "Paper desk", idea: "Index cards, a clip and a ticket punch.",
    sun: (0xffffff, 2.4, 0.65), depth: 0.012, edge: (0xf7f3e8, 0), back: 0xefe9da,
    roughness: 0.95, coat: 0, foil: (0xffffff, 0, 0), outline: .index, join: .clip,
    wax: false, cast: .punch, spring: (340, 27), grain: 9,
    sparks: [0xe5533d, 0x2f8fc4, 0xf2b632, 0x3f9b62], ring: (0, 0xf2b632), impact: 0.09)
}
