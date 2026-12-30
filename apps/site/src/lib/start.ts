import { play } from "./cast";
import { combo, panel } from "./demos";
import { install } from "./install";
import { find, setMotion, setStyle, start } from "./scene";

/** Connects the scripts to the page that the browser shows now. */
export function run() {
  // Motion follows the system until the visitor selects something else.
  const motion = find<HTMLInputElement>("motion");
  const system = matchMedia("(prefers-reduced-motion: reduce)");
  let choice: string | null = null;
  try {
    choice = localStorage.getItem("motion");
  } catch {} // Storage can be blocked.
  const apply = () => {
    motion.checked = choice ? choice === "on" : !system.matches;
    setMotion(motion.checked);
  };
  apply();
  system.addEventListener("change", apply);
  motion.addEventListener("change", () => {
    choice = motion.checked ? "on" : "off";
    try {
      localStorage.setItem("motion", choice);
    } catch {}
    apply();
  });

  const menu = find("menu");
  const toggle = document.querySelector<HTMLElement>(".nav__toggle");
  const open = (on: boolean) => {
    menu.classList.toggle("open", on);
    if (toggle) toggle.ariaExpanded = String(on);
  };
  toggle?.addEventListener("click", () => open(!menu.matches(".open")));
  menu.addEventListener("click", () => open(false));
  addEventListener("keydown", (e) => {
    if (e.key !== "Escape" || !menu.matches(".open")) return;
    open(false);
    toggle?.focus();
  });

  document.addEventListener("change", (event) => {
    const input = event.target as HTMLInputElement;
    if (/^(big-)?style$/.test(input.name)) setStyle(input.value);
  });

  const hands = find("hands");
  if (hands) {
    play(hands);
    panel();
    combo(find("stack"));
  }
  const os = find("os");
  if (os) install(os);
  start();
  document.documentElement.dataset.ready = "";
}
