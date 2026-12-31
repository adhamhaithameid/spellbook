//! Local database: prompts, combos, favourites, settings and usage counts.
use std::path::Path;

use rusqlite::{Connection, OptionalExtension, Result, Row, params};
use serde::{Deserialize, Serialize};

use crate::compose::{SkillFormat, agent_apps};

/// Append only. The index of an entry is the database version before it runs.
const MIGRATIONS: &[&str] = &["
    CREATE TABLE prompts (
        id TEXT PRIMARY KEY, title TEXT NOT NULL, body TEXT NOT NULL,
        category TEXT NOT NULL, updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    ) STRICT;
    CREATE TABLE combos (id TEXT PRIMARY KEY, name TEXT NOT NULL, cards TEXT NOT NULL) STRICT;
    CREATE TABLE favourites (card TEXT PRIMARY KEY) STRICT;
    CREATE TABLE categories (card TEXT PRIMARY KEY, name TEXT NOT NULL) STRICT;
    CREATE TABLE variables (name TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT;
    CREATE TABLE settings (id INTEGER PRIMARY KEY CHECK (id = 1), json TEXT NOT NULL) STRICT;
    CREATE TABLE casts (
        card TEXT NOT NULL, target TEXT NOT NULL, method TEXT NOT NULL,
        at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    ) STRICT;
    CREATE INDEX casts_card ON casts (card, at);
"];

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Prompt {
    pub id: String,
    pub title: String,
    pub body: String,
    pub category: String,
}

/// The version of the prompt file. Increase it when an older app cannot read the file.
const FILE_VERSION: u32 = 1;

#[derive(Serialize, Deserialize)]
struct PromptFile {
    spellbook: u32,
    prompts: Vec<SharedPrompt>,
}

/// A prompt without its id, which has a meaning on one Mac only.
#[derive(Serialize, Deserialize)]
struct SharedPrompt {
    title: String,
    text: String,
    #[serde(default)]
    category: String,
}

#[derive(Debug, Default, PartialEq, Eq, uniffi::Record)]
pub struct Imported {
    pub added: u32,
    /// Prompts that were already here.
    pub skipped: u32,
}

/// Cards are ids such as `skill:tdd` and `prompt:<uuid>`, top card first.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Combo {
    pub id: String,
    pub name: String,
    pub cards: Vec<String>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize, uniffi::Enum)]
#[serde(rename_all = "lowercase")]
pub enum Motion {
    /// Follows the macOS "Reduce motion" setting.
    #[default]
    System,
    Full,
    Reduced,
}

/// How the cards look and what they do when they are cast.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize, uniffi::Enum)]
#[serde(rename_all = "lowercase")]
pub enum CardStyle {
    #[default]
    Ticket,
    Trading,
    Arcane,
    Tarot,
    Desk,
}

/// What opens with the hotkey or the menu bar icon.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize, uniffi::Enum)]
#[serde(rename_all = "lowercase")]
pub enum Launcher {
    /// A search window in the middle of the screen.
    #[default]
    Window,
    /// A small bar at the edge of the screen.
    Dock,
    /// The notch, or the same place on a screen without one.
    Notch,
    /// The library with two hands of cards.
    Cards,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize, uniffi::Enum)]
#[serde(rename_all = "lowercase")]
pub enum DockShows {
    /// Only while one of `dock_apps` is in front.
    #[default]
    Apps,
    Always,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize, uniffi::Enum)]
#[serde(rename_all = "lowercase")]
pub enum Edge {
    Left,
    /// The default, because agents have their text box at the bottom.
    #[default]
    Right,
    Bottom,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct Settings {
    pub skill_format: SkillFormat,
    pub terminal_line_breaks: bool,
    pub motion: Motion,
    pub card_style: CardStyle,
    pub sound: bool,
    pub hotkey: String,
    pub launcher: Launcher,
    pub dock_shows: DockShows,
    pub dock_edge: Edge,
    /// App ids, for example bundle ids on macOS.
    pub dock_apps: Vec<String>,
    /// The person has seen the introduction.
    pub intro_seen: bool,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            skill_format: SkillFormat::Auto,
            terminal_line_breaks: false,
            motion: Motion::System,
            card_style: CardStyle::Ticket,
            sound: true,
            hotkey: "Alt+Space".into(),
            launcher: Launcher::Window,
            dock_shows: DockShows::Apps,
            dock_edge: Edge::Right,
            dock_apps: agent_apps(),
            intro_seen: false,
        }
    }
}

