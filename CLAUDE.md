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

## Workflow

### Issues first

- All work starts as a GitHub issue, created from the issue templates and
  labelled `feature`, `enhancement`, `bug`, `chore`, `docs` or `blocked`.
- Issues are then worked with `/work-issues`.
- The issues and PRs are the project's record of what was done, when and why.
  Keep changes scoped to their issue; anything else you find becomes a new issue.

### Branches

- Integration branch: `main`.

### Gates

Run from the repo root, in this order. `godot` is the standard (non-.NET)
Godot 4.8 binary on `PATH`. All commands are headless and need no display.

1. **Import and script check.** Exits 0 only if the import succeeds and every
   project script (outside `addons/`) parses:

   ```sh
   godot --headless --import && find . -name "*.gd" -not -path "./addons/*" -not -path "./.godot/*" -print0 | xargs -0 -n1 godot --headless --check-only -s
   ```

   `--import` alone exits 0 even when a script has parse errors, which is why
   the `--check-only` pass is part of this gate.

2. **Unit tests (GUT).** Runs every `test_*.gd` under `tests/`; exits non-zero
   when a test fails:

   ```sh
   godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
   ```

   Run gate 1 first: on a fresh clone with no `.godot/` cache, GUT quits with
   exit code 0 without running any tests. GUT also skips, with only a warning,
   a test script that fails to parse; gate 1 is what catches that.

There is no formatter or linter gate yet.

### CI

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs both gates on every
pull request and on every push to `main`, on `ubuntu-latest`. It also fails
when GUT ran zero tests. The Godot version CI uses is pinned in that file's
`GODOT_VERSION`; when the project moves to a new Godot version, change it there
and in [`docs/DESIGN.md`](docs/DESIGN.md#tech-choices) together.

### Tests that need the runtime AI

Tests that call the real `claude` CLI cannot run in CI. Such a test script
extends `LlmTest` ([`tests/llm_test.gd`](tests/llm_test.gd)) instead of
`GutTest`, which skips the whole script when `claude` is not on `PATH`, or when
`RPG_SKIP_LLM_TESTS` is set to anything other than empty or `0`. CI sets
`RPG_SKIP_LLM_TESTS=1`; set it locally to skip them too.

## Language and engine

- Godot 4.x (standard, non-.NET build).
- GDScript. Do not use C#.

## Asset licensing

The repo is **public**, so every committed asset must be redistributable.

- **CC0 is preferred.**
- **CC-BY is allowed**, provided a row is added to [`CREDITS.md`](CREDITS.md) in
  the **same commit** as the asset.
- **Fonts may also be SIL OFL** (in `assets/fonts/`, with the licence text and
  a `CREDITS.md` row).
- **Never commit assets whose licence forbids redistribution** (e.g. raw Mixamo
  files).

## UI

The UI follows the Brass & Vellum design system
([`design_system/README.md`](design_system/README.md)), mapped into Godot as
described in [`docs/DESIGN.md`](docs/DESIGN.md#ui).

- **No raw values in UI code.** Never write a colour literal (`Color(...)`,
  `Color.RED`, `"#rrggbb"`) or a colour or font-size theme override in a UI
  script or scene. Use the default theme (type variations such as `TitleMD`,
  `IronButton` and `ListRow`) and the `UiTokens` constants. If something is
  missing, add a token to `design_system/tokens.json` (or a style to the
  theme builder) and rerun `tools/build_ui_theme.gd`.
- Build screens from the components in `scripts/ui/components/`
  (`BvWindow`, `BvSlot`, `BvTooltip`, `BvList`…; see
  [`docs/DESIGN.md`](docs/DESIGN.md#ui)). Don't style a screen by hand.
- Every new UI file must pass the "no raw values" lint
  ([`tests/test_ui_lint.gd`](tests/test_ui_lint.gd)). It scans every script
  and scene under `scenes/ui/`, `scripts/ui/`, `scenes/debug/` and
  `scripts/debug/`, so put UI files there. A UI file that has to live
  elsewhere goes in its `EXTRA_FILES`. Don't add to its `EXCEPTIONS` (the
  theme machinery and the debug tools that aren't game UI) to get a screen
  past the lint.
- Never hand-edit `scripts/ui/ui_tokens.gd`, `ui/theme/brass_vellum.tres` or
  `assets/ui/icons/`. They're generated:

  ```sh
  godot --headless -s tools/build_ui_theme.gd && godot --headless --import
  ```

## Runtime data stays out of git

Never commit save files, NPC memory files or any other per-player runtime data.

## Runtime AI integration

All runtime AI integration must follow
[AI proposes, engine disposes](docs/DESIGN.md#ai-proposes-engine-disposes): the
LLM returns structured JSON proposals, and the engine validates every action
against the real game rules and state before applying it. The LLM never mutates
game state directly.
