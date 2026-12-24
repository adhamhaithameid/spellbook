//! The skills.sh directory: search over HTTP, install and update with its command line tool.
use std::{path::Path, process::Command, time::Duration};

use serde::{Deserialize, Serialize};

const CLI: &str = "skills@1.12.2";

#[derive(Debug, Serialize, Deserialize, uniffi::Record)]
pub struct Listing {
    /// `owner/repo`
    pub source: String,
    #[serde(rename = "skillId")]
    pub skill: String,
    pub installs: u32,
}

pub fn search(query: &str) -> Result<Vec<Listing>, String> {
    #[derive(Deserialize)]
    struct Response {
        skills: Vec<Listing>,
    }
    let agent: ureq::Agent = ureq::Agent::config_builder()
        .timeout_global(Some(Duration::from_secs(20)))
        .build()
        .into();
    agent
        .get("https://skills.sh/api/search")
        .query("q", query)
        .query("limit", "30")
        .call()
        .and_then(|mut r| r.body_mut().read_json::<Response>())
        .map(|r| r.skills)
        .map_err(|e| format!("skills.sh did not answer: {e}"))
}

pub fn install(home: &Path, source: &str, skill: &str) -> Result<(), String> {
    run(
        home,
        &["add", safe(source)?, "-g", "-y", "-s", safe(skill)?],
    )
}

pub fn update(home: &Path, skill: &str) -> Result<(), String> {
    run(home, &["update", safe(skill)?, "-g", "-y"])
}

/// Rejects text that the tool could read as an option, a wildcard or another path.
fn safe(value: &str) -> Result<&str, String> {
    let ok = value.starts_with(|c: char| c.is_ascii_alphanumeric())
        && !value.contains("..")
        && value
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || "-_./".contains(c));
    ok.then_some(value)
        .ok_or_else(|| format!("Not a valid skill: {value}"))
}

/// A desktop app can start without Node.js in PATH, so the user's shell finds it.
fn npx() -> Command {
    if cfg!(windows) {
        let mut command = Command::new("cmd");
        command.args(["/C", "npx", "-y"]);
        return command;
    }
    let shell = if cfg!(target_os = "macos") {
        "/bin/zsh"
    } else {
        "/bin/bash"
    };
    let mut command = Command::new(shell);
    command.args(["-ilc", "exec npx -y \"$@\"", "spellbook"]);
    command
}

fn run(home: &Path, args: &[&str]) -> Result<(), String> {
    let output = npx()
        .arg(CLI)
        .args(args)
        .env(if cfg!(windows) { "USERPROFILE" } else { "HOME" }, home)
        .env("DISABLE_TELEMETRY", "1")
        .env("NO_COLOR", "1")
        .current_dir(home)
        .stdin(std::process::Stdio::null())
        .output()
        .map_err(|e| e.to_string())?;
    if output.status.success() {
        return Ok(());
    }
    let text = [output.stdout, output.stderr].concat();
    let text = String::from_utf8_lossy(&text);
    let tail: Vec<_> = text
        .lines()
        .rev()
        .filter(|l| !l.trim().is_empty())
        .take(4)
        .collect();
    Err(
        if text.contains("command not found") || text.contains("not recognized") {
            "Node.js is required to install skills. Get it from nodejs.org.".into()
        } else {
            tail.into_iter().rev().collect::<Vec<_>>().join("\n")
        },
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Uses the network and npm. Run with `cargo test -- --ignored`.
    #[test]
    #[ignore]
    fn find_install_and_update_a_real_skill() {
        let home = tempfile::tempdir().unwrap();
        std::fs::create_dir(home.path().join(".claude")).unwrap();
        let found = search("frontend-design").unwrap();
        let listing = found
            .iter()
            .find(|l| l.source == "anthropics/skills")
            .unwrap();
        install(home.path(), &listing.source, &listing.skill).unwrap();
        let skills = crate::skills::scan(home.path());
        assert_eq!(skills.len(), 1);
        assert_eq!(skills[0].name, "frontend-design");
        update(home.path(), "frontend-design").unwrap();
        let error = install(home.path(), "anthropics/skills", "no-such-skill").unwrap_err();
        assert!(!error.is_empty());
        assert_eq!(crate::skills::scan(home.path()).len(), 1);
    }

    #[test]
    fn options_and_wildcards_are_rejected() {
        for bad in ["--all", "*", "", "../x", "a b", "a;b", "$(x)", "/etc"] {
            assert!(safe(bad).is_err(), "{bad:?}");
        }
        assert!(safe("vercel-labs/agent-skills").is_ok());
    }
}
