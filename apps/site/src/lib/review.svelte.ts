/** The owner's answers in the library. They stay in this browser only. */
export const VERDICTS = ["Keep", "Change", "Drop"] as const;

export interface Answer {
  name: string;
  verdict: string;
  note: string;
}

const KEY = "review";

export const review = $state<Record<string, Answer>>({});

export function load() {
  try {
    Object.assign(review, JSON.parse(localStorage.getItem(KEY) ?? "{}"));
  } catch {} // Storage can be blocked, or hold old data.
}

export function save(id: string, answer: Answer) {
  review[id] = answer;
  try {
    localStorage.setItem(KEY, JSON.stringify(review));
  } catch {}
}

/** The answers as text that the owner pastes to the person who builds. */
export function report(answers: Record<string, Answer>): string {
  const lines = Object.values(answers)
    .filter((a) => a.verdict || a.note.trim())
    .map((a) => {
      const note = a.note.trim().replace(/\s+/g, " ");
      return `- ${a.name}: ${a.verdict || "No verdict"}${note ? `. ${note}` : ""}`;
    });
  return lines.length
    ? `# Spellbook library review\n\n${lines.join("\n")}\n`
    : "";
}
