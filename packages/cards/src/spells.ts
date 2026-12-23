import * as THREE from "three";
import { LOOK, type Particles } from "./particles";
import type { CardStyle } from "./styles";

const random = (from: number, to: number) => from + Math.random() * (to - from);
const cache = new Map<string, THREE.Color>();

/** Particles are drawn without colour management, so keep the CSS value as it is. */
function raw(hex: string) {
  let color = cache.get(hex);
  if (!color) {
    color = new THREE.Color().setStyle(hex, THREE.LinearSRGBColorSpace);
    cache.set(hex, color);
  }
  return color;
}
const pick = (style: CardStyle) =>
  raw(style.sparks[Math.floor(Math.random() * style.sparks.length)] as string);

/** Even directions on a ball, so that a firework opens in three dimensions. */
function ball(i: number, count: number): [number, number, number] {
  const y = 1 - (2 * (i + 0.5)) / count;
  const r = Math.sqrt(1 - y * y);
  const a = i * 2.399963;
  return [Math.cos(a) * r, y, Math.sin(a) * r];
}

interface Shell {
  x: number;
  y: number;
  delay: number;
  power: number;
  colors: [THREE.Color, THREE.Color];
  willow?: boolean;
}

function shell(fx: Particles, s: Shell) {
  const count = Math.round(70 * Math.min(s.power, 1.3));
  const life = s.willow ? 1.7 : 1.05;
  fx.emit({
    x: s.x,
    y: s.y,
    color: s.colors[0],
    size: 230 * s.power,
    life: 0.4,
    delay: s.delay,
    look: LOOK.glow,
  });
  for (let i = 0; i < count; i++) {
    const [x, y, z] = ball(i, count);
    const inner = i % 3 === 0;
    const speed = (inner ? 230 : 420) * s.power * random(0.88, 1.1);
    const color = s.colors[inner ? 1 : 0];
    // Later particles on the same path are the tail of the first one.
    const tail = s.willow ? 9 : 6;
    for (let j = 0; j < tail; j++)
      fx.emit({
        x: s.x,
        y: s.y,
        vx: x * speed,
        vy: y * speed,
        vz: z * speed,
        color,
        size: (j === 0 ? 11 : 8 - j * 0.6) * Math.min(s.power, 1.2),
        life: life * random(0.75, 1) * (1 - j * 0.05),
        delay: s.delay + j * 0.02,
        drag: s.willow ? 2.4 : 3.1,
        gravity: s.willow ? 210 : 130,
      });
  }
  // Crackle: small stars that open after the main burst.
  for (let i = 0; i < 26; i++) {
    const [x, y] = ball(i, 26);
    const r = 125 * s.power * random(0.5, 1.15);
    fx.emit({
      x: s.x + x * r,
      y: s.y + y * r - 14,
      vy: -20,
      color: s.colors[1],
      size: random(16, 34),
      life: random(0.18, 0.34),
      delay: s.delay + random(0.45, 1),
      look: LOOK.glint,
    });
  }
}

function rocket(
  fx: Particles,
  from: [number, number],
  to: [number, number],
  delay: number,
  flight: number,
  color: THREE.Color,
) {
  const steps = 26;
  for (let i = 0; i < steps; i++) {
    const t = i / steps;
    // Fast at the start, slow at the top.
    const e = 1 - (1 - t) ** 2;
    fx.emit({
      x: from[0] + (to[0] - from[0]) * e + random(-1, 1),
      y: from[1] + (to[1] - from[1]) * e,
      vx: random(-14, 14),
      vy: random(-50, -10),
      color,
      size: 9,
      life: random(0.25, 0.45),
      delay: delay + t * flight,
      gravity: 60,
    });
  }
}

export interface Spot {
  x: number;
  y: number;
  /** Highest point that is still visible. */
  top: number;
  /** Card width in pixels. */
  width: number;
}

