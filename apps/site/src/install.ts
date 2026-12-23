import { copy } from "./demos";

export type System = "macOS" | "Windows" | "Linux" | "phone";

export function system(
  agent = navigator.userAgent,
  touches = navigator.maxTouchPoints,
): System | undefined {
  if (/iPhone|iPad|iPod|Android/.test(agent)) return "phone";
  // An iPad says that it is a Mac, but no Mac has a touch screen.
  if (/Mac/.test(agent)) return touches > 1 ? "phone" : "macOS";
  if (/Windows/.test(agent)) return "Windows";
  if (/Linux|X11|CrOS/.test(agent)) return "Linux";
}

const only =
  "Spellbook is only for macOS today. You can still read the steps below.";
const LINES: Record<System, string> = {
  macOS: "You are on a Mac. The steps below work for you.",
  Windows: `You are on Windows. ${only}`,
  Linux: `You are on Linux. ${only}`,
  phone: `You are on a phone or tablet. ${only}`,
};

export function install(line: HTMLElement) {
  const found = system();
  if (found) line.textContent = LINES[found];
  for (const button of document.querySelectorAll<HTMLElement>("[data-copy]"))
    button.addEventListener("click", async () => {
      const done = await copy(button.dataset.copy as string);
      button.textContent = done ? "Copied" : "Blocked";
      setTimeout(() => {
        button.textContent = "Copy";
      }, 2000);
    });
}