#[derive(Debug, Default)]
pub struct Library {
    pub prompts: Vec<Prompt>,
    pub combos: Vec<Combo>,
    pub favourites: Vec<String>,
    pub categories: Vec<(String, String)>,
    /// Most used first. Recent casts count more.
    pub ranked: Vec<String>,
    /// Card and time of its last cast in Unix seconds, newest first.
    pub history: Vec<(String, i64)>,
}

pub struct Store(Connection);

impl Store {
    pub fn open(path: &Path) -> Result<Self> {
        Self::prepare(Connection::open(path)?)
    }

    fn prepare(mut db: Connection) -> Result<Self> {
        let version: u32 = db.query_row("PRAGMA user_version", [], |r| r.get(0))?;
        for (i, sql) in MIGRATIONS.iter().enumerate().skip(version as usize) {
            let tx = db.transaction()?;
            tx.execute_batch(sql)?;
            tx.pragma_update(None, "user_version", i as u32 + 1)?;
            if i == 0 {
                for (title, category, body) in STARTERS {
                    tx.execute(
                        "INSERT INTO prompts (id, title, category, body) VALUES (?, ?, ?, ?)",
                        params![new_id(), title, category, body],
                    )?;
                }
            }
            tx.commit()?;
        }
        Ok(Self(db))
    }

    fn all<T>(&self, sql: &str, map: impl FnMut(&Row) -> Result<T>) -> Result<Vec<T>> {
        self.0.prepare(sql)?.query_map([], map)?.collect()
    }

    pub fn library(&self) -> Result<Library> {
        let pair = |r: &Row| Ok((r.get(0)?, r.get(1)?));
        Ok(Library {
            prompts: self.all(
                "SELECT id, title, body, category FROM prompts ORDER BY title COLLATE NOCASE",
                prompt_row,
            )?,
            combos: self.all(
                "SELECT id, name, cards FROM combos ORDER BY name COLLATE NOCASE",
                |r| {
                    Ok(Combo {
                        id: r.get(0)?,
                        name: r.get(1)?,
                        cards: serde_json::from_str(&r.get::<_, String>(2)?).unwrap_or_default(),
                    })
                },
            )?,
            favourites: self.all("SELECT card FROM favourites ORDER BY rowid", |r| r.get(0))?,
            categories: self.all("SELECT card, name FROM categories", pair)?,
            ranked: self.all(
                "SELECT card FROM casts GROUP BY card
                 ORDER BY SUM(1.0 / (1 + julianday('now') - julianday(at))) DESC, MAX(rowid) DESC
                 LIMIT 20",
                |r| r.get(0),
            )?,
            history: self.all(
                "SELECT card, unixepoch(MAX(at)) FROM casts GROUP BY card ORDER BY MAX(rowid) DESC",
                pair_time,
            )?,
        })
    }

    pub fn prompt(&self, id: &str) -> Result<Option<Prompt>> {
        self.0
            .query_row(
                "SELECT id, title, body, category FROM prompts WHERE id = ?",
                [id],
                prompt_row,
            )
            .optional()
    }

    /// Values from the last time, by blank name.
    pub fn variables(&self) -> Result<Vec<(String, String)>> {
        self.all("SELECT name, value FROM variables", |r| {
            Ok((r.get(0)?, r.get(1)?))
        })
    }

    pub fn save_prompt(&self, mut prompt: Prompt) -> std::result::Result<Prompt, String> {
        prompt.title = required(&prompt.title, "title")?;
        required(&prompt.body, "text")?;
        prompt.category = prompt.category.trim().into();
        if prompt.id.is_empty() {
            prompt.id = new_id();
        }
        self.0
            .execute(
                "INSERT INTO prompts (id, title, body, category) VALUES (?, ?, ?, ?)
                 ON CONFLICT (id) DO UPDATE SET title = excluded.title, body = excluded.body,
                 category = excluded.category, updated_at = CURRENT_TIMESTAMP",
                params![prompt.id, prompt.title, prompt.body, prompt.category],
            )
            .map_err(|e| e.to_string())?;
        Ok(prompt)
    }

