# rpg

A personal-experiment 3D RPG built in Godot, focused on exploration, crafting
and questing in a high-fantasy world with steampunk accents. It is made for
evening tinkering, not for sale, but it is meant to look good, move well and feel
alive.

The experiment at its core: the content is AI-generated. Claude Code authors
the world (lore, places, factions, items, NPCs) as data files, and during play
the game asks an LLM to drive NPC conversations, NPC decisions and crafting.
The player talks to NPCs in free text, and NPCs remember the player across
sessions.

## Status

Pre-alpha. Nothing is playable yet.

## Prerequisites

- [Godot](https://godotengine.org/) 4.8, the standard (non-.NET) build, on your
  `PATH` as `godot`. Use the official binary rather than the Flatpak: the
  Flatpak sandbox stops the game from starting the host's `claude` CLI.
- The [Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI, `claude`,
  on your `PATH` and logged in. The game uses it as its runtime AI.

## Running

Import the project once after cloning (and after pulling new assets); this
builds the `.godot/` cache, which is not committed:

```sh
godot --headless --import
```

Open the project in the editor:

```sh
godot --editor project.godot
```

Run the game without the editor (from the repo root):

```sh
godot
```

Run the unit tests ([GUT](https://github.com/bitwes/Gut)), headless, in a few
processes at once (Linux, needs Python 3):

```sh
tools/run_tests.py               # the game tests, and the tests of the asset tools you changed
tools/run_tests.py --tools all   # the game tests, and the tests of every asset tool
```

Or in one process, which takes a few times as long:

```sh
godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit          # the game tests
godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/assets -gexit   # the tests of the asset tools
```

The tests can also be run from the GUT panel in the editor. The full set of
gates a change must pass is listed in [`CLAUDE.md`](CLAUDE.md#gates).

## Project layout

| Path       | Contents                                                                 |
| ---------- | ------------------------------------------------------------------------ |
| `scenes/`  | Godot scenes (`.tscn`). `scenes/ui/main_menu.tscn` is the main scene; it starts `scenes/world/continent.tscn`, which needs a [built world](docs/design/world-building.md#the-game-on-the-continent). |
| `scripts/` | GDScript code.                                                           |
| `assets/`  | Imported art, audio and fonts, with their `.import` sidecar files.        |
| `data/`    | Authored world content (lore, places, factions, items, NPCs) as data files. |
| `tests/`   | GUT unit tests (`test_*.gd`).                                            |
| `addons/`  | Vendored third-party Godot add-ons, such as `addons/gut/`.               |

Saves and other per-player runtime data are written to Godot's `user://`
directory (`user://saves/`, as JSON), outside the repo.

## Further reading

- [`docs/DESIGN.md`](docs/DESIGN.md): the design, in short, with a link to the file
  of each concept in [`docs/design/`](docs/design/README.md).
- [`CLAUDE.md`](CLAUDE.md): working conventions for Claude Code in this repo.
- [`CREDITS.md`](CREDITS.md): the source and licence of every asset.

## Licence

The game is free to play, share and change, but its world and art are not for
commercial use:

- **Code**: GPLv3. See [`LICENSE`](LICENSE).
- **World data and the project's own art**: CC BY-NC-SA 4.0. See
  [`LICENSES/CC-BY-NC-SA-4.0.txt`](LICENSES/CC-BY-NC-SA-4.0.txt).
- **Third-party assets**: their own licences. See [`CREDITS.md`](CREDITS.md).

[`LICENSING.md`](LICENSING.md) says exactly what falls under what.
