//! Suggests groups of skills from their maker, their name and their subject.
use std::collections::{BTreeMap, BTreeSet};

use crate::cards::{Card, Glyph, Kind};

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum Basis {
    Maker,
    Name,
    Topic,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct SkillGroup {
    pub title: String,
    /// The ids of the skills, in name order.
    pub cards: Vec<String>,
}

/// A group needs this many skills. Two are quicker to stack by hand.
const SMALLEST: usize = 3;

/// Words in a name that say nothing about the subject.
const EMPTY: &[&str] = &[
    "a", "an", "and", "for", "in", "of", "on", "the", "to", "with",
];

/// A skill can be in several groups. A group that is already a combo is left out.
pub fn suggest(cards: &[Card], basis: Basis) -> Vec<SkillGroup> {
    let saved: BTreeSet<BTreeSet<&str>> = cards
        .iter()
        .filter(|c| c.kind == Kind::Combo)
        .map(|c| {
            c.contents
                .iter()
                .map(String::as_str)
                .collect::<BTreeSet<_>>()
        })
        .collect();
    let mut skills: Vec<&Card> = cards.iter().filter(|c| c.kind == Kind::Skill).collect();
    skills.sort_by_key(|c| c.title.to_lowercase());
    let mut found: BTreeMap<String, Vec<String>> = BTreeMap::new();
    for skill in skills {
        for title in titles(skill, basis) {
            found.entry(title).or_default().push(skill.id.clone());
        }
    }
    let mut groups: Vec<SkillGroup> = found
        .into_iter()
        .filter(|(_, cards)| {
            cards.len() >= SMALLEST
                && !saved.contains(&cards.iter().map(String::as_str).collect::<BTreeSet<_>>())
        })
        .map(|(title, cards)| SkillGroup { title, cards })
        .collect();
    groups.sort_by_key(|g| std::cmp::Reverse(g.cards.len()));
    groups
}

fn titles(skill: &Card, basis: Basis) -> Vec<String> {
    match basis {
        Basis::Maker => (!skill.maker.is_empty())
            .then(|| skill.maker.clone())
            .into_iter()
            .collect(),
        Basis::Name => {
            let name = skill.title.to_lowercase();
            let mut words: Vec<String> = name
                .split(|c: char| !c.is_alphanumeric())
                .filter(|w| w.len() > 1 && !EMPTY.contains(w))
                .map(Into::into)
                .collect();
            words.sort();
            words.dedup();
            words
        }
        Basis::Topic => topic(skill.glyph).map(Into::into).into_iter().collect(),
    }
}

/// The glyph of a card is its subject. A skill with no known subject is in no group.
fn topic(glyph: Glyph) -> Option<&'static str> {
    Some(match glyph {
        Glyph::Accessibility => "Accessibility",
        Glyph::Bug => "Bugs",
        Glyph::Shield => "Security",
        Glyph::Scissors => "Cleanup",
        Glyph::Film => "Motion",
        Glyph::Cube => "3D",
        Glyph::Gauge => "Performance",
        Glyph::Flask => "Testing",
        Glyph::List => "Planning",
        Glyph::Branch => "Git",
        Glyph::Search => "Review and search",
        Glyph::Layout => "Interface",
        Glyph::Palette => "Design",
        Glyph::Mail => "Email",
        Glyph::Megaphone => "Marketing",
        Glyph::Pen => "Writing",
        Glyph::Database => "Data",
        Glyph::Cloud => "Cloud",
        Glyph::Chart => "Analysis",
        Glyph::Book => "Learning",
        Glyph::Map => "Architecture",
        Glyph::Wand | Glyph::Chat | Glyph::Stack => return None,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{cards::Shelf, skills::Skill, store::Combo, store::Library};

    fn skill(name: &str, maker: &str, description: &str) -> Skill {
        Skill {
            name: name.into(),
            maker: maker.into(),
            description: description.into(),
            locations: vec![],
        }
    }

    fn shelf(combos: Vec<Combo>) -> Shelf {
        let skills = vec![
            skill("write-docs", "me", "prose"),
            skill("write-prd", "me", "a plan"),
            skill("write-adr", "me", "prose"),
            skill("zzz", "", "nothing known"),
        ];
        Shelf::new(
            skills,
            Library {
                combos,
                ..Library::default()
            },
        )
    }

    fn found(shelf: &Shelf, basis: Basis) -> Vec<(String, usize)> {
        suggest(&shelf.cards, basis)
            .into_iter()
            .map(|g| (g.title, g.cards.len()))
            .collect()
    }

    #[test]
    fn skills_group_by_maker_name_and_topic() {
        let shelf = shelf(vec![]);
        assert_eq!(found(&shelf, Basis::Maker), [("me".into(), 3)]);
        assert_eq!(found(&shelf, Basis::Name), [("write".into(), 3)]);
        assert_eq!(found(&shelf, Basis::Topic), [("Writing".into(), 3)]);
    }

    #[test]
    fn a_saved_group_is_not_suggested_again() {
        let cards = ["skill:write-prd", "skill:write-adr", "skill:write-docs"];
        let shelf = shelf(vec![Combo {
            id: "1".into(),
            name: "Writers".into(),
            cards: cards.map(Into::into).into(),
        }]);
        assert!(found(&shelf, Basis::Maker).is_empty());
    }
}
