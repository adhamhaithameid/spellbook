import type { Stage } from "@spellbook/cards";
import { type KeyboardEvent, type Ref, useEffect, useRef } from "react";
import type { Card, Hands } from "./model";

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
  /** The same cards in two fans. Without this the cards are in rows. */
  hands?: Hands;
  stage?: Stage;
  ref: Ref<HTMLDivElement>;
  onSelect: (card: Card) => void;
  onDrag: (card: Card) => void;
  onCopy: (card: Card) => void;
  onStack: (card: Card) => void;
}) {
  const { cards, selected, stage, hands } = props;
  const active = cards.some((c) => c.id === selected) ? selected : cards[0]?.id;
  const elements = useRef(new Map<string, HTMLElement>());

  useEffect(() => {
    stage?.sync(
      cards.flatMap((card) => {
        const element = elements.current.get(card.id);
        if (!element) return [];
        const { id, kind, title, text } = card;
        const data = { id, kind, title, text };
        for (const hand of ["left", "right"] as const) {
          const place = hands?.[hand].indexOf(card) ?? -1;
          if (hands && place >= 0) {
            const fan = place - (hands[hand].length - 1) / 2;
            return [{ data, element, fan, hand }];
          }
        }
        return [{ data, element }];
      }),
    );
  }, [stage, cards, hands]);

  const onKeyDown = (event: KeyboardEvent, card: Card) => {
    const list = event.currentTarget.closest("[role=listbox]") as Element;
    const columns = hands
      ? 1
      : getComputedStyle(list).gridTemplateColumns.split(" ").length;
    const step = {
      ArrowRight: 1,
      ArrowLeft: -1,
      ArrowDown: columns,
      ArrowUp: -columns,
    }[event.key];
    if (step !== undefined) {
      const all = [...list.querySelectorAll<HTMLElement>("[role=option]")];
      all[all.indexOf(event.currentTarget as HTMLElement) + step]?.focus();
    } else if (event.key === "Enter") props.onCopy(card);
    else if (event.key === " ") props.onStack(card);
    else return;
    event.preventDefault();
  };

  const option = (card: Card) => (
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
      onKeyDown={(event) => onKeyDown(event, card)}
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
  );

  return (
    <div
      className={`${hands ? "hands" : "grid"} ${stage ? "live" : ""}`}
      role="listbox"
      aria-label={props.label}
      ref={props.ref}
    >
      {hands
        ? (["left", "right"] as const).map(
            (side) =>
              hands[side].length > 0 && (
                // biome-ignore lint/a11y/useSemanticElements: a listbox can only hold groups and options
                <div
                  key={side}
                  role="group"
                  className="hand"
                  aria-label={side === "left" ? "Skills" : "Prompts"}
                >
                  {hands[side].map(option)}
                </div>
              ),
          )
        : cards.map(option)}
    </div>
  );
}
