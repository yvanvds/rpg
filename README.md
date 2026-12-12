# rpg

A personal-experiment 3D RPG built in Godot, focused on exploration, crafting
and questing in a high-fantasy world with steampunk accents. It is made for
evening tinkering, not for sale or polish.

The experiment at its core: the content is AI-generated. Claude Code authors
the world (lore, places, factions, items, NPCs) as data files, and during play
the game asks an LLM to drive NPC conversations, NPC decisions and crafting.
The player talks to NPCs in free text, and NPCs remember the player across
sessions.

## Status

Pre-alpha. Nothing is playable yet.

## Prerequisites

- [Godot](https://godotengine.org/) 4.x, the standard (non-.NET) build.
- The [Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI, `claude`,
  on your `PATH` and logged in. The game uses it as its runtime AI.

## Running

To be added once the Godot project exists.

## Further reading

- [`docs/DESIGN.md`](docs/DESIGN.md): the design document.
- [`CLAUDE.md`](CLAUDE.md): working conventions for Claude Code in this repo.
- [`CREDITS.md`](CREDITS.md): third-party asset attribution.

## Licence

GPLv3. See [`LICENSE`](LICENSE).
