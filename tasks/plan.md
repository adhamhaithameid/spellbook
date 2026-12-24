# Plan: from the merged Swift app to a release

Decisions: [HANDOFF](../docs/HANDOFF.md), D-45 to D-52. Beads holds the tasks and their pass conditions: `bd show <id>`.

## 1. Polish, no input needed

1. Open Settings from every launcher (`spell-98v.1`)
2. Open Spellbook at login (`spell-98v.2`)
3. Test the names that VoiceOver reads (`spell-98v.6`)
4. Keep the keyboard after a cancelled drag (`spell-98v.3`)
5. Make the focus ring follow the tilted card (`spell-98v.4`)
6. Keep card titles readable in a hand (`spell-98v.5`)
7. Interrupt each opening and closing (`spell-98v.7`)

Checkpoint: merge, review the pictures, build the app (`spell-98v.13`).

## 2. Support, no input needed

- Gallery of every state on localhost (`spell-98v.8`)
- Measure the speed of the 3D cards (`spell-98v.9`)
- Changelog and privacy pages (`spell-98v.10`)
- Draw the visual code map again (`spell-98v.11`)

## 3. Owner

- Approve the macOS app (`spell-98v.12`). This includes a real notch, signed-in apps and VoiceOver.
- Final name, GitHub Pages, Apple Developer account

## 4. Release, after the Apple account

Sign and notarise, updates, GitHub release, demo video, case study (`spell-o23`).

## 5. Windows and Linux, after the approval

Decide each toolkit with a small test first (`spell-lk7.2`, `spell-lk7.3`), then plan the apps.

## Risks

| Risk                                            | Answer                                                             |
| ----------------------------------------------- | ------------------------------------------------------------------ |
| The first real use changes the design           | Polish stays small. No new feature before the owner tries the app. |
| Wayland may block a floating window or a hotkey | Test it before any Linux design                                    |
| The test Mac has no notch                       | The owner checks it                                                |
