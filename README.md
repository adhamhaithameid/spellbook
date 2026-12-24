# Spellbook

Your AI skills and prompts as 3D cards on macOS. Drag a card into an app, let go, and it becomes text.

Open it the way you like, with ⌥ Space or the menu bar icon:

- **Window:** search, prompts, skills and your last five cards
- **Dock:** three icons at the edge of the screen, always or only over the apps that you choose
- **Notch:** point at the notch and it opens into prompts and skills
- **Cards:** two hands of 3D cards, skills left and prompts right

**Status:** early development, macOS only. There is no release yet, so you build it from source. The name is a working name.

## Run it

You need Xcode 26 or later and [rustup](https://rustup.rs).

```sh
apps/macos/Scripts/build.sh release
open apps/macos/build/Spellbook.app
```

## What is here

- `crates/engine`: the Rust engine for every platform, without a user interface
- `apps/macos`: the native macOS app, in Swift and Metal
- `packages/cards`: the 3D cards for the website. `pnpm --filter @spellbook/cards dev` opens a workshop.
- `apps/site`: the landing page and the install page
- `tests/drag`: real mouse and keyboard tests of each launcher, for CI

The website needs Node 22.14 and pnpm.

## Plan

- [Handoff](docs/HANDOFF.md): product, architecture and decisions
- `bd ready`: next tasks, tracked with [Beads](https://github.com/gastownhall/beads)

## Licence

[MIT](LICENSE)
