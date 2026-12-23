import { useEffect, useState } from "react";
import { commands, type Listing } from "./bindings";
import { ConfirmButton } from "./ConfirmButton";

export function Directory(props: {
  installed: Set<string>;
  busy: boolean;
  run: (action: () => Promise<unknown>, done?: string) => void;
}) {
  const [query, setQuery] = useState("");
  const [result, setResult] = useState<Listing[] | string>([]);

  useEffect(() => {
    if (query.trim().length < 2) {
      setResult([]);
      return;
    }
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
        aria-label="Search skills.sh"
        placeholder="Search skills.sh"
        value={query}
        onChange={(e) => setQuery(e.target.value)}
      />
      <p>
        Skills come from other people and can change what your agent does. Read
        the source before you install one.
      </p>
      {typeof result === "string" ? (
        <p role="alert">{result}</p>
      ) : (
        <ul className="rows">
          {result.map((item) => (
            <li key={`${item.source}/${item.skillId}`}>
              <span>
                <strong>{item.skillId}</strong> {item.source},{" "}
                {item.installs.toLocaleString()} installs
              </span>
              {props.installed.has(item.skillId) ? (
                <span>Installed</span>
              ) : props.busy ? (
                <span>Please wait…</span>
              ) : (
                <ConfirmButton
                  label="Install"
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
      )}
    </main>
  );
}
