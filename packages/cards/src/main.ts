// The workshop: every style with every state, on localhost and as a demo page.
import { type CardData, Overlay, STYLES, Stage, type StyleId } from "./index";

const $ = <T extends HTMLElement>(id: string) =>
  document.getElementById(id) as T;
const WIDTH = 150;

const CARDS: (CardData & { cast: string })[] = [
  {
    id: "bug",
    kind: "prompt",
    title: "Find the root cause",
    text: "Reproduce it, prove the cause, then fix it.",
    cast: "The save button fails. Reproduce it first. Then find the root cause.",
  },
  {
    id: "tdd",
    kind: "skill",
    title: "tdd",
    text: "One failing test, one fix, repeat.",
    cast: "/tdd",
  },
  {
    id: "combo",
    kind: "combo",
    title: "Ship a change",
    text: "tdd + Review my change",
    cast: "/tdd\nReview the current diff. List real defects only.",
  },
  {
    id: "design",
    kind: "skill",
    title: "frontend-design",
    text: "Layouts with a clear point of view.",
    cast: "/frontend-design",
  },
  {
    id: "simple",
    kind: "prompt",
    title: "Make it simpler",
    text: "Remove code before you add code.",
    cast: "Simplify this file without a change in behaviour.",
  },
];

const params = new URLSearchParams(location.search);
let style = (STYLES.find((s) => s.id === params.get("style"))?.id ??
  "ticket") as StyleId;
const motion = $<HTMLInputElement>("motion");
motion.checked = !matchMedia("(prefers-reduced-motion: reduce)").matches;
const sound = $<HTMLInputElement>("sound");
const target = $("target");
const message = $("message");

const items = CARDS.map((data) => {
  const item = document.createElement("li");
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = data.title;
  item.append(button);
  $("hand").append(item);
  return { data, element: button };
});

const stage = new Stage($("stage"), $("hand"), $("frame"), style);
const overlay = new Overlay($("overlay"));
const setMotion = () => {
  stage.reduced = !motion.checked;
  stage.wake();
};
motion.onchange = setMotion;
sound.onchange = () => {
  stage.sound.on = sound.checked;
};
setMotion();
stage.sync(items.map((item, i) => ({ ...item, fan: i - 2 })));

for (const { data, element } of items) {
  const say = () => {
    message.textContent = data.cast;
  };
  element.onpointermove = (e) => stage.hover(data.id, e.clientX, e.clientY);
  element.onpointerleave = () => stage.hover();
  element.onfocus = () => stage.hover(data.id);
  element.onblur = () => stage.hover();
  element.onclick = (e) => {
    if (e.detail) return; // a mouse click; the keyboard sends zero
    say();
    stage.cast(data.id);
  };
  element.onpointerdown = (down) => {
    stage.press(data.id);
    element.setPointerCapture(down.pointerId);
    const ghost = new Image();
    let dragging = false;
    const inside = (e: PointerEvent) => {
      const r = target.getBoundingClientRect();
      return (
        e.clientX > r.left &&
        e.clientX < r.right &&
        e.clientY > r.top &&
        e.clientY < r.bottom
      );
    };
    const move = (e: PointerEvent) => {
      if (!dragging) {
        if (Math.hypot(e.clientX - down.clientX, e.clientY - down.clientY) < 5)
          return;
        dragging = true;
        ghost.src = stage.photo([data], 220, 280, WIDTH);
        ghost.className = "ghost";
        ghost.alt = "";
        document.body.append(ghost);
        overlay.begin({
          style,
          cards: [data],
          reduced: stage.reduced,
          sound: sound.checked,
          width: WIDTH,
        });
        stage.lift([data.id]);
      }
      ghost.style.translate = `${e.clientX - 110}px ${e.clientY - 140}px`;
      target.classList.toggle("over", inside(e));
      overlay.move(e.clientX, e.clientY);
    };
    const up = (e: PointerEvent) => {
      element.removeEventListener("pointermove", move);
      element.removeEventListener("pointerup", up);
      element.removeEventListener("pointercancel", up);
      stage.press();
      if (!dragging) return;
      ghost.remove();
      target.classList.remove("over");
      if (e.type === "pointerup" && inside(e)) {
        say();
        overlay.drop(e.clientX, e.clientY);
      } else overlay.cancel();
      stage.land();
    };
    element.addEventListener("pointermove", move);
    element.addEventListener("pointerup", up);
    element.addEventListener("pointercancel", up);
  };
}

for (const s of STYLES) {
  const label = document.createElement("label");
  const input = document.createElement("input");
  input.type = "radio";
  input.name = "style";
  input.checked = s.id === style;
  input.onchange = () => {
    style = s.id;
    stage.setStyle(style);
  };
  label.append(input, s.name);
  $("styles").append(label);
}
