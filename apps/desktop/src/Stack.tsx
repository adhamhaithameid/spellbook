import { type FormEvent, useState } from "react";
import type { Card } from "./model";

/** Cards stacked into one cast. The first card is the top of the stack. */
export function Stack(props: {
  cards: Card[];
  onChange: (cards: Card[]) => void;
  onDrag: () => void;
  onCopy: () => void;
  onSave: (name: string) => void;
}) {
  const { cards } = props;
  const [name, setName] = useState("");
  const move = (from: number, to: number) => {
    const next = [...cards];
    next.splice(to, 0, ...next.splice(from, 1));
    props.onChange(next);
  };
  const save = (event: FormEvent) => {
    event.preventDefault();
    props.onSave(name);
    setName("");
  };
  return (
    <section className="stack" aria-label="Stack">
      <ol>
        {cards.map((card, i) => (
          <li key={card.id}>
            {card.title}
            <button
              type="button"
              aria-label={`Move ${card.title} up`}
              disabled={i === 0}
              onClick={() => move(i, i - 1)}
            >
              ←
            </button>
            <button
              type="button"
              aria-label={`Remove ${card.title}`}
              onClick={() => props.onChange(cards.filter((c) => c !== card))}
            >
              ×
            </button>
          </li>
        ))}
      </ol>
      <button
        type="button"
        className="handle"
        draggable
        onClick={props.onCopy}
        onDragStart={(event) => {
          event.preventDefault();
          props.onDrag();
        }}
      >
        Drag or copy {cards.length} {cards.length === 1 ? "card" : "cards"}
      </button>
      <form onSubmit={save}>
        <input
          required
          aria-label="Combo name"
          placeholder="Combo name"
          value={name}
          onChange={(e) => setName(e.target.value)}
        />
        <button type="submit">Save combo</button>
      </form>
      <button type="button" onClick={() => props.onChange([])}>
        Clear
      </button>
    </section>
  );
}
