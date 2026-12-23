mod compose;
mod drag;
mod effects;
mod files;
mod shell;
mod skills;
mod skills_sh;
mod store;

use std::{
    path::PathBuf,
    sync::{Mutex, MutexGuard, PoisonError},
};

use compose::{Options, Part, Target};
use store::{Combo, Imported, Library, Prompt, Settings, Store};
use tauri::{AppHandle, Emitter, Manager, State, WebviewWindow};
use tauri_specta::{Builder, collect_commands};

type Answer<T = ()> = Result<T, String>;

struct App {
    home: PathBuf,
    store: Mutex<Store>,
}

impl App {
    fn store(&self) -> MutexGuard<'_, Store> {
        self.store.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn options(&self) -> Answer<Options> {
        let settings = self.store().settings().map_err(text)?;
        Ok(Options {
            skill_format: settings.skill_format,
            terminal_line_breaks: settings.terminal_line_breaks,
        })
    }
}

fn text(error: impl ToString) -> String {
    error.to_string()
}

#[tauri::command(async)]
fn list_agents(app: State<App>) -> Vec<skills::Agent> {
    skills::agents(&app.home)
}

#[tauri::command(async)]
fn list_skills(app: State<App>) -> Vec<skills::Skill> {
    skills::scan(&app.home)
}

#[tauri::command(async)]
fn read_skill(app: State<App>, name: String) -> Answer<String> {
    skills::read(&app.home, &name)
}

#[tauri::command(async)]
fn set_skill_enabled(app: State<App>, name: String, agent: String, on: bool) -> Answer {
    skills::set_enabled(&app.home, &name, &agent, on)
}

/// Moves the skill to the Trash. The user can restore it from there.
#[tauri::command(async)]
fn delete_skill(app: State<App>, name: String) -> Answer {
    use trash::macos::{DeleteMethod, TrashContextExtMacos};
    let mut context = trash::TrashContext::new();
    // The Finder method needs a permission to control Finder.
    context.set_delete_method(DeleteMethod::NsFileManager);
    skills::delete(&app.home, &name, |path| context.delete(path).map_err(text))?;
    app.store().forget(&format!("skill:{name}")).map_err(text)
}

#[tauri::command(async)]
fn search_directory(query: String) -> Answer<Vec<skills_sh::Listing>> {
    skills_sh::search(&query)
}

#[tauri::command(async)]
fn install_skill(app: State<App>, source: String, skill: String) -> Answer {
    skills_sh::install(&app.home, &source, &skill)
}

#[tauri::command(async)]
fn update_skill(app: State<App>, name: String) -> Answer {
    skills_sh::update(&app.home, &name)
}

#[tauri::command(async)]
fn library(app: State<App>) -> Answer<Library> {
    app.store().library().map_err(text)
}

#[tauri::command(async)]
fn save_prompt(app: State<App>, prompt: Prompt) -> Answer<Prompt> {
    app.store().save_prompt(prompt)
}

#[tauri::command(async)]
fn delete_prompt(app: State<App>, id: String) -> Answer {
    app.store().delete_prompt(&id).map_err(text)
}

/// Saves every prompt to a file that the user chooses. `false` if the user cancels.
/// Sync, because a macOS dialog needs the main thread.
#[tauri::command]
fn export_prompts(app: State<App>) -> Answer<bool> {
    let Some(path) = files::choose_new("Spellbook prompts.json") else {
        return Ok(false);
    };
    let json = app.store().export_prompts()?;
    std::fs::write(path, json).map_err(text)?;
    Ok(true)
}

/// Adds the prompts of a file that the user chooses. Nothing if the user cancels.
#[tauri::command]
fn import_prompts(app: State<App>) -> Answer<Option<Imported>> {
    const LARGEST: u64 = 20_000_000;
    let Some(path) = files::choose_existing() else {
        return Ok(None);
    };
    if std::fs::metadata(&path).map_err(text)?.len() > LARGEST {
        return Err("This file is too large for a prompt file.".into());
    }
    let json = std::fs::read_to_string(path).map_err(text)?;
    app.store().import_prompts(&json).map(Some)
}

#[tauri::command(async)]
fn save_combo(app: State<App>, combo: Combo) -> Answer<Combo> {
    app.store().save_combo(combo)
}

#[tauri::command(async)]
fn delete_combo(app: State<App>, id: String) -> Answer {
    app.store().delete_combo(&id).map_err(text)
}

#[tauri::command(async)]
fn set_favourite(app: State<App>, card: String, on: bool) -> Answer {
    app.store().set_favourite(&card, on).map_err(text)
}

#[tauri::command(async)]
fn set_category(app: State<App>, card: String, name: String) -> Answer {
    app.store().set_category(&card, &name).map_err(text)
}

#[tauri::command(async)]
fn remember_variables(app: State<App>, values: Vec<(String, String)>) -> Answer {
    app.store().remember_variables(&values).map_err(text)
}

#[tauri::command(async)]
fn settings(app: State<App>) -> Answer<Settings> {
    app.store().settings().map_err(text)
}

#[tauri::command]
fn save_settings(handle: AppHandle, app: State<App>, settings: Settings) -> Answer {
    let old = app.store().settings().map_err(text)?;
    if old.hotkey != settings.hotkey {
        shell::change_hotkey(&handle, &old.hotkey, &settings.hotkey)?;
    }
    app.store().save_settings(&settings)
}

