//! Reads and manages skill folders on disk.
use std::{
    collections::{BTreeMap, HashMap},
    fs, io,
    path::{Path, PathBuf},
};

#[cfg(unix)]
use std::os::unix::fs::symlink;
#[cfg(windows)]
use std::os::windows::fs::symlink_dir as symlink;

/// The only place that knows where agents keep skills: id, name, folder below home.
const AGENTS: &[(&str, &str, &str)] = &[
    ("shared", "Shared (.agents)", ".agents/skills"),
    ("claude", "Claude Code", ".claude/skills"),
    ("codex", "Codex", ".codex/skills"),
    ("cursor", "Cursor", ".cursor/skills"),
    ("gemini", "Gemini CLI", ".gemini/skills"),
    ("opencode", "OpenCode", ".config/opencode/skills"),
];

/// The skills.sh list of where each skill came from.
const LOCK: &str = ".agents/.skill-lock.json";

#[derive(Clone, Debug, uniffi::Record)]
pub struct Agent {
    pub id: String,
    pub name: String,
    pub installed: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Location {
    pub agent: String,
    /// `false` for a link to a copy that lives somewhere else.
    pub original: bool,
}

#[derive(Clone, Debug)]
pub struct Skill {
    pub name: String,
    pub description: String,
    /// Who made it, or empty when nothing on disk says so.
    pub maker: String,
    pub locations: Vec<Location>,
}

pub fn agents(home: &Path) -> Vec<Agent> {
    AGENTS
        .iter()
        .map(|(id, name, dir)| Agent {
            id: (*id).into(),
            name: (*name).into(),
            installed: home.join(dir).parent().is_some_and(Path::is_dir),
        })
        .collect()
}

pub fn folders(home: &Path) -> Vec<PathBuf> {
    AGENTS.iter().map(|(_, _, dir)| home.join(dir)).collect()
}

fn folder(home: &Path, agent: &str) -> Result<PathBuf, String> {
    AGENTS
        .iter()
        .find(|(id, _, _)| *id == agent)
        .map(|(_, _, dir)| home.join(dir))
        .ok_or_else(|| format!("Unknown agent: {agent}"))
}

/// A skill name becomes part of a path, so it must be one plain folder name.
fn valid(name: &str) -> Result<(), String> {
    let plain = !name.is_empty() && !name.starts_with('.') && !name.contains(['/', '\\', '\0']);
    plain
        .then_some(())
        .ok_or_else(|| format!("Not a valid skill name: {name}"))
}

/// Lists skills once per name. Agents call a skill by its folder name, so links and copies are one card.
pub fn scan(home: &Path) -> Vec<Skill> {
    let mut found: BTreeMap<String, Skill> = BTreeMap::new();
    for (agent, _, dir) in AGENTS {
        let Ok(entries) = fs::read_dir(home.join(dir)) else {
            continue;
        };
        for entry in entries.flatten() {
            let Ok(name) = entry.file_name().into_string() else {
                continue;
            };
            if valid(&name).is_err() || !entry.path().join("SKILL.md").is_file() {
                continue;
            }
            let original = !entry.path().is_symlink();
            let skill = found.entry(name.clone()).or_insert_with(|| Skill {
                description: fs::read_to_string(entry.path().join("SKILL.md"))
                    .map(|text| description(&text))
                    .unwrap_or_default(),
                name,
                maker: String::new(),
                locations: vec![],
            });
            if skill.maker.is_empty() && !original {
                skill.maker = collection(&entry.path(), home).unwrap_or_default();
            }
            skill.locations.push(Location {
                agent: (*agent).into(),
                original,
            });
        }
    }
    let owners = owners(home);
    for skill in found.values_mut().filter(|s| s.maker.is_empty()) {
        skill.maker = owners.get(&skill.name).cloned().unwrap_or_default();
    }
    found.into_values().collect()
}

/// A link into `<maker>/skills/<name>` names its maker with that folder.
/// Agents' own folders, such as `.agents/skills`, name nobody.
fn collection(link: &Path, home: &Path) -> Option<String> {
    let target = fs::canonicalize(link).ok()?;
    let skills = target
        .parent()
        .filter(|p| p.file_name() == Some("skills".as_ref()))?;
    let mut maker = skills.parent()?;
    // Plugin caches hold `<plugin>/<version>/skills`. A version names nobody.
    while version(maker.file_name()?.to_str()?) {
        maker = maker.parent()?;
    }
    let name = maker.file_name()?.to_str()?;
    let home = fs::canonicalize(home).ok()?;
    (maker != home && !name.starts_with('.')).then(|| name.to_owned())
}

/// A folder such as `1.2.3`, `v2.0` or a commit hash.
fn version(name: &str) -> bool {
    let number = name.strip_prefix('v').unwrap_or(name);
    let numbered = number
        .split_once('.')
        .is_some_and(|(major, _)| !major.is_empty() && major.bytes().all(|b| b.is_ascii_digit()));
    let hash = name.len() >= 7
        && name.bytes().all(|b| b.is_ascii_hexdigit() || b == b'-')
        && name.bytes().any(|b| b.is_ascii_digit());
    numbered || hash
}

/// The GitHub owner of each skill that skills.sh installed.
fn owners(home: &Path) -> HashMap<String, String> {
    let text = fs::read_to_string(home.join(LOCK)).unwrap_or_default();
    let lock: serde_json::Value = serde_json::from_str(&text).unwrap_or_default();
    let Some(skills) = lock["skills"].as_object() else {
        return HashMap::new();
    };
    skills
        .iter()
        .filter_map(|(name, entry)| {
            let (owner, _) = entry["source"].as_str()?.split_once('/')?;
            Some((name.clone(), owner.to_owned()))
        })
        .collect()
}

fn locate(home: &Path, name: &str) -> Result<PathBuf, String> {
    valid(name)?;
    folders(home)
        .into_iter()
        .map(|dir| dir.join(name))
        .find(|path| path.join("SKILL.md").is_file())
        .ok_or_else(|| format!("{name} is not installed"))
}

/// The text of SKILL.md without its front matter.
pub fn read(home: &Path, name: &str) -> Result<String, String> {
    let text = fs::read_to_string(locate(home, name)?.join("SKILL.md")).map_err(err)?;
    Ok(split(&text)
        .map_or(text.as_str(), |(_, body)| body)
        .trim()
        .into())
}

/// Adds or removes one agent's link. Never removes an original.
pub fn set_enabled(home: &Path, name: &str, agent: &str, on: bool) -> Result<(), String> {
    let source = fs::canonicalize(locate(home, name)?).map_err(err)?;
    let dir = folder(home, agent)?;
    let path = dir.join(name);
    match (on, path.is_symlink(), path.exists()) {
        (true, _, true) | (false, false, false) => Ok(()),
        (true, true, false) => Err(format!("{name} is a broken link in this agent's folder")),
        (true, false, false) => {
            fs::create_dir_all(&dir).map_err(err)?;
            symlink(source, path).map_err(err)
        }
        (false, true, _) => unlink(&path),
        (false, false, true) => Err(format!(
            "This agent holds the original copy of {name}. Delete the skill to remove it."
        )),
    }
}

/// Moves originals to the Trash and removes links. A link's source outside the agent folders stays.
pub fn delete(
    home: &Path,
    name: &str,
    trash: impl Fn(&Path) -> Result<(), String>,
) -> Result<(), String> {
    locate(home, name)?;
    let paths = folders(home).into_iter().map(|dir| dir.join(name));
    let (links, originals): (Vec<_>, Vec<_>) = paths
        .filter(|p| p.is_symlink() || p.exists())
        .partition(|p| p.is_symlink());
    // Originals first: if the Trash fails, nothing has changed.
    for path in originals {
        trash(&path)?;
    }
    for link in links {
        unlink(&link)?;
    }
    Ok(())
}

/// Windows has a different call for a link to a folder.
fn unlink(path: &Path) -> Result<(), String> {
    if cfg!(windows) {
        fs::remove_dir(path)
    } else {
        fs::remove_file(path)
    }
    .map_err(err)
}

fn err(error: io::Error) -> String {
    error.to_string()
}

fn split(text: &str) -> Option<(&str, &str)> {
    let rest = text.trim_start_matches('\u{feff}').strip_prefix("---")?;
    let (head, body) = rest.split_once("\n---")?;
    Some((head, body.split_once('\n').map_or("", |(_, b)| b)))
}

/// Reads `description` line by line. Many real skills hold invalid YAML, so a strict parser fails.
fn description(text: &str) -> String {
    let Some((head, _)) = split(text) else {
        return String::new();
    };
    let mut lines = head.lines().skip_while(|l| !l.starts_with("description:"));
    let Some(first) = lines.next() else {
        return String::new();
    };
    let first = first["description:".len()..].trim();
    let first = if first.starts_with(['>', '|']) {
        ""
    } else {
        first
    };
    let more = lines.take_while(|l| l.is_empty() || l.starts_with([' ', '\t']));
    let text = std::iter::once(first)
        .chain(more.map(str::trim))
        .filter(|l| !l.is_empty())
        .collect::<Vec<_>>()
        .join(" ");
    for quote in ['"', '\''] {
        if let Some(inner) = text.strip_prefix(quote).and_then(|t| t.strip_suffix(quote)) {
            return inner.replace("\\\"", "\"").replace("''", "'");
        }
    }
    text
}

#[cfg(test)]
mod tests {
    use super::*;

