import AVFoundation

/// Quiet sounds made in code, so there are no audio files.
public final class Sound {
  public var on = true
  private static let rate = 44_100.0
  private var engine: AVAudioEngine?
  private let player = AVAudioPlayerNode()

  public init() {}

  /// The introduction opens: air rises, then a chord of bells.
  public func intro() {
    play(3.2) {
      $0.hiss(0, 1.4, from: 250, to: 3800, level: 0.24)
      for (i, note) in [262.0, 392, 523, 659, 784, 1047, 1319].enumerated() {
        $0.bell(0.5 + Double(i) * 0.11, note, 2, level: 0.08)
      }
      $0.thump(1.3, 65, level: 0.3)
    }
  }

  /// A card leaves the hand.
  func lift() { play(0.2) { $0.hiss(0, 0.14, from: 1400, to: 3200, level: 0.16) } }

  /// A card joins a stack.
  func join() {
    play(0.8) {
      $0.hiss(0, 0.07, from: 900, to: 500, level: 0.3)
      $0.bell(0.03, 659, 0.5, level: 0.1)
      $0.bell(0.09, 988, 0.6, level: 0.08)
    }
  }

  /// The times match the light of the fireworks.
  func cast(_ look: Look) {
    play(3) { score in
      let start = Double(look.impact)
      switch look.cast {
      case .tear: score.crackle(0, 0.18, 34, level: 0.5)
      case .punch: score.thump(start, 190, level: 0.3)
      case .embers: score.hiss(0, 0.95, from: 500, to: 1500, level: 0.3)
      case .sweep, .flip: score.hiss(0, 0.5, from: 700, to: 3600, level: 0.22)
      }
      for (i, note) in [523.0, 659, 784, 1047, 1319].enumerated() {
        score.bell(start + Double(i) * 0.055, note, 1.3, level: 0.09)
      }
      for i in 0..<3 {
        let burst = start + Double(i) * 0.36 + 0.34
        score.thump(burst, 85, level: 0.34 + Double(i) * 0.08)
        score.hiss(burst, 0.5, from: 1800, to: 300, level: 0.2)
        score.crackle(burst + 0.45, 0.55, 22, level: 0.22)
      }
    }
  }

  private func play(_ seconds: Double, _ write: @escaping @Sendable (inout Score) -> Void) {
    guard on else { return }
    Task {
      let samples = await Self.render(seconds, write)
      guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 1),
        let buffer = AVAudioPCMBuffer(
          pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
        let data = buffer.floatChannelData
      else { return }
      buffer.frameLength = buffer.frameCapacity
      for (i, sample) in samples.enumerated() { data[0][i] = sample }
      do {
        if engine == nil {
          let engine = AVAudioEngine()
          engine.attach(player)
          engine.connect(player, to: engine.mainMixerNode, format: format)
          self.engine = engine
        }
        if engine?.isRunning == false { try engine?.start() }
        // Stop drops the sound that still plays.
        player.stop()
        player.play()
        await player.scheduleBuffer(buffer)
      } catch {
        // A spell without sound is still a spell.
        on = false
      }
    }
  }

  @concurrent private nonisolated static func render(
    _ seconds: Double, _ write: @Sendable (inout Score) -> Void
  ) async -> [Float] {
    var score = Score(rate: 44_100, seconds: seconds)
    write(&score)
    return score.samples.map { $0 * 0.3 }
  }
}

/// Adds simple sounds to a list of samples.
nonisolated struct Score {
  let rate: Double
  private(set) var samples: [Float]

  init(rate: Double, seconds: Double) {
    self.rate = rate
    samples = [Float](repeating: 0, count: Int(rate * seconds))
  }

  private mutating func add(_ at: Double, _ length: Double, _ wave: (Double) -> Double) {
    let start = Int(at * rate)
    for i in 0..<Int(length * rate) where start + i < samples.count {
      samples[start + i] += Float(wave(Double(i) / rate))
    }
  }

  /// Rises to 1, then falls until `length`.
  private func envelope(_ t: Double, attack: Double, length: Double) -> Double {
    if t < attack { return pow(1e-4, 1 - t / attack) }
    return pow(1e-4, (t - attack) / max(length - attack, 1e-4))
  }

  mutating func hiss(_ at: Double, _ length: Double, from: Double, to: Double, level: Double) {
    // Noise through a filter that lets one moving pitch pass.
    var low = 0.0, band = 0.0
    let rate = rate, shape = envelope
    add(at, length) { t in
      let pitch = from * pow(to / from, t / length)
      let f = 2 * sin(.pi * min(pitch, rate / 7) / rate)
      low += f * band
      band += f * (Double.random(in: -1...1) - low - 1.25 * band)
      return band * level * shape(t, length * 0.15, length)
    }
  }

  mutating func bell(_ at: Double, _ note: Double, _ length: Double, level: Double) {
    // Two tones that are not in tune with each other sound like metal.
    let shape = envelope
    for (ratio, part) in [(1.0, 1.0), (2.76, 0.3)] {
      add(at, length * part) { t in
        sin(2 * .pi * note * ratio * t) * level * part * shape(t, 0.004, length * part)
      }
    }
  }

  mutating func thump(_ at: Double, _ note: Double, level: Double) {
    var phase = 0.0
    let rate = rate, shape = envelope
    add(at, 0.4) { t in
      phase += 2 * .pi * note * pow(0.45, min(t / 0.3, 1)) / rate
      return sin(phase) * level * shape(t, 0.006, 0.4)
    }
  }

  mutating func crackle(_ at: Double, _ length: Double, _ count: Int, level: Double) {
    for _ in 0..<count {
      hiss(
        at + .random(in: 0...length), 0.018, from: .random(in: 2500...5500), to: 1500,
        level: level * .random(in: 0...1) + 0.01)
    }
  }
}
