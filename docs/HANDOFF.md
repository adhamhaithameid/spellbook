# Project Handoff: Spell-Card Dock for AI Agents

> **Working name:** _Spellbook_ (placeholder, not decided; see [§13 Open Questions](#13-open-questions))
> **Handoff date:** 2026-12-21
> **Status:** Building the drag spike ([§9.1](#91-phase-0--week-1-drag-spike-blocking)).
> **Owner:** Solo developer.

---

## Table of Contents

1. [How to Use This Handoff](#1-how-to-use-this-handoff)
2. [Purpose & Vision](#2-purpose--vision)
3. [Core Concepts & Glossary](#3-core-concepts--glossary)
4. [Feature Specification](#4-feature-specification)
5. [Market Research & Positioning](#5-market-research--positioning)
6. [Technical Architecture & Stack](#6-technical-architecture--stack)
7. [Telemetry, Analytics & Wrapped](#7-telemetry-analytics--wrapped)
8. [Quality, Maintainability & Release Engineering](#8-quality-maintainability--release-engineering)
9. [Roadmap & Phases](#9-roadmap--phases)
10. [Risks & Mitigations](#10-risks--mitigations)
11. [Decision Log](#11-decision-log)
12. [Rules for Agents Continuing This Work](#12-rules-for-agents-continuing-this-work)
13. [Open Questions](#13-open-questions)
14. [References](#14-references)

---

## 1. How to Use This Handoff

- This file is the **single source of truth** for the project. Anything not written here has not been decided.
- Every decision in [§11 Decision Log](#11-decision-log) has an ID (`D-xx`) and a status:
  - **DECIDED**: the owner agreed. Do not change it without asking the owner.
  - **RECOMMENDED**: proposed by the assistant and not yet confirmed. You can refine it, but give your reasons.
  - **OPEN**: needs a decision. See [§13](#13-open-questions).
- When you change anything, update this file in the same commit: the relevant section, the decision log and the changelog at the bottom.
- Sections are numbered so they're easy to reference, for example "see §6.4".

---

## 2. Purpose & Vision

### 2.1 One-line pitch

A playful desktop dock that holds your AI **skills** and **prompts** as collectible **cards / magic spells**. You **drag and drop** them into any AI agent (Claude, Codex, Cursor, Antigravity, terminals…) instead of typing.

### 2.2 The problem

- Using a skill today means typing `/skill-name`, remembering what it does and explaining how to apply it.
- People retype the same long prompts over and over (for example _"Act as a senior front-end engineer and do X, Y, Z…"_).
- Skills sit in scattered dot-folders (`~/.claude/skills`, `~/.agents/skills`, …), and installing, updating or deleting them means using the command line.

### 2.3 The solution

1. **Spell Dock**: a small always-available dock or panel that shows skills and prompts as cards.
2. **Drag-to-cast**: drop a card into a chat input, and the right text (a skill reference and/or prompt text), a file or a symlink is inserted for you.
3. **Skills Port**: browse, install, update and delete skills through **skills.sh**.
4. **Prompts Port**: a large library of ready-made prompts plus the user's own frequently used prompts.
5. Categories, filters, folders and files inside the app so everything is easy to find.

### 2.4 Goals

| Priority | Goal                                                                                               |
| -------- | -------------------------------------------------------------------------------------------------- |
| P0       | Excellent **interaction design and engineering** skill: the drag "feel", motion, card physicality. |
| P0       | Genuinely faster than typing when you reuse skills and prompts.                                    |
| P1       | Cross-platform desktop app: macOS first, then Windows, then Linux.                                 |
| P1       | Open to the community: shareable decks, open source.                                               |
| P2       | Fun, game-like layer (levels, rarity, Wrapped) that doesn't get in the way of the tool.            |

### 2.5 Non-goals

- **No web app version** (owner decision D-01). The website is for marketing and docs only.
- Not a chat client. It feeds existing agents and doesn't replace them.
- No sending prompt contents to servers (privacy rule, D-14).

---

## 3. Core Concepts & Glossary

| Term             | Meaning                                                                                                                                                  |
| ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Card**         | The visual unit in the dock. It represents either a Skill or a Prompt.                                                                                   |
| **Spell**        | A card being cast (dropped) into an agent. Also used for a **combo** of stacked cards.                                                                   |
| **Skill**        | A folder with a `SKILL.md` file (the Agent Skills format) that coding agents load. Lives in folders such as `~/.claude/skills/` and `~/.agents/skills/`. |
| **Prompt**       | Reusable text, optionally with `{{variables}}`.                                                                                                          |
| **Deck**         | A named collection of cards (for example "Rails Starter Deck", "Designer's Grimoire"). It can be shared.                                                 |
| **Hand**         | A small set of about 5 cards called up near the cursor with a hotkey.                                                                                    |
| **Cast**         | The act of dropping a card or combo into a target app.                                                                                                   |
| **Combo**        | Several cards stacked into one spell that produces a single combined output.                                                                             |
| **Skills Port**  | The part of the app that manages skills through skills.sh.                                                                                               |
| **Prompts Port** | The part of the app that manages the prompt library.                                                                                                     |
| **Target**       | The app or field a card is dropped onto (Claude Desktop, terminal, Cursor, Finder…).                                                                     |
| **skills.sh**    | Vercel's public skills directory and CLI (`npx skills add <owner/repo>`).                                                                                |

---

## 4. Feature Specification

### 4.1 Spell Dock (core)

- Lives as a dock, floating panel or menu bar (tray) item. Final form factor: OPEN (Q-03).
- Shows cards with category filters and search.
- Cards can be dragged out of the app into other apps (see §6.3 for how).

### 4.2 Drag-to-Cast

What a drop produces:

- **Skill card** → inserts a skill reference, for example `/skill-name` plus a short usage line. Alternatively it attaches or adds the `SKILL.md` file, or creates a symlink into the project's skills folder.
- **Prompt card** → inserts the full prompt text, with variables filled in.
- **Combo** → inserts one combined block.

### 4.3 Skills Port

- Browse and search skills.sh from inside the app.
- Install, update, delete and enable/disable skills for each agent.
- Show which agents (Claude Code, Codex, Cursor, Gemini CLI…) can see each skill.
- Manage symlinks from a central library into each agent's folder.
- Read and render `SKILL.md` inside the app.

### 4.4 Prompts Port

- A built-in library of ready-to-use prompts, sorted into categories.
- The user's own prompts (for example a "Senior Front-end Engineer" persona).
- Variables like `{{page}}` and `{{framework}}`.
- Categories, tags, folders, favorites.

### 4.5 Organization

- Categories for both skills and prompts, with filtering.
- Folders and files inside the app, so the user can browse and inspect skills and prompts like a file system.

### 4.6 Enhancements (proposed in discussion, all RECOMMENDED)

| ID   | Feature                     | Description                                                                                                                              | Phase |
| ---- | --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ----- |
| E-01 | **Combos**                  | Stack cards (for example "Senior Frontend" + `frontend-design` skill + "Use Tailwind") into one spell. **The strongest unique feature.** | v1    |
| E-02 | **Cast-time variables**     | When a card is dropped, a small prompt asks for blanks like `{{page}}` before inserting.                                                 | v1    |
| E-03 | **Smart drop**              | Output depends on the target: `/skill` in Claude Code, prompt text in chat apps, a symlink in Finder.                                    | v1.x  |
| E-04 | **Hand near cursor**        | A hotkey summons about 5 relevant cards next to the mouse, like a card game, picked from what's used most in the active app.             | v1    |
| E-05 | **Light game layer**        | Cards level up with use. Rarity comes from skills.sh install counts. Keep it subtle.                                                     | v1.x  |
| E-06 | **Community decks**         | Export or import a deck as one file or link. Gallery on the website.                                                                     | v2    |
| E-07 | **MCP server**              | Agents can find and pull the user's cards themselves.                                                                                    | v2    |
| E-08 | **Raycast extension + CLI** | Other ways to reach the same library.                                                                                                    | v2    |
| E-09 | **Wrapped**                 | A yearly summary (for example "2026 Wrapped") of skills and prompts added and spells cast. See §7.4.                                     | v1.x  |
| E-10 | **Sound + haptics**         | Pickup, hover and cast sounds that add to the feeling of handling a physical card.                                                       | v1    |

---

## 5. Market Research & Positioning

_Research done 2026-12-21. Re-check before launch, because this area moves fast._

### 5.1 Verdict

**The parts already exist. The combination and the interaction model don't.** No product was found that combines a card dock, both skills and prompts, drag-to-cast into any agent, combos and a game layer.

### 5.2 Prompt-library apps (crowded)

| Product                        | Notes                                                                                                   |
| ------------------------------ | ------------------------------------------------------------------------------------------------------- |
| PromptNest (Mac App Store)     | Global hotkey opens a floating search panel and copies the prompt to the clipboard; supports variables. |
| Prompt Library (Product Hunt)  | Collections and tags; hotkey launcher inserts into any app.                                             |
| AINoter (Mac)                  | Folder-based prompt manager with drag-and-drop reordering.                                              |
| Promptrr                       | iOS/iPad, Mac menu bar, Safari extension; curated library.                                              |
| PromptDock (Firefox extension) | Floating picker on ChatGPT/Claude that inserts into the chat input.                                     |
| Lazy Quips (Mac)               | Copy-only snippets for Claude, Codex, Cursor; no integration.                                           |
| Magic Potion                   | Visual drag-and-drop prompt _builder_ (a canvas, not a dock).                                           |

**What they share:** clipboard or hotkey copy-paste. None use draggable cards as the main interaction, and none manage skills.

### 5.3 Skill managers that use skills.sh (crowded, at least 12)

| Product                        | Stack / notes                                                                                  |
| ------------------------------ | ---------------------------------------------------------------------------------------------- |
| Anvil (s0up4200/anvil)         | Tauri + React + Rust; a desktop skills.sh client for 40+ agents.                               |
| Skiller (gannonh/skiller)      | Desktop app + CLI; master library, syncs to agent folders, skills.sh discovery, update checks. |
| Skills Manager (xingkongliang) | Central library at `~/.skills-manager`; global, agent and project workspaces; sync.            |
| Skills Manager (yibie)         | Native macOS (SwiftUI); many agents; skills.sh search.                                         |
| Chops (Shpigford/chops)        | Native SwiftUI; skills + agents across Claude Code, Cursor, Codex, Windsurf, Amp.              |
| SkillDeck (crossoverjie)       | Native macOS; dependency graph, bulk operations, symlinks + lock file.                         |
| AgentSkills (chrlsio)          | Tauri 2 + Rust + SQLite; skills.sh + ClawHub marketplaces; in-app editor.                      |
| Others                         | SkillDock, YouSkill, skills-manage, Skills Desktop, Skill Forge, CodexSkillManager, Popskill…  |

**What they share:** library or list interfaces for managing skills. None treat skills as cards you drag into a chat.

### 5.4 Card metaphors found

- A Microsoft DevBlogs experiment that maps concepts onto a deck of playing cards, as a learning tool and not an input method.
- Botpress "cards", which are workflow building blocks inside their own builder.

### 5.5 Positioning statement

> Prompt managers copy text. Skill managers organize folders. **Spellbook makes your AI toolkit something you hold and cast.** Cards you drag, stack into combos and use in any agent.

### 5.6 Strategic implication

Library CRUD and the skills.sh browser are **expected basics, not selling points**. Build them fast and plainly, and spend the effort on the card interaction, combos, the hand and motion.

---

## 6. Technical Architecture & Stack

### 6.1 Platform strategy

- **Desktop only** (D-01). Targets: macOS → Windows → Linux (D-02). The owner is happy to ship macOS first and add the others later.
- One cross-platform codebase from day one, so later platforms mostly mean packaging and testing work.

### 6.2 Stack overview (RECOMMENDED, D-03 to D-13)

| Layer                     | Choice                                                                       | Why                                                                                                                                                                   |
| ------------------------- | ---------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| App framework             | **Tauri 2**                                                                  | Small binaries and low memory (it runs in the dock all day); targets macOS, Windows and Linux; official plugins for tray, global shortcut, updater, SQL, file system. |
| Frontend                  | **React + TypeScript (strict) + Vite**                                       | Largest ecosystem for motion and 3D libraries.                                                                                                                        |
| Native core               | **Rust** (Tauri backend)                                                     | File system, symlinks, skills folders, SQLite, native drag, OS integration.                                                                                           |
| Rust↔TS contract          | **tauri-specta**                                                             | Generates TypeScript types from Rust commands, so the two halves can't drift apart.                                                                                   |
| Local DB                  | **SQLite** (`rusqlite` or `tauri-plugin-sql`)                                | Cards, decks, usage events (for Wrapped), settings.                                                                                                                   |
| State                     | **Zustand** (UI state) + **TanStack Query** (async/remote)                   | Simple and easy to test.                                                                                                                                              |
| Styling                   | **Tailwind CSS 4** + **shadcn/ui** (Radix)                                   | Fast, accessible building blocks you own and can restyle.                                                                                                             |
| Design tokens             | **Figma Variables → Tokens Studio → Style Dictionary → Tailwind**            | A change in Figma reaches both the app and the website.                                                                                                               |
| UI motion                 | **Motion** (formerly Framer Motion)                                          | Springs, layout animation, gestures.                                                                                                                                  |
| Card animation            | **Rive**                                                                     | Interactive state machines (idle, hover, drag, cast, level-up), made by a designer in the Rive editor.                                                                |
| 3D                        | **React Three Fiber + drei**, **Blender → glTF**, **Spline** for quick tests | 3D cards and effects; Spline for fast prototypes.                                                                                                                     |
| Telemetry                 | **Aptabase** (`tauri-plugin-aptabase`)                                       | Open source and privacy-first; no personal data, cookies or device IDs; free tier of 20k events a month.                                                              |
| Crash reporting           | **Sentry**                                                                   | Errors in Rust and the frontend.                                                                                                                                      |
| Website                   | **Astro + MDX** on **Cloudflare Pages**                                      | Static, fast, good for SEO; same Tailwind tokens as the app.                                                                                                          |
| Website analytics         | **Plausible**                                                                | Privacy-friendly page and referrer analytics (Aptabase itself recommends Plausible for websites).                                                                     |
| Community backend (later) | **Cloudflare Workers + D1** (Supabase as an alternative)                     | Deck sharing, global counters. Not needed for v1.                                                                                                                     |
| Distribution              | **GitHub Releases** + Tauri updater                                          | Free hosting; download counts through the API.                                                                                                                        |

### 6.3 Drag-out mechanism (critical, see Risk R-01)

**Problem:** the cross-platform drag-out tools are built for **files**:

- `tauri-plugin-drag` (CrabNebula's `drag-rs`): drags a **file path + icon** out of the window on macOS, Windows and Linux (GTK).
- Electron `webContents.startDrag`: also built around a file + icon.

The core feature needs to drop **text**.

**Result (2026-12-23):** `tauri-plugin-drag` 2.2.0 also drags raw text on macOS. See [ADR 1](adr/0001-drag-native-text.md). The plan below is history.

**Plan (try in this order):**

1. **HTML5 drag with `dataTransfer.setData('text/plain', …)`** from the webview. WKWebView (macOS), WebView2 (Windows) and WebKitGTK (Linux) normally pass this drag to the operating system, so text drops into other apps. Check Tauri's `dragDropEnabled` window setting, because it can interfere on Windows.
2. **Fallback A: file drag** with `tauri-plugin-drag`. Write a temporary `.md` file (prompt or `SKILL.md`) and drag that. Claude Desktop attaches it; terminals paste its path.
3. **Fallback B: custom native drag** in Rust: `NSDraggingSession` with a string pasteboard item (macOS, via `objc2`), OLE `DoDragDrop` with `CF_UNICODETEXT` (Windows), GTK drag source (Linux).
4. **Fallback C: clipboard + simulated paste.** On drop or click, copy the text and send ⌘V / Ctrl+V. This needs accessibility permission and should be the last resort.

**The test matrix for the Week 1 spike** is in §9.1.

### 6.4 Monorepo layout (RECOMMENDED)

```
spellbook/
├── apps/
│   ├── desktop/          # Tauri 2 app
│   │   ├── src/          # React + TS frontend
│   │   └── src-tauri/    # Rust core
│   └── web/              # Astro marketing + docs site
├── packages/
│   ├── tokens/           # Style Dictionary output (from Figma)
│   ├── ui/               # Shared React components (optional; Astro can embed React islands)
│   ├── card-schema/      # Card/Deck/Prompt JSON schema + TS types (zod)
│   └── config/           # Shared tsconfig, biome config
├── design/               # Figma links, Rive (.riv), Blender/glTF sources
├── docs/                 # ADRs, this HANDOFF.md
├── turbo.json
└── pnpm-workspace.yaml
```
Tooling: **pnpm workspaces + Turborepo**.

### 6.5 Data model (draft, RECOMMENDED)

```ts
type CardKind = "skill" | "prompt";

interface Card {
  id: string; // uuid
  kind: CardKind;
  title: string;
  description?: string;
  category: string;
  tags: string[];
  // skill cards
  skillPath?: string; // absolute path to skill folder
  skillSource?: "local" | "github" | "skills.sh";
  skillRef?: string; // e.g. owner/repo/skill-name
  // prompt cards
  body?: string; // may contain {{variables}}
  variables?: { name: string; default?: string }[];
  // presentation
  art?: { rive?: string; color?: string; icon?: string };
  rarity?: "common" | "rare" | "epic" | "legendary";
  level: number;
  createdAt: string;
  updatedAt: string;
}

interface Deck {
  id: string;
  name: string;
  cardIds: string[];
  shareable: boolean;
}

interface Combo {
  id: string;
  name: string;
  cardIds: string[];
  template?: string;
}

interface UsageEvent {
  // local only; feeds Wrapped
  id: string;
  type:
    | "cast"
    | "card_created"
    | "skill_installed"
    | "skill_updated"
    | "skill_removed";
  cardId?: string;
  targetApp?: string; // best-effort, e.g. 'Claude', 'Terminal'
  at: string;
}
```
Deck share format: one JSON file (`.spelldeck`?), validated with zod in `packages/card-schema`. The extension is OPEN.

### 6.6 Skills integration details

- Known skill folders to scan: `~/.claude/skills/`, `~/.agents/skills/` (the skills.sh central folder), `~/.cursor/skills/`, `~/.codex/…` and others. Keep this as a **registry table** in Rust that's easy to extend.
- Install method: call `npx skills add <owner/repo>` or use the skills.sh API directly. Check the current API before building.
- Central library plus symlinks into each agent's folder, the same model existing managers use.
- Show skills that were installed outside the app as well, so the view always matches what agents actually see.

### 6.7 Website (marketing + SEO)

- Astro static site: landing page, download page (detects the visitor's OS), docs, changelog, blog.
- SEO: semantic HTML, Open Graph and Twitter cards, sitemap, JSON-LD `SoftwareApplication` schema, fast loading.
- **Programmatic SEO later:** one public page per community deck or spell, which brings in search traffic.
- Track download-button clicks as Plausible goals.

---

## 7. Telemetry, Analytics & Wrapped

### 7.1 Principles (DECIDED, D-14)

- **Counts only. Never send prompt or skill contents.**
- Users can opt out in Settings, and the first launch explains telemetry in plain words.
- No personal identifiers.

### 7.2 Metrics wanted by the owner

| Metric                               | Source                                                                |
| ------------------------------------ | --------------------------------------------------------------------- |
| Downloads                            | GitHub Releases API download counts + Plausible download-button goals |
| Installs                             | Aptabase `app_first_launch` event                                     |
| Active users / versions / OS         | Aptabase (version and OS info are built in)                           |
| Spells cast                          | Aptabase `spell_cast` (properties: `card_kind`, `is_combo`)           |
| Prompts used                         | Aptabase `prompt_used`                                                |
| Skills installed / updated / removed | Aptabase `skill_installed` / `skill_updated` / `skill_removed`        |
| Website traffic                      | Plausible                                                             |

### 7.3 Event naming convention

`snake_case`, `object_action`. Properties must be low-cardinality enums. **No free text.**

### 7.4 Wrapped (E-09)

- Computed **on the user's machine** from the local `UsageEvent` table. No server needed.
- Example stats: skills added, prompts created, spells cast, top card, favorite combo, busiest month, top target app.
- Output: an animated in-app story (Motion/Rive) plus an exportable **share card image** for social media.
- Optional later: a "community Wrapped" of anonymous global totals from Aptabase or Workers.

---

## 8. Quality, Maintainability & Release Engineering

### 8.1 Code quality

- TypeScript `strict`; **Biome** for linting and formatting.
- Rust: `clippy` (deny warnings in CI), `rustfmt`.
- `tauri-specta` keeps the Rust↔TS types in sync.
- zod schemas in `packages/card-schema` are the single definition of card, deck and combo data.

### 8.2 Testing

| Level       | Tool                                                                    |
| ----------- | ----------------------------------------------------------------------- |
| Unit (TS)   | Vitest                                                                  |
| Unit (Rust) | `cargo test`                                                            |
| Components  | Storybook (also the place to polish card states and motion)             |
| E2E         | WebdriverIO + `tauri-driver` (Windows/Linux); manual checklist on macOS |
| Drag matrix | Manual checklist per release (see §9.1 matrix)                          |

### 8.3 CI/CD

- GitHub Actions + **`tauri-action`**, building macOS (arm64 + x64), Windows and Linux on every release tag.
- **release-please** for versioning and changelogs.
- Tauri updater with signed update manifests.

### 8.4 Code signing & packaging

| OS      | Requirement                                                                                    | Format                                  |
| ------- | ---------------------------------------------------------------------------------------------- | --------------------------------------- |
| macOS   | Apple Developer Program ($99/yr), Developer ID + notarization                                  | `.dmg`                                  |
| Windows | Code signing certificate (for example Azure Trusted Signing) so SmartScreen doesn't warn users | `.msi` / NSIS `.exe`                    |
| Linux   | No signing needed                                                                              | AppImage, `.deb`; later `.rpm`, Flatpak |

### 8.5 Error handling & observability

- Sentry for frontend and Rust panics.
- A local log file the user can attach to GitHub issues.
- GitHub issue templates (bug, feature, deck submission).

### 8.6 Documentation practice

- Keep this `HANDOFF.md` up to date.
- Record significant decisions as short ADRs in `docs/adr/`, and also add a line to §11.

---

## 9. Roadmap & Phases

Target: fast delivery without cutting quality. Rough solo estimate is about 8 weeks to a signed macOS release.

### 9.1 Phase 0 · Week 1: Drag spike (BLOCKING)

Build a tiny Tauri app with one draggable card and test the methods from §6.3.

**Test matrix:** fill in ✅ / ❌ / ⚠️ for each method × target × OS.

| Target ↓ / OS →                  | macOS                                                 | Windows | Linux |
| -------------------------------- | ----------------------------------------------------- | ------- | ----- |
| Claude Desktop chat input        |                                                       |         |       |
| claude.ai in a browser           | ⚠️ Chrome text fields work; signed-in page not tested |         |       |
| ChatGPT / Codex                  |                                                       |         |       |
| Cursor / VS Code chat            |                                                       |         |       |
| Terminal running Claude Code     | ⚠️ Terminal works; Claude Code itself not tested      |         |       |
| Finder / Explorer / file manager |                                                       |         |       |

**Exit criteria:** at least one method reliably drops text into Claude Desktop, a browser chat and a terminal on macOS. Record the results here.

### 9.2 Phase 1 · Weeks 2–4: Core (macOS)

- SQLite schema, card CRUD, categories, search, folders.
- Skills Port: scan local folders, skills.sh browse/install/update/delete, symlinks.
- Prompts Port: starter library + user prompts + variables.
- Basic dock/panel UI built from Figma tokens.

### 9.3 Phase 2 · Weeks 5–6: The magic

- Rive card states, Motion drag physics, cast animation, sound.
- Combos (E-01), cast-time variables (E-02), hotkey Hand (E-04).

### 9.4 Phase 3 · Weeks 7–8: Launch

- Astro website + Plausible; Aptabase events; Sentry.
- Signing and notarization; Tauri updater; GitHub Releases.
- Demo video (30 seconds) + design write-up for the portfolio.

### 9.5 Phase 4: Expand

- Windows release → Linux release.
- Wrapped (E-09), game layer (E-05), smart drop (E-03).
- Community decks + gallery (E-06), Workers/D1 backend.
- MCP server (E-07), Raycast extension + CLI (E-08).

---

## 10. Risks & Mitigations

| ID   | Risk                                                   | Impact                         | Mitigation                                                                                                                |
| ---- | ------------------------------------------------------ | ------------------------------ | ------------------------------------------------------------------------------------------------------------------------- |
| R-01 | Text drag-out doesn't work in some targets or OSes     | **Critical**: core feature     | Week 1 spike; fallbacks A–C in §6.3.                                                                                      |
| R-02 | Webview differences (WKWebView / WebView2 / WebKitGTK) | Visual or behavior bugs per OS | CI builds on all OSes; avoid cutting-edge CSS; test on each OS.                                                           |
| R-03 | Heavy 3D/WebGL runs less smoothly on Linux WebKitGTK   | Janky animations on Linux      | Linux ships last; reduced-motion / low-graphics mode; keep 3D optional. Electron is the fallback if this becomes serious. |
| R-04 | Crowded market (§5)                                    | Low differentiation            | Lead with the interaction model, combos and the hand; basics stay plain.                                                  |
| R-05 | skills.sh API or skill format changes                  | Broken Skills Port             | Wrap it in one Rust module; cache; degrade gracefully when offline.                                                       |
| R-06 | Agents change their skill folder paths                 | Skills not found               | Data-driven agent registry; user path overrides.                                                                          |
| R-07 | Privacy concerns about telemetry                       | Loss of trust                  | Counts only, opt-out, documented on the website.                                                                          |
| R-08 | Signing costs and complexity                           | Install warnings               | Budget for the Apple ($99/yr) and Windows certificates; automate in CI.                                                   |
| R-09 | Game layer feels gimmicky                              | Hurts tool credibility         | Subtle by default; a "focus mode" that hides it.                                                                          |

---

## 11. Decision Log

| ID   | Decision                                                                                                                                                                                                                    | Status                         | Rationale                                                                                                                |
| ---- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------ | ------------------------------------------------------------------------------------------------------------------------ |
| D-01 | Desktop only, no web app                                                                                                                                                                                                    | **DECIDED**                    | The owner thinks a web version wouldn't be useful or fun.                                                                |
| D-02 | Ship order: macOS → Windows → Linux (one shared codebase)                                                                                                                                                                   | **DECIDED**                    | The owner accepts a staged release.                                                                                      |
| D-03 | Tauri 2 over Electron or native per OS                                                                                                                                                                                      | **DECIDED**                    | Small footprint for an always-running dock; one codebase; plugin ecosystem. Trade-off: webview differences (R-02, R-03). |
| D-04 | React + TypeScript + Vite                                                                                                                                                                                                   | RECOMMENDED                    | Ecosystem for Motion, Rive, R3F.                                                                                         |
| D-05 | Rust core + tauri-specta                                                                                                                                                                                                    | **DECIDED**                    | Type-safe IPC; file system and symlink work.                                                                             |
| D-06 | SQLite local store                                                                                                                                                                                                          | RECOMMENDED                    | Offline-first; feeds Wrapped.                                                                                            |
| D-07 | Tailwind 4 + shadcn/ui + Figma token pipeline                                                                                                                                                                               | RECOMMENDED                    | Fast, consistent design from Figma to code.                                                                              |
| D-08 | Motion + Rive + R3F/Blender/Spline                                                                                                                                                                                          | RECOMMENDED                    | Covers UI motion, interactive card states and 3D for "crazy ideas".                                                      |
| D-09 | Aptabase for app telemetry                                                                                                                                                                                                  | RECOMMENDED                    | Privacy-first, official Tauri plugin, free tier.                                                                         |
| D-10 | Astro + Cloudflare Pages + Plausible for website                                                                                                                                                                            | RECOMMENDED                    | SEO, speed, privacy.                                                                                                     |
| D-11 | No custom backend in v1; Workers + D1 later                                                                                                                                                                                 | RECOMMENDED                    | Ship faster; add it only when community decks need it.                                                                   |
| D-12 | pnpm + Turborepo monorepo                                                                                                                                                                                                   | RECOMMENDED                    | Shared tokens and schema between app and site.                                                                           |
| D-13 | GitHub Actions + tauri-action + release-please + Sentry                                                                                                                                                                     | RECOMMENDED                    | Automated cross-OS builds and maintainability.                                                                           |
| D-14 | Telemetry: counts only, never content; opt-out                                                                                                                                                                              | **DECIDED** (privacy baseline) | User trust; GDPR-friendly.                                                                                               |
| D-15 | Wrapped computed locally                                                                                                                                                                                                    | RECOMMENDED                    | Privacy; no backend needed.                                                                                              |
| D-16 | Week 1 drag spike before any other work                                                                                                                                                                                     | **DECIDED**                    | R-01 is the single biggest technical risk.                                                                               |
| D-17 | Positioning around interaction, combos and casting rather than library features                                                                                                                                             | RECOMMENDED                    | Market research (§5).                                                                                                    |
| D-18 | Functional features first; 3D, motion and visual design after                                                                                                                                                               | **DECIDED**                    | Owner decision 2026-12-23.                                                                                               |
| D-19 | Visual theme stays open. Prototype each option and hybrids, then choose (Q-02)                                                                                                                                              | **DECIDED**                    | Owner decision 2026-12-23.                                                                                               |
| D-20 | A cast inserts text only and never sends                                                                                                                                                                                    | **DECIDED**                    | A wrong drop does no harm.                                                                                               |
| D-21 | One app with a motion switch; motion off keeps every feature                                                                                                                                                                | **DECIDED**                    | Follows the macOS setting by default.                                                                                    |
| D-22 | Component library is Storybook on localhost with Git history, not Figma                                                                                                                                                     | **DECIDED**                    | It can run the real 3D and drag behaviour.                                                                               |
| D-23 | Public repository, MIT licence (Q-04)                                                                                                                                                                                       | **DECIDED**                    | Community goal.                                                                                                          |
| D-24 | CI and tests cover macOS only until the owner approves the macOS app. Replaces the all-OS builds in §8.3 and R-02                                                                                                           | **DECIDED**                    | Owner decision 2026-12-23.                                                                                               |
| D-25 | Apple Developer Program is paid for later, before release                                                                                                                                                                   | **DECIDED**                    | Development does not need it.                                                                                            |
| D-26 | Portfolio quality and real users have equal priority; no deadline                                                                                                                                                           | **DECIDED**                    | Owner decision 2026-12-23.                                                                                               |
| D-27 | Drag cards as native text on macOS ([ADR 1](adr/0001-drag-native-text.md))                                                                                                                                                  | RECOMMENDED                    | Most reliable method in real drags; confirm in signed-in apps.                                                           |
| D-28 | Floating panel opened by a hotkey near the pointer, plus a menu bar icon (Q-03). It never activates, so the target app keeps focus                                                                                          | **DECIDED**                    | Owner decision, round 2.                                                                                                 |
| D-29 | Default hotkey is Option+Space. The user can change it                                                                                                                                                                      | **DECIDED**                    | Owner decision, round 2.                                                                                                 |
| D-30 | First view is a hand of five cards: favourites, then most used. Search finds the rest. One card per skill name                                                                                                              | **DECIDED**                    | Owner decision, round 2. Agents call a skill by its folder name.                                                         |
| D-31 | A skill card inserts `/name` in coding agents and a sentence elsewhere. The user can change it in settings                                                                                                                  | **DECIDED**                    | Owner decision, round 2.                                                                                                 |
| D-32 | Blanks are filled before the drag                                                                                                                                                                                           | **DECIDED**                    | A question after the drop needs extra macOS permissions.                                                                 |
| D-33 | Enter copies a card. This is the path without a drag                                                                                                                                                                        | **DECIDED**                    | Needs no permission.                                                                                                     |
| D-34 | Delete moves a skill to the Trash after a second click. Disable removes only one agent's link                                                                                                                               | **DECIDED**                    | Undo without a custom backup.                                                                                            |
| D-35 | The user orders a combo. The top card comes first                                                                                                                                                                           | **DECIDED**                    | Owner decision, round 2.                                                                                                 |
| D-36 | The text changes with the app below the pointer. Terminals get one line, because a line break can act as Enter                                                                                                              | **DECIDED**                    | Keeps D-20 true. A setting keeps line breaks.                                                                            |
| D-37 | Target app comes from the window below the pointer (Q-08)                                                                                                                                                                   | **DECIDED**                    | Needs no permission.                                                                                                     |
| D-38 | End-to-end tests use a WebDriver server inside a test-only build. Its window stays hidden. Real mouse tests run only in CI                                                                                                  | **DECIDED**                    | The owner works on the same Mac.                                                                                         |
| D-39 | Ship all five card styles. The user selects one in Settings, with a live 3D example of each. Replaces D-19                                                                                                                  | **DECIDED**                    | Owner decision 2026-12-23.                                                                                               |
| D-40 | A cast shows a spell circle and fireworks over the target app, in a clear window that ignores the mouse and keyboard                                                                                                        | **DECIDED**                    | The owner wants real magic. The text goes in at once and never waits for the effect.                                     |
| D-41 | The app chrome follows macOS: system font, system material, system controls. The cards are the only decoration                                                                                                              | **DECIDED**                    | Owner decision 2026-12-23: use the Apple design system.                                                                  |
| D-42 | The hand of five is now two hands: skills and groups with a skill on the left, prompts and groups of prompts on the right. Changes D-30                                                                                     | **DECIDED**                    | Owner decision 2026-12-23.                                                                                               |
| D-43 | A card that is ready or dragged has energy around it. It stays a card until the drop, then it becomes a block of text at once                                                                                               | **DECIDED**                    | Owner decision 2026-12-23: like the moment a duel card activates. No Yu-Gi-Oh art, names or layout.                      |
| D-44 | The website is plain Vite and TypeScript in `apps/site`, with the real 3D cards. Replaces D-10                                                                                                                              | **DECIDED**                    | Agent decision 2026-12-24: two static pages do not need a framework. The host is still open.                             |
| D-45 | One Rust engine (`crates/engine`) for all platforms, and a native app for each platform. Replaces D-03, D-04 and D-07 ([ADR 2](adr/0002-rust-engine-native-apps.md))                                                        | **DECIDED**                    | Owner decision 2026-12-24.                                                                                               |
| D-46 | The macOS app is Swift: SwiftUI and AppKit for windows, Metal for cards and spells. Minimum macOS 14; Liquid Glass from macOS 26                                                                                            | **DECIDED**                    | Owner chose Swift. Agent chose Metal: it draws without a window, so tests stay headless.                                 |
| D-47 | The user selects how Spellbook opens: Window, Dock, Notch or Cards. Window is the default. Changes D-28 and D-42                                                                                                            | **DECIDED**                    | Owner decision 2026-12-24. The two hands stay as the library and as the fourth choice.                                   |
| D-48 | Window: search, then Prompts and Skills, then the last five casts with title, description, picture and age                                                                                                                  | **DECIDED**                    | Owner decision 2026-12-24.                                                                                               |
| D-49 | Dock: prompts, search, skills. It shows always or only over chosen apps. The right edge is the default                                                                                                                      | **DECIDED**                    | Owner decision. Agent chose the edge: agents have their text box at the bottom.                                          |
| D-50 | Notch: it opens on hover into prompts and skills with a search field. A screen without a notch gets a small black tab                                                                                                       | **DECIDED**                    | Owner decision. Agent added the tab.                                                                                     |
| D-51 | A launcher that opens with the keyboard does not animate. The pointer must move before it selects something                                                                                                                 | **DECIDED**                    | Agent decision: people open it many times each day.                                                                      |
| D-52 | A window becomes invisible when a drag starts, so it never hides the target                                                                                                                                                 | **DECIDED**                    | Agent decision.                                                                                                          |
| D-53 | The library opens with the details closed, so that five card titles are readable in each hand. A click opens the details                                                                                                    | **DECIDED**                    | Agent decision.                                                                                                          |
| D-54 | The component library for the native app is a page of test pictures (`Scripts/gallery.sh`). Changes D-22                                                                                                                    | **DECIDED**                    | Agent decision: Storybook shows web components only.                                                                     |
| D-55 | Skills group by maker, name word and topic. The person accepts or edits a group and keeps it as a combo card                                                                                                                | **DECIDED**                    | Owner request 2026-12-30. The maker comes from the linked folder, then from the skills.sh lock file.                     |
| D-56 | The website is Svelte on Cloudflare, with a library of cards and interactions. The domain comes from is-a.dev. Changes D-44                                                                                                 | **DECIDED**                    | Owner request 2026-12-30.                                                                                                |
| D-57 | An introduction dims the screen, plays a chime and shows four steps. The app shows it on first start and from the menu. The site shows it on a button, because browsers block sound before a click                          | **DECIDED**                    | Owner request 2026-12-30. Agent chose the button for the site.                                                           |
| D-58 | A Repodeck page on GitHub Pages holds the links, the code maps and the repository facts                                                                                                                                     | **DECIDED**                    | Owner request 2026-12-30. It goes live when the owner turns on GitHub Pages and sets the `REPODECK` variable.            |
| D-59 | A card dropped on a window that takes no text goes to the input field of that window. Spellbook pastes it with the Accessibility permission and never presses Enter. Without the permission, the text goes to the clipboard | **DECIDED**                    | Owner decision 2026-12-31. Limits D-32 and D-37: a drop on a text field still needs no permission.                       |

---

## 12. Rules for Agents Continuing This Work

1. **Read this whole file first.** Follow DECIDED items. Ask the owner before reversing one.
2. **Do the drag spike (§9.1) before building features**, unless its results are already recorded.
3. **Privacy:** never add telemetry that sends prompt text, skill contents, file paths or other free-text user data.
4. **Interaction quality comes first:** treat drag feel, motion and card states as main features, not extras.
5. Keep basics (CRUD, skills.sh browser) simple and robust. Don't over-design them.
6. Use the data-driven agent registry for skill paths. Never hardcode a path in UI code.
7. Validate all card, deck and combo data through `packages/card-schema` (zod).
8. Every change that affects architecture or scope → update §6, §11 and the Changelog in this file.
9. Before launch, re-check the competitor list in §5. The area changes monthly.
10. Name delivered files using only letters, digits, spaces and `. _ -`.

---

## 13. Open Questions

| ID   | Question                                                                              | Notes                                                                  |
| ---- | ------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Q-01 | Final product name                                                                    | "Spellbook" is a placeholder. Check domain and trademark availability. |
| Q-02 | Visual theme: fantasy spells, tarot, trading-card game, or a minimal "cards" look?    | Affects Rive art direction and branding.                               |
| Q-03 | Form factor: floating dock, edge-docked drawer, menu-bar popover, or all of these?    | Decide after the drag spike.                                           |
| Q-04 | Open-source license (MIT / Apache-2.0 / GPL) and monetization, if any                 | Community goal suggests open source.                                   |
| Q-05 | Deck file extension and share-link format                                             | e.g. `.spelldeck`.                                                     |
| Q-06 | Which built-in prompt library to ship (write our own vs. curate openly licensed ones) | Check licenses.                                                        |
| Q-07 | Telemetry opt-in vs. opt-out default                                                  | Aptabase is anonymous; still decide and document.                      |
| Q-08 | Smart-drop target detection method per OS                                             | Active-window APIs need permissions on macOS.                          |

---

## 14. References

**Competitors: prompt managers**

- PromptNest: https://apps.apple.com/app/id6757267731
- Prompt Library: https://www.producthunt.com/products/prompt-library
- AINoter: https://apps.apple.com/app/id6756668862
- PromptDock (Firefox): https://addons.mozilla.org/firefox/addon/promptdock/
- Lazy Quips: https://apps.apple.com/app/id6783259528
- Magic Potion: https://futuretools.io/tools/magic-potion

**Competitors: skill managers**

- Anvil: https://github.com/s0up4200/anvil
- Skiller: https://github.com/gannonh/skiller
- Skills Manager (xingkongliang): https://github.com/xingkongliang/skills-manager
- Skills Manager (yibie): https://github.com/yibie/skills-manager
- Chops: https://github.com/hnshah/chops
- SkillDeck: https://dev.to/crossoverjie/i-built-a-native-macos-app-to-manage-ai-code-agent-skills-heres-why-51b4
- AgentSkills: https://github.com/chrlsio/agent-skills

**Card-metaphor precedents**

- Microsoft DevBlogs, prompts as playing cards: https://devblogs.microsoft.com/all-things-azure/turning-ai-prompts-into-playing-cards-a-platform-engineering-experiment

**Technical**

- skills.sh / Vercel skills intro: https://vercel.com/blog/introducing-skills
- drag-rs / tauri-plugin-drag: https://github.com/spacedriveapp/drag-rs, https://docs.crabnebula.dev/plugins/drag-rs/
- Electron native file drag & drop: https://www.electronjs.org/docs/latest/tutorial/native-file-drag-drop
- Aptabase for Tauri: https://aptabase.com/for-tauri
- Aptabase docs: https://aptabase.com/docs

---

## Changelog

| Date       | Change                                                                                                                       |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------- |
| 2026-12-21 | Initial handoff created from the ideation chat: idea, market research, stack, telemetry, Wrapped, roadmap, risks, decisions. |
| 2026-12-23 | First interview round: added D-18 to D-26; confirmed D-03, D-05 and D-16.                                                    |
| 2026-12-23 | Drag spike: native text drag works on macOS. Added D-27 and ADR 1.                                                           |
| 2026-12-23 | Second interview round: added D-28 to D-38. Built the functional core.                                                       |
| 2026-12-24 | Replaced the Tauri app with a Rust engine and a native Swift app. Added D-45 to D-52 and ADR 2.                              |
| 2026-12-30 | Skill groups in the engine and the macOS library. Added D-55 and D-56.                                                       |
| 2026-12-30 | The website is now SvelteKit with a static build. Added the card and interaction library at `/library`.                      |
| 2026-12-30 | Added the introduction to the app and the website (D-57).                                                                    |
| 2026-12-30 | Added the Repodeck page (D-58).                                                                                              |
| 2026-12-31 | A card dropped on a window now goes to its input field (D-59).                                                               |
