//! The Spellbook engine: skills on disk, prompts, search, and the text that a cast inserts.
//! It has no user interface. Each platform has its own native app on top of [`Engine`].
mod cards;
mod compose;
mod groups;
mod skills;
mod skills_sh;
mod store;

use std::{
    collections::HashMap,
    path::PathBuf,
    sync::{Mutex, MutexGuard, PoisonError},
};

pub use cards::{Blank, Card, Filter, Glyph, Kind, Side};
pub use compose::SkillFormat;
use compose::{Options, Target};
pub use groups::{Basis, SkillGroup};
pub use skills::{Agent, Location};
pub use skills_sh::Listing;
use store::Store;
pub use store::{CardStyle, Combo, DockShows, Edge, Imported, Launcher, Motion, Prompt, Settings};

uniffi::setup_scaffolding!();

/// A message for the person who uses the app.
#[derive(Debug, uniffi::Error)]
pub enum Failure {
    Message { text: String },
}

impl std::fmt::Display for Failure {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        let Self::Message { text } = self;
        f.write_str(text)
    }
}
impl std::error::Error for Failure {}

impl From<String> for Failure {
    fn from(text: String) -> Self {
        Self::Message { text }
    }
}
impl From<rusqlite::Error> for Failure {
    fn from(error: rusqlite::Error) -> Self {
        error.to_string().into()
    }
}

type Answer<T = ()> = Result<T, Failure>;

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

/// All calls are safe from any thread. Calls that change something refresh the cards.
#[derive(uniffi::Object)]
pub struct Engine {
    home: PathBuf,
    store: Mutex<Store>,
    shelf: Mutex<cards::Shelf>,
}

#[uniffi::export]
impl Engine {
    /// `home` holds the agents' skill folders. `data` holds the database.
    #[uniffi::constructor]
    pub fn new(home: String, data: String) -> Answer<Self> {
        let data = PathBuf::from(data);
        std::fs::create_dir_all(&data).map_err(|e| e.to_string())?;
        let engine = Self {
            home: home.into(),
            store: Mutex::new(Store::open(&data.join("spellbook.db"))?),
            shelf: Mutex::default(),
        };
        engine.refresh()?;
        Ok(engine)
    }

    /// Reads the skills and prompts again.
    pub fn refresh(&self) -> Answer {
        let skills = skills::scan(&self.home);
        let library = lock(&self.store).library()?;
        *lock(&self.shelf) = cards::Shelf::new(skills, library);
        Ok(())
    }

    /// Without words, favourites and most used cards come first.
    pub fn search(&self, query: String, filter: Filter) -> Vec<Card> {
        lock(&self.shelf).search(&query, &filter)
    }

    pub fn card(&self, id: String) -> Option<Card> {
        lock(&self.shelf).get(&id).cloned()
    }

    /// The cards that were cast last, newest first.
    pub fn history(&self, limit: u32) -> Vec<Card> {
        lock(&self.shelf).history(limit as usize)
    }

    pub fn categories(&self) -> Vec<String> {
        let shelf = lock(&self.shelf);
        let mut names: Vec<_> = shelf.cards.iter().map(|c| c.category.clone()).collect();
        names.retain(|name| !name.is_empty());
        names.sort_by_key(|name| name.to_lowercase());
        names.dedup();
        names
    }

    /// Groups of skills that a person can keep as one card. Largest first.
    pub fn suggest_groups(&self, basis: Basis) -> Vec<SkillGroup> {
        groups::suggest(&lock(&self.shelf).cards, basis)
    }

    /// The cards that a cast really uses: combos are open, missing cards are gone.
    pub fn flatten(&self, ids: Vec<String>) -> Vec<Card> {
        let shelf = lock(&self.shelf);
        shelf.flatten(&ids).into_iter().cloned().collect()
    }

