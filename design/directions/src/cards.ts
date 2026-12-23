import bug from "@phosphor-icons/core/assets/bold/bug-bold.svg?raw";
import flask from "@phosphor-icons/core/assets/bold/flask-bold.svg?raw";
import layout from "@phosphor-icons/core/assets/bold/layout-bold.svg?raw";
import scan from "@phosphor-icons/core/assets/bold/magnifying-glass-bold.svg?raw";
import scissors from "@phosphor-icons/core/assets/bold/scissors-bold.svg?raw";

export interface CardData {
  index: number;
  kind: "skill" | "prompt";
  title: string;
  text: string;
  cast: string;
  icon: string;
}

const path = (svg: string) => /\sd="([^"]+)"/.exec(svg)?.[1] ?? "";

export const CARDS: CardData[] = [
  {
    kind: "prompt",
    title: "Find the root cause",
    text: "Reproduce it, prove the cause, then fix it.",
    cast: "The save button fails. Reproduce it first. Then find the root cause.",
    icon: path(bug),
  },
  {
    kind: "skill",
    title: "Test first",
    text: "One failing test, one fix, repeat.",
    cast: "/tdd",
    icon: path(flask),
  },
  {
    kind: "skill",
    title: "Frontend design",
    text: "Layouts with a clear point of view.",
    cast: "/frontend-design",
    icon: path(layout),
  },
  {
    kind: "prompt",
    title: "Review my change",
    text: "Real defects only, most serious first.",
    cast: "Review the current diff. List real defects only.",
    icon: path(scan),
  },
  {
    kind: "prompt",
    title: "Make it simpler",
    text: "Remove code before you add code.",
    cast: "Simplify this file without a change in behaviour.",
    icon: path(scissors),
  },
].map((card, index) => ({ ...card, index }) as CardData);
