import { card as cardOf, compose } from "./cards";
import { calm, find, read, scene, style } from "./scene";

/** How long a finger rests on a card before it lifts. A shorter touch scrolls or taps. */
const HOLD = 180;

/** The two hands and the message box of the first screen. */
export function play(hands: HTMLElement) {
  const chat = find<HTMLElement>("chat");
  const box = find<HTMLTextAreaElement>("message");
  const status = find<HTMLElement>("cast-status");
  const clear = find<HTMLElement>("clear");
  const cards = [...hands.querySelectorAll<HTMLElement>(".card")];
  let last = "";

  const insert = (id: string) => {
    const text = compose([id], "chat");
    const typed = box.value;
    // A new cast replaces the last one, but never the visitor's own words.
    box.value =
      !typed.trim() || typed === last ? text : `${typed.trimEnd()}\n${text}`;
    last = text === box.value ? text : "";
    box.scrollTop = 0;
    clear.hidden = false;
    status.textContent = `The text of ${cardOf(id).title} is in the message box.`;
  };
  const setClear = () => {
    clear.hidden = !box.value;
  };
  box.addEventListener("input", setClear);
  clear.addEventListener("click", () => {
    box.value = "";
    setClear();
    box.focus();
  });

  const inside = (e: PointerEvent) => {
    const r = chat.getBoundingClientRect();
    return (
      e.clientX > r.left &&
      e.clientX < r.right &&
      e.clientY > r.top &&
      e.clientY < r.bottom
    );
  };

  for (const element of cards) {
    const key = element.dataset.card as string;
    const id = key.split("-")[0] as string;
    let dragged = false;

    element.addEventListener("click", () => {
      if (dragged) return;
      insert(id);
      scene.stage?.cast(key);
    });
    element.addEventListener("contextmenu", (e) => e.preventDefault());
    element.addEventListener("pointerdown", (down) => {
      if (down.button !== 0) return;
      dragged = false;
      const width = element.offsetWidth;
      let ghost: HTMLElement | undefined;
      let at = down;
      scene.stage?.press(key);

      const place = () => {
        if (!ghost) return;
        ghost.style.translate = `${at.clientX - ghost.offsetWidth / 2}px ${at.clientY - ghost.offsetHeight / 2}px`;
        chat.classList.toggle("over", inside(at));
        scene.overlay?.move(at.clientX, at.clientY);
      };
      const lift = () => {
        dragged = true;
        element.setPointerCapture(down.pointerId);
        const { data } = read(element);
        if (scene.stage) {
          const picture = new Image(width * 1.5, width * 1.9);
          picture.src = scene.stage.photo(
            [data],
            picture.width,
            picture.height,
            width,
          );
          picture.alt = "";
          ghost = picture;
        } else ghost = element.cloneNode(true) as HTMLElement;
        ghost.style.setProperty("--w", `${width}px`);
        ghost.classList.add("ghost");
        ghost.ariaHidden = "true";
        document.body.append(ghost);
        document.documentElement.classList.add("dragging");
        element.classList.add("away");
        scene.overlay?.begin({
          style: style(),
          cards: [data],
          reduced: calm(),
          sound: false,
          width,
        });
        scene.stage?.hover();
        scene.stage?.lift([key]);
        place();
      };
      const touch = down.pointerType === "touch";
      const timer = touch ? window.setTimeout(lift, HOLD) : 0;

      const move = (e: PointerEvent) => {
        at = e;
        const far = Math.hypot(
          e.clientX - down.clientX,
          e.clientY - down.clientY,
        );
        if (!ghost && far < 5) return;
        if (!ghost && touch) return stop();
        if (!ghost) lift();
        else place();
      };
      const stop = () => {
        clearTimeout(timer);
        for (const type of ["pointermove", "pointerup", "pointercancel"])
          removeEventListener(type, type === "pointermove" ? onMove : onEnd);
        removeEventListener("keydown", quit);
        removeEventListener("touchmove", hold);
        scene.stage?.press();
      };
      const end = (cast: boolean) => {
        stop();
        if (!ghost) return;
        ghost.remove();
        chat.classList.remove("over");
        document.documentElement.classList.remove("dragging");
        element.classList.remove("away");
        if (cast) {
          insert(id);
          scene.overlay?.drop(at.clientX, at.clientY);
        } else scene.overlay?.cancel();
        scene.stage?.land();
      };
      const onMove = (e: Event) => move(e as PointerEvent);
      const onEnd = (e: Event) => {
        at = e as PointerEvent;
        end(e.type === "pointerup" && inside(at));
      };
      const quit = (e: KeyboardEvent) => {
        if (e.key === "Escape") end(false);
      };
      // The page must not scroll while a finger holds a card.
      const hold = (e: TouchEvent) => {
        if (ghost) e.preventDefault();
      };
      addEventListener("pointermove", onMove);
      addEventListener("pointerup", onEnd);
      addEventListener("pointercancel", onEnd);
      addEventListener("keydown", quit);
      addEventListener("touchmove", hold, { passive: false });
    });
  }

  // Like in the app: Tab goes to a hand, and the arrow keys move between its cards.
  for (const hand of hands.querySelectorAll(".hand")) {
    const held = [...hand.querySelectorAll<HTMLElement>(".card")];
    held.forEach((element, i) => {
      element.tabIndex = i ? -1 : 0;
      element.addEventListener("keydown", (e) => {
        const step = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
        const next = step ? held[i + step] : undefined;
        if (!next?.offsetParent) return;
        e.preventDefault();
        element.tabIndex = -1;
        next.tabIndex = 0;
        next.focus();
      });
    });
  }
}