/// The text that an app gets when Spellbook does not know it.
#[tauri::command(async)]
fn preview(app: State<App>, parts: Vec<Part>) -> Answer<String> {
    Ok(compose::compose(&parts, Target::Other, app.options()?))
}

#[tauri::command]
fn copy_cast(app: State<App>, parts: Vec<Part>, cards: Vec<String>) -> Answer {
    let cast = compose::compose(&parts, Target::Other, app.options()?);
    #[cfg(feature = "e2e")]
    std::fs::write(app.home.join("clipboard.txt"), cast).map_err(text)?;
    #[cfg(not(feature = "e2e"))]
    drag::copy(&cast);
    app.store().record_cast(&cards, "", "copy").map_err(text)
}

/// Starts the native drag. A sync command runs on the main thread, which AppKit requires.
#[tauri::command]
fn drag_cast(
    window: WebviewWindow,
    app: State<App>,
    parts: Vec<Part>,
    cards: Vec<String>,
    png: String,
    size: (u32, u32),
) -> Answer {
    use base64::Engine;
    let png = png.trim_start_matches("data:image/png;base64,");
    let png = base64::prelude::BASE64_STANDARD.decode(png).map_err(text)?;
    let options = app.options()?;
    let ns_window = window.ns_window().map_err(text)?;
    let ns_window: &objc2_app_kit::NSWindow = unsafe { &*ns_window.cast() };
    let view = ns_window.contentView().ok_or("the window is empty")?;
    let handle = window.app_handle().clone();
    // The overlay follows the card and never takes the drop.
    effects::show(&handle, drag::pointer());
    effects::log(&handle, "at the start");
    let mover = handle.clone();
    let started = drag::start(
        &view,
        parts,
        options,
        png,
        (size.0.into(), size.1.into()),
        drag::Events {
            moved: Box::new(move |point| effects::send(&mover, "spell-move", point)),
            ended: Box::new(move |target, point| {
                if let Some(target) = &target {
                    let recorded = handle
                        .state::<App>()
                        .store()
                        .record_cast(&cards, target, "drag");
                    if let Err(error) = recorded {
                        eprintln!("could not record the cast: {error}");
                    }
                    shell::hide(&handle);
                    effects::send(&handle, "spell-drop", point);
                } else {
                    effects::send(&handle, "spell-cancel", point);
                }
                let _ = handle.emit("drag-ended", target.is_some());
            }),
        },
    );
    if let Err(error) = &started {
        eprintln!("could not start the drag: {error}");
        effects::hide(window.app_handle());
    }
    started
}

/// Messages from the pages, for a bug report. They hold no card text.
#[tauri::command]
fn report(window: WebviewWindow, message: String) {
    eprintln!("{}: {message}", window.label());
}

/// The overlay calls this when its last light is gone.
#[tauri::command]
fn hide_overlay(handle: AppHandle) {
    effects::hide(&handle);
}

#[tauri::command]
fn hide(handle: AppHandle) {
    shell::hide(&handle);
}

fn commands() -> Builder<tauri::Wry> {
    Builder::new().commands(collect_commands![
        list_agents,
        list_skills,
        read_skill,
        set_skill_enabled,
        delete_skill,
        search_directory,
        install_skill,
        update_skill,
        library,
        save_prompt,
        delete_prompt,
        export_prompts,
        import_prompts,
        save_combo,
        delete_combo,
        set_favourite,
        set_category,
        remember_variables,
        settings,
        save_settings,
        preview,
        copy_cast,
        drag_cast,
        hide,
        hide_overlay,
        report,
    ])
}

pub fn run() {
    let commands = commands();
    let builder = tauri::Builder::default();
    #[cfg(feature = "e2e")]
    let builder = builder.plugin(tauri_plugin_wdio_webdriver::init());
    #[cfg(not(feature = "e2e"))]
    let builder = builder.plugin(tauri_plugin_single_instance::init(|handle, _, _| {
        // The plugin calls this on a background thread. AppKit needs the main thread.
        let app = handle.clone();
        if let Err(error) = handle.run_on_main_thread(move || shell::show(&app)) {
            eprintln!("could not open the panel: {error}");
        }
    }));
    builder
        .plugin(tauri_nspanel::init())
        .plugin(shell::hotkey_plugin())
        .invoke_handler(commands.invoke_handler())
        .setup(|app| {
            // Tests set SPELLBOOK_HOME so that they never touch real skills or data.
            let (home, data) = match std::env::var_os("SPELLBOOK_HOME") {
                Some(home) => (PathBuf::from(&home), PathBuf::from(home).join("spellbook")),
                None => (app.path().home_dir()?, app.path().app_data_dir()?),
            };
            std::fs::create_dir_all(&data)?;
            let store = Store::open(&data.join("spellbook.db"))?;
            let hotkey = store.settings()?.hotkey;
            app.manage(App {
                home,
                store: Mutex::new(store),
            });
            drag::warm_up();
            shell::setup(app, &hotkey)?;
            effects::setup(app)?;
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error while running Spellbook");
}

#[cfg(test)]
mod tests {
    /// Writes `src/bindings.ts`. CI fails if the committed file differs.
    #[test]
    fn export_bindings() {
        super::commands()
            .export(
                specta_typescript::Typescript::default(),
                "../src/bindings.ts",
            )
            .unwrap();
    }
}
