import arrowUp from "@phosphor-icons/core/assets/bold/arrow-up-bold.svg?raw";
import check from "@phosphor-icons/core/assets/bold/check-bold.svg?raw";
import pencil from "@phosphor-icons/core/assets/bold/pencil-simple-bold.svg?raw";
import plus from "@phosphor-icons/core/assets/bold/plus-bold.svg?raw";
import star from "@phosphor-icons/core/assets/bold/star-bold.svg?raw";
import close from "@phosphor-icons/core/assets/bold/x-bold.svg?raw";
import starFilled from "@phosphor-icons/core/assets/fill/star-fill.svg?raw";

const path = (svg: string) => /\sd="([^"]+)"/.exec(svg)?.[1] ?? "";
const ICONS = {
  arrowUp: path(arrowUp),
  check: path(check),
  close: path(close),
  pencil: path(pencil),
  plus: path(plus),
  star: path(star),
  starFilled: path(starFilled),
};

/** A decoration. The button around it needs its own name. */
export function Icon(props: { name: keyof typeof ICONS }) {
  return (
    <svg className="icon" viewBox="0 0 256 256" aria-hidden="true">
      <path d={ICONS[props.name]} />
    </svg>
  );
}
