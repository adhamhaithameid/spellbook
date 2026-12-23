import type { Combo, Library, Part, Prompt, Skill } from "./bindings";

export type Card =
  | {
      id: string;
      kind: "skill";
      title: string;
      text: string;
      category: string;
      skill: Skill;
    }
  | {
      id: string;
      kind: "prompt";
      title: string;
      text: string;
      category: string;
      prompt: Prompt;
    }
  | {
      id: string;
      kind: "combo";
      title: string;
      text: string;
      category: string;
      combo: Combo;
    };

export type Values = Record<string, string>;

export function buildCards(skills: Skill[], library: Library): Card[] {
  const categories = new Map(library.categories);
  const cards: Card[] = [
    ...library.prompts.map(
      (prompt): Card => ({
        id: `prompt:${prompt.id}`,
        kind: "prompt",
        title: prompt.title,
        text: prompt.body,
        category: prompt.category,
        prompt,
      }),
    ),
    ...skills.map((skill): Card => {
      const id = `skill:${skill.name}`;
      return {
        id,
        kind: "skill",
        title: skill.name,
        text: skill.description,
        category: categories.get(id) ?? "",
        skill,
      };
    }),
  ];
  const titles = new Map(cards.map((c) => [c.id, c.title]));
  return [
    ...library.combos.map((combo): Card => {
      const id = `combo:${combo.id}`;
      return {
        id,
        kind: "combo",
        title: combo.name,
        text: combo.cards
          .map((c) => titles.get(c) ?? "Missing card")
          .join(" + "),
        category: categories.get(id) ?? "",
        combo,
      };
    }),
    ...cards,
  ];
}

/** Every word must match. Title matches come first, then category, then text. */
export function search(cards: Card[], query: string): Card[] {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  if (words.length === 0) return cards;
  const scored = cards.flatMap((card) => {
    const title = card.title.toLowerCase();
    const category = card.category.toLowerCase();
    const text = card.text.toLowerCase();
    let score = 0;
    for (const word of words) {
      if (title === word) score += 8;
      else if (title.startsWith(word)) score += 5;
      else if (title.includes(word)) score += 3;
      else if (category.includes(word)) score += 2;
      else if (text.includes(word)) score += 1;
      else return [];
    }
    return [{ card, score }];
  });
  return scored.sort((a, b) => b.score - a.score).map((s) => s.card);
}

export interface Hands {
  /** Skills, and groups that have a skill in them. */
  left: Card[];
  /** Prompts, and groups of prompts only. */
  right: Card[];
}

const hasSkill = (card: Card) =>
  card.kind === "skill" ||
  (card.kind === "combo" &&
    card.combo.cards.some((id) => id.startsWith("skill:")));

/** Two hands of cards: favourites, then most used, then the rest for a new user. */
export function hands(cards: Card[], library: Library, size = 5): Hands {
  const byId = new Map(cards.map((c) => [c.id, c]));
  const ids = new Set([
    ...library.favourites,
    ...library.ranked,
    ...cards.map((c) => c.id),
  ]);
  const all = [...ids].flatMap((id) => byId.get(id) ?? []);
  return {
    left: all.filter(hasSkill).slice(0, size),
    right: all.filter((c) => !hasSkill(c)).slice(0, size),
  };
}

/** Opens combos into their skills and prompts, in order. Missing cards are left out. */
export function flatten(stack: Card[], cards: Card[]): Card[] {
  const byId = new Map(cards.map((c) => [c.id, c]));
  return stack.flatMap((card) =>
    card.kind === "combo"
      ? card.combo.cards.flatMap((id) => byId.get(id) ?? [])
      : [card],
  );
}

const BLANK = /\{\{\s*([^{}]+?)\s*\}\}/g;

export function blanks(cards: Card[]): string[] {
  const names = cards.flatMap((card) =>
    card.kind === "prompt"
      ? [...card.text.matchAll(BLANK)].map((m) => m[1] as string)
      : [],
  );
  return [...new Set(names)];
}

export function toParts(cards: Card[], values: Values): Part[] {
  return cards.map((card) =>
    card.kind === "skill"
      ? { kind: "skill", name: card.title }
      : {
          kind: "prompt",
          text: card.text.replace(
            BLANK,
            (all, name: string) => values[name]?.trim() || all,
          ),
        },
  );
}
