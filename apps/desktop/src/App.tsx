import type { Spell } from "@spellbook/cards";
import { emitTo, listen } from "@tauri-apps/api/event";
import {
  type KeyboardEvent,
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import {
  type Agent,
  commands,
  type Library,
  type Prompt,
  type Settings,
  type Skill,
} from "./bindings";
import { CardGrid } from "./CardGrid";
import { Details } from "./Details";
import { Directory } from "./Directory";
import { DRAG_SIZE, dragImage } from "./dragImage";
import { Icon } from "./Icon";
import {
  blanks,
  buildCards,
  type Card,
  flatten,
  hands,
  search,
  toParts,
  type Values,
} from "./model";
import { PromptForm } from "./PromptForm";
import { report } from "./report";
import { SettingsPage } from "./SettingsPage";
import { Stack } from "./Stack";
import { useMotion } from "./useMotion";
import { useStage } from "./useStage";

const LIMIT = 60;
/** The picture that the system drags: its size, and the card inside it. */
const PHOTO = { width: 210, height: 260, card: 132 };
const VIEWS = { cards: "Cards", directory: "Get skills", settings: "Settings" };
type View = keyof typeof VIEWS;

interface Data {
  skills: Skill[];
  agents: Agent[];
  library: Library;
  settings: Settings;
}

async function load(): Promise<Data> {
  const [skills, agents, library, settings] = await Promise.all([
    commands.listSkills(),
    commands.listAgents(),
    commands.library(),
    commands.settings(),
  ]);
  return { skills, agents, library, settings };
}

export default function App() {
  const [data, setData] = useState<Data>();
  const [message, setMessage] = useState("");
  const reload = useCallback(
    () => load().then(setData, (error) => setMessage(String(error))),
    [],
  );
  useEffect(() => {
    reload();
    const stop = listen("shown", reload);
    return () => {
      stop.then((off) => off());
    };
  }, [reload]);
  const reduced = useMotion(data?.settings.motion ?? "system");

  if (!data) return <p role="status">{message || "Loading…"}</p>;
  return (
    <Loaded
      {...data}
      reduced={reduced}
      reload={reload}
      message={message}
      setMessage={setMessage}
    />
  );
}

function Loaded(
  props: Data & {
    reduced: boolean;
    reload: () => Promise<void>;
    message: string;
    setMessage: (message: string) => void;
  },
) {
  const { skills, agents, library, settings, reduced, reload, setMessage } =
    props;
  const [view, setView] = useState<View>("cards");
  const [query, setQuery] = useState("");
  const [filter, setFilter] = useState("");
  const [selectedId, setSelectedId] = useState<string>();
  const [stackIds, setStackIds] = useState<string[]>([]);
  const [values, setValues] = useState<Values>(() =>
    Object.fromEntries(library.variables),
  );
  const [editing, setEditing] = useState<Prompt>();
  const [busy, setBusy] = useState(false);
  const input = useRef<HTMLInputElement>(null);
  const grid = useRef<HTMLDivElement>(null);
  const host = useRef<HTMLDivElement>(null);
  const health = useRef(0);
  const frame = useRef<HTMLDivElement>(null);
  const stage = useStage({
    host,
    grid,
    frame,
    style: settings.card_style,
    reduced,
    sound: settings.sound,
  });

  useEffect(() => {
    // The first picture loads fonts and shaders. Do it before the first drag.
    const face = {
      id: "",
      kind: "prompt",
      title: "Warm up",
      text: "",
    } as const;
    stage?.photo([face], PHOTO.width, PHOTO.height, PHOTO.card);
  }, [stage]);

  const cards = useMemo(() => buildCards(skills, library), [skills, library]);
  const byId = useMemo(() => new Map(cards.map((c) => [c.id, c])), [cards]);
  const favourites = useMemo(
    () => new Set(library.favourites),
    [library.favourites],
  );
  const categories = useMemo(
    () => [...new Set(cards.map((c) => c.category).filter(Boolean))].sort(),
    [cards],
  );
  const inHand = !query.trim() && !filter;
  const held = useMemo(() => hands(cards, library), [cards, library]);
  const found = useMemo(() => {
    if (inHand) return [...held.left, ...held.right];
    const [type, value] = filter.split(":");
    return search(
      cards.filter(
        (c) =>
          !type ||
          (type === "kind" && c.kind === value) ||
          (type === "favourites" && favourites.has(c.id)) ||
          (type === "category" && c.category === value),
      ),
      query,
    );
  }, [cards, held, favourites, query, filter, inHand]);
  const shown = useMemo(() => found.slice(0, LIMIT), [found]);

  // Like Spotlight, the first card is selected until the user selects another one.
  const selected = (selectedId && byId.get(selectedId)) || found[0];
  const stack = stackIds.flatMap((id) => byId.get(id) ?? []);

  useEffect(() => {
    const stop = listen("shown", () => {
      setMessage("");
      input.current?.focus();
      input.current?.select();
      stage?.deal();
      health.current ||= window.setTimeout(
        () => report(`3D cards: ${stage?.health ?? "none"}`),
        1800,
      );
    });
    const landed = listen("drag-ended", () => stage?.land());
    return () => {
      stop.then((off) => off());
      landed.then((off) => off());
    };
  }, [setMessage, stage]);

  /** Runs an action and shows `done`, or the text that the action returns. */
  const run = async (action: () => Promise<unknown>, done = "") => {
    setBusy(true);
    setMessage("Working…");
    try {
      const result = await action();
      setMessage(done || (typeof result === "string" ? result : ""));
    } catch (error) {
      setMessage(String(error));
    }
    await reload();
    setBusy(false);
  };

  /** Returns the parts to cast, or opens the first empty blank. */
  const prepare = (chosen: Card[]) => {
    const flat = flatten(chosen, cards);
    if (flat.length === 0) {
      setMessage("The cards in this combo no longer exist.");
      return;
    }
    const names = blanks(flat);
    const empty = names.find((name) => !values[name]?.trim());
    if (empty) {
      const card = chosen.find((c) =>
        blanks(flatten([c], cards)).includes(empty),
      );
      setEditing(undefined);
      setSelectedId(card?.id);
      setMessage(`Fill in “${empty}”, then cast the card.`);
      setTimeout(() =>
        document
          .querySelector<HTMLInputElement>(
            `[data-blank="${CSS.escape(empty)}"]`,
          )
          ?.focus(),
      );
      return;
    }
    if (names.length > 0)
      commands
        .rememberVariables(names.map((n) => [n, values[n] ?? ""]))
        .catch((error) => setMessage(String(error)));
    return { flat, parts: toParts(flat, values), ids: chosen.map((c) => c.id) };
  };

  const drag = (chosen: Card[]) => {
    const cast = prepare(chosen);
    if (!cast) return;
    const faces = (chosen.length === 1 ? chosen : cast.flat).map(
      ({ id, kind, title, text }) => ({ id, kind, title, text }),
    );
    const { width, height, card } = PHOTO;
    const spell: Spell = {
      style: settings.card_style,
      cards: faces,
      reduced,
      sound: settings.sound,
      width: card,
    };
    emitTo("overlay", "spell", spell);
    commands
      .dragCast(
        cast.parts,
        cast.ids,
        stage?.photo(faces, width, height, card) ?? dragImage(cast.flat),
        stage ? [width, height] : DRAG_SIZE,
      )
      .then(
        () => stage?.lift(cast.ids),
        (error) => setMessage(String(error)),
      );
  };

  const copy = (chosen: Card[]) => {
    const cast = prepare(chosen);
    if (!cast) return;
    commands.copyCast(cast.parts, cast.ids).then(
      () => {
        setMessage("Copied. Paste it into your agent.");
        for (const id of cast.ids) stage?.cast(id);
      },
      (error) => setMessage(String(error)),
    );
  };

  const addToStack = (card: Card) => {
    setStackIds((ids) => (ids.includes(card.id) ? ids : [...ids, card.id]));
    stage?.join(card.id);
  };

  useEffect(() => {
    // New results start at the top.
    if (query || filter) frame.current?.scrollTo(0, 0);
  }, [query, filter]);

  const newPrompt = () =>
    setEditing({ id: "", title: "", body: "", category: "" });

  const onSearchKey = (event: KeyboardEvent) => {
    if (event.key === "ArrowDown") {
      event.preventDefault();
      grid.current?.querySelector<HTMLElement>("[tabindex='0']")?.focus();
    } else if (event.key === "Enter" && found[0]) copy([found[0]]);
  };

  const onEscape = (event: KeyboardEvent) => {
    if (event.key !== "Escape") return;
    if (editing) setEditing(undefined);
    else if (query) setQuery("");
    else commands.hide();
  };

  const flatSelected = selected ? flatten([selected], cards) : [];
  return (
    // biome-ignore lint/a11y/noStaticElementInteractions: Escape works anywhere in the panel
    <div className="app" onKeyDown={onEscape}>
      <header data-tauri-drag-region>
        <h1 className="hidden">Spellbook: {VIEWS[view]}</h1>
        <nav>
          {Object.entries(VIEWS).map(([id, name]) => (
            <button
              key={id}
              type="button"
              aria-current={view === id ? "page" : undefined}
              onClick={() => setView(id as View)}
            >
              {name}
            </button>
          ))}
        </nav>
        <p role="status">{props.message}</p>
        <button
          type="button"
          className="quiet"
          aria-label="Close"
          title="Close (Esc)"
          onClick={() => commands.hide()}
        >
          <Icon name="close" />
        </button>
      </header>
      {view === "directory" && (
        <Directory
          installed={new Set(skills.map((s) => s.name))}
          busy={busy}
          run={run}
        />
      )}
      {view === "settings" && (
        <SettingsPage
          settings={settings}
          reduced={reduced}
          onSave={(next) => run(() => commands.saveSettings(next), "Saved.")}
          onExport={() =>
            run(async () =>
              (await commands.exportPrompts()) ? "Your prompts are saved." : "",
            )
          }
          onImport={() =>
            run(async () => {
              const result = await commands.importPrompts();
              if (!result) return "";
              const { added, skipped } = result;
              return `${added} new ${added === 1 ? "prompt" : "prompts"}. ${skipped} already here.`;
            })
          }
        />
      )}
      {/* The page stays in place, so that its 3D cards do not load again. */}
      <main
        className={inHand ? "cards in-hand" : "cards"}
        hidden={view !== "cards"}
        ref={host}
      >
        <div className="browse">
          <div className="bar">
            <input
              ref={input}
              type="search"
              aria-label="Search cards"
              placeholder={`Search ${cards.length} cards`}
              // biome-ignore lint/a11y/noAutofocus: a launcher starts in its search field
              autoFocus
              value={query}
              onChange={(e) => {
                setQuery(e.target.value);
                setSelectedId(undefined);
              }}
              onKeyDown={onSearchKey}
            />
            <select
              aria-label="Filter"
              value={filter}
              onChange={(e) => {
                setFilter(e.target.value);
                setSelectedId(undefined);
              }}
            >
              <option value="">All cards</option>
              <option value="favourites">Favourites</option>
              <option value="kind:prompt">Prompts</option>
              <option value="kind:skill">Skills</option>
              <option value="kind:combo">Combos</option>
              {categories.map((c) => (
                <option key={c} value={`category:${c}`}>
                  {c}
                </option>
              ))}
            </select>
            <button type="button" onClick={newPrompt}>
              <Icon name="plus" /> New prompt
            </button>
          </div>
          <div className="frame" ref={frame}>
            <CardGrid
              ref={grid}
              stage={stage}
              hands={inHand ? held : undefined}
              label={inHand ? "Your hands" : "Results"}
              cards={shown}
              selected={selected?.id}
              favourites={favourites}
              onSelect={(card) => {
                setSelectedId(card.id);
                setEditing(undefined);
              }}
              onDrag={(card) => drag([card])}
              onCopy={(card) => copy([card])}
              onStack={addToStack}
            />
            {found.length === 0 && (
              <div className="empty">
                {inHand ? (
                  <>
                    <h2>Your spellbook is empty</h2>
                    <p>Write a prompt, or get a skill from skills.sh.</p>
                    <div className="actions">
                      <button type="button" onClick={newPrompt}>
                        New prompt
                      </button>
                      <button
                        type="button"
                        onClick={() => setView("directory")}
                      >
                        Get skills
                      </button>
                    </div>
                  </>
                ) : (
                  <>
                    <h2>No card matches</h2>
                    <p>
                      {query.trim()
                        ? "Try another word, or look for it on skills.sh."
                        : "There are no cards of this type."}
                    </p>
                    <div className="actions">
                      <button
                        type="button"
                        onClick={() => {
                          setQuery("");
                          setFilter("");
                        }}
                      >
                        Show my cards
                      </button>
                    </div>
                  </>
                )}
              </div>
            )}
            {found.length > LIMIT && (
              <p>{found.length - LIMIT} more. Type to narrow the list.</p>
            )}
          </div>
        </div>
        {editing ? (
          <PromptForm
            key={editing.id}
            prompt={editing}
            categories={categories}
            onCancel={() => setEditing(undefined)}
            onSave={(prompt) =>
              run(async () => {
                const saved = await commands.savePrompt(prompt);
                setSelectedId(`prompt:${saved.id}`);
                setEditing(undefined);
              }, "Saved.")
            }
          />
        ) : (
          selected && (
            <Details
              key={selected.id}
              card={selected}
              names={blanks(flatSelected)}
              parts={toParts(flatSelected, values)}
              values={values}
              agents={agents}
              favourite={favourites.has(selected.id)}
              onValue={(name, value) =>
                setValues((old) => ({ ...old, [name]: value }))
              }
              onCopy={() => copy([selected])}
              onStack={() => addToStack(selected)}
              onEdit={setEditing}
              run={run}
            />
          )
        )}
        {stack.length > 0 && (
          <Stack
            cards={stack}
            onChange={(next) => setStackIds(next.map((c) => c.id))}
            onDrag={() => drag(stack)}
            onCopy={() => copy(stack)}
            onSave={(name) =>
              run(async () => {
                // A combo holds plain cards, so that a combo never contains itself.
                await commands.saveCombo({
                  id: "",
                  name,
                  cards: flatten(stack, cards).map((c) => c.id),
                });
                setStackIds([]);
              }, "Saved.")
            }
          />
        )}
      </main>
    </div>
  );
}