    fn add(home: &Path, dir: &str, name: &str, text: &str) -> PathBuf {
        let path = home.join(dir).join(name);
        fs::create_dir_all(&path).unwrap();
        fs::write(path.join("SKILL.md"), text).unwrap();
        path
    }
    fn home() -> tempfile::TempDir {
        let home = tempfile::tempdir().unwrap();
        add(
            home.path(),
            ".agents/skills",
            "tdd",
            "---\nname: tdd\ndescription: Test first\n---\n# Body\n",
        );
        home
    }
    fn trash(path: &Path) -> Result<(), String> {
        fs::remove_dir_all(path).map_err(err)
    }

    #[test]
    fn linked_copies_show_once() {
        let home = home();
        set_enabled(home.path(), "tdd", "claude", true).unwrap();
        add(home.path(), ".codex/skills", "tdd", "copy");
        let skills = scan(home.path());
        assert_eq!(skills.len(), 1);
        assert_eq!(skills[0].description, "Test first");
        let originals: Vec<_> = skills[0]
            .locations
            .iter()
            .map(|l| (l.agent.as_str(), l.original))
            .collect();
        assert_eq!(
            originals,
            [("shared", true), ("claude", false), ("codex", true)]
        );
    }

    #[test]
    fn the_maker_comes_from_the_link_and_then_from_the_lock_file() {
        let home = home();
        let source = add(home.path(), "library/emil/skills", "animate", "x");
        symlink(&source, home.path().join(".agents/skills/animate")).unwrap();
        fs::write(
            home.path().join(LOCK),
            r#"{"skills":{"tdd":{"source":"mattpocock/skills"},"animate":{"source":"other/x"}}}"#,
        )
        .unwrap();
        set_enabled(home.path(), "tdd", "claude", true).unwrap();
        let makers: Vec<_> = scan(home.path())
            .into_iter()
            .map(|s| (s.name, s.maker))
            .collect();
        assert_eq!(
            makers,
            [
                ("animate".into(), "emil".into()),
                ("tdd".into(), "mattpocock".into())
            ]
        );
    }

