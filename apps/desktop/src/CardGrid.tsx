import type { KeyboardEvent, Ref } from "react";
import type { Card } from "./model";

const KIND = { skill: "Skill", prompt: "Prompt", combo: "Combo" };

export function CardGrid(props: {
  cards: Card[];
  selected?: string;
  favourites: Set<string>;
  label: string;
  ref?: Ref<HTMLDivElement>;
  onSelect: (card: Card) => void;
  onDrag: (card: Card) => void;
  onCopy: (card: Card) => void;
  onStack: (card: Card) => void;
}) {
  const { cards, selected } = props;
  const active = cards.some((c) => c.id === selected) ? selected : cards[0]?.id;

  const onKeyDown = (event: KeyboardEvent, index: number, card: Card) => {
    const columns = Math.max(
      1,
      getComputedStyle(
        event.currentTarget.parentElement as Element,
      ).gridTemplateColumns.split(" ").length,
    );
    const step = {
      ArrowRight: 1,
      ArrowLeft: -1,
      ArrowDown: columns,
      ArrowUp: -columns,
    }[event.key];
    if (step !== undefined) {
      const next = event.currentTarget.parentElement?.children[index + step];
      if (next instanceof HTMLElement) next.focus();
    } else if (event.key === "Enter") props.onCopy(card);
    else if (event.key === " ") props.onStack(card);
    else return;
    event.preventDefault();
  };

  return (
    <div
      className="grid"
      role="listbox"
      aria-label={props.label}
      ref={props.ref}
    >
      {cards.map((card, index) => (
        <div
          key={card.id}
          role="option"
          className={`card ${card.kind}`}
          draggable
          tabIndex={card.id === active ? 0 : -1}
          aria-selected={card.id === selected}
          onFocus={() => props.onSelect(card)}
          onKeyDown={(event) => onKeyDown(event, index, card)}
          onDoubleClick={() => props.onStack(card)}
          onDragStart={(event) => {
            event.preventDefault();
            props.onDrag(card);
          }}
        >
          <span className="kind">
            {KIND[card.kind]}
            {props.favourites.has(card.id) && (
              <span role="img" aria-label="favourite">
                {" "}
                ★
              </span>
            )}
          </span>
          <strong>{card.title}</strong>
          <span className="text">{card.text}</span>
        </div>
      ))}
    </div>
  );
}
