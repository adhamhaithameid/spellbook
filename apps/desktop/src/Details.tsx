import { useEffect, useState } from "react";
import Markdown from "react-markdown";
import type { Agent, Part, Prompt } from "./bindings";
import { commands } from "./bindings";
import { ConfirmButton } from "./ConfirmButton";
import type { Card, Values } from "./model";

export function Details(props: {
  card: Card;
  names: string[];
  parts: Part[];
  values: Values;
  agents: Agent[];
  favourite: boolean;
  onValue: (name: string, value: string) => void;
  onCopy: () => void;
  onStack: () => void;
  onEdit: (prompt: Prompt) => void;
  /** Runs an action, shows its error, and reloads the library. */
  run: (action: () => Promise<unknown>, done?: string) => void;
}) {
  const { card, run } = props;
  const [preview, setPreview] = useState("");
  const [body, setBody] = useState<string>();
  const parts = JSON.stringify(props.parts);

  useEffect(() => {
    let current = true;
    commands.preview(JSON.parse(parts)).then(
      (text) => current && setPreview(text),
      (error) => current && setPreview(String(error)),
    );
    return () => {
      current = false;
    };
  }, [parts]);

  return (
    <section className="details" aria-label={card.title}>
      <h2>{card.title}</h2>
      {card.kind !== "prompt" && <p>{card.text}</p>}
      {props.names.map((name) => (
        <label key={name}>
          {name}
          <input
            data-blank={name}
            value={props.values[name] ?? ""}
            onChange={(e) => props.onValue(name, e.target.value)}
          />
        </label>
      ))}
      <pre className="preview" data-testid="preview">
        {preview}
      </pre>
      <div className="actions">
        <button type="button" onClick={props.onCopy}>
          Copy
        </button>
        <button type="button" onClick={props.onStack}>
          Add to stack
        </button>
        <button
          type="button"
          aria-pressed={props.favourite}
          onClick={() =>
            run(() => commands.setFavourite(card.id, !props.favourite))
          }
        >
          Favourite
        </button>
        {card.kind === "prompt" && (
          <>
            <button type="button" onClick={() => props.onEdit(card.prompt)}>
              Edit
            </button>
            <ConfirmButton
              label="Delete"
              confirm="Delete forever?"
              onConfirm={() =>
                run(() => commands.deletePrompt(card.prompt.id), "Deleted.")
              }
            />
          </>
        )}
        {card.kind === "combo" && (
          <ConfirmButton
            label="Delete"
            confirm="Delete forever?"
            onConfirm={() =>
              run(() => commands.deleteCombo(card.combo.id), "Deleted.")
            }
          />
        )}
        {card.kind === "skill" && (
          <>
            <button
              type="button"
              onClick={() =>
                run(
                  () => commands.updateSkill(card.title),
                  `${card.title} is up to date.`,
                )
              }
            >
              Update
            </button>
            <ConfirmButton
              label="Delete"
              confirm="Move to Trash?"
              onConfirm={() =>
                run(
                  () => commands.deleteSkill(card.title),
                  `${card.title} is in the Trash.`,
                )
              }
            />
          </>
        )}
      </div>
      {card.kind !== "prompt" && (
        <CategoryField
          key={card.id}
          value={card.category}
          onSave={(name) => run(() => commands.setCategory(card.id, name))}
        />
      )}
      {card.kind === "skill" && (
        <>
          <fieldset>
            <legend>Available in</legend>
            {props.agents
              .filter((agent) => agent.installed)
              .map((agent) => {
                const at = card.skill.locations.find(
                  (l) => l.agent === agent.id,
                );
                return (
                  <label key={agent.id} className="check">
                    <input
                      type="checkbox"
                      checked={!!at}
                      disabled={at?.original}
                      onChange={() =>
                        run(() =>
                          commands.setSkillEnabled(card.title, agent.id, !at),
                        )
                      }
                    />
                    {agent.name}
                    {at?.original && " (original)"}
                  </label>
                );
              })}
          </fieldset>
          <details
            onToggle={(event) => {
              if (event.currentTarget.open && body === undefined)
                commands
                  .readSkill(card.title)
                  .then(setBody, (error) => setBody(String(error)));
            }}
          >
            <summary>Read the skill</summary>
            <div className="markdown">
              {/* Skills are third-party text: links and images must not load. */}
              <Markdown
                components={{
                  a: ({ href, children }) => (
                    <span title={href}>{children}</span>
                  ),
                  img: ({ alt }) => <span>{alt}</span>,
                }}
              >
                {body ?? "Loading…"}
              </Markdown>
            </div>
          </details>
        </>
      )}
    </section>
  );
}

function CategoryField(props: {
  value: string;
  onSave: (name: string) => void;
}) {
  const [name, setName] = useState(props.value);
  const save = () => name.trim() !== props.value && props.onSave(name);
  return (
    <label>
      Category
      <input
        value={name}
        onChange={(e) => setName(e.target.value)}
        onBlur={save}
        onKeyDown={(e) => e.key === "Enter" && save()}
      />
    </label>
  );
}
