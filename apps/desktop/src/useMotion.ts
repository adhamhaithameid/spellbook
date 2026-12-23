import { useEffect, useState } from "react";
import type { Motion } from "./bindings";

const query = window.matchMedia("(prefers-reduced-motion: reduce)");

/** Returns `true` for reduced motion. Styles read `data-motion` on the page. */
export function useMotion(motion: Motion): boolean {
  const [system, setSystem] = useState(query.matches);
  useEffect(() => {
    const change = () => setSystem(query.matches);
    query.addEventListener("change", change);
    return () => query.removeEventListener("change", change);
  }, []);
  const reduced = motion === "system" ? system : motion === "reduced";
  useEffect(() => {
    document.documentElement.dataset.motion = reduced ? "reduced" : "full";
  }, [reduced]);
  return reduced;
}
