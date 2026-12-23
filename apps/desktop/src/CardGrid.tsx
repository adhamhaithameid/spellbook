import type { Stage } from "@spellbook/cards";
import { type KeyboardEvent, type Ref, useEffect, useRef } from "react";
import type { Card } from "./model";

const KIND = { skill: "Skill", prompt: "Prompt", combo: "Combo" };

/**
 * The cards as page elements: focus, keys, clicks and names for screen readers.
 * The stage draws a 3D card over each one. Without a stage they show as they are.
 */
export function CardGrid(props: {
  cards: Card[];
  selected?: string;
  favourites: Set<string>;
  label: string;
  /** A fan of a few cards. Otherwise the cards are in rows. */
  hand: boolean;
  stage?: Stage;
  ref: Ref<HTMLDivElement>;
  onSelect: (card: Card) => void;
  onDrag: (card: Card) => void;
  onCopy: (card: Card) => void;
  onStack: (card: Card) => void;
}) {
  const { cards, selected, stage, hand } = props;
  const active = cards.some((c) => c.id === selected) ? selected : cards[0]?.id;
  const elements = useRef(new Map<string, HTMLElement>());

  useEffect(() => {
    stage?.sync(
      cards.flatMap((card, i) => {
        const element = elements.current.get(card.id);
        const { id, kind, title, text } = card;
        const fan = hand ? i - (cards.length - 1) / 2 : undefined;
        return element
          ? [{ data: { id, kind, title, text }, element, fan }]
          : [];
      }),
    );
  }, [stage, cards, hand]);

  const onKeyDown = (event: KeyboardEvent, index: number, card: Card) => {
    const columns = hand
      ? 1
      : getComputedStyle(
          event.currentTarget.parentElement as Element,
        ).gridTemplateColumns.split(" ").length;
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
      className={`${hand ? "hand" : "grid"} ${stage ? "live" : ""}`}
      role="listbox"
      aria-label={props.label}
      ref={props.ref}
    >
      {cards.map((card, index) => (
        <div
          key={card.id}
          ref={(element) => {
            if (element) elements.current.set(card.id, element);
            else elements.current.delete(card.id);
          }}
          role="option"
          className={`card ${card.kind}`}
          draggable
          tabIndex={card.id === active ? 0 : -1}
          aria-selected={card.id === selected}
          onFocus={() => {
            props.onSelect(card);
            stage?.hover(card.id);
          }}
          onBlur={() => stage?.hover()}
          onPointerMove={(e) => stage?.hover(card.id, e.clientX, e.clientY)}
          onPointerLeave={() => stage?.hover()}
          onPointerDown={() => stage?.press(card.id)}
          onPointerUp={() => stage?.press()}
          onKeyDown={(event) => onKeyDown(event, index, card)}
          onDoubleClick={() => props.onStack(card)}
          onDragStart={(event) => {
            event.preventDefault();
            stage?.press();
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
