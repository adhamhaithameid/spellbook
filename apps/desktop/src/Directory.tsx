import { iconFor } from "@spellbook/cards";
import { useEffect, useState } from "react";
import { commands, type Listing } from "./bindings";
import { ConfirmButton } from "./ConfirmButton";
import { Icon } from "./Icon";

const TOPICS = ["design", "testing", "review", "documentation", "security"];
const count = new Intl.NumberFormat("en", {
  notation: "compact",
  maximumFractionDigits: 1,
});

export function Directory(props: {
  installed: Set<string>;
  busy: boolean;
  run: (action: () => Promise<unknown>, done?: string) => void;
}) {
  const [query, setQuery] = useState("");
  /** Nothing while a search runs, a list, or an error. */
  const [result, setResult] = useState<Listing[] | string>();
  const asked = query.trim().length >= 2;

  useEffect(() => {
    setResult(undefined);
    if (query.trim().length < 2) return;
    let current = true;
    const timer = setTimeout(() => {
      commands.searchDirectory(query.trim()).then(
        (list) => current && setResult(list),
        (error) => current && setResult(String(error)),
      );
    }, 300);
    return () => {
      current = false;
      clearTimeout(timer);
    };
  }, [query]);

  return (
    <main className="page">
      <input
        type="search"
        className="big"
        // biome-ignore lint/a11y/noAutofocus: this page is a search
        autoFocus
        aria-label="Search skills.sh"
        placeholder="Search skills.sh"
        value={query}
        onChange={(e) => setQuery(e.target.value)}
      />
      {!asked && (
        <div className="empty">
          <h2>Find a new skill</h2>
          <p>Search by name or topic, or start with one of these.</p>
          <div className="actions">
            {TOPICS.map((topic) => (
              <button key={topic} type="button" onClick={() => setQuery(topic)}>
                {topic}
              </button>
            ))}
          </div>
        </div>
      )}
      {asked && result === undefined && <p className="note">Searching…</p>}
      {asked && typeof result === "string" && <p role="alert">{result}</p>}
      {asked && Array.isArray(result) && result.length === 0 && (
        <div className="empty">
          <h2>No skill matches “{query.trim()}”</h2>
          <p>Try a shorter or more general word.</p>
        </div>
      )}
      {asked && Array.isArray(result) && result.length > 0 && (
        <>
          <p className="note">
            Skills come from other people and can change what your agent does.
            Read the source before you install one.
          </p>
          <ul className="group rows">
            {result.map((item) => (
              <li key={`${item.source}/${item.skillId}`}>
                <svg className="icon" viewBox="0 0 256 256" aria-hidden="true">
                  <path
                    d={iconFor({
                      kind: "skill",
                      title: item.skillId,
                      text: "",
                    })}
                  />
                </svg>
                <span>
                  <strong>{item.skillId}</strong>
                  <small>
                    {item.source} · {count.format(item.installs)}{" "}
                    {item.installs === 1 ? "install" : "installs"}
                  </small>
                </span>
                {props.installed.has(item.skillId) ? (
                  <span className="done">
                    <Icon name="check" /> Installed
                  </span>
                ) : (
                  <ConfirmButton
                    label="Install"
                    disabled={props.busy}
                    confirm={`Trust ${item.source}?`}
                    onConfirm={() =>
                      props.run(
                        () => commands.installSkill(item.source, item.skillId),
                        `${item.skillId} is installed.`,
                      )
                    }
                  />
                )}
              </li>
            ))}
          </ul>
        </>
      )}
    </main>
  );
}
