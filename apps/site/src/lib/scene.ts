import type { Overlay, Stage, StageCard, StyleId } from "@spellbook/cards";

const RETRIES = 5;
let page: HTMLElement;

/** For elements that the page always has. */
export const find = <T extends HTMLElement>(id: string) =>
  document.getElementById(id) as T;

export const scene: { stage?: Stage; overlay?: Overlay } = {};
export const style = () => page.dataset.style as StyleId;
export const calm = () => page.dataset.moving !== "on";

/** The 3D card gets its face from the plain card below it. */
export function read(element: HTMLElement): StageCard {
  const text = (part: string) => element.querySelector(part)?.textContent ?? "";
  const data = {
    id: element.dataset.card as string,
    kind: (["skill", "prompt", "combo"] as const).find((kind) =>
      element.classList.contains(kind),
    ) as "skill" | "prompt" | "combo",
    title: text("strong"),
    text: text(".text"),
  };
  const own = element.dataset.style as StyleId | undefined;
  return { data, element, ...(own && { style: own }) };
}

const visible = (element: Element) => element.getClientRects().length > 0;

/** Gives the stage every card that the page shows now. */
export function sync() {
  if (!scene.stage) return;
  const cards: StageCard[] = [];
  for (const element of document.querySelectorAll<HTMLElement>(".card")) {
    if (!visible(element)) continue;
    const card = read(element);
    const hand = element.closest<HTMLElement>(".hand");
    if (hand) {
      const held = [...hand.querySelectorAll(".card")].filter(visible);
      card.fan = held.indexOf(element) - (held.length - 1) / 2;
      card.hand = hand.dataset.hand as "left" | "right";
    }
    cards.push(card);
  }
  scene.stage.sync(cards);
}

export function setStyle(id: string) {
  page.dataset.style = id;
  scene.stage?.setStyle(style());
  for (const input of document.querySelectorAll<HTMLInputElement>(
    "[name=style], [name=big-style]",
  ))
    input.checked = input.value === id;
}

export function setMotion(on: boolean) {
  page = document.documentElement;
  page.dataset.moving = on ? "on" : "off";
  if (!scene.stage) return;
  scene.stage.reduced = !on;
  scene.stage.wake();
}

/** The browser can take a graphics context away. WebKit often takes the first one. */
function keep<T extends { dispose(): void }>(
  name: string,
  make: (canvas: HTMLCanvasElement) => T,
  use: (made?: T) => void,
  attempt = 0,
) {
  const canvas = document.createElement("canvas");
  canvas.className = name;
  canvas.ariaHidden = "true";
  document.body.append(canvas);
  let made: T | undefined;
  let gone = false;
  const again = () => {
    if (gone) return;
    gone = true;
    use();
    made?.dispose();
    canvas.remove();
    if (attempt < RETRIES)
      setTimeout(keep, 400 * 2 ** attempt, name, make, use, attempt + 1);
  };
  canvas.addEventListener("webglcontextlost", again);
  try {
    made = make(canvas);
    use(made);
  } catch {
    again();
  }
}

/** Loads the 3D code. Without WebGL 2 it does nothing, and the plain cards stay. */
async function load() {
  if (!document.createElement("canvas").getContext("webgl2")) return;
  const { Overlay, Stage } = await import("@spellbook/cards");
  const frame = document.createElement("div");
  frame.className = "stage";
  document.body.append(frame);
  let near = true;
  const watch = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting } of entries)
      if (isIntersecting) seen.add(target);
      else seen.delete(target);
    near = seen.size > 0;
    // The drawing stops when no card is on the screen, so hide the last picture.
    page.classList.toggle("no-cards", !near);
    if (scene.stage) scene.stage.shown = near ? undefined : false;
  });
  const seen = new Set<Element>();
  for (const card of document.querySelectorAll(".card")) watch.observe(card);
  new ResizeObserver(sync).observe(document.body);

  keep<Stage>(
    "stage",
    (canvas) => new Stage(canvas, document.body, frame, style()),
    (stage) => {
      scene.stage = stage;
      if (stage) {
        page.dataset.cards = "live";
        stage.sound.on = false;
        stage.reduced = calm();
        stage.shown = near ? undefined : false;
        stage.setStyle(style());
        sync();
      } else delete page.dataset.cards;
    },
  );
  if (document.querySelector("#hands, [data-spells]"))
    keep<Overlay>(
      "spell",
      (canvas) => {
        const overlay = new Overlay(canvas);
        overlay.warmUp();
        return overlay;
      },
      (overlay) => {
        scene.overlay = overlay;
      },
    );
}

/** The page is ready first. The 3D code comes when the browser has time. */
export function start() {
  page = document.documentElement;
  const later = () =>
    "requestIdleCallback" in window
      ? requestIdleCallback(() => load(), { timeout: 1500 })
      : setTimeout(load, 200);
  if (document.readyState === "complete") later();
  else addEventListener("load", later, { once: true });

  document.addEventListener("pointermove", (event) => {
    const card = (event.target as Element).closest?.<HTMLElement>(".card");
    const dragging = page.classList.contains("dragging");
    if (event.pointerType === "touch" || dragging) return;
    hover(card ?? undefined, event);
  });
  document.addEventListener("pointerdown", () => hover());
  document.addEventListener("focusin", (event) => {
    const target = event.target as Element;
    if (target.matches(".card:focus-visible")) hover(target as HTMLElement);
  });
  document.addEventListener("focusout", () => hover());
}

let hovered: HTMLElement | undefined;
function hover(card?: HTMLElement, at?: PointerEvent) {
  if (!card && !hovered) return;
  hovered = card;
  scene.stage?.hover(card?.dataset.card, at?.clientX, at?.clientY);
}
