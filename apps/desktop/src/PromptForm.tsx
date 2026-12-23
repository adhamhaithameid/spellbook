import { useState } from "react";
import type { Prompt } from "./bindings";

export function PromptForm(props: {
  prompt: Prompt;
  categories: string[];
  onSave: (prompt: Prompt) => void;
  onCancel: () => void;
}) {
  const [prompt, setPrompt] = useState(props.prompt);
  const set = (change: Partial<Prompt>) => setPrompt({ ...prompt, ...change });
  return (
    <form
      className="details"
      aria-label="Prompt"
      onSubmit={(event) => {
        event.preventDefault();
        props.onSave(prompt);
      }}
    >
      <div className="scroll">
        <div className="part">
          <h2>{prompt.id ? "Edit prompt" : "New prompt"}</h2>
          <label>
            Title
            <input
              // biome-ignore lint/a11y/noAutofocus: the user asked for this form
              autoFocus
              required
              value={prompt.title}
              onChange={(e) => set({ title: e.target.value })}
            />
          </label>
          <label>
            Category
            <input
              list="categories"
              value={prompt.category}
              onChange={(e) => set({ category: e.target.value })}
            />
          </label>
          <datalist id="categories">
            {props.categories.map((c) => (
              <option key={c} value={c} />
            ))}
          </datalist>
        </div>
        <div className="part grow-part">
          <label className="grow">
            Text
            <textarea
              required
              aria-describedby="blank-help"
              value={prompt.body}
              onChange={(e) => set({ body: e.target.value })}
            />
          </label>
          <p id="blank-help">
            Write {"{{name}}"} for a blank to fill in at each cast.
          </p>
        </div>
      </div>
      <div className="foot">
        <button type="button" onClick={props.onCancel}>
          Cancel
        </button>
        <button type="submit" className="primary">
          Save
        </button>
      </div>
    </form>
  );
}
