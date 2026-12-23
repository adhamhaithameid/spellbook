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
  let overlay: Overlay | undefined;

  /** The system can take the graphics context away, often for the first canvas. */
  const build = (attempt = 0) => {
    const canvas = document.createElement("canvas");
    canvas.className = "stage";
    document.body.replaceChildren(canvas);
    let done = false;
    const again = (reason: string) => {
      if (done) return;
      done = true;
      report(`the spell window lost its 3D context: ${reason}`);
      const old = overlay;
      overlay = undefined;
      old?.dispose();
      // A spell that is on now has no picture any more.
      commands.hideOverlay();
      setTimeout(
        () => build(attempt + 1),
        Math.min(400 * 2 ** attempt, 30_000),
      );
    };
    canvas.addEventListener("webglcontextlost", () => again("taken away"));
    try {
      const made = new Overlay(canvas);
      made.onSlow = report;
      made.onEnd = () => {
        report(`spell: ${made.health}`);
        commands.hideOverlay();
      };
      overlay = made;
      made.warmUp();
    } catch (error) {
      again(String(error));
    }
  };
  build();

  listen<Spell>("spell", (e) => overlay?.begin(e.payload));
  listen<Point>("spell-move", (e) => overlay?.move(e.payload.x, e.payload.y));
  listen<Point>("spell-drop", (e) => {
    report(`drop at ${e.payload.x}, ${e.payload.y}`);
    if (overlay) overlay.drop(e.payload.x, e.payload.y);
    else commands.hideOverlay();
  });
  listen("spell-cancel", () => {
    if (overlay) overlay.cancel();
    else commands.hideOverlay();
  });
}
