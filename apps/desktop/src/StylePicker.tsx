import { STYLES, type StyleId } from "@spellbook/cards";
import { type RefObject, useEffect, useRef } from "react";
import { useStage } from "./useStage";

const KINDS = ["skill", "prompt", "combo", "skill", "prompt"] as const;

/** One real card of each style. A click selects the style and shows its spell. */
export function StylePicker(props: {
  value: StyleId;
  /** The part of the page that scrolls. */
  frame: RefObject<HTMLElement | null>;
  reduced: boolean;
  sound: boolean;
  onChange: (style: StyleId) => void;
}) {
  const host = useRef<HTMLFieldSetElement>(null);
  const grid = useRef<HTMLDivElement>(null);
  const items = useRef(new Map<StyleId, HTMLElement>());
  const stage = useStage({
    host,
    grid,
    frame: props.frame,
    style: "ticket",
    reduced: props.reduced,
    sound: props.sound,
  });

  useEffect(() => {
    stage?.sync(
      STYLES.flatMap((style, i) => {
        const element = items.current.get(style.id);
        const kind = KINDS[i % KINDS.length] ?? "skill";
        return element
          ? [
              {
                data: {
                  id: style.id,
                  kind,
                  title: style.name,
                  text: style.idea,
                },
                element,
                style: style.id,
              },
            ]
          : [];
      }),
    );
  }, [stage]);

  return (
    <fieldset className={stage ? "styles live" : "styles"} ref={host}>
      <legend>Card style</legend>
      <div className="style-grid" ref={grid}>
        {STYLES.map((style) => (
          <label
            key={style.id}
            onPointerMove={(e) => stage?.hover(style.id, e.clientX, e.clientY)}
            onPointerLeave={() => stage?.hover()}
          >
            <span
              className="sample"
              ref={(element) => {
                if (element) items.current.set(style.id, element);
              }}
            />
            <span>
              <input
                type="radio"
                name="card-style"
                value={style.id}
                checked={props.value === style.id}
                onChange={() => {
                  props.onChange(style.id);
                  stage?.cast(style.id);
                }}
              />
              {style.name}
            </span>
          </label>
        ))}
      </div>
    </fieldset>
  );
}
