import type { CardStyle } from "./styles";

/** Quiet sounds made in code, so there are no audio files. */
export class Sound {
  on = true;
  private context?: AudioContext;
  private out?: GainNode;
  private noise?: AudioBuffer;

  /** The introduction opens: air rises, then a chord of bells. */
  intro() {
    this.play((t) => {
      this.hiss(t, 1.4, 250, 3800, 0.24);
      for (const [i, note] of [262, 392, 523, 659, 784, 1047, 1319].entries())
        this.bell(t + 0.5 + i * 0.11, note, 2, 0.08);
      this.thump(t + 1.3, 65, 0.3);
    });
  }

  /** A card leaves the hand. */
  lift() {
    this.play((t) => this.hiss(t, 0.14, 1400, 3200, 0.16));
  }

  /** A card joins a stack. */
  join() {
    this.play((t) => {
      this.hiss(t, 0.07, 900, 500, 0.3);
      this.bell(t + 0.03, 659, 0.5, 0.1);
      this.bell(t + 0.09, 988, 0.6, 0.08);
    });
  }

  /** The times match the light in `castSpell`. */
  cast(style: CardStyle) {
    this.play((t) => {
      const start = t + style.impact;
      if (style.cast === "tear") this.crackle(t, 0.18, 34, 0.5);
      else if (style.cast === "punch") this.thump(start, 190, 0.3);
      else if (style.cast === "embers") this.hiss(t, 0.95, 500, 1500, 0.3);
      else this.hiss(t, 0.5, 700, 3600, 0.22);
      for (const [i, note] of [523, 659, 784, 1047, 1319].entries())
        this.bell(start + i * 0.055, note, 1.3, 0.09);
      for (const i of [0, 1, 2]) {
        const burst = start + i * 0.36 + 0.34;
        this.thump(burst, 85, 0.34 + i * 0.08);
        this.hiss(burst, 0.5, 1800, 300, 0.2);
        this.crackle(burst + 0.45, 0.55, 22, 0.22);
      }
    });
  }

  private play(score: (now: number) => void) {
    if (!this.on) return;
    try {
      if (!this.context) {
        this.context = new AudioContext();
        this.out = this.context.createGain();
        this.out.gain.value = 0.3;
        this.out.connect(this.context.destination);
        const { sampleRate } = this.context;
        this.noise = this.context.createBuffer(1, sampleRate * 2, sampleRate);
        const samples = this.noise.getChannelData(0);
        for (let i = 0; i < samples.length; i++)
          samples[i] = Math.random() * 2 - 1;
      }
      this.context.resume();
      score(this.context.currentTime + 0.01);
    } catch (error) {
      // A spell without sound is still a spell.
      console.warn("Sound is not available", error);
      this.on = false;
    }
  }

  private envelope(at: number, attack: number, length: number, level: number) {
    const gain = (this.context as AudioContext).createGain();
    gain.gain.setValueAtTime(0.0001, at);
    gain.gain.exponentialRampToValueAtTime(level, at + attack);
    gain.gain.exponentialRampToValueAtTime(0.0001, at + length);
    gain.connect(this.out as GainNode);
    return gain;
  }

  private hiss(
    at: number,
    length: number,
    from: number,
    to: number,
    level: number,
  ) {
    const context = this.context as AudioContext;
    const source = context.createBufferSource();
    source.buffer = this.noise as AudioBuffer;
    const filter = context.createBiquadFilter();
    filter.type = "bandpass";
    filter.Q.value = 0.8;
    filter.frequency.setValueAtTime(from, at);
    filter.frequency.exponentialRampToValueAtTime(to, at + length);
    source
      .connect(filter)
      .connect(this.envelope(at, length * 0.15, length, level));
    source.start(at, Math.random());
    source.stop(at + length);
  }

  private bell(at: number, note: number, length: number, level: number) {
    // Two tones that are not in tune with each other sound like metal.
    for (const [ratio, part] of [
      [1, 1],
      [2.76, 0.3],
    ] as const) {
      const tone = (this.context as AudioContext).createOscillator();
      tone.frequency.value = note * ratio;
      tone.connect(this.envelope(at, 0.004, length * part, level * part));
      tone.start(at);
      tone.stop(at + length);
    }
  }

  private thump(at: number, note: number, level: number) {
    const tone = (this.context as AudioContext).createOscillator();
    tone.frequency.setValueAtTime(note, at);
    tone.frequency.exponentialRampToValueAtTime(note * 0.45, at + 0.3);
    tone.connect(this.envelope(at, 0.006, 0.4, level));
    tone.start(at);
    tone.stop(at + 0.4);
  }

  private crackle(at: number, length: number, count: number, level: number) {
    for (let i = 0; i < count; i++)
      this.hiss(
        at + Math.random() * length,
        0.018,
        2500 + Math.random() * 3000,
        1500,
        level * Math.random() + 0.01,
      );
  }
}
