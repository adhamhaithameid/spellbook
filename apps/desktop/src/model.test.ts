import { expect, test } from "vitest";
import type { Library, Skill } from "./bindings";
import { blanks, buildCards, flatten, hands, search, toParts } from "./model";

const skill = (name: string, description = ""): Skill => ({
  name,
  description,
  locations: [],
});
const library: Library = {
  prompts: [
    {
      id: "1",
      title: "Review",
      body: "Review {{ page }} with {{tool}}, then {{page}}.",
      category: "Quality",
    },
  ],
  combos: [{ id: "9", name: "Ship", cards: ["skill:tdd", "gone", "prompt:1"] }],
  favourites: ["skill:tdd", "skill:deleted"],
  categories: [["skill:tdd", "Testing"]],
  variables: [],
  ranked: ["skill:review-code", "skill:tdd"],
};
const cards = buildCards(
  [skill("tdd", "Test first"), skill("review-code"), skill("zod", "review")],
  library,
);
const titles = (list: { title: string }[]) => list.map((c) => c.title);
const get = (title: string) => cards.filter((c) => c.title === title);

test("search ranks title above text and needs every word", () => {
  expect(titles(search(cards, "review"))).toEqual([
    "Review",
    "review-code",
    "Ship",
    "zod",
  ]);
  expect(titles(search(cards, "testing"))).toEqual(["tdd"]);
  expect(search(cards, "review nothing")).toEqual([]);
});

test("search is fast enough for each key press with 2000 cards", () => {
  const many = Array.from({ length: 2000 }, (_, i) =>
    skill(`skill-${i}`, "a long description ".repeat(20)),
  );
  const all = buildCards(many, library);
  const start = performance.now();
  search(all, "long skill-1");
  expect(performance.now() - start).toBeLessThan(50);
});

test("skills are in the left hand and prompts in the right hand", () => {
  const { left, right } = hands(cards, library);
  // Favourites, then used cards, then the rest. Deleted cards are left out.
  expect(titles(left)).toEqual(["tdd", "review-code", "Ship", "zod"]);
  expect(titles(right)).toEqual(["Review"]);
  expect(hands(cards, library, 2).left).toHaveLength(2);
});

test("a group of prompts only is in the right hand", () => {
  const combos = [{ id: "7", name: "Two prompts", cards: ["prompt:1"] }];
  const all = buildCards([], { ...library, combos });
  const { left, right } = hands(all, { ...library, combos });
  expect(titles(left)).toEqual([]);
  expect(titles(right)).toEqual(["Two prompts", "Review"]);
});

test("a combo opens in order without its missing cards", () => {
  expect(titles(flatten(get("Ship"), cards))).toEqual(["tdd", "Review"]);
});

test("blanks are found once and filled everywhere", () => {
  const review = get("Review");
  expect(blanks(review)).toEqual(["page", "tool"]);
  expect(toParts(review, { page: "$& home", tool: " " })).toEqual([
    {
      kind: "prompt",
      text: "Review $& home with {{tool}}, then $& home.",
    },
  ]);
});

test("a skill description with braces is not a blank", () => {
  expect(
    blanks(
      buildCards([skill("x", "{{y}}")], {
        ...library,
        prompts: [],
        combos: [],
      }),
    ),
  ).toEqual([]);
});
