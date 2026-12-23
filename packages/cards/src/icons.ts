import book from "@phosphor-icons/core/assets/bold/book-open-text-bold.svg?raw";
import bug from "@phosphor-icons/core/assets/bold/bug-bold.svg?raw";
import chart from "@phosphor-icons/core/assets/bold/chart-line-up-bold.svg?raw";
import chat from "@phosphor-icons/core/assets/bold/chat-text-bold.svg?raw";
import cloud from "@phosphor-icons/core/assets/bold/cloud-bold.svg?raw";
import cube from "@phosphor-icons/core/assets/bold/cube-bold.svg?raw";
import database from "@phosphor-icons/core/assets/bold/database-bold.svg?raw";
import mail from "@phosphor-icons/core/assets/bold/envelope-simple-bold.svg?raw";
import film from "@phosphor-icons/core/assets/bold/film-strip-bold.svg?raw";
import flask from "@phosphor-icons/core/assets/bold/flask-bold.svg?raw";
import gauge from "@phosphor-icons/core/assets/bold/gauge-bold.svg?raw";
import git from "@phosphor-icons/core/assets/bold/git-branch-bold.svg?raw";
import layout from "@phosphor-icons/core/assets/bold/layout-bold.svg?raw";
import list from "@phosphor-icons/core/assets/bold/list-checks-bold.svg?raw";
import shield from "@phosphor-icons/core/assets/bold/lock-key-bold.svg?raw";
import wand from "@phosphor-icons/core/assets/bold/magic-wand-bold.svg?raw";
import search from "@phosphor-icons/core/assets/bold/magnifying-glass-bold.svg?raw";
import map from "@phosphor-icons/core/assets/bold/map-trifold-bold.svg?raw";
import megaphone from "@phosphor-icons/core/assets/bold/megaphone-bold.svg?raw";
import palette from "@phosphor-icons/core/assets/bold/palette-bold.svg?raw";
import pen from "@phosphor-icons/core/assets/bold/pen-nib-bold.svg?raw";
import accessibility from "@phosphor-icons/core/assets/bold/person-arms-spread-bold.svg?raw";
import scissors from "@phosphor-icons/core/assets/bold/scissors-bold.svg?raw";
import stack from "@phosphor-icons/core/assets/bold/stack-bold.svg?raw";

export type Kind = "skill" | "prompt" | "combo";

/** What a card shows on its face. */
export interface CardData {
  id: string;
  kind: Kind;
  title: string;
  text: string;
}

// The first match wins, so narrow words come before wide ones.
const WORDS: [RegExp, string][] = [
  [/access|a11y|screen reader/, accessibility],
  [/bug|debug|diagnos|root cause|fix/, bug],
  [/secur|threat|auth|permission/, shield],
  [/simpl|refactor|remov|clean/, scissors],
  [/anim|motion|video|transition/, film],
  [/three|3d|webgl|shader/, cube],
  [/perf|speed|fast|optimi/, gauge],
  [/test|tdd|experiment/, flask],
  [/plan|task|spec|roadmap/, list],
  [/commit|branch|merge|pull request|\bpr\b|git/, git],
  [/review|audit|inspect|search|find|research/, search],
  [/front|layout|interface|\bui\b|\bux\b/, layout],
  [/design|colou?r|brand|theme|figma/, palette],
  [/email|mail|newsletter/, mail],
  [/market|launch|social|\bads?\b/, megaphone],
  [/writ|doc|prose|copy|edit/, pen],
  [/data|sql|database/, database],
  [/cloud|deploy|worker/, cloud],
  [/chart|analy|metric|statist/, chart],
  [/explain|learn|teach|understand/, book],
  [/map|architect|structure/, map],
];
const DEFAULT = { skill: wand, prompt: chat, combo: stack };

const path = (svg: string) => /\sd="([^"]+)"/.exec(svg)?.[1] ?? "";

/** The SVG path of the picture that fits a card best, on a 256 by 256 grid. */
export function iconFor(card: Pick<CardData, "kind" | "title" | "text">) {
  if (card.kind === "combo") return path(stack);
  for (const source of [card.title, card.text])
    for (const [words, svg] of WORDS)
      if (words.test(source.toLowerCase())) return path(svg);
  return path(DEFAULT[card.kind]);
}
