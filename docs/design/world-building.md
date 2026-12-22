# World building

The world: its data files, its size and layout, and the map.

- **One hand-authored map**, authored by Claude, **grown incrementally** over the
  course of the project.

## World data

The authoring AI writes the world as **JSON under `data/`** (not Godot `.tres`
resources: JSON is easy to write, diff and review, and matches the save
format). The `WorldData` autoload (`scripts/world/world_data.gd`) loads it at
startup and validates it: required fields and their types, unique ids (an
NPC's or faction's id matches its file name), and references that resolve
(scopes, factions, relationships, schedule places, models). Each problem is reported
as one line naming the file.

- `data/lore/world.json`: the **lore bible**: `name`, `premise`, `balance`,
  `history`, `magic_and_technology`, `tone`. It goes into every NPC prompt, so
  it holds only what everyone in the realm knows, in under 220 words.
- `data/lore/scopes.json`: the **[knowledge scopes](knowledge.md#knowledge-scopes)**, as
  `{"scopes": [{"id", "kind", "name"}]}`. The kind is `place`, `trade`, `rank`
  or `route`. The name completes "You know … in depth."
- `data/lore/entries/<id>.json`: one **lore entry** each: `id`, `name`,
  `aliases` (other words a player may use for it; may be empty), `scopes`
  (one or more scope ids), optionally `summary` (one line, at most 160
  characters) and `text` (in full, at most 500 characters, and complete on
  its own: it replaces the summary). Every village and every named place is a
  lore entry too, made from its own file, with its description as the text.
  - Entry, village and place ids share one id space. Two entries that share a
    scope may not share a name or alias (ignoring case and "the"); entries in
    different scopes may, since every village has its well.
  - Avoid aliases that are everyday words ("well", "kettle"): any line with
    that word brings the entry up. Use "the well".
  - To add a region: add its scope, its village and entries in that scope, and
    give the scope to the NPCs who know it, at `rumour` for those far away.
- `data/factions/<id>.json`: `id`, `name`, `summary` (one line), `description`,
  `aims`.
- `data/places/<village id>.json`: a village (`id`, `name`, `description`,
  `scopes`) and its named `places`, each with a stable `id`, `name` and
  `description`. Place ids are what `walk_to` targets and what the map places
  markers for. Both may have `aliases` and a `summary`, as a lore entry does;
  a place may have its own `scopes` instead of its village's. A village may
  list the ids of its `neighbours`, where its [news](knowledge.md#world-events) goes as a
  rumour; naming it on one side is enough. Its `law` says who keeps
  [the law](law.md#the-law) there, and how:
  - `enforcer`: `council`, `reeve`, `watch` or `none`. With `none` it has no other
    fields; a village without a `law` has none either.
  - `called` ("the village council", as it reads in a sentence), `manner` (how it
    judges, in a sentence or two, for the request), `members` (the NPCs who hold
    the authority; they live there, and the first one takes the fines) and `seat`
    (the place there where they sit).
  - `crimes`: `{event kind: weight}`, 1 to 100 as for [events](knowledge.md#world-events); no
    good deeds and no reports.
  - `penalties`: those it can use, each once. `restitution` and `fine` need the
    `fine`, `{"item_id", "weight_each"}`: one of that item for every so many
    points of weight. `call_watch` needs a neighbour whose enforcer is a `watch`.
  - `petition`, which `banish` needs: how a banished player pleads to come back,
    `{"by": "go_between", "npc", "place"}`, an NPC who is no member and whose
    schedule goes to that place, or `{"by": "letter", "place"}`; not at the seat.
- `data/npcs/<id>.json`: `id`, `name`, `race` (a plain string; the playable
  races are human, elf and dwarf, and the rest of the race list is an
  [open question](../DESIGN.md#open-questions)), `age`, `role`, `faction` (an id, or
  `""` for none), `appearance`, `personality`, `speech_style`, `backstory`,
  `secrets`, `goals` and `knows` (lists of strings; `knows` is for personal
  knowledge; `secrets` is required but
  [may be empty](npcs.md#every-resident-has-a-full-sheet)), `scopes` (`{scope id: depth}`, each `deep`, `common` or
  `rumour`), `relationships`
  (`{"npcs": {id: attitude}, "factions": {id: attitude}}`, and optionally
  `"ties": {npc id: "kin" or "friend"}` for the few who hear its
  [news](knowledge.md#world-events) first; on one side is enough), `schedule` (a place
  id for each of `morning`, `afternoon`, `evening`, `night`), `inventory`
  (`[{"item_id", "count"}]`, each id a material or an item from `items/`),
  and optionally `model` (a KayKit Adventurers stand-in body: `Knight`,
  `Mage`, `Rogue` or `Barbarian`), `quest_giver` with a `quest_seed` idea,
  and `body` (#41): the NPC's look on the [base body](player-character.md).
  - `body` is a `CharacterAppearance` dict (`race`, `sliders`,
    `skin_color`, `eye_color`, and optionally `hair`, `beard` and
    `hair_color`) plus
    an optional `equipment`, `{slot: item id}` (`chest`, `head`, `weapon`).
    The authoring AI writes it together with `appearance`, so the model and
    the text the runtime AI reads agree: its hairstyle and beard are the
    styles of [Hair and beards](hair.md) nearest what the text
    says (Brannoc's beard braided with iron rings is the braided beard).
    What the text names that the body cannot show yet (an apron, a long
    cloak, rings in a beard) stays in the text only.
  - Validation, one line per problem naming the file: the body's race is
    one of `characters/races.json` and the NPC's own `race`; each slider is
    known, a number, and in the race's range (race-only sliders only for
    their race); the colours are colours; the hairstyle and the beard are
    `""` or styles of their kind in `assets/hair/`; only known fields; and each
    equipment item is a ready-made item of a worn base type, in a known slot
    that is its base type's.
  - **Every sheet says how the NPC takes pressure**, in a sentence in its
    `personality`: does a threat frighten it, harden it, leave it cold, and does
    it talk afterwards? Nothing enforces it, but it is all that decides who
    gives in to a threat ([Conduct](law.md#conduct)).
  - `model` stays as the fallback for an NPC without a `body`; an NPC with
    one keeps it too.
- `data/items/base_types.json`, `materials.json` and `items.json`: the base
  item types, the materials and the ready-made items (see [Items](items.md)).

The first village is **Mossbrook**, in the realm of **Aerendel**, with four
NPCs pulling in different directions over a vote on a crystal mine at the
forest edge. [`WORLD.md`](../WORLD.md) is the readable overview.

## The map

The village map is [`scenes/world/village.tscn`](../../scenes/world/village.tscn),
where the game is played; the main menu (see [Save files](saves.md))
starts it. Its layout follows [`WORLD.md`](../WORLD.md#the-map).

![Mossbrook from above](../images/village_top_down.jpg)

- **Size**: the walkable area is about 275 × 340 m, about two minutes' walk
  (3 m/s) from the entrance in the south to the forest edge in the north.
- **Structure**: the root (`Village`, `scripts/world/village.gd`) holds the
  shared environment, the player and the map's **areas**. An area is a
  `NavigationRegion3D` holding everything it is made of: its terrain, roads,
  buildings, props, dressing, place markers and NPC spawns. There is one area,
  `Mossbrook`; more areas are added as sibling regions (or scenes instanced as
  siblings), and the place and spawn lookups search them all.
- **Ground**: a `Terrain` (`scripts/world/terrain/`) is a flat-shaded,
  vertex-coloured grid of 2 m cells with gentle noise. It conforms to the
  features authored in its area: `TerrainPad`s level and paint a patch
  (building plots, the cobbled square, the garden, fields, a pass through the
  hills), `TerrainPath`s paint roads, and a `TerrainRiver` carves its bed and
  shows its water. Each building scene under `scenes/world/props/` carries its
  own pad, so a moved building takes its level plot with it. Nodes in the
  `snap_to_ground` group (markers, spawns, props) are put on the ground when
  the terrain is built, so authoring them needs only x and z. The ground and
  its collision are built at load (with the dressing, under a second), not
  stored.
- **Dressing**: `Scatter` (`scripts/world/scatter.gd`) places grass, bushes,
  rocks and trees over an area, keeping off roads, pads and river banks, with a
  fixed seed so the layout never changes by itself. Copies are drawn with
  `MultiMeshInstance3D`s in 64 m tiles; trees, bushes and rocks get a cylinder
  collider each. A model with LODs (meshes with visibility ranges, like the
  trees' `_LOD0` to `_LOD2`) keeps them: each mesh's `MultiMeshInstance3D`
  gets its range, cut at the Scatter's own `visibility_range` (a LOD that
  would start past it is not built). A `MultiMeshInstance3D`'s range is
  measured from the centre of its box, so a whole tile swaps LOD at once;
  such models are tiled by `lod_chunk_size` (16 m), so a copy swaps within
  about 11 m of its LOD distance, and every mesh of a tile shares one box,
  so the trunk and the leaves swap together (#98). Gears, pipes and a boiler stand round Fizzwick's workshop.
- **Boundaries** are natural, not invisible walls: outside the walkable area
  the ground climbs steeper than 45°, with the Elderwood on the hills to the
  north and woods all round; the river runs along the east side; a rockslide
  closes the south road's pass, and a fallen tree lies across the path into the
  Elderwood. Both are where later areas can connect.
- **Places**: one `Place` marker (`scripts/world/place.gd`) per place id in
  `data/places/`, standing where an NPC would stand (in front of a door,
  beside the well). `Village.get_place_position(id)` looks one up. Each NPC
  has an `NpcSpawn` by the place its schedule starts the day at, and the
  player starts at `PlayerSpawn`, at the village entrance, facing north.
- **Material pickups**: each area's `Pickups` node holds the
  [material pickups](items.md) found there.
- **Crafting bench**: the `crafting_bench` place has the Kenney workbench
  (`scenes/world/crafting_bench.tscn`), an `Interactable` that opens the
  [crafting panel](crafting.md).
- **Navigation**: each area's navigation mesh is baked from its static
  colliders when the map loads, on a worker thread (about 1.5 s), so it never
  goes stale; `Village.navigation_ready` says when paths can be found. Agents
  are 0.5 m in radius and 2 m tall, climb 25 cm and slopes up to 45°.
- **Cost**: at 1920 × 1080 with V-Sync off and no frame cap, a frame takes
  1.5 to 1.9 ms (about 520 to 660 fps; under 1 ms of it on the GPU) on an RTX
  5070 Laptop GPU, against 16.7 ms at the 60 fps cap. Draw calls stay under
  500.

![The village square](../images/village_square.jpg)
![The forest edge](../images/village_forest_edge.jpg)
