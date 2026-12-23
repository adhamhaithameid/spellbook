//! The panel, the menu bar icon and the global hotkey.
use tauri::{
    App, AppHandle, Emitter, LogicalPosition, LogicalSize, Manager, WebviewUrl, Wry,
    menu::{Menu, MenuItem},
    plugin::TauriPlugin,
    tray::TrayIconBuilder,
    window::{Effect, EffectState, EffectsBuilder},
};
use tauri_nspanel::{
    CollectionBehavior, ManagerExt, PanelBuilder, PanelLevel, StyleMask, tauri_panel,
};
use tauri_plugin_global_shortcut::{GlobalShortcutExt, ShortcutState};

const PANEL: &str = "main";
const SIZE: LogicalSize<f64> = LogicalSize::new(840.0, 600.0);

tauri_panel! {
    panel!(SpellPanel {
        config: {
            can_become_key_window: true,
            is_floating_panel: true
        }
    })
}

pub fn hotkey_plugin() -> TauriPlugin<Wry> {
    tauri_plugin_global_shortcut::Builder::new()
        .with_handler(|handle, _, event| {
            if event.state == ShortcutState::Pressed {
                toggle(handle);
            }
        })
        .build()
}

pub fn setup(app: &mut App, hotkey: &str) -> Result<(), Box<dyn std::error::Error>> {
    // No Dock icon: the panel must not take focus from the target app.
    app.set_activation_policy(tauri::ActivationPolicy::Accessory);
    PanelBuilder::<_, SpellPanel>::new(app.handle(), PANEL)
        .url(WebviewUrl::default())
        .title("Spellbook")
        .size(SIZE.into())
        .level(PanelLevel::Floating)
        .style_mask(StyleMask::empty().borderless().nonactivating_panel())
        .collection_behavior(
            CollectionBehavior::new()
                .can_join_all_spaces()
                .full_screen_auxiliary(),
        )
        .hides_on_deactivate(false)
        .has_shadow(true)
        .no_activate(true)
        .transparent(true)
        .corner_radius(14.0)
        .with_window(|w| {
            w.decorations(false)
                .transparent(true)
                .visible(false)
                .disable_drag_drop_handler()
                .effects(
                    EffectsBuilder::new()
                        .effect(Effect::Popover)
                        .state(EffectState::Active)
                        .radius(14.0)
                        .build(),
                )
        })
        .build()?;
    if cfg!(feature = "e2e") {
        return Ok(());
    }

    let open = MenuItem::with_id(app, "open", "Open Spellbook", true, None::<&str>)?;
    let quit = MenuItem::with_id(app, "quit", "Quit Spellbook", true, None::<&str>)?;
    TrayIconBuilder::new()
        .icon(app.default_window_icon().ok_or("no app icon")?.clone())
        .tooltip("Spellbook")
        .menu(&Menu::with_items(app, &[&open, &quit])?)
        .on_menu_event(|handle, event| match event.id().as_ref() {
            "open" => show(handle),
            "quit" => handle.exit(0),
            _ => {}
        })
        .build(app)?;

    // Another app may own the hotkey. The menu bar icon still works, so do not stop.
    if let Err(error) = app.global_shortcut().register(hotkey) {
        eprintln!("could not register {hotkey}: {error}");
    }
    show(app.handle());
    Ok(())
}

pub fn change_hotkey(handle: &AppHandle, old: &str, new: &str) -> Result<(), String> {
    let shortcuts = handle.global_shortcut();
    shortcuts
        .register(new)
        .map_err(|e| format!("Cannot use this hotkey: {e}"))?;
    let _ = shortcuts.unregister(old);
    Ok(())
}

pub fn show(handle: &AppHandle) {
    let Ok(panel) = handle.get_webview_panel(PANEL) else {
        return;
    };
    // `panel.to_window()` is not a getter: it turns the panel into a plain window for good.
    if let Some(window) = handle.get_webview_window(PANEL) {
        if let Some(position) = near_pointer(handle) {
            let _ = window.set_position(position);
        }
        let _ = window.emit("shown", ());
    }
    panel.show_and_make_key();
}

pub fn hide(handle: &AppHandle) {
    if let Ok(panel) = handle.get_webview_panel(PANEL) {
        panel.hide();
        // The page stops its animation.
        let _ = handle.emit_to(PANEL, "hidden", ());
    }
}

fn toggle(handle: &AppHandle) {
    match handle.get_webview_panel(PANEL) {
        Ok(panel) if panel.is_visible() => hide(handle),
        _ => show(handle),
    }
}

/// Centres the panel on the pointer and keeps it inside that display.
fn near_pointer(handle: &AppHandle) -> Option<LogicalPosition<f64>> {
    let pointer = handle.cursor_position().ok()?;
    let monitors = handle.available_monitors().ok()?;
    let monitor = monitors.iter().find(|m| {
        let (p, s) = (m.position(), m.size());
        (p.x as f64..p.x as f64 + s.width as f64).contains(&pointer.x)
            && (p.y as f64..p.y as f64 + s.height as f64).contains(&pointer.y)
    })?;
    let scale = monitor.scale_factor();
    let area = monitor.work_area();
    let origin = area.position.to_logical::<f64>(scale);
    let size = area.size.to_logical::<f64>(scale);
    let pointer = pointer.to_logical::<f64>(scale);
    Some(LogicalPosition::new(
        inside(pointer.x, SIZE.width, origin.x, size.width),
        inside(pointer.y, SIZE.height, origin.y, size.height),
    ))
}

fn inside(centre: f64, length: f64, start: f64, available: f64) -> f64 {
    const GAP: f64 = 12.0;
    let last = (start + available - length - GAP).max(start + GAP);
    (centre - length / 2.0).clamp(start + GAP, last)
}

#[cfg(test)]
mod tests {
    use super::inside;

    #[test]
    fn panel_stays_on_the_display() {
        assert_eq!(inside(700.0, 720.0, 0.0, 1440.0), 340.0);
        assert_eq!(inside(0.0, 720.0, 0.0, 1440.0), 12.0);
        assert_eq!(inside(1440.0, 720.0, 0.0, 1440.0), 708.0);
        assert_eq!(inside(-100.0, 720.0, -1920.0, 1920.0), -732.0);
        assert_eq!(inside(300.0, 720.0, 0.0, 600.0), 12.0);
    }
}