    /// Every prompt as JSON, for a backup or another person.
    pub fn export_prompts(&self) -> std::result::Result<String, String> {
        let prompts = self
            .library()
            .map_err(|e| e.to_string())?
            .prompts
            .into_iter()
            .map(|p| SharedPrompt {
                title: p.title,
                text: p.body,
                category: p.category,
            })
            .collect();
        serde_json::to_string_pretty(&PromptFile {
            spellbook: FILE_VERSION,
            prompts,
        })
        .map_err(|e| e.to_string())
    }

    /// Adds the prompts of a file. It never changes a prompt that is already here.
    /// A file with one bad prompt adds nothing.
    pub fn import_prompts(&self, json: &str) -> std::result::Result<Imported, String> {
        let file: PromptFile = serde_json::from_str(json)
            .map_err(|e| format!("This is not a Spellbook prompt file: {e}"))?;
        if file.spellbook > FILE_VERSION {
            return Err("This file is from a newer version of Spellbook.".into());
        }
        let text = |e: rusqlite::Error| e.to_string();
        let mut known: std::collections::HashSet<(String, String)> = self
            .library()
            .map_err(text)?
            .prompts
            .into_iter()
            .map(|p| (p.title, p.body))
            .collect();
        let mut result = Imported::default();
        // Dropping the transaction before the commit undoes everything.
        let change = self.0.unchecked_transaction().map_err(text)?;
        for prompt in file.prompts {
            if known.insert((prompt.title.trim().into(), prompt.text.clone())) {
                self.save_prompt(Prompt {
                    id: String::new(),
                    title: prompt.title,
                    body: prompt.text,
                    category: prompt.category,
                })?;
                result.added += 1;
            } else {
                result.skipped += 1;
            }
        }
        change.commit().map_err(text)?;
        Ok(result)
    }

    pub fn delete_prompt(&self, id: &str) -> Result<()> {
        self.0.execute("DELETE FROM prompts WHERE id = ?", [id])?;
        self.forget(&format!("prompt:{id}"))
    }

    pub fn save_combo(&self, mut combo: Combo) -> std::result::Result<Combo, String> {
        combo.name = required(&combo.name, "name")?;
        if combo.cards.is_empty() {
            return Err("A combo needs at least one card.".into());
        }
        if combo.id.is_empty() {
            combo.id = new_id();
        }
        let cards = serde_json::to_string(&combo.cards).map_err(|e| e.to_string())?;
        self.0
            .execute(
                "INSERT OR REPLACE INTO combos (id, name, cards) VALUES (?, ?, ?)",
                params![combo.id, combo.name, cards],
            )
            .map_err(|e| e.to_string())?;
        Ok(combo)
    }

    pub fn delete_combo(&self, id: &str) -> Result<()> {
        self.0.execute("DELETE FROM combos WHERE id = ?", [id])?;
        self.forget(&format!("combo:{id}"))
    }

    /// Removes a deleted card's favourite and category. Usage counts stay.
    pub fn forget(&self, card: &str) -> Result<()> {
        self.0
            .execute("DELETE FROM favourites WHERE card = ?", [card])?;
        self.0
            .execute("DELETE FROM categories WHERE card = ?", [card])?;
        Ok(())
    }

    pub fn set_favourite(&self, card: &str, on: bool) -> Result<()> {
        let sql = if on {
            "INSERT OR IGNORE INTO favourites (card) VALUES (?)"
        } else {
            "DELETE FROM favourites WHERE card = ?"
        };
        self.0.execute(sql, [card]).map(drop)
    }

    pub fn set_category(&self, card: &str, name: &str) -> Result<()> {
        if name.trim().is_empty() {
            self.0
                .execute("DELETE FROM categories WHERE card = ?", [card])
        } else {
            self.0.execute(
                "INSERT OR REPLACE INTO categories (card, name) VALUES (?, ?)",
                [card, name.trim()],
            )
        }
        .map(drop)
    }

