import { type FormEvent, useState } from "react";
import { Icon } from "./Icon";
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
  const [name, setName] = useState<string>();
  const raise = (from: number) => {
    const next = [...cards];
    next.splice(from - 1, 0, ...next.splice(from, 1));
    props.onChange(next);
  };
  const save = (event: FormEvent) => {
    event.preventDefault();
    if (name) props.onSave(name);
  };
  return (
    <section className="stack" aria-label="Stack">
      <ol>
        {cards.map((card, i) => (
          <li key={card.id} className={card.kind}>
            <span title={card.title}>{card.title}</span>
            {i > 0 && (
              <button
                type="button"
                className="quiet"
                aria-label={`Move ${card.title} up`}
                title="Cast earlier"
                onClick={() => raise(i)}
              >
                <Icon name="arrowUp" />
              </button>
            )}
            <button
              type="button"
              className="quiet"
              aria-label={`Remove ${card.title}`}
              title="Remove"
              onClick={() => props.onChange(cards.filter((c) => c !== card))}
            >
              <Icon name="close" />
            </button>
          </li>
        ))}
      </ol>
      {name === undefined ? (
        <>
          <button type="button" onClick={() => setName("")}>
            Save as combo
          </button>
          <button
            type="button"
            className="primary handle"
            draggable
            title="Drag into an app, or click to copy"
            onClick={props.onCopy}
            onDragStart={(event) => {
              event.preventDefault();
              props.onDrag();
            }}
          >
            Cast {cards.length} {cards.length === 1 ? "card" : "cards"}
          </button>
        </>
      ) : (
        <form onSubmit={save}>
          <input
            // biome-ignore lint/a11y/noAutofocus: the user asked for this field
            autoFocus
            required
            aria-label="Combo name"
            placeholder="Combo name"
            value={name}
            onChange={(e) => setName(e.target.value)}
          />
          <button type="button" onClick={() => setName(undefined)}>
            Cancel
          </button>
          <button type="submit" className="primary">
            Save
          </button>
        </form>
      )}
    </section>
  );
}
