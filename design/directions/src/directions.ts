import * as THREE from "three";
import type { CardData } from "./cards";

export const W = 1.5;
export const H = 2.1;
const PX = 400; // canvas pixels per world unit

type Ctx = CanvasRenderingContext2D;
export type CastStyle = "embers" | "sweep" | "flip" | "punch" | "tear";

export interface Direction {
  id: string;
  name: string;
  idea: string;
  ground: string;
  light: { color: string; key: number; fill: number };
  depth: number;
  edge: THREE.MeshPhysicalMaterialParameters;
  face: THREE.MeshPhysicalMaterialParameters;
  /** Draws the printed face. Units are pixels, origin top left. */
  draw: (ctx: Ctx, card: CardData, w: number, h: number) => void;
  /** Draws a white mask of the parts that are metal foil. */
  foil?: {
    material: THREE.MeshPhysicalMaterialParameters;
    draw: (ctx: Ctx, card: CardData, w: number, h: number) => void;
  };
  back: string;
  outline: "card" | "ticket" | "index";
  extra?: "wax" | "none";
  join: "ribbon" | "none" | "clip";
  cast: CastStyle;
  spring: { stiffness: number; damping: number };
}

const SERIF = 'ui-serif, "New York", Georgia, serif';
const DIDOT = 'Didot, "Bodoni 72", Georgia, serif';
const TYPEWRITER = '"American Typewriter", "Courier New", monospace';
const CONDENSED =
  '"Avenir Next Condensed", "Helvetica Neue", Arial, sans-serif';

function wrap(
  ctx: Ctx,
  text: string,
  x: number,
  y: number,
  width: number,
  leading: number,
  lines = 9,
) {
  let line = "";
  let count = 1;
  for (const word of text.split(" ")) {
    const next = line ? `${line} ${word}` : word;
    if (ctx.measureText(next).width > width && line) {
      ctx.fillText(line, x, y);
      y += leading;
      line = word;
      if (++count > lines) return y;
    } else line = next;
  }
  ctx.fillText(line, x, y);
  return y + leading;
}

function icon(ctx: Ctx, card: CardData, x: number, y: number, size: number) {
  ctx.save();
  ctx.translate(x - size / 2, y - size / 2);
  ctx.scale(size / 256, size / 256);
  ctx.fill(new Path2D(card.icon));
  ctx.restore();
}

/** Fine grain. It keeps flat paper from looking like plastic. */
function grain(ctx: Ctx, w: number, h: number, amount: number) {
  const image = ctx.getImageData(0, 0, w, h);
  let seed = 7;
  for (let i = 0; i < image.data.length; i += 4) {
    seed = (seed * 16807) % 2147483647;
    const n = (seed / 2147483647 - 0.5) * amount;
    for (let c = 0; c < 3; c++)
      image.data[i + c] = (image.data[i + c] ?? 0) + n;
  }
  ctx.putImageData(image, 0, 0);
}

const STOCK = { skill: "#1f4e5f", prompt: "#b3472e", combo: "#38543a" };

const trading: Direction = {
  id: "trading",
  name: "Trading cards",
  idea: "Thick stock, foil details, real light. The card is a thing you own.",
  ground: "#cfc8bc",
  light: { color: "#fff6e8", key: 2.6, fill: 0.55 },
  depth: 0.05,
  edge: { color: "#f3ecdf", roughness: 0.7 },
  face: { roughness: 0.42, clearcoat: 0.6, clearcoatRoughness: 0.25 },
  back: "#23302f",
  outline: "card",
  join: "none",
  cast: "sweep",
  spring: { stiffness: 260, damping: 24 },
  draw(ctx, card, w, h) {
    ctx.fillStyle = "#f3ecdf";
    ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = STOCK[card.kind];
    ctx.beginPath();
    ctx.roundRect(26, 26, w - 52, h * 0.52, 22);
    ctx.fill();
    ctx.fillStyle = "#f3ecdf";
    icon(ctx, card, w / 2, 26 + h * 0.26, 250);
    ctx.fillStyle = "#23201b";
    ctx.font = `700 74px ${CONDENSED}`;
    const y = wrap(ctx, card.title, 36, h * 0.52 + 100, w - 60, 70, 2);
    ctx.font = `500 46px ${CONDENSED}`;
    ctx.fillStyle = "#575047";
    wrap(ctx, card.text, 36, y - 4, w - 60, 50, 3);
    grain(ctx, w, h, 8);
  },
  foil: {
    material: {
      color: "#ffffff",
      metalness: 1,
      roughness: 0.22,
      iridescence: 1,
      iridescenceIOR: 1.6,
      iridescenceThicknessMinimum: 180,
      iridescenceThicknessMaximum: 520,
    },
    draw(ctx, card, w, h) {
      ctx.strokeStyle = "#fff";
      ctx.lineWidth = 7;
      ctx.beginPath();
      ctx.roundRect(26, 26, w - 52, h * 0.52, 22);
      ctx.stroke();
      ctx.fillStyle = "#fff";
      icon(ctx, card, w / 2, 26 + h * 0.26, 250);
    },
  },
};

