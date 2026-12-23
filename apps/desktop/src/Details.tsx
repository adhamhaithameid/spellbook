import { useEffect, useState } from "react";
import Markdown from "react-markdown";
import type { Agent, Part, Prompt } from "./bindings";
import { commands } from "./bindings";
import { ConfirmButton } from "./ConfirmButton";
import { Icon } from "./Icon";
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

  const remove =
    card.kind === "skill"
      ? {
          confirm: "Move to Trash?",
          done: `${card.title} is in the Trash.`,
          action: () => commands.deleteSkill(card.title),
        }
      : {
          confirm: "Delete forever?",
          done: "Deleted.",
          action: () =>
            card.kind === "prompt"
              ? commands.deletePrompt(card.prompt.id)
              : commands.deleteCombo(card.combo.id),
        };

  return (
    <section className="details" aria-label={card.title}>
      <div className="scroll">
        <div className="part">
          <div className="title">
            <h2>{card.title}</h2>
            {card.kind === "prompt" && (
              <button
                type="button"
                className="quiet"
                aria-label="Edit"
                title="Edit"
                onClick={() => props.onEdit(card.prompt)}
              >
                <Icon name="pencil" />
              </button>
            )}
            <button
              type="button"
              className="quiet star"
              aria-label="Favourite"
              title={props.favourite ? "Remove from favourites" : "Favourite"}
              aria-pressed={props.favourite}
              onClick={() =>
                run(() => commands.setFavourite(card.id, !props.favourite))
              }
            >
              <Icon name={props.favourite ? "starFilled" : "star"} />
            </button>
          </div>
          {card.kind !== "prompt" && card.text && (
            <p className="about">{card.text}</p>
          )}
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
        </div>
        <div className="part">
          {card.kind === "skill" && (
            <fieldset>
              <legend>Available in</legend>
              {props.agents
                .filter((agent) => agent.installed)
                .map((agent) => {
                  const at = card.skill.locations.find(
                    (l) => l.agent === agent.id,
                  );
                  return (
                    <label key={agent.id} className="row">
                      <span>
                        {agent.name}
                        {at?.original && <small> original</small>}
                      </span>
                      <input
                        type="checkbox"
                        className="switch"
                        checked={!!at}
                        disabled={at?.original}
                        onChange={() =>
                          run(() =>
                            commands.setSkillEnabled(card.title, agent.id, !at),
                          )
                        }
                      />
                    </label>
                  );
                })}
            </fieldset>
          )}
          {card.kind === "skill" && (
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
          )}
          <details>
            <summary>Manage</summary>
            {card.kind !== "prompt" && (
              <CategoryField
                key={card.id}
                value={card.category}
                onSave={(name) =>
                  run(() => commands.setCategory(card.id, name))
                }
              />
            )}
            <div className="actions">
              {card.kind === "skill" && (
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
              )}
              <ConfirmButton
                label="Delete"
                confirm={remove.confirm}
                onConfirm={() => run(remove.action, remove.done)}
              />
            </div>
          </details>
        </div>
      </div>
      <div className="foot">
        <button type="button" onClick={props.onStack}>
          Add to stack
        </button>
        <button type="button" className="primary" onClick={props.onCopy}>
          Copy
        </button>
      </div>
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
