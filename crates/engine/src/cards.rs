//! The cards that a person sees: one list of skills, prompts and combos, search, hands and blanks.
use std::collections::{HashMap, HashSet};

use crate::{
    compose::Part,
    skills::{Location, Skill},
    store::Library,
};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum Kind {
    Skill,
    Prompt,
    Combo,
}

/// The two halves of every launcher. A combo with a skill in it is on the skill side.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum Side {
    Skills,
    Prompts,
}

/// The subject of a card. Each platform shows it with its own picture.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum Glyph {
    Accessibility,
    Bug,
    Shield,
    Scissors,
    Film,
    Cube,
    Gauge,
    Flask,
    List,
    Branch,
    Search,
    Layout,
    Palette,
    Mail,
    Megaphone,
    Pen,
    Database,
    Cloud,
    Chart,
    Book,
    Map,
    Wand,
    Chat,
    Stack,
}

/// The first match wins, so narrow words come before wide ones. `=` marks a whole word.
const WORDS: &[(Glyph, &[&str])] = &[
    (Glyph::Accessibility, &["access", "a11y", "screen reader"]),
    (Glyph::Bug, &["bug", "diagnos", "root cause", "fix"]),
    (Glyph::Shield, &["secur", "threat", "auth", "permission"]),
    (Glyph::Scissors, &["simpl", "refactor", "remov", "clean"]),
    (Glyph::Film, &["anim", "motion", "video", "transition"]),
    (Glyph::Cube, &["three", "3d", "webgl", "shader"]),
    (Glyph::Gauge, &["perf", "speed", "fast", "optimi"]),
    (Glyph::Flask, &["test", "tdd", "experiment"]),
    (Glyph::List, &["plan", "task", "spec", "roadmap"]),
    (
        Glyph::Branch,
        &["commit", "branch", "merge", "pull request", "=pr", "git"],
    ),
    (
        Glyph::Search,
        &["review", "audit", "inspect", "search", "find"],
    ),
    (
        Glyph::Layout,
        &["front", "layout", "interface", "=ui", "=ux"],
    ),
    (
        Glyph::Palette,
        &["design", "color", "colour", "brand", "theme", "figma"],
    ),
    (Glyph::Mail, &["mail", "newsletter"]),
    (
        Glyph::Megaphone,
        &["market", "launch", "social", "=ad", "=ads"],
    ),
    (Glyph::Pen, &["writ", "doc", "prose", "copy", "edit"]),
    (Glyph::Database, &["data", "sql"]),
    (Glyph::Cloud, &["cloud", "deploy", "worker"]),
    (Glyph::Chart, &["chart", "analy", "metric", "statist"]),
    (Glyph::Book, &["explain", "learn", "teach", "understand"]),
    (Glyph::Map, &["map", "architect", "structure"]),
];

fn glyph(kind: Kind, title: &str, text: &str) -> Glyph {
    if kind == Kind::Combo {
        return Glyph::Stack;
    }
    let holds = |source: &str, word: &str| match word.strip_prefix('=') {
        Some(whole) => source
            .split(|c: char| !c.is_alphanumeric())
            .any(|w| w == whole),
        None => source.contains(word),
    };
    [title, text]
        .into_iter()
        .map(str::to_lowercase)
        .find_map(|source| {
            let found = WORDS
                .iter()
                .find(|(_, words)| words.iter().any(|w| holds(&source, w)));
            found.map(|(glyph, _)| *glyph)
        })
        .unwrap_or(if kind == Kind::Skill {
            Glyph::Wand
        } else {
            Glyph::Chat
        })
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Card {
    /// `skill:tdd`, `prompt:<uuid>` or `combo:<uuid>`
    pub id: String,
    pub kind: Kind,
    pub side: Side,
    pub glyph: Glyph,
    pub title: String,
    /// The description of a skill, the text of a prompt, or the cards of a combo.
    pub text: String,
    pub category: String,
    /// Who made a skill, or empty.
    pub maker: String,
    pub favourite: bool,
    /// Unix seconds of the last cast.
    pub used_at: Option<i64>,
    /// The ids in a combo, top card first.
    pub contents: Vec<String>,
    /// Where a skill is installed.
    pub locations: Vec<Location>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq, uniffi::Enum)]