const arcane: Direction = {
  id: "arcane",
  name: "Arcane",
  idea: "Pages from an old book, held by wax. Heat and embers when you cast.",
  ground: "#2b241d",
  light: { color: "#ffd9a3", key: 3.4, fill: 0.4 },
  depth: 0.02,
  edge: { color: "#b69a6b", roughness: 0.9 },
  face: { roughness: 0.92 },
  back: "#4a2f1d",
  outline: "card",
  extra: "wax",
  join: "ribbon",
  cast: "embers",
  spring: { stiffness: 170, damping: 19 },
  draw(ctx, card, w, h) {
    ctx.fillStyle = "#dcc79c";
    ctx.fillRect(0, 0, w, h);
    ctx.strokeStyle = "#5b4425";
    ctx.lineWidth = 3;
    ctx.strokeRect(34, 34, w - 68, h - 68);
    ctx.fillStyle = "#33230f";
    ctx.textAlign = "center";
    ctx.font = `600 68px ${SERIF}`;
    const y = wrap(ctx, card.title, w / 2, 128, w - 110, 70, 2);
    ctx.fillStyle = "#6b3318";
    icon(ctx, card, w / 2, y + 90, 200);
    ctx.fillStyle = "#4b3820";
    ctx.font = `400 43px ${SERIF}`;
    wrap(ctx, card.text, w / 2, y + 262, w - 110, 52, 4);
    grain(ctx, w, h, 26);
  },
};

const NUMERALS = ["I", "II", "III", "IV", "V"];

const tarot: Direction = {
  id: "tarot",
  name: "Tarot",
  idea: "One large engraved emblem and a numeral. Slow, formal, turned over to cast.",
  ground: "#1f2b33",
  light: { color: "#fff3df", key: 2.8, fill: 0.5 },
  depth: 0.028,
  edge: { color: "#c9a45c", metalness: 1, roughness: 0.3 },
  face: { roughness: 0.7 },
  back: "#7c2a22",
  outline: "card",
  join: "none",
  cast: "flip",
  spring: { stiffness: 150, damping: 22 },
  draw(ctx, card, w, h) {
    ctx.fillStyle = "#efe6d2";
    ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = "#26343d";
    ctx.textAlign = "center";
    ctx.font = `700 66px ${DIDOT}`;
    ctx.fillText(NUMERALS[card.index] ?? "", w / 2, 112);
    icon(ctx, card, w / 2, h * 0.45, 330);
    ctx.font = `700 66px ${DIDOT}`;
    wrap(ctx, card.title, w / 2, h - 158, w - 120, 68, 2);
    grain(ctx, w, h, 12);
  },
  foil: {
    material: { color: "#d8b25f", metalness: 1, roughness: 0.28 },
    draw(ctx, _card, w, h) {
      ctx.strokeStyle = "#fff";
      ctx.lineWidth = 9;
      ctx.strokeRect(30, 30, w - 60, h - 60);
      ctx.lineWidth = 3;
      ctx.strokeRect(46, 46, w - 92, h - 92);
    },
  },
};

const desk: Direction = {
  id: "desk",
  name: "Paper desk",
  idea: "Index cards, a binder clip and a ticket punch. Quick, plain, useful.",
  ground: "#7d6a55",
  light: { color: "#ffffff", key: 2.4, fill: 0.7 },
  depth: 0.012,
  edge: { color: "#f7f3e8", roughness: 0.95 },
  face: { roughness: 0.95 },
  back: "#efe9da",
  outline: "index",
  join: "clip",
  cast: "punch",
  spring: { stiffness: 340, damping: 27 },
  draw(ctx, card, w, h) {
    ctx.fillStyle = "#f7f3e8";
    ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = "#c0392b";
    ctx.fillRect(0, 148, w, 4);
    ctx.fillStyle = "#8fb3c6";
    for (let y = 212; y < h - 20; y += 60) ctx.fillRect(0, y, w, 3);
    ctx.fillStyle = "#26231d";
    ctx.font = `600 54px ${TYPEWRITER}`;
    wrap(ctx, card.title, 36, 70, w - 150, 56, 2);
    icon(ctx, card, w - 74, 76, 80);
    ctx.font = `400 47px ${TYPEWRITER}`;
    wrap(ctx, card.text, 36, 203, w - 66, 60, 9);
    grain(ctx, w, h, 9);
  },
};