    /// The blanks of these cards, with the values from the last time.
    pub fn blanks(&self, ids: Vec<String>) -> Answer<Vec<Blank>> {
        let names = {
            let shelf = lock(&self.shelf);
            cards::blanks(&shelf.flatten(&ids))
        };
        let known: HashMap<_, _> = lock(&self.store).variables()?.into_iter().collect();
        Ok(names
            .into_iter()
            .map(|name| Blank {
                value: known.get(&name).cloned().unwrap_or_default(),
                name,
            })
            .collect())
    }

    pub fn remember(&self, blanks: Vec<Blank>) -> Answer {
        let values: Vec<_> = blanks.into_iter().map(|b| (b.name, b.value)).collect();
        Ok(lock(&self.store).remember_variables(&values)?)
    }

    /// The text for an app. Leave out `app` when it is not known.
    pub fn compose(
        &self,
        ids: Vec<String>,
        values: HashMap<String, String>,
        app: Option<String>,
    ) -> Answer<String> {
        let settings = lock(&self.store).settings()?;
        let shelf = lock(&self.shelf);
        let parts = cards::parts(&shelf.flatten(&ids), &values);
        Ok(compose::compose(
            &parts,
            Target::from_app_id(app.as_deref()),
            Options {
                skill_format: settings.skill_format,
                terminal_line_breaks: settings.terminal_line_breaks,
            },
        ))
    }

    /// Counts a cast. `method` is `drag` or `copy`. It never stores the text.
    pub fn record(&self, ids: Vec<String>, app: String, method: String) -> Answer {
        lock(&self.store).record_cast(&ids, &app, &method)?;
        self.refresh()
    }

    pub fn prompt(&self, id: String) -> Answer<Option<Prompt>> {
        Ok(lock(&self.store).prompt(&id)?)
    }

    /// An empty id makes a new prompt. Returns the card id.
    pub fn save_prompt(&self, prompt: Prompt) -> Answer<String> {
        let saved = lock(&self.store).save_prompt(prompt)?;
        self.refresh()?;
        Ok(format!("prompt:{}", saved.id))
    }

    /// Returns the card id.
    pub fn save_combo(&self, name: String, cards: Vec<String>) -> Answer<String> {
        // A combo holds plain cards, so that a combo never contains itself.
        let cards = self.flatten(cards).into_iter().map(|c| c.id).collect();
        let id = String::new();
        let saved = lock(&self.store).save_combo(Combo { id, name, cards })?;
        self.refresh()?;
        Ok(format!("combo:{}", saved.id))
    }

    /// Moves a skill to the Trash. Deletes a prompt or a combo for good.
    pub fn delete(&self, card: String) -> Answer {
        match card.split_once(':') {
            Some(("skill", name)) => {
                skills::delete(&self.home, name, throw_away)?;
                lock(&self.store).forget(&card)?;
            }
            Some(("prompt", id)) => lock(&self.store).delete_prompt(id)?,
            Some(("combo", id)) => lock(&self.store).delete_combo(id)?,
            _ => return Err(format!("Not a card: {card}").into()),
        }
        self.refresh()
    }

    pub fn set_favourite(&self, card: String, on: bool) -> Answer {
        lock(&self.store).set_favourite(&card, on)?;
        self.refresh()
    }

    pub fn set_category(&self, card: String, name: String) -> Answer {
        lock(&self.store).set_category(&card, &name)?;
        self.refresh()
    }

    /// Every prompt as JSON.
    pub fn export_prompts(&self) -> Answer<String> {
        Ok(lock(&self.store).export_prompts()?)
    }

    pub fn import_prompts(&self, json: String) -> Answer<Imported> {
        let result = lock(&self.store).import_prompts(&json)?;
        self.refresh()?;
        Ok(result)
    }

    pub fn settings(&self) -> Answer<Settings> {
        Ok(lock(&self.store).settings()?)
    }

    pub fn save_settings(&self, settings: Settings) -> Answer {
        Ok(lock(&self.store).save_settings(&settings)?)
    }

