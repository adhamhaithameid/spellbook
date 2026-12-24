// swift-tools-version: 6.2
// Run Scripts/engine.sh first. It writes the Generated folder.
import PackageDescription

// Views and Metal work belong to the main thread.
let ui: [SwiftSetting] = [
  .defaultIsolation(MainActor.self),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]

let package = Package(
  name: "Spellbook",
  platforms: [.macOS(.v14)],
  products: [.executable(name: "Spellbook", targets: ["Spellbook"])],
  targets: [
    // The Rust engine: a static library and its generated interface.
    .target(
      name: "spellbook_engineFFI", path: "Generated/EngineFFI",
      linkerSettings: [
        .unsafeFlags(["-LGenerated/lib"]), .linkedLibrary("spellbook_engine"),
        .linkedFramework("Security"), .linkedFramework("CoreServices"),
      ]),
    .target(
      name: "SpellbookEngine", dependencies: ["spellbook_engineFFI"], path: "Generated/Engine",
      swiftSettings: [.swiftLanguageMode(.v5)]),
    // 3D cards, light and sound.
    .target(name: "Spells", dependencies: ["SpellbookEngine"], swiftSettings: ui),
    // Windows and views.
    .target(
      name: "SpellbookApp", dependencies: ["Spells", "SpellbookEngine"], path: "Sources/App",
      swiftSettings: ui),
    .executableTarget(name: "Spellbook", dependencies: ["SpellbookApp"], swiftSettings: ui),
    .testTarget(name: "SpellsTests", dependencies: ["Spells"], swiftSettings: ui),
    .testTarget(name: "AppTests", dependencies: ["SpellbookApp"], swiftSettings: ui),
  ]
)
