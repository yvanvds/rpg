# Save files

The save files: what is in them, when they are written, and the main menu that
loads them.

**Decided (2026-12-12): plain JSON files under Godot's `user://` directory.**
Godot `.tres` resources were rejected as less readable and able to embed
scripts; SQLite as an extra native dependency. Saves never go into the repo
(`user://` is outside it, and `saves/` is in `.gitignore` in case).

- **Layout**: a slot is a folder, `user://saves/<slot>/` (one slot, `main`,
  for now):
  - `meta.json`: `save_version`, `created` and `saved` (UTC, ISO 8601) and
    `play_time_sec`;
  - `world.json`: one key per system: `clock` (`day`, `hour`), `player`
    (position, facing, camera, the `map` they are on, whether they are `flying`, which heaps of the [magic dust](sky-and-weather.md#magical-weather) that lies there they gathered (`dust`), what they took from which [hollow tree](world-building.md#hollow-trees), with the day (`hollow_trees`), the name chosen in the
    [character creator](player-character.md), what of [what everybody has](items.md) they were given (`kit`), and whether the
    [lantern](gear.md#the-lantern) burns (`lantern_lit`)), `appearance` (the player's
    look, `CharacterAppearance.to_dict`: race, slider values, skin, eye and
    hair colours, hairstyle and beard ids), `inventory` (the player's pack: its stacks,
    each a whole item and a count), `equipment` (what the player wears:
    each filled slot, `chest`, `head`, `weapon`, `off_hand`, `under_top` or
    `under_bottom`, with its whole item, colours included; an
    [underwear](gear.md#underwear) slot is `null` when nothing is on there, and a
    save without that slot loads with the plain set on),
    `recipes` (the player's
    [recipe book](crafting.md)), `laps` (the last and the best time they ran on each
    track that has a [gnome's clock](plots.md#the-gnomes-clock), in seconds, by the track's id; a save
    without it loads with none), `pickups` (the gathered material pickups, by
    node path, and the day each was gathered), `goods` (the
    [owned goods](items.md) that were taken, by node path), `npcs` (each NPC's position,
    facing, goal, the place a reached goal holds it at, and its inventory),
    `quests` (the [quests](quests.md), offered, active, completed and failed,
    each whole with its objectives' progress and its reward, and the number
    the next quest id takes), `events` (the [event log](knowledge.md#world-events), each
    event with who knows of it, how, since when and whom they tell, what feeds
    their [suspicion](law.md#suspicion) and whether they reported it, whether it
    is held back, in game hours since day 1,
    00:00, the [evidence](law.md#witnesses-and-evidence), who saw the player near
    which place, and the number the next event id takes; a save without it
    loads with none), `law` (the [cases](law.md#the-law), each with its reports, what
    was decided and why, whether it is settled, whether there was a hearing and the
    id of its order, and the
    number the next case id takes; loaded after the events and dropped with an
    error when its event is not there), `voices` (whether the
    [burning bush](npcs.md#the-burning-bush) has met the player, and was left standing);
  - `npc_memory/<npc id>.json`: one per NPC, its [memory](npcs.md#npc-memory).

  Every file is pretty-printed (tabs, one key per line) so the owner can read
  and hand-edit it. Floats are written at full precision, so a load gives
  back exactly what was saved.
- **`SaveSystem` autoload** (`scripts/save/save_system.gd`). It does not know
  the game's systems: each one registers a section of `world.json`
  (`register_section(name, save, load)`) or a directory of the slot
  (`register_directory(name, save, load)`). Every map registers the clock,
  the player, the player's appearance, the player's inventory, the player's
  equipment and the recipe book (`PlayerSave`); the village also the pickups, the goods, the quests,
  the events and the law, and its
  `NpcSpawner` the NPCs and their memories. A system that
  registers after a save was loaded (the world is built after Continue)
  gets its part at once. A new game starts from nothing, or from what the
  character creator hands `new_game(start)`: the `player` section with the
  name, the `appearance`, the underwear and the `clock` at 8:00 on day 1, which the
  player gets the same way.
- **What nobody registered for is kept** (#378): the next save has it as the last one did. The game is played on
  [the continent](world-building.md#the-game-on-the-continent), which has no NPCs, quests, events and law yet, so
  what a save made in the village knows of them waits there.
- **A place belongs to a map**: `map` is `continent`, and a save without it was made in the village. A map that finds
  another's place in the save starts the player at its own start, with everything else as saved.
- **Atomic**: a save is written whole into `<slot>.tmp/`, then swapped in:
  the old slot is renamed to `<slot>.old/`, the new one renamed into place,
  and the old one deleted. A crash before the swap leaves the previous save
  as it was; a crash between the two renames is undone the next time the
  slot is used.
- **Versions**: `save_version` is 1. A save from a newer version is refused;
  an older one is brought up to date by the migrations registered in
  `SaveSystem.migrations` (none yet).
- **When**: on quit (closing the window) and on F5 (the `save_game` action),
  but only in a **game session**, started from the main menu; not when there is no built world to
  play in. A scene run on
  its own, and every test, is not a session, so it never touches the
  player's save; tests that save point the save system at a test-only
  folder (`user://test_saves/`).
- **Main menu** (`scenes/ui/main_menu.tscn`, the main scene): the game's
  title in `title-xl` Cinzel (there's no logo yet) over a `BvMenu`:
  Continue (only when there is a save; it loads it), New game (opens the
  [character creator](player-character.md); its Confirm starts afresh, and
  the save on disk is overwritten by the next save, while its Back leaves
  the save alone), Settings (the [settings window](settings.md), over the
  menu) and Quit. Under
  it a line says when the save was made and how long the game has been
  played, or why Continue can't be chosen. Up and down (keyboard or
  gamepad) move the focus between the items that can be chosen, and the
  focused one is lit. It sits on `surface-0`, or dims a world behind it
  with the scrim (`over_world`).

![Main menu](../images/ui_main_menu.jpg)