    pub fn agents(&self) -> Vec<Agent> {
        skills::agents(&self.home)
    }

    pub fn read_skill(&self, name: String) -> Answer<String> {
        Ok(skills::read(&self.home, &name)?)
    }

    pub fn set_skill_enabled(&self, name: String, agent: String, on: bool) -> Answer {
        skills::set_enabled(&self.home, &name, &agent, on)?;
        self.refresh()
    }

    /// Uses the network.
    pub fn search_directory(&self, query: String) -> Answer<Vec<Listing>> {
        Ok(skills_sh::search(&query)?)
    }

    /// Uses the network and Node.js. It can take a minute.
    pub fn install_skill(&self, source: String, skill: String) -> Answer {
        skills_sh::install(&self.home, &source, &skill)?;
        self.refresh()
    }

    /// Uses the network and Node.js. It can take a minute.
    pub fn update_skill(&self, name: String) -> Answer {
        skills_sh::update(&self.home, &name)?;
        self.refresh()
    }
}

/// The person can take the folder back from the system Trash.
fn throw_away(path: &std::path::Path) -> Result<(), String> {
    #[allow(unused_mut)]
    let mut context = trash::TrashContext::new();
    #[cfg(target_os = "macos")]
    {
        use trash::macos::{DeleteMethod, TrashContextExtMacos};
        // The Finder method needs a permission to control Finder.
        context.set_delete_method(DeleteMethod::NsFileManager);
    }
    context.delete(path).map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn engine() -> (tempfile::TempDir, Engine) {
        let home = tempfile::tempdir().unwrap();
        let skill = home.path().join(".agents/skills/tdd");
        std::fs::create_dir_all(&skill).unwrap();
        std::fs::write(
            skill.join("SKILL.md"),
            "---\ndescription: Test first\n---\n",
        )
        .unwrap();
        let path = |name: &str| home.path().join(name).to_string_lossy().into_owned();
        let engine = Engine::new(path(""), path("data")).unwrap();
        (home, engine)
    }

    #[test]
    fn a_cast_goes_from_card_to_text_to_history() {
        let (_home, engine) = engine();
        let prompt = engine
            .save_prompt(Prompt {
                id: String::new(),
                title: "Look".into(),
                body: "Look at {{file}}.\nThen stop.".into(),
                category: String::new(),
            })
            .unwrap();
        let combo = engine
            .save_combo("Both".into(), vec!["skill:tdd".into(), prompt])
            .unwrap();
        let ids = vec![combo.clone()];
        let mut blanks = engine.blanks(ids.clone()).unwrap();
        assert_eq!(blanks[0].name, "file");
        blanks[0].value = "main.rs".into();
        engine.remember(blanks.clone()).unwrap();
        assert_eq!(engine.blanks(ids.clone()).unwrap(), blanks);

        let values: HashMap<_, _> = blanks.into_iter().map(|b| (b.name, b.value)).collect();
        let text = |app: Option<&str>| {
            engine
                .compose(ids.clone(), values.clone(), app.map(Into::into))
                .unwrap()
        };
        assert_eq!(
            text(Some("com.apple.Terminal")),
            "/tdd Look at main.rs. Then stop."
        );
        assert_eq!(
            text(None),
            "Use the tdd skill.\nLook at main.rs.\nThen stop."
        );

        assert!(engine.history(5).is_empty());
        engine
            .record(ids.clone(), "app".into(), "drag".into())
            .unwrap();
        let history = engine.history(5);
        assert_eq!(history[0].id, combo);
        assert!(history[0].used_at.unwrap() > 1_700_000_000);
    }

    #[test]
    fn a_wrong_card_id_is_an_error() {
        let (_home, engine) = engine();
        assert!(engine.delete("nothing".into()).is_err());
        assert!(engine.delete("skill:../x".into()).is_err());
        assert!(engine.card("skill:tdd".into()).is_some());
    }
}
