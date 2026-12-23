import type { Card } from "./model";

export const DRAG_SIZE: [number, number] = [132, 176];

const COLOURS = { skill: "#1d4ed8", prompt: "#b45309", combo: "#7e22ce" };

/** Draws the card that follows the pointer outside the app. */
export function dragImage(cards: Card[]): string {
  const [width, height] = DRAG_SIZE;
  const canvas = document.createElement("canvas");
  canvas.width = width * 2;
  canvas.height = height * 2;
  const ctx = canvas.getContext("2d");
  const top = cards[0];
  if (!ctx || !top) throw new Error("There is no card to draw");
  ctx.scale(2, 2);
  const layers = Math.min(cards.length, 3);
  for (let i = layers - 1; i >= 0; i--) {
    ctx.fillStyle = COLOURS[cards[i]?.kind ?? "prompt"];
    ctx.strokeStyle = "#fff";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.roundRect(1 + i * 6, 1 + i * 6, width - 14, height - 14, 10);
    ctx.fill();
    ctx.stroke();
  }
  ctx.fillStyle = "#fff";
  ctx.font = "600 13px system-ui";
  let line = "";
  let y = 26;
  for (const word of top.title.split(/(?<=[\s-])/)) {
    if (line && ctx.measureText(line + word).width > width - 36) {
      ctx.fillText(line, 12, y);
      line = "";
      y += 17;
      if (y > 110) break;
    }
    line += word;
  }
  ctx.fillText(line, 12, y, width - 36);
  if (cards.length > 1) ctx.fillText(`${cards.length} cards`, 12, height - 28);
  return canvas.toDataURL("image/png");
}