pub enum Filter {
    #[default]
    All,
    Favourites,
    Side {
        side: Side,
    },
    Kind {
        kind: Kind,
    },
    Category {
        name: String,
    },
}

impl Filter {
    fn holds(&self, card: &Card) -> bool {
        match self {
            Self::All => true,
            Self::Favourites => card.favourite,
            Self::Side { side } => card.side == *side,
            Self::Kind { kind } => card.kind == *kind,
            Self::Category { name } => card.category == *name,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct Blank {
    pub name: String,
    pub value: String,
}

/// Every card, with the order in which a person reaches for them.
#[derive(Default)]
pub struct Shelf {
    pub cards: Vec<Card>,
    /// Lower case title, category and text of each card, for the search.
    lower: Vec<[String; 3]>,
    index: HashMap<String, usize>,
    /// Favourites, then most used, then the rest.
    order: Vec<usize>,
    /// Last cast first.
    recent: Vec<usize>,
}

impl Shelf {
    pub fn new(skills: Vec<Skill>, library: Library) -> Self {
        let categories: HashMap<_, _> = library.categories.into_iter().collect();
        let favourites: HashSet<_> = library.favourites.iter().cloned().collect();
        let used: HashMap<_, _> = library.history.iter().cloned().collect();
        let category = |id: &str| categories.get(id).cloned().unwrap_or_default();
        let card = |id: String, kind, title: String, text: String, category| Card {
            side: if kind == Kind::Skill {
                Side::Skills
            } else {
                Side::Prompts
            },
            glyph: glyph(kind, &title, &text),
            favourite: favourites.contains(&id),
            used_at: used.get(&id).copied(),
            id,
            kind,
            title,
            text,
            category,
            maker: String::new(),
            contents: vec![],
            locations: vec![],
        };
        let plain: Vec<Card> = library
            .prompts
            .into_iter()
            .map(|p| {
                let id = format!("prompt:{}", p.id);
                card(id, Kind::Prompt, p.title, p.body, p.category)
            })
            .chain(skills.into_iter().map(|s| {
                let id = format!("skill:{}", s.name);
                let category = category(&id);
                Card {
                    maker: s.maker,
                    locations: s.locations,
                    ..card(id, Kind::Skill, s.name, s.description, category)
                }
            }))
            .collect();
        let titles: HashMap<_, _> = plain.iter().map(|c| (&c.id, &c.title)).collect();
        let combos: Vec<Card> = library
            .combos
            .into_iter()
            .map(|combo| {
                let id = format!("combo:{}", combo.id);
                let names: Vec<_> = combo
                    .cards
                    .iter()
                    .map(|c| titles.get(c).map_or("Missing card", |t| t.as_str()))
                    .collect();
                let category = category(&id);
                Card {
                    side: if combo.cards.iter().any(|c| c.starts_with("skill:")) {
                        Side::Skills
                    } else {
                        Side::Prompts
                    },
                    contents: combo.cards.clone(),
                    ..card(id, Kind::Combo, combo.name, names.join(" + "), category)
                }
            })
            .collect();
        let cards: Vec<Card> = combos.into_iter().chain(plain).collect();
        let lower = cards
            .iter()
            .map(|c| {
                let labels = format!("{} {}", c.category, c.maker);
                [&c.title, &labels, &c.text].map(|s| s.to_lowercase())
            })
            .collect();
        let index: HashMap<_, _> = cards
            .iter()
            .enumerate()
            .map(|(i, c)| (c.id.clone(), i))
            .collect();
        let find = |id: &String| index.get(id).copied();
        let mut seen = HashSet::new();
        let order = library
            .favourites
            .iter()
            .chain(&library.ranked)
            .filter_map(find)
            .chain(0..cards.len())
            .filter(|i| seen.insert(*i))
            .collect();
        let recent = library
            .history
            .iter()
            .filter_map(|(id, _)| find(id))
            .collect();
        Self {
            cards,
            lower,
            index,
            order,
            recent,
        }
    }

    pub fn get(&self, id: &str) -> Option<&Card> {
        self.index.get(id).map(|i| &self.cards[*i])
    }

    /// Every word must match. Title matches come first, then category, then text.
    /// Without words, the cards come in the order of use.
    pub fn search(&self, query: &str, filter: &Filter) -> Vec<Card> {
        let query = query.to_lowercase();
        let words: Vec<_> = query.split_whitespace().collect();
        let mut found: Vec<(u32, usize)> = self
            .order
            .iter()
            .copied()
            .filter(|i| filter.holds(&self.cards[*i]))
            .filter_map(|i| Some((score(&self.lower[i], &words)?, i)))
            .collect();
        found.sort_by_key(|(score, _)| std::cmp::Reverse(*score));
        found
            .into_iter()
            .map(|(_, i)| self.cards[i].clone())
            .collect()
    }

    pub fn history(&self, limit: usize) -> Vec<Card> {
        self.recent
            .iter()
            .take(limit)
            .map(|i| self.cards[*i].clone())
            .collect()
    }

    /// Opens combos into their skills and prompts, in order. Missing cards are left out.
    pub fn flatten(&self, ids: &[String]) -> Vec<&Card> {
        ids.iter()
            .filter_map(|id| self.get(id))
            .flat_map(|card| match card.kind {
                Kind::Combo => card.contents.iter().filter_map(|id| self.get(id)).collect(),
                _ => vec![card],
            })
            .collect()
    }
}

fn score([title, category, text]: &[String; 3], words: &[&str]) -> Option<u32> {
    words.iter().try_fold(0, |sum, word| {
        let points = if title == word {
            8
        } else if title.starts_with(word) {
            5
        } else if title.contains(word) {
            3
        } else if category.contains(word) {
            2
        } else if text.contains(word) {
            1
        } else {
            return None;
        };
        Some(sum + points)
    })
}

/// Splits a prompt at its `{{blanks}}`: the text before each one, its name, and the rest.
fn pieces(text: &str) -> (Vec<(&str, &str, &str)>, &str) {
    let mut found = vec![];
    let mut rest = text;
    let mut from = 0;
    while let Some(open) = rest[from..].find("{{").map(|i| i + from) {
        let Some(close) = rest[open..].find("}}").map(|i| i + open) else {
            break;
        };
        let name = rest[open + 2..close].trim();
        if name.is_empty() || name.contains(['{', '}']) {
            from = open + 1;
            continue;
        }
        found.push((&rest[..open], name, &rest[open..close + 2]));
        rest = &rest[close + 2..];
        from = 0;
    }
    (found, rest)
}

/// The names to fill in, once each. Only a prompt can have them.
pub fn blanks(cards: &[&Card]) -> Vec<String> {
    let mut names: Vec<String> = vec![];
    for card in cards.iter().filter(|c| c.kind == Kind::Prompt) {
        for (_, name, _) in pieces(&card.text).0 {
            if !names.iter().any(|n| n == name) {
                names.push(name.into());
            }
        }
    }
    names
}

/// An empty value leaves the blank in the text.
pub fn parts(cards: &[&Card], values: &HashMap<String, String>) -> Vec<Part> {
    cards
        .iter()
        .map(|card| {
            if card.kind == Kind::Skill {
                return Part::Skill {
                    name: card.title.clone(),
                };
            }
            let (found, rest) = pieces(&card.text);
            let mut text = String::new();
            for (before, name, blank) in found {
                text += before;
                let value = values.get(name).map(|v| v.trim());
                text += value.filter(|v| !v.is_empty()).unwrap_or(blank);
            }
            Part::Prompt { text: text + rest }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::store::{Combo, Prompt};

    fn skill(name: &str, description: &str) -> Skill {
        Skill {
            name: name.into(),
            maker: String::new(),
            description: description.into(),
            locations: vec![],
        }
    }
    fn library() -> Library {
        Library {
            prompts: vec![Prompt {
                id: "1".into(),
                title: "Review".into(),
                body: "Review {{ page }} with {{tool}}, then {{page}}.".into(),
                category: "Quality".into(),
            }],
            combos: vec![Combo {
                id: "9".into(),
                name: "Ship".into(),
                cards: ["skill:tdd", "gone", "prompt:1"].map(Into::into).into(),
            }],
            favourites: vec!["skill:tdd".into(), "skill:deleted".into()],
            categories: vec![("skill:tdd".into(), "Testing".into())],
            ranked: vec!["skill:review-code".into(), "skill:tdd".into()],
            history: vec![("skill:review-code".into(), 20), ("gone".into(), 10)],
        }
    }
    fn shelf() -> Shelf {
        let skills = vec![
            skill("tdd", "Test first"),
            skill("review-code", ""),
            skill("zod", "review {{y}}"),
        ];
        Shelf::new(skills, library())
    }
    fn titles(cards: Vec<Card>) -> Vec<String> {
        cards.into_iter().map(|c| c.title).collect()
    }
    fn side(side: Side) -> Filter {
        Filter::Side { side }
    }

    #[test]
    fn search_ranks_title_above_text_and_needs_every_word() {
        let find = |q| titles(shelf().search(q, &Filter::All));
        assert_eq!(find("review"), ["Review", "review-code", "Ship", "zod"]);
        assert_eq!(find("testing"), ["tdd"]);
        assert!(find("review nothing").is_empty());
    }

    #[test]
    fn without_words_favourites_and_used_cards_come_first() {
        let shelf = shelf();
        let left = titles(shelf.search("", &side(Side::Skills)));
        // The combo has a skill in it, so it is on the skill side.
        assert_eq!(left, ["tdd", "review-code", "Ship", "zod"]);
        assert_eq!(titles(shelf.search(" ", &side(Side::Prompts))), ["Review"]);
        let testing = Filter::Category {
            name: "Testing".into(),
        };
        assert_eq!(titles(shelf.search("", &testing)), ["tdd"]);
    }

    #[test]
    fn a_combo_of_prompts_is_on_the_prompt_side() {
        let mut library = library();
        library.combos[0].cards = vec!["prompt:1".into()];
        let shelf = Shelf::new(vec![], library);
        assert_eq!(shelf.get("combo:9").unwrap().side, Side::Prompts);
    }

    #[test]
    fn history_shows_cards_that_still_exist() {
        let history = shelf().history(5);
        assert_eq!(history.len(), 1);
        assert_eq!(history[0].used_at, Some(20));
    }

    #[test]
    fn a_combo_opens_in_order_without_its_missing_cards() {
        let shelf = shelf();
        let cards = shelf.flatten(&["combo:9".into()]);
        let names: Vec<_> = cards.iter().map(|c| c.title.as_str()).collect();
        assert_eq!(names, ["tdd", "Review"]);
    }

    #[test]
    fn blanks_are_found_once_and_filled_everywhere() {
        let shelf = shelf();
        let review = shelf.flatten(&["prompt:1".into()]);
        assert_eq!(blanks(&review), ["page", "tool"]);
        let values = [("page", "{{tool}} home"), ("tool", " ")]
            .map(|(k, v)| (k.to_string(), v.to_string()))
            .into();
        let Part::Prompt { text } = &parts(&review, &values)[0] else {
            panic!()
        };
        assert_eq!(
            text,
            "Review {{tool}} home with {{tool}}, then {{tool}} home."
        );
        assert!(blanks(&shelf.flatten(&["skill:zod".into()])).is_empty());
    }

    #[test]
    fn odd_braces_are_plain_text() {
        for text in [
            "{{}}", "{{ }}", "a {{b", "}}{{", "{ {a} }", "{{\u{e9}", "{{{",
        ] {
            assert!(pieces(text).0.is_empty(), "{text}");
        }
        assert_eq!(pieces("{{{a}}}").0[0].1, "a");
        assert_eq!(pieces("{{}} {{caf\u{e9}}}").0[0].1, "caf\u{e9}");
    }

    #[test]
    fn a_card_gets_the_picture_of_its_subject() {
        assert_eq!(glyph(Kind::Skill, "ui-typography", ""), Glyph::Layout);
        assert_eq!(glyph(Kind::Skill, "build", "Open a PR."), Glyph::Branch);
        assert_eq!(glyph(Kind::Skill, "prune", "guide"), Glyph::Wand);
        assert_eq!(glyph(Kind::Prompt, "Hello", ""), Glyph::Chat);
    }

    #[test]
    fn search_is_fast_enough_for_each_key_press() {
        let text = "a long description ".repeat(20);
        let skills = (0..2000)
            .map(|i| skill(&format!("skill-{i}"), &text))
            .collect();
        let shelf = Shelf::new(skills, library());
        let start = std::time::Instant::now();
        assert_eq!(shelf.search("long skill-1999", &Filter::All).len(), 1);
        assert!(start.elapsed().as_millis() < 100);
    }
}
