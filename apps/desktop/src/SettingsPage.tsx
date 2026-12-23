import { useRef, useState } from "react";
import type { Motion, Settings, SkillFormat } from "./bindings";
import { StylePicker } from "./StylePicker";

export function SettingsPage(props: {
  settings: Settings;
  reduced: boolean;
  onSave: (settings: Settings) => void;
  onExport: () => void;
  onImport: () => void;
}) {
  const { settings } = props;
  const page = useRef<HTMLElement>(null);
  const save = (change: Partial<Settings>) =>
    props.onSave({ ...settings, ...change });
  return (
    <main className="page" ref={page}>
      <StylePicker
        frame={page}
        value={settings.card_style}
        reduced={props.reduced}
        sound={settings.sound}
        onChange={(card_style) => save({ card_style })}
      />
      <h2>Casting</h2>
      <div className="group">
        <label className="row">
          A skill card inserts
          <select
            value={settings.skill_format}
            onChange={(e) =>
              save({ skill_format: e.target.value as SkillFormat })
            }
          >
            <option value="auto">/name in coding agents</option>
            <option value="slash">Always /name</option>
            <option value="sentence">Always a sentence</option>
          </select>
        </label>
        <label className="row">
          <span>
            Keep line breaks in terminals
            <small>
              Caution: a plain shell then runs each line as a command.
            </small>
          </span>
          <input
            type="checkbox"
            className="switch"
            checked={settings.terminal_line_breaks}
            onChange={(e) => save({ terminal_line_breaks: e.target.checked })}
          />
        </label>
        <Hotkey value={settings.hotkey} onSave={(hotkey) => save({ hotkey })} />
      </div>
      <h2>Prompts</h2>
      <div className="group">
        <div className="row">
          <span>
            Your prompts as a file
            <small>
              For a backup, another Mac or another person. An import never
              changes a prompt that you have.
            </small>
          </span>
          <span className="actions">
            <button type="button" onClick={props.onImport}>
              Import
            </button>
            <button type="button" onClick={props.onExport}>
              Export
            </button>
          </span>
        </div>
      </div>
      <h2>Magic</h2>
      <div className="group">
        <label className="row">
          Motion
          <select
            value={settings.motion}
            onChange={(e) => save({ motion: e.target.value as Motion })}
          >
            <option value="system">Same as macOS</option>
            <option value="full">Full</option>
            <option value="reduced">Reduced</option>
          </select>
        </label>
        <label className="row">
          Spell sounds
          <input
            type="checkbox"
            className="switch"
            checked={settings.sound}
            onChange={(e) => save({ sound: e.target.checked })}
          />
        </label>
      </div>
    </main>
  );
}

const SYMBOLS: Record<string, string> = {
  Control: "⌃",
  Alt: "⌥",
  Shift: "⇧",
  Super: "⌘",
};

/** `Alt+Space` as macOS writes it: ⌥ Space. */
const keys = (hotkey: string) =>
  hotkey
    .split("+")
    .map((key) => SYMBOLS[key] ?? key.replace(/^(Key|Digit)/, ""))
    .join(" ");

const MODIFIERS = ["Meta", "Alt", "Control", "Shift"];

function Hotkey(props: { value: string; onSave: (hotkey: string) => void }) {
  const [listening, setListening] = useState(false);
  return (
    <div className="row">
      <span id="hotkey">Open Spellbook</span>
      <button
        type="button"
        aria-describedby="hotkey"
        onClick={() => setListening(true)}
        onBlur={() => setListening(false)}
        onKeyDown={(event) => {
          if (!listening || event.key === "Tab") return;
          event.preventDefault();
          event.stopPropagation();
          if (event.key === "Escape") return setListening(false);
          if (MODIFIERS.includes(event.key)) return;
          const keys = [
            event.metaKey && "Super",
            event.ctrlKey && "Control",
            event.altKey && "Alt",
            event.shiftKey && "Shift",
          ].filter(Boolean);
          // A hotkey without a modifier would block that key in every app.
          if (keys.length === 0 || (keys.length === 1 && event.shiftKey))
            return;
          setListening(false);
          props.onSave([...keys, event.code].join("+"));
        }}
      >
        {listening ? "Press the new keys…" : keys(props.value)}
      </button>
    </div>
  );
}
