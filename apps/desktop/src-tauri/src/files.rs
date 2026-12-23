//! Lets the user choose a file. The macOS dialog is the permission, so the app needs no other.
use std::path::PathBuf;

/// Where to save. `None` if the user cancels.
#[cfg(not(feature = "e2e"))]
pub fn choose_new(name: &str) -> Option<PathBuf> {
    use objc2::MainThreadMarker;
    use objc2_app_kit::{NSApplication, NSModalResponseOK, NSSavePanel};
    use objc2_foundation::NSString;
    let mtm = MainThreadMarker::new()?;
    let panel = NSSavePanel::savePanel(mtm);
    panel.setNameFieldStringValue(&NSString::from_str(name));
    // The app is in the menu bar only. Without this the dialog opens behind other windows.
    NSApplication::sharedApplication(mtm).activate();
    if panel.runModal() != NSModalResponseOK {
        return None;
    }
    panel.URL()?.path().map(|p| PathBuf::from(p.to_string()))
}

/// The file to read. `None` if the user cancels.
#[cfg(not(feature = "e2e"))]
pub fn choose_existing() -> Option<PathBuf> {
    use objc2::MainThreadMarker;
    use objc2_app_kit::{NSApplication, NSModalResponseOK, NSOpenPanel};
    let mtm = MainThreadMarker::new()?;
    let panel = NSOpenPanel::openPanel(mtm);
    panel.setCanChooseFiles(true);
    panel.setCanChooseDirectories(false);
    panel.setAllowsMultipleSelection(false);
    NSApplication::sharedApplication(mtm).activate();
    if panel.runModal() != NSModalResponseOK {
        return None;
    }
    panel.URL()?.path().map(|p| PathBuf::from(p.to_string()))
}

/// A test cannot use a system dialog, so the file is always in the test home.
#[cfg(feature = "e2e")]
pub fn choose_new(name: &str) -> Option<PathBuf> {
    Some(PathBuf::from(std::env::var_os("SPELLBOOK_HOME")?).join(name))
}

#[cfg(feature = "e2e")]
pub fn choose_existing() -> Option<PathBuf> {
    choose_new("Spellbook prompts.json")
}
