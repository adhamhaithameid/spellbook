import { useRef, useState } from "react";
import type { Motion, Settings, SkillFormat } from "./bindings";
import { StylePicker } from "./StylePicker";

export function SettingsPage(props: {
  settings: Settings;
  reduced: boolean;
  onSave: (settings: Settings) => void;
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
      <label>
        A skill card inserts
        <select
          value={settings.skill_format}
          onChange={(e) =>
            save({ skill_format: e.target.value as SkillFormat })
          }
        >
          <option value="auto">
            /name in coding agents, a sentence elsewhere
          </option>
          <option value="slash">Always /name</option>
          <option value="sentence">Always a sentence</option>
        </select>
      </label>
      <label>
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
      <label className="check">
        <input
          type="checkbox"
          checked={settings.sound}
          onChange={(e) => save({ sound: e.target.checked })}
        />
        Spell sounds
      </label>
      <Hotkey value={settings.hotkey} onSave={(hotkey) => save({ hotkey })} />
      <label className="check">
        <input
          type="checkbox"
          checked={settings.terminal_line_breaks}
          onChange={(e) => save({ terminal_line_breaks: e.target.checked })}
        />
        Keep line breaks in terminals
      </label>
      <p>
        Caution: a plain shell runs each line of a cast as a command when line
        breaks are kept.
      </p>
    </main>
  );
}

const MODIFIERS = ["Meta", "Alt", "Control", "Shift"];

function Hotkey(props: { value: string; onSave: (hotkey: string) => void }) {
  const [listening, setListening] = useState(false);
  return (
    <div className="field">
      <span id="hotkey">Hotkey</span>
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
        {listening ? "Press the new keys…" : props.value}
      </button>
    </div>
  );
}