    pub fn remember_variables(&self, values: &[(String, String)]) -> Result<()> {
        for (name, value) in values {
            self.0.execute(
                "INSERT OR REPLACE INTO variables (name, value) VALUES (?, ?)",
                [name, value],
            )?;
        }
        Ok(())
    }

    pub fn record_cast(&self, cards: &[String], target: &str, method: &str) -> Result<()> {
        for card in cards {
            self.0.execute(
                "INSERT INTO casts (card, target, method) VALUES (?, ?, ?)",
                [card, target, method],
            )?;
        }
        Ok(())
    }

    pub fn settings(&self) -> Result<Settings> {
        let json: Option<String> = self
            .0
            .query_row("SELECT json FROM settings", [], |r| r.get(0))
            .optional()?;
        // Start from the defaults, so that settings from an older version stay valid.
        let mut value = serde_json::json!(Settings::default());
        if let Some(Ok(serde_json::Value::Object(saved))) = json.map(|j| serde_json::from_str(&j)) {
            value
                .as_object_mut()
                .into_iter()
                .for_each(|v| v.extend(saved.clone()));
        }
        Ok(serde_json::from_value(value).unwrap_or_default())
    }

    pub fn save_settings(&self, settings: &Settings) -> std::result::Result<(), String> {
        let json = serde_json::to_string(settings).map_err(|e| e.to_string())?;
        self.0
            .execute(
                "INSERT OR REPLACE INTO settings (id, json) VALUES (1, ?)",
                [json],
            )
            .map(drop)
            .map_err(|e| e.to_string())
    }
}

fn prompt_row(r: &Row) -> Result<Prompt> {
    Ok(Prompt {
        id: r.get(0)?,
        title: r.get(1)?,
        body: r.get(2)?,
        category: r.get(3)?,
    })
}

fn pair_time(r: &Row) -> Result<(String, i64)> {
    Ok((r.get(0)?, r.get(1)?))
}

fn new_id() -> String {
    uuid::Uuid::new_v4().to_string()
}

fn required(value: &str, what: &str) -> std::result::Result<String, String> {
    let value = value.trim();
    (!value.is_empty())
        .then(|| value.into())
        .ok_or_else(|| format!("Add a {what}."))
}

/// Written for Spellbook, so they share its licence: title, category, text.
const STARTERS: &[(&str, &str, &str)] = &[
    (
        "Find the root cause",
        "Debug",
        "This fails: {{problem}}\n\nReproduce it first. Then find the root cause, not only the symptom. Show the evidence before you change code. After the fix, run the same steps again.",
    ),
    (
        "Review my change",
        "Review",
        "Review the current diff for {{goal}}.\n\nList real defects only, most serious first. For each one, give the file, the line, how it fails and the smallest fix. Say so if you find nothing.",
    ),
    (
        "Explain this code",
        "Learn",
        "Explain how {{topic}} works in this codebase.\n\nStart with one sentence. Then follow the main path from start to end and name the files. Finish with the part that surprises new people.",
    ),
    (
        "Plan before code",
        "Plan",
        "I want to build {{feature}}.\n\nDo not write code yet. Ask me about the decisions that change the design. Then give a short plan with the files to change, the risks and how we prove it works.",
    ),
    (
        "Write tests first",
        "Test",
        "Add tests for {{behaviour}}.\n\nWrite one failing test, make it pass, then continue with the next. Test what a user can observe, not internal details.",
    ),
    (
        "Make it simpler",
        "Refactor",
        "Simplify {{file}} without a change in behaviour.\n\nRemove code before you add code. Keep the public interface. Run the tests before and after.",
    ),
    (
        "Check accessibility",
        "Design",
        "Check {{screen}} for accessibility.\n\nTest keyboard use, focus order, names for screen readers, contrast and reduced motion. Fix clear defects and list the ones that need a decision.",
    ),
    (
        "Senior front-end engineer",
        "Role",
        "Act as a senior front-end engineer. Work on {{page}} with {{framework}}.\n\nReuse existing components. Cover the loading, empty and error states. Keep it fast and usable with a keyboard.",
    ),
];

#[cfg(test)]
mod tests {
    use super::*;

