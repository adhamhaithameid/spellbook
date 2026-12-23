//! The overlay: a clear window over the whole display that shows the spell outside the panel.
//! It never takes the mouse or the keyboard, so the app below gets the drop.
use std::sync::Mutex;

use serde::Serialize;
use tauri::{App, AppHandle, Emitter, LogicalPosition, LogicalSize, Manager, WebviewUrl};
use tauri_nspanel::{
    CollectionBehavior, ManagerExt, PanelBuilder, PanelLevel, StyleMask, tauri_panel,
};

const OVERLAY: &str = "overlay";

tauri_panel! {
    panel!(OverlayPanel {
        config: {
            can_become_key_window: false,
            is_floating_panel: true
        }
    })
}

/// A display in points, from the top left of the main display.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Area {
    x: f64,
    y: f64,
    width: f64,
    height: f64,
}

impl Area {
    fn holds(&self, (x, y): (f64, f64)) -> bool {
        (self.x..self.x + self.width).contains(&x) && (self.y..self.y + self.height).contains(&y)
    }
}

/// The display that the overlay covers now.
#[derive(Default)]
struct Covered(Mutex<Area>);

#[derive(Clone, Serialize)]
struct Point {
    x: f64,
    y: f64,
}

pub fn setup(app: &mut App) -> tauri::Result<()> {
    app.manage(Covered::default());
    // A WebDriver test must find one window only.
    if cfg!(feature = "e2e") {
        return Ok(());
    }
    PanelBuilder::<_, OverlayPanel>::new(app.handle(), OVERLAY)
        .url(WebviewUrl::App("index.html#overlay".into()))
        .title("Spellbook effects")
        // Above the Dock, so that no app window hides the effects.
        .level(PanelLevel::Status)
        .style_mask(StyleMask::empty().borderless().nonactivating_panel())
        .collection_behavior(
            CollectionBehavior::new()
                .can_join_all_spaces()
                .full_screen_auxiliary()
                .stationary()
                .ignores_cycle(),
        )
        .hides_on_deactivate(false)
        .ignores_mouse_events(true)
        .has_shadow(false)
        .no_activate(true)
        .transparent(true)
        .with_window(|w| {
            w.decorations(false)
                // Without this the page has a white background.
                .transparent(true)
                .visible(false)
                .focused(false)
                .disable_drag_drop_handler()
        })
        .build()?;
    Ok(())
}

/// Shows the overlay on the display at `point`. Must run on the main thread.
pub fn show(handle: &AppHandle, point: (f64, f64)) {
    if let Ok(panel) = handle.get_webview_panel(OVERLAY) {
        cover(handle, point);
        panel.order_front_regardless();
    }
}

pub fn hide(handle: &AppHandle) {
    log(handle, "before it hides");
    if let Ok(panel) = handle.get_webview_panel(OVERLAY) {
        panel.hide();
    }
}

/// Tells the overlay where the card is. `event` is `spell-move` or `spell-drop`.
pub fn send(handle: &AppHandle, event: &str, point: (f64, f64)) {
    if event == "spell-drop" {
        // The panel is gone now. Keep the overlay in front of the app that got the text.
        show(handle, point);
        log(handle, "at the drop");
        if std::env::var_os("SPELLBOOK_TRACE").is_some() {
            trace(handle);
        }
    }
    let area = cover(handle, point);
    let local = Point {
        x: point.0 - area.x,
        y: point.1 - area.y,
    };
    if let Err(error) = handle.emit_to(OVERLAY, event, local) {
        eprintln!("could not send {event}: {error}");
    }
}

/// Where the overlay really is, for a bug report.
pub fn log(handle: &AppHandle, when: &str) {
    let visible = handle.get_webview_panel(OVERLAY).map(|p| p.is_visible());
    let place = handle
        .get_webview_window(OVERLAY)
        .map(|w| (w.outer_position().ok(), w.outer_size().ok()));
    eprintln!("overlay {when}: visible {:?}, {place:?}", visible.ok());
}

/// Logs the state of the overlay for three seconds after a drop. Tests only.
fn trace(handle: &AppHandle) {
    let handle = handle.clone();
    let start = std::time::Instant::now();
    std::thread::spawn(move || {
        for _ in 0..20 {
            let app = handle.clone();
            let _ = handle.run_on_main_thread(move || {
                let Some(window) = app
                    .get_webview_window(OVERLAY)
                    .and_then(|w| w.ns_window().ok())
                else {
                    return;
                };
                let window: &objc2_app_kit::NSWindow = unsafe { &*window.cast() };
                let ns_app = objc2_app_kit::NSApplication::sharedApplication(window.mtm());
                eprintln!(
                    "trace {} ms: visible {}, on this space {}, occlusion {}, number {}, alpha {}, app hidden {}, app active {}",
                    start.elapsed().as_millis(),
                    window.isVisible(),
                    window.isOnActiveSpace(),
                    window.occlusionState().0,
                    window.windowNumber(),
                    window.alphaValue(),
                    ns_app.isHidden(),
                    ns_app.isActive(),
                );
            });
            std::thread::sleep(std::time::Duration::from_millis(150));
        }
    });
}

/// Moves the overlay when the card goes to another display.
fn cover(handle: &AppHandle, point: (f64, f64)) -> Area {
    let state = handle.state::<Covered>();
    let mut covered = state.0.lock().unwrap_or_else(|e| e.into_inner());
    if covered.holds(point) {
        return *covered;
    }
    let area = handle
        .available_monitors()
        .unwrap_or_default()
        .iter()
        .map(|m| {
            let position = m.position().to_logical::<f64>(m.scale_factor());
            let size = m.size().to_logical::<f64>(m.scale_factor());
            Area {
                x: position.x,
                y: position.y,
                width: size.width,
                height: size.height,
            }
        })
        .find(|area| area.holds(point));
    if let (Some(area), Some(window)) = (area, handle.get_webview_window(OVERLAY)) {
        // Size first: a Mac window keeps its bottom edge and grows upwards.
        let _ = window.set_size(LogicalSize::new(area.width, area.height));
        let _ = window.set_position(LogicalPosition::new(area.x, area.y));
        *covered = area;
    }
    *covered
}

#[cfg(test)]
mod tests {
    use super::Area;

    #[test]
    fn a_point_belongs_to_one_display() {
        let main = Area {
            width: 1440.0,
            height: 900.0,
            ..Area::default()
        };
        let left = Area { x: -1440.0, ..main };
        assert!(main.holds((0.0, 0.0)) && !left.holds((0.0, 0.0)));
        assert!(left.holds((-1.0, 899.0)) && !main.holds((-1.0, 899.0)));
        assert!(!main.holds((1440.0, 10.0)));
    }
}