    #[test]
    fn a_version_folder_is_not_a_maker() {
        let home = home();
        for (name, dir) in [
            ("a", "cache/superpowers/7.0.2/skills"),
            ("b", "cache/caveman/655b7d9c5431/skills"),
            ("c", "cache/playwright/7d7dbbd9bc87-be1b3418/skills"),
            ("d", "cache/37signals/skills"),
        ] {
            let source = add(home.path(), dir, name, "x");
            symlink(&source, home.path().join(".agents/skills").join(name)).unwrap();
        }
        let makers: Vec<_> = scan(home.path())
            .into_iter()
            .filter(|s| s.name != "tdd")
            .map(|s| s.maker)
            .collect();
        assert_eq!(
            makers,
            ["superpowers", "caveman", "playwright", "37signals"]
        );
    }

    #[test]
    fn broken_links_and_other_files_are_ignored() {
        let home = home();
        symlink("/nowhere", home.path().join(".agents/skills/gone")).unwrap();
        fs::write(home.path().join(".agents/skills/notes.txt"), "").unwrap();
        fs::create_dir(home.path().join(".agents/skills/empty")).unwrap();
        assert_eq!(scan(home.path()).len(), 1);
    }

    #[test]
    fn descriptions_in_real_formats() {
        for (yaml, expected) in [
            ("description: a: b", "a: b"),
            ("description: \"say \\\"hi\\\"\"", "say \"hi\""),
            ("description: 'it''s'", "it's"),
            ("description: >\n  one\n  two\nlicense: MIT", "one two"),
            ("description: |-\n  one\n\n  two", "one two"),
            ("description:\n  one", "one"),
            ("name: x", ""),
        ] {
            assert_eq!(description(&format!("---\n{yaml}\n---\n")), expected);
        }
        assert_eq!(description("no front matter"), "");
    }

    #[test]
    fn disable_removes_a_link_but_never_an_original() {
        let home = home();
        set_enabled(home.path(), "tdd", "claude", true).unwrap();
        set_enabled(home.path(), "tdd", "claude", false).unwrap();
        assert!(!home.path().join(".claude/skills/tdd").exists());
        assert!(set_enabled(home.path(), "tdd", "shared", false).is_err());
        assert!(home.path().join(".agents/skills/tdd/SKILL.md").exists());
    }

    #[test]
    fn delete_keeps_sources_outside_agent_folders() {
        let home = home();
        let outside = add(home.path(), "work", "mine", "x");
        let link = home.path().join(".agents/skills/mine");
        symlink(&outside, &link).unwrap();
        delete(home.path(), "mine", trash).unwrap();
        assert!(!link.is_symlink());
        assert!(outside.join("SKILL.md").exists());
    }

    #[test]
    fn delete_changes_nothing_when_the_trash_fails() {
        let home = home();
        set_enabled(home.path(), "tdd", "claude", true).unwrap();
        assert!(delete(home.path(), "tdd", |_| Err("full".into())).is_err());
        assert_eq!(scan(home.path())[0].locations.len(), 2);
        delete(home.path(), "tdd", trash).unwrap();
        assert!(scan(home.path()).is_empty());
    }

    #[test]
    fn names_cannot_leave_the_folder() {
        let home = home();
        for name in ["../tdd", "", ".", "..", "a/b"] {
            assert!(read(home.path(), name).is_err(), "{name:?}");
            assert!(delete(home.path(), name, trash).is_err(), "{name:?}");
        }
        assert_eq!(read(home.path(), "tdd").unwrap(), "# Body");
    }
}
