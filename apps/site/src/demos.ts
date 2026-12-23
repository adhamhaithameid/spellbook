import { blanks, card, compose, fill } from "./cards";
import { find, scene, sync } from "./scene";

const idOf = (element: HTMLElement) =>
  (element.dataset.card as string).split("-")[0] as string;

export async function copy(text: string): Promise<boolean> {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    return false;
  }
}

/** Search, blanks, preview and copy work as they do in the panel of the app. */
export function panel() {
  const cards = [...find("results").querySelectorAll<HTMLElement>(".card")];
  // A blank keeps its last value, as in the app.
  const values: Record<string, string> = Object.assign(
    {},
    ...cards.map((element) => card(idOf(element)).values),
  );
  let chosen = idOf(cards[0] as HTMLElement);

  const show = () => {
    find("preview").textContent = fill(card(chosen).text, values);
    find("copy-status").textContent = "";
  };
  const select = (element: HTMLElement) => {
    chosen = idOf(element);
    for (const other of cards) other.ariaPressed = String(other === element);
    find("details-title").textContent = card(chosen).title;
    find("blanks").replaceChildren(
      ...blanks(card(chosen).text).map((name) => {
        const label = document.createElement("label");
        label.className = "field";
        const input = document.createElement("input");
        input.autocomplete = "off";
        input.value = values[name] ?? "";
        input.addEventListener("input", () => {
          values[name] = input.value;
          show();
        });
        label.append(name, input);
        return label;
      }),
    );
    show();
  };
  for (const element of cards)
    element.addEventListener("click", () => select(element));
  select(cards[0] as HTMLElement);

  find("search").addEventListener("input", (e) => {
    const words = (e.target as HTMLInputElement).value
      .toLowerCase()
      .split(/\s+/)
      .filter(Boolean);
    let found = 0;
    for (const element of cards) {
      const text = element.textContent.toLowerCase();
      const hit = words.every((word) => text.includes(word));
      (element.parentElement as HTMLElement).hidden = !hit;
      if (hit) found++;
    }
    find("empty").hidden = found > 0;
    sync();
  });

  find("copy").addEventListener("click", async () => {
    const empty = blanks(card(chosen).text).find((n) => !values[n]?.trim());
    if (empty) {
      find("copy-status").textContent = `Fill in “${empty}” first.`;
      find("blanks").querySelector("input")?.focus();
      return;
    }
    const done = await copy(find("preview").textContent);
    find("copy-status").textContent = done
      ? "Copied"
      : "Your browser blocked the copy";
  });
}

/** The order of the cards is the order of the text. */
export function combo(stack: HTMLElement) {
  const update = () => {
    const items = [...stack.children] as HTMLElement[];
    items.forEach((item, i) => {
      const [before, after] = item.querySelectorAll("button");
      if (before) before.disabled = i === 0;
      if (after) after.disabled = i === items.length - 1;
    });
    find("combo-text").textContent = compose(
      items.map((item) => item.dataset.id as string),
      "agent",
    );
  };
  update();
  stack.addEventListener("click", (event) => {
    const button = (event.target as Element).closest("button");
    const item = button?.closest("li");
    if (!button || !item) return;
    if (button.dataset.move === "1") item.nextElementSibling?.after(item);
    else item.previousElementSibling?.before(item);
    update();
    // A disabled button loses the focus, so its neighbour gets it.
    if (button.disabled)
      item.querySelector<HTMLElement>("button:enabled")?.focus();
    else button.focus();
    const moved = item.querySelector<HTMLElement>(".card")?.dataset.card;
    if (moved) scene.stage?.join(moved);
  });
}
