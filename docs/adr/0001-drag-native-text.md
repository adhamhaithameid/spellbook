# 1. Drag cards as native text

Status: accepted for macOS, pending the owner's check in signed-in apps. Date: 2026-12-23

## Context

A card must drop text into other apps. The handoff assumed that `tauri-plugin-drag` moves only files. Version 2.2.0 also accepts raw pasteboard data on macOS.

## Evidence

Real mouse drags on macOS 27.3 (M1), using `tests/drag`. The figures count successful drops.

| Method                                 | Native text view | Chrome fields            | Terminal  | Total        |
| -------------------------------------- | ---------------- | ------------------------ | --------- | ------------ |
| HTML5 text                             | 1/1              | 4/7                      | 12/12     | 17/20        |
| Native text (`public.utf8-plain-text`) | 1/1              | 7/7                      | 11/12     | 19/20        |
| File (`.md`)                           | path only        | opens the file as a page | path only | not suitable |

The cause of the misses is not known. The test program can also miss a drag.

## Decision

Use native text drag. Keep click-to-copy as the path without a drag. Do not use file drag for prompts.

## Consequences

- **A line break can act as Enter.** Terminal sends line breaks as carriage returns. A program that enables bracketed paste receives them as pasted text. A plain shell runs each line. The cast module must handle this before release, because a cast must never send.
- The plugin supports raw data on macOS only. Windows and Linux need a new decision.
- Repeat this matrix after each change to the drag code.
