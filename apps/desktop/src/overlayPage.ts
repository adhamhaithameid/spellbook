import { Overlay, type Spell } from "@spellbook/cards";
import { listen } from "@tauri-apps/api/event";
import { commands } from "./bindings";
import { report } from "./report";

interface Point {
  x: number;
  y: number;
}

/** Runs in the clear window over the display. Rust sends the place of the card. */
export function startOverlay() {
  document.documentElement.dataset.page = "overlay";
  const canvas = document.createElement("canvas");
  canvas.className = "stage";
  document.body.replaceChildren(canvas);
  const overlay = new Overlay(canvas);
  overlay.warmUp();
  overlay.onSlow = report;
  overlay.onEnd = () => {
    report(`spell: ${overlay.health}`);
    commands.hideOverlay();
  };
  listen<Spell>("spell", (e) => overlay.begin(e.payload));
  listen<Point>("spell-move", (e) => overlay.move(e.payload.x, e.payload.y));
  listen<Point>("spell-drop", (e) => overlay.drop(e.payload.x, e.payload.y));
  listen("spell-cancel", () => overlay.cancel());
}