const hybrid: Direction = {
  id: "hybrid",
  name: "Spell ticket",
  idea: "A trading card with a ticket stub. To cast is to tear the stub. A clip holds a combo.",
  ground: "#c9c1b3",
  light: { color: "#fff6e8", key: 2.6, fill: 0.55 },
  depth: 0.04,
  edge: { color: "#f3ecdf", roughness: 0.75 },
  face: { roughness: 0.5, clearcoat: 0.35, clearcoatRoughness: 0.35 },
  back: "#23302f",
  outline: "ticket",
  join: "clip",
  cast: "tear",
  spring: { stiffness: 260, damping: 24 },
  draw(ctx, card, w, h) {
    ctx.fillStyle = STOCK[card.kind];
    ctx.fillRect(0, 0, w, h * 0.77);
    ctx.fillStyle = "#f3ecdf";
    ctx.fillRect(0, h * 0.77, w, h * 0.23);
    ctx.font = `700 82px ${CONDENSED}`;
    wrap(ctx, card.title, 40, 108, w - 70, 76, 2);
    icon(ctx, card, w / 2, h * 0.47, 270);
    ctx.fillStyle = "#23201b";
    ctx.font = `600 46px ${CONDENSED}`;
    wrap(ctx, card.text, 40, h * 0.77 + 76, w - 70, 49, 2);
    grain(ctx, w, h, 8);
  },
  foil: {
    material: {
      color: "#f2d9a6",
      metalness: 1,
      roughness: 0.24,
      iridescence: 0.7,
      iridescenceIOR: 1.5,
      iridescenceThicknessMinimum: 200,
      iridescenceThicknessMaximum: 460,
    },
    draw(ctx, card, w, h) {
      ctx.fillStyle = "#fff";
      icon(ctx, card, w / 2, h * 0.47, 270);
    },
  },
};

export const DIRECTIONS = [hybrid, trading, arcane, tarot, desk];

/** The height of the ticket's tear line, from the centre of the card. */
export const TEAR_Y = H / 2 - H * 0.77;

/** The outline between two heights. A ticket cut at its tear line gets half of each notch. */
export function outline(
  kind: Direction["outline"],
  top = H / 2,
  bottom = -H / 2,
): THREE.Shape {
  const shape = new THREE.Shape();
  const radius = { card: 0.09, ticket: 0.08, index: 0.025 }[kind];
  const x = W / 2;
  const q = Math.PI / 2;
  const cutTop = top !== H / 2;
  const cutBottom = bottom !== -H / 2;
  const rt = cutTop ? 0.065 : radius;
  const rb = cutBottom ? 0.065 : radius;
  shape.moveTo(-x + rb, bottom);
  shape.lineTo(x - rb, bottom);
  if (cutBottom) shape.absarc(x, bottom, rb, 2 * q, q, true);
  else shape.absarc(x - rb, bottom + rb, rb, -q, 0, false);
  shape.lineTo(x, top - rt);
  if (cutTop) shape.absarc(x, top, rt, -q, -2 * q, true);
  else shape.absarc(x - rt, top - rt, rt, 0, q, false);
  shape.lineTo(-x + rt, top);
  if (cutTop) shape.absarc(-x, top, rt, 0, -q, true);
  else shape.absarc(-x + rt, top - rt, rt, q, 2 * q, false);
  shape.lineTo(-x, bottom + rb);
  if (cutBottom) shape.absarc(-x, bottom, rb, q, 0, true);
  else shape.absarc(-x + rb, bottom + rb, rb, 2 * q, 3 * q, false);
  return shape;
}

export function faceGeometry(shape: THREE.Shape): THREE.ShapeGeometry {
  const geometry = new THREE.ShapeGeometry(shape, 10);
  const position = geometry.getAttribute("position");
  const uv = geometry.getAttribute("uv");
  for (let i = 0; i < position.count; i++)
    uv.setXY(i, position.getX(i) / W + 0.5, position.getY(i) / H + 0.5);
  return geometry;
}

export function texture(
  paint: (ctx: Ctx, w: number, h: number) => void,
  color: boolean,
): THREE.CanvasTexture {
  const canvas = document.createElement("canvas");
  canvas.width = W * PX;
  canvas.height = H * PX;
  const ctx = canvas.getContext("2d", { willReadFrequently: true });
  if (!ctx) throw new Error("2D canvas is not available");
  paint(ctx, canvas.width, canvas.height);
  const map = new THREE.CanvasTexture(canvas);
  if (color) map.colorSpace = THREE.SRGBColorSpace;
  map.anisotropy = 8;
  return map;
}
