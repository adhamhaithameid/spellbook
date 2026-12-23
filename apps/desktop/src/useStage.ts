import { Stage, type StyleId } from "@spellbook/cards";
import { type RefObject, useEffect, useRef, useState } from "react";
import { report } from "./report";

const RETRIES = 5;

/**
 * A 3D stage on top of page elements. Returns nothing until it is ready.
 * Without WebGL it stays empty and the page shows its plain cards.
 */
export function useStage(options: {
  /** The canvas goes in here. */
  host: RefObject<HTMLElement | null>;
  grid: RefObject<HTMLElement | null>;
  frame: RefObject<HTMLElement | null>;
  style: StyleId;
  reduced: boolean;
  sound: boolean;
}): Stage | undefined {
  const { host, grid, frame, style, reduced, sound } = options;
  const [stage, setStage] = useState<Stage>();
  const [attempt, setAttempt] = useState(0);
  const first = useRef(style);

  useEffect(() => {
    if (!host.current || !grid.current || !frame.current) return;
    const canvas = document.createElement("canvas");
    canvas.className = "stage";
    canvas.ariaHidden = "true";
    host.current.append(canvas);
    let made: Stage | undefined;
    let live = true;
    let timer = 0;
    // The system can take the graphics context away, for example under load.
    const again = () => {
      if (!live || attempt >= RETRIES) return;
      timer = window.setTimeout(() => setAttempt(attempt + 1), 400);
    };
    canvas.addEventListener("webglcontextlost", again);
    try {
      made = new Stage(canvas, grid.current, frame.current, first.current);
      made.onSlow = report;
      setStage(made);
    } catch (error) {
      report(`3D cards are not available: ${error}`);
      again();
    }
    return () => {
      live = false;
      clearTimeout(timer);
      setStage(undefined);
      made?.dispose();
      canvas.remove();
    };
  }, [host, grid, frame, attempt]);

  useEffect(() => {
    if (!stage) return;
    stage.reduced = reduced;
    stage.sound.on = sound;
    stage.setStyle(style);
    stage.wake();
  }, [stage, style, reduced, sound]);

  return stage;
}
