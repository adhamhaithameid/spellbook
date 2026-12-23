use std::{fs, path::PathBuf};
use tauri::Manager;

/// Writes the card text to a file in the app cache, so it can be dragged as a file.
#[tauri::command]
fn write_card_file(app: tauri::AppHandle, body: String) -> Result<PathBuf, String> {
    let dir = app.path().app_cache_dir().map_err(|e| e.to_string())?;
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let path = dir.join("card.md");
    fs::write(&path, body).map_err(|e| e.to_string())?;
    Ok(path)
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_drag::init())
        .invoke_handler(tauri::generate_handler![write_card_file])
        .run(tauri::generate_context!())
        .expect("error while running Spellbook");
}