/** The full spell of a style: what the card gives off, then the fireworks. */
export function castSpell(
  fx: Particles,
  style: CardStyle,
  at: Spot,
  /** Seconds until the light starts. */
  start = style.impact,
) {
  const s = at.width / 132;
  const colors = style.sparks.map(raw) as [
    THREE.Color,
    THREE.Color,
    ...THREE.Color[],
  ];
  const color = (i: number) => colors[i % colors.length] as THREE.Color;

  // The flash at the card.
  fx.emit({
    ...at,
    color: color(0),
    size: 300 * s,
    life: 0.55,
    delay: start,
    look: LOOK.glow,
  });
  for (let i = 0; i < 90; i++) {
    const a = random(0, Math.PI * 2);
    const speed = random(90, 520) * s;
    for (let j = 0; j < 4; j++)
      fx.emit({
        x: at.x + Math.cos(a) * 30 * s,
        y: at.y + Math.sin(a) * 42 * s,
        vx: Math.cos(a) * speed,
        vy: Math.sin(a) * speed + 60,
        vz: random(-80, 160),
        color: pick(style),
        size: 9 - j * 1.5,
        life: random(0.4, 0.9),
        delay: start + j * 0.016,
        drag: 3.2,
        gravity: 240,
      });
  }

  if (style.cast === "embers")
    for (let i = 0; i < 260; i++)
      fx.emit({
        x: at.x + random(-62, 62) * s,
        y: at.y + random(-86, 86) * s,
        vx: random(-30, 30),
        vy: random(60, 300) * s,
        vz: random(-20, 90),
        color: pick(style),
        size: random(5, 15),
        life: random(0.7, 1.9),
        delay: random(0, 0.8),
        look: LOOK.ember,
        drag: 0.9,
        gravity: -30,
      });
  if (style.cast === "tear" || style.cast === "punch")
    for (let i = 0; i < 130; i++) {
      const a = random(0.15, 0.85) * Math.PI;
      const speed = random(160, 620) * s;
      fx.emit({
        x: at.x + random(-50, 50) * s,
        y: at.y - 40 * s,
        vx: Math.cos(a) * speed,
        vy: Math.sin(a) * speed,
        vz: random(-120, 160),
        color: pick(style),
        size: random(9, 17),
        life: random(1.3, 2.4),
        delay: start,
        look: LOOK.paper,
        drag: 2.1,
        gravity: 300,
      });
    }
  if (style.cast === "sweep" || style.cast === "flip")
    for (let i = 0; i < 90; i++) {
      const a = (i / 90) * Math.PI * 2;
      const r = random(60, 130) * s;
      fx.emit({
        x: at.x + Math.cos(a) * r,
        y: at.y + Math.sin(a) * r,
        vx: Math.cos(a + 1.4) * 90 * s,
        vy: Math.sin(a + 1.4) * 90 * s,
        color: pick(style),
        size: random(16, 46),
        life: random(0.4, 0.9),
        delay: start * (i / 90) + random(0, 0.5),
        look: LOOK.glint,
        drag: 1.4,
      });
    }

  // Three rockets. The gap between them keeps the light below three flashes per second.
  const willow = style.cast === "flip" || style.cast === "embers";
  for (const [i, dx, dy, power] of [
    [0, -130, 190, 0.85],
    [1, 150, 235, 1],
    [2, 10, 300, 1.25],
  ] as const) {
    const x = at.x + dx * s + random(-18, 18);
    const y = Math.min(at.y + dy * s, at.top - 90);
    const delay = start + i * 0.36;
    const flight = 0.34;
    rocket(fx, [at.x, at.y], [x, y], delay, flight, color(0));
    shell(fx, {
      x,
      y,
      delay: delay + flight,
      power: power * Math.min(s, 1.2),
      colors: [color(i), color(i + 1)],
      willow: willow || i === 2,
    });
  }
}

/** The card turns into a block of text that settles at the pointer. */
export function toText(fx: Particles, style: CardStyle, at: Spot) {
  const s = at.width / 132;
  const rows = 9;
  for (let row = 0; row < rows; row++) {
    const y = (1 - (2 * row) / (rows - 1)) * 76 * s;
    const end = (row === rows - 1 ? 0.1 : 1) * 60 * s;
    let x = -60 * s;
    while (x < end) {
      const size = Math.min(random(12, 38) * s, 62 * s - x);
      const from = { x: at.x + x + size / 2, y: at.y + y };
      fx.emit({
        ...from,
        // The rows close up from the size of a card to the size of a paragraph.
        vx: -x * 0.5,
        vy: -y * 2.2,
        color: raw(style.sparks[row % 2 ? 1 : 0]),
        size,
        life: random(0.75, 1),
        delay: row * 0.012,
        look: LOOK.word,
        drag: 4.5,
      });
      x += size + 5 * s;
    }
  }
}

/** Light that a moving card leaves behind. */
export function trail(
  fx: Particles,
  style: CardStyle,
  x: number,
  y: number,
  vx: number,
  vy: number,
) {
  for (let i = 0; i < 3; i++)
    fx.emit({
      x: x + random(-40, 40),
      y: y + random(-55, 55),
      vx: vx * 0.12 + random(-25, 25),
      vy: vy * 0.12 + random(-25, 25),
      color: pick(style),
      size: i === 0 ? random(14, 28) : random(5, 10),
      life: random(0.4, 0.9),
      look: i === 0 ? LOOK.glint : LOOK.spark,
      drag: 1.5,
      gravity: 70,
    });
}

/** A few sparks from the edge of a card, for a card below the pointer. */
export function shimmer(
  fx: Particles,
  style: CardStyle,
  box: { x: number; y: number; width: number; height: number },
  strong: boolean,
) {
  const side = Math.random() < 0.6;
  const u = random(-0.5, 0.5);
  const v = Math.random() < 0.5 ? -0.5 : 0.5;
  fx.emit({
    x: box.x + (side ? v : u) * box.width,
    y: box.y + (side ? u : v) * box.height,
    vx: random(-10, 10),
    vy: random(14, 46),
    color: pick(style),
    size: strong ? random(6, 22) : random(4, 14),
    life: random(0.6, 1.3),
    look: Math.random() < 0.4 ? LOOK.glint : LOOK.ember,
    gravity: -8,
  });
}

/** Two cards become one stack. */
export function join(fx: Particles, style: CardStyle, x: number, y: number) {
  for (let i = 0; i < 70; i++) {
    const a = (i / 70) * Math.PI * 2;
    for (let j = 0; j < 4; j++)
      fx.emit({
        x,
        y,
        vx: Math.cos(a) * 260,
        vy: Math.sin(a) * 260,
        color: pick(style),
        size: 9 - j * 1.6,
        life: 0.6,
        delay: j * 0.018,
        drag: 3.4,
      });
  }
}
