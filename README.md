# Spellbook

A macOS app that holds your AI skills and prompts as 3D cards. Skills are in your left hand and prompts are in your right hand. Drag a card into an app, let go, and it becomes text.

**Status:** early development, macOS only. There is no release yet, so you build it from source. The name is a working name.

## Run it

You need Xcode command line tools, [rustup](https://rustup.rs), Node 22 and pnpm.

```sh
pnpm install
pnpm dev      # run the app
pnpm build    # make Spellbook.app
```

## What is here

- `apps/desktop`: the app (Tauri 2, Rust and React)
- `packages/cards`: the 3D cards, spells and sounds. `pnpm --filter @spellbook/cards dev` opens a workshop.
- `apps/site`: the landing page and the install page
- `tests/drag`: real mouse drags into real apps, for CI

## Plan

- [Handoff](docs/HANDOFF.md): product, architecture and decisions
- `bd ready`: next tasks, tracked with [Beads](https://github.com/gastownhall/beads)

## Licence

[MIT](LICENSE)
