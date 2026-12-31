/** The example cards of the site. The prompts are the starters that ship with the app. */
export interface Card {
  kind: "skill" | "prompt" | "combo";
  title: string;
  text: string;
  /** Example values for the blanks in the text. */
  values?: Record<string, string>;
  /** What a combo holds, in order. */
  holds?: string[];
}

export const CARDS = {
  tdd: {
    kind: "skill",
    title: "tdd",
    text: "One failing test, one fix, then the next test.",
  },
  frontend: {
    kind: "skill",
    title: "frontend-design",
    text: "Build interfaces with a clear point of view.",
  },
  review: {
    kind: "skill",
    title: "code-review",
    text: "Find real defects in a change, most serious first.",
  },
  docs: {
    kind: "skill",
    title: "write-docs",
    text: "Write a page that a new user can follow.",
  },
  ship: {
    kind: "combo",
    title: "Ship a change",
    text: "tdd + Review my change",
    holds: ["tdd", "change"],
  },
  cause: {
    kind: "prompt",
    title: "Find the root cause",
    text: "This fails: {{problem}}\n\nReproduce it first. Then find the root cause, not only the symptom. Show the evidence before you change code. After the fix, run the same steps again.",
    values: { problem: "the save button does nothing" },
  },
  change: {
    kind: "prompt",
    title: "Review my change",
    text: "Review the current diff for {{goal}}.\n\nList real defects only, most serious first. For each one, give the file, the line, how it fails and the smallest fix. Say so if you find nothing.",
    values: { goal: "the new login page" },
  },
  explain: {
    kind: "prompt",
    title: "Explain this code",
    text: "Explain how {{topic}} works in this codebase.\n\nStart with one sentence. Then follow the main path from start to end and name the files. Finish with the part that surprises new people.",
    values: { topic: "the login" },
  },
  plan: {
    kind: "prompt",
    title: "Plan before code",
    text: "I want to build {{feature}}.\n\nDo not write code yet. Ask me about the decisions that change the design. Then give a short plan with the files to change, the risks and how we prove it works.",
    values: { feature: "a search field" },
  },
  tests: {
    kind: "prompt",
    title: "Write tests first",
    text: "Add tests for {{behaviour}}.\n\nWrite one failing test, make it pass, then continue with the next. Test what a user can observe, not internal details.",
    values: { behaviour: "the empty basket" },
  },
  simpler: {
    kind: "prompt",
    title: "Make it simpler",
    text: "Simplify {{file}} without a change in behaviour.\n\nRemove code before you add code. Keep the public interface. Run the tests before and after.",
    values: { file: "basket.ts" },
  },
  access: {
    kind: "prompt",
    title: "Check accessibility",
    text: "Check {{screen}} for accessibility.\n\nTest keyboard use, focus order, names for screen readers, contrast and reduced motion. Fix clear defects and list the ones that need a decision.",
    values: { screen: "the sign-up form" },
  },
  senior: {
    kind: "prompt",
    title: "Senior front-end engineer",
    text: "Act as a senior front-end engineer. Work on {{page}} with {{framework}}.\n\nReuse existing components. Cover the loading, empty and error states. Keep it fast and usable with a keyboard.",
    values: { page: "the account page", framework: "React" },
  },
} satisfies Record<string, Card>;

export type CardId = keyof typeof CARDS;
export const card = (id: string): Card => CARDS[id as CardId];

const BLANK = /\{\{\s*([^{}]+?)\s*\}\}/g;

export const blanks = (text: string) => [
  ...new Set([...text.matchAll(BLANK)].map((match) => match[1] as string)),
];

export const fill = (text: string, values: Record<string, string> = {}) =>
  text.replace(BLANK, (all, name: string) => values[name]?.trim() || all);

export type Target = "chat" | "agent" | "terminal";

/** The text that a target app receives. It follows `compose.rs` in the app. */
export function compose(ids: string[], target: Target): string {
  const text = ids
    .flatMap((id) => card(id).holds ?? [id])
    .map((id, i) => {
      const { kind, title, text, values } = card(id);
      if (kind !== "skill") return fill(text, values);
      return target !== "chat" && i === 0
        ? `/${title} `
        : `Use the ${title} skill.`;
    })
    .join("\n");
  return target === "terminal" ? text.split(/\s+/).join(" ") : text;
}
