//! Turns cards into the text that a target app receives. No I/O.
use serde::{Deserialize, Serialize};

#[derive(Clone, Debug)]
pub enum Part {
    Skill { name: String },
    Prompt { text: String },
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize, uniffi::Enum)]
#[serde(rename_all = "lowercase")]
pub enum SkillFormat {
    /// `/name` in coding agents, a sentence everywhere else.
    #[default]
    Auto,
    Slash,
    Sentence,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Target {
    Terminal,
    CodingAgent,
    Other,
}

const TERMINALS: &[&str] = &[
    "com.apple.Terminal",
    "com.googlecode.iterm2",
    "com.mitchellh.ghostty",
    "net.kovidgoyal.kitty",
    "com.github.wez.wezterm",
    "org.alacritty",
    "io.alacritty",
    "dev.warp.Warp-Stable",
    "co.zeit.hyper",
];

const CODING_AGENTS: &[&str] = &[
    "com.microsoft.VSCode",
    "com.todesktop.230313mzl4w4u92", // Cursor
    "dev.zed.Zed",
    "com.openai.codex",
    "com.google.antigravity",
    "com.google.antigravity-ide",
    "ai.opencode.desktop",
    "com.t3tools.t3code",
    "dev.zcode.app",
    "com.minimax.agent",
];

/// Chat apps. A skill is a sentence there.
const CHATS: &[&str] = &["com.anthropic.claudefordesktop", "com.openai.chat"];

/// Apps where people talk to an agent, for a launcher that shows only there.
pub fn agent_apps() -> Vec<String> {
    [CHATS, CODING_AGENTS, TERMINALS]
        .concat()
        .into_iter()
        .map(Into::into)
        .collect()
}

impl Target {
    pub fn from_app_id(id: Option<&str>) -> Self {
        match id {
            Some(id) if TERMINALS.contains(&id) => Self::Terminal,
            Some(id) if CODING_AGENTS.contains(&id) => Self::CodingAgent,
            _ => Self::Other,
        }
    }
}

#[derive(Clone, Copy, Debug, Default)]
pub struct Options {
    pub skill_format: SkillFormat,
    /// Keep line breaks in terminals. A plain shell runs each line, so this is off by default.
    pub terminal_line_breaks: bool,
}

pub fn compose(parts: &[Part], target: Target, options: Options) -> String {
    let slash = match options.skill_format {
        SkillFormat::Auto => target != Target::Other,
        SkillFormat::Slash => true,
        SkillFormat::Sentence => false,
    };
    let text = parts
        .iter()
        .enumerate()
        .map(|(i, part)| match part {
            // Agents read a slash command only at the start of a message.
            Part::Skill { name } if slash && i == 0 => format!("/{name} "),
            Part::Skill { name } => format!("Use the {name} skill."),
            Part::Prompt { text } => text.trim().to_string(),
        })
        .collect::<Vec<_>>()
        .join("\n");
    let text = clean(&text);
    if target == Target::Terminal && !options.terminal_line_breaks {
        let line = text.split_whitespace().collect::<Vec<_>>().join(" ");
        // Keep the space after a lone slash command so that typing can continue.
        return if text.ends_with(' ') {
            line + " "
        } else {
            line
        };
    }
    text
}

/// Removes control characters. An escape sequence could end a terminal's paste mode early.
fn clean(text: &str) -> String {
    text.replace("\r\n", "\n")
        .replace('\r', "\n")
        .chars()
        .filter(|c| !c.is_control() || matches!(c, '\n' | '\t'))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn skill(name: &str) -> Part {
        Part::Skill { name: name.into() }
    }
    fn prompt(text: &str) -> Part {
        Part::Prompt { text: text.into() }
    }
    fn auto(parts: &[Part], target: Target) -> String {
        compose(parts, target, Options::default())
    }

    #[test]
    fn skill_is_a_command_in_agents_and_a_sentence_elsewhere() {
        assert_eq!(auto(&[skill("tdd")], Target::CodingAgent), "/tdd ");
        assert_eq!(auto(&[skill("tdd")], Target::Terminal), "/tdd ");
        assert_eq!(auto(&[skill("tdd")], Target::Other), "Use the tdd skill.");
    }

    #[test]
    fn setting_overrides_the_target() {
        let options = |skill_format| Options {
            skill_format,
            ..Options::default()
        };
        assert_eq!(
            compose(&[skill("a")], Target::Other, options(SkillFormat::Slash)),
            "/a "
        );
        assert_eq!(
            compose(
                &[skill("a")],
                Target::Terminal,
                options(SkillFormat::Sentence)
            ),
            "Use the a skill."
        );
    }

    #[test]
    fn combo_keeps_order_and_uses_one_command() {
        let parts = [skill("a"), skill("b"), prompt("Review it.")];
        assert_eq!(
            auto(&parts, Target::CodingAgent),
            "/a \nUse the b skill.\nReview it."
        );
        assert_eq!(
            auto(&[prompt("Hi."), skill("a")], Target::CodingAgent),
            "Hi.\nUse the a skill."
        );
    }

    #[test]
    fn terminal_text_never_contains_enter() {
        for text in ["a\nb", "a\r\nb", "a\rb\n", "a\n\n\tb"] {
            let out = auto(&[prompt(text)], Target::Terminal);
            assert_eq!(out, "a b", "{text:?}");
        }
        assert_eq!(auto(&[prompt("a\nb")], Target::Other), "a\nb");
    }

    #[test]
    fn control_characters_are_removed() {
        let options = Options {
            terminal_line_breaks: true,
            ..Options::default()
        };
        let out = compose(&[prompt("a\x1b[201~\x03b\nc")], Target::Terminal, options);
        assert_eq!(out, "a[201~b\nc");
    }
}
