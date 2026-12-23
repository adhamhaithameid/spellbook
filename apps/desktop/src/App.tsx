import { startDrag } from "@crabnebula/tauri-plugin-drag";
import { invoke } from "@tauri-apps/api/core";
import { type DragEvent, useState } from "react";
import "./app.css";

// Phase 0 spike (HANDOFF §9.1): which drag method drops text into other apps?
const TEXT =
  "SPELLBOOK-SPIKE Act as a senior front-end engineer.\nReview {{page}} — café ✓";

function dragImage(): string {
  const canvas = document.createElement("canvas");
  canvas.width = 120;
  canvas.height = 168;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("2D canvas is not available");
  ctx.fillStyle = "#1f2937";
  ctx.fillRect(0, 0, 120, 168);
  ctx.fillStyle = "#fff";
  ctx.font = "16px system-ui";
  ctx.fillText("Card", 12, 28);
  return canvas.toDataURL("image/png");
}

export default function App() {
  const [log, setLog] = useState<string[]>([]);
  const add = (line: string) => setLog((lines) => [line, ...lines].slice(0, 8));

  const onHtml5 = (e: DragEvent) => {
    e.dataTransfer.setData("text/plain", TEXT);
    e.dataTransfer.effectAllowed = "copy";
    add("html5: started");
  };

  const native = (method: "native-text" | "file") => async (e: DragEvent) => {
    e.preventDefault();
    try {
      const item =
        method === "file"
          ? [await invoke<string>("write_card_file", { body: TEXT })]
          : { data: TEXT, types: ["public.utf8-plain-text"] };
      await startDrag({ item, icon: dragImage(), mode: "copy" }, ({ result }) =>
        add(`${method}: ${result}`),
      );
      add(`${method}: started`);
    } catch (error) {
      add(`${method}: ERROR ${String(error)}`);
    }
  };

  return (
    <main>
      <ul className="cards">
        <li
          className="card"
          draggable
          onDragStart={onHtml5}
          onDragEnd={(e) => add(`html5: ended (${e.dataTransfer.dropEffect})`)}
        >
          1. HTML5 text
        </li>
        <li className="card" draggable onDragStart={native("native-text")}>
          2. Native text
        </li>
        <li className="card" draggable onDragStart={native("file")}>
          3. File (.md)
        </li>
      </ul>
      <pre aria-live="polite">
        {log.join("\n") || "Drag a card into another app."}
      </pre>
    </main>
  );
}
