import { useEffect } from "react";
import type { Motion } from "./bindings";

const query = window.matchMedia("(prefers-reduced-motion: reduce)");

/** Sets `data-motion` on the page. Styles and effects read only this value. */
export function useMotion(motion: Motion) {
  useEffect(() => {
    const apply = () => {
      const reduced =
        motion === "system" ? query.matches : motion === "reduced";
      document.documentElement.dataset.motion = reduced ? "reduced" : "full";
    };
    apply();
    query.addEventListener("change", apply);
    return () => query.removeEventListener("change", apply);
  }, [motion]);
}
