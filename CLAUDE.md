# CLAUDE.md

Working conventions for Claude Code in this repo.

## Project

A personal-experiment 3D RPG in Godot, focused on exploration, crafting and
questing in a high-fantasy world with steampunk accents. Its content is
AI-generated: Claude Code authors the world as data files at build time, and at
play time the game queries an LLM for NPC dialogue, NPC decisions and crafting
judgement. [`docs/DESIGN.md`](docs/DESIGN.md) is the source of truth for design
decisions. Design changes get recorded there, in the same change that makes
them; anything listed there under "Open questions" is not decided yet.

## Workflow: issues first

- All work starts as a GitHub issue, created from the issue templates and
  labelled `feature`, `enhancement`, `bug`, `chore`, `docs` or `blocked`.
- Issues are then worked with `/work-issues`.
- The issues and PRs are the project's record of what was done, when and why.
  Keep changes scoped to their issue; anything else you find becomes a new issue.

## Language and engine

- Godot 4.x (standard, non-.NET build).
- GDScript. Do not use C#.

## Asset licensing

The repo is **public**, so every committed asset must be redistributable.

- **CC0 is preferred.**
- **CC-BY is allowed**, provided a row is added to [`CREDITS.md`](CREDITS.md) in
  the **same commit** as the asset.
- **Never commit assets whose licence forbids redistribution** (e.g. raw Mixamo
  files).

## Runtime data stays out of git

Never commit save files, NPC memory files or any other per-player runtime data.

## Runtime AI integration

All runtime AI integration must follow
[AI proposes, engine disposes](docs/DESIGN.md#ai-proposes-engine-disposes): the
LLM returns structured JSON proposals, and the engine validates every action
against the real game rules and state before applying it. The LLM never mutates
game state directly.
