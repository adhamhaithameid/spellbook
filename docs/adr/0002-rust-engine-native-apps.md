# 2. One Rust engine and a native app for each platform

Date: 2026-12-24. Status: accepted. Replaces the Tauri part of D-03.

## Decision

`crates/engine` holds everything that is the same on macOS, Windows and Linux: skills on disk, prompts, combos, search, history, blanks, settings, the skills.sh directory, and the text that each target app gets. It has no user interface and no platform code, except how to make a link and how to start a shell.

Each platform has its own app for everything that a person sees. The macOS app is Swift. It calls the engine through an interface that UniFFI writes from the Rust code.

## Why

- The owner wants each platform to feel native, with its own design, motion and 3D.
- A launcher must open at once and stay above other windows. A web view needed workarounds for both.
- The rules that must not differ stay in one place. A cast never presses Enter on any platform.

## Cost

- Each platform needs its own interface code and its own tests.
- The 3D code exists twice: Metal in the app and WebGL on the website. The website copy can stay simple.

## Other options

- Keep Tauri: one interface for all platforms, but not native.
- Swift for everything on macOS: the rules would then be written again for Windows and Linux.

## For the next platforms

- Windows: C# with the `uniffi-bindgen-cs` generator, or Rust with a native toolkit.
- Linux: Rust with GTK. It can use the engine as a normal crate.
- `Target::from_app_id` needs the app ids of that platform.