    fn store() -> Store {
        Store::prepare(Connection::open_in_memory().unwrap()).unwrap()
    }
    fn prompt(title: &str, body: &str) -> Prompt {
        Prompt {
            id: String::new(),
            title: title.into(),
            body: body.into(),
            category: "Test".into(),
        }
    }

    #[test]
    fn data_survives_a_restart_and_starters_are_added_once() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("db");
        let first = Store::open(&path).unwrap();
        let saved = first.save_prompt(prompt("Mine", "text")).unwrap();
        for p in first.library().unwrap().prompts {
            if p.id != saved.id {
                first.delete_prompt(&p.id).unwrap();
            }
        }
        drop(first);
        let again = Store::open(&path).unwrap().library().unwrap();
        assert_eq!(again.prompts, [saved]);
    }

    #[test]
    fn bad_data_is_rejected() {
        let store = store();
        assert!(store.save_prompt(prompt(" ", "x")).is_err());
        assert!(store.save_prompt(prompt("x", "\n")).is_err());
        let combo = Combo {
            id: String::new(),
            name: "x".into(),
            cards: vec![],
        };
        assert!(store.save_combo(combo).is_err());
    }

    #[test]
    fn deleting_a_card_removes_its_favourite() {
        let store = store();
        let saved = store.save_prompt(prompt("Mine", "text")).unwrap();
        let card = format!("prompt:{}", saved.id);
        store.set_favourite(&card, true).unwrap();
        store.set_favourite(&card, true).unwrap();
        assert_eq!(store.library().unwrap().favourites, [card]);
        store.delete_prompt(&saved.id).unwrap();
        assert!(store.library().unwrap().favourites.is_empty());
    }

    #[test]
    fn recent_casts_rank_above_old_ones() {
        let store = store();
        for _ in 0..3 {
            store.record_cast(&["old".into()], "", "drag").unwrap();
        }
        store
            .0
            .execute("UPDATE casts SET at = datetime('now', '-60 days')", [])
            .unwrap();
        store.record_cast(&["new".into()], "", "drag").unwrap();
        assert_eq!(store.library().unwrap().ranked, ["new", "old"]);
    }

    #[test]
    fn exported_prompts_come_back_once() {
        let from = store();
        let count = from.library().unwrap().prompts.len() as u32;
        let file = from.export_prompts().unwrap();
        assert!(!file.contains("\"id\""));
        let to = store();
        for prompt in to.library().unwrap().prompts {
            to.delete_prompt(&prompt.id).unwrap();
        }
        let all = Imported {
            added: count,
            skipped: 0,
        };
        assert_eq!(to.import_prompts(&file).unwrap(), all);
        let none = Imported {
            added: 0,
            skipped: count,
        };
        assert_eq!(to.import_prompts(&file).unwrap(), none);
        let texts = |s: &Store| {
            let mut all: Vec<_> = s.library().unwrap().prompts;
            all.sort_by(|a, b| a.title.cmp(&b.title));
            all.into_iter()
                .map(|p| (p.title, p.body, p.category))
                .collect::<Vec<_>>()
        };
        assert_eq!(texts(&from), texts(&to));
    }

    #[test]
    fn a_bad_prompt_file_adds_nothing() {
        let store = store();
        let before = store.library().unwrap().prompts.len();
        for bad in [
            "hello",
            "{}",
            r#"{"spellbook":2,"prompts":[]}"#,
            r#"{"spellbook":1,"prompts":[{"title":"Good","text":"x"},{"title":" ","text":"y"}]}"#,
        ] {
            assert!(store.import_prompts(bad).is_err(), "{bad}");
        }
        assert_eq!(store.library().unwrap().prompts.len(), before);
    }

    #[test]
    fn settings_from_an_older_version_get_defaults() {
        let store = store();
        assert_eq!(store.settings().unwrap(), Settings::default());
        store
            .0
            .execute(
                "INSERT INTO settings VALUES (1, '{\"motion\":\"reduced\"}')",
                [],
            )
            .unwrap();
        let settings = store.settings().unwrap();
        assert_eq!(settings.motion, Motion::Reduced);
        assert_eq!(settings.hotkey, "Alt+Space");
        assert_eq!(settings.card_style, CardStyle::Ticket);
        assert_eq!(settings.launcher, Launcher::Window);
    }
}
