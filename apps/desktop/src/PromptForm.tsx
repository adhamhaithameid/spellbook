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
      <label>
        Text. Write {"{{name}}"} for a blank.
        <textarea
          required
          rows={9}
          value={prompt.body}
          onChange={(e) => set({ body: e.target.value })}
        />
      </label>
      <div className="actions">
        <button type="submit">Save</button>
        <button type="button" onClick={props.onCancel}>
          Cancel
        </button>
      </div>
    </form>
  );
}
