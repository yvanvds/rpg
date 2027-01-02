# World building

The world: its data files, its size and layout, and the map.

- **One hand-authored map**, authored by Claude, **grown incrementally** over the
  course of the project.

## The continent

Decided with the owner on 2026-12-22 (#245). The map and its tool are built;
the game does not use them yet, and is still played in Mossbrook's own scene
(see [The map](#the-map)).

- **What it is**: a continent with ocean all round it, with mountains, hills,
  flatlands, deserts, forests and lakes, for 4 to 6 cities and about 50 towns,
  and later more exotic places (dens, caves, a dwarven city).
- **Size: about 16 × 16 km, centred on the world origin**, on the standard
  single-precision build of Godot. Its
  [large world coordinates](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html)
  table recommends at most 4096 to 8192 m from the origin for a third-person
  game, so ±8192 m needs neither a double-precision build nor origin shifting.
  8 × 8 km was rejected: too cramped for 56 settlements and several biomes.
- **Claude writes the layout as a [spec file](#the-layout-spec); the owner
  judges pictures of it** and says what to change, by the names of its
  features. There is no GUI map tool in the loop.
- **The order of work**: the terrain first, then the places of cities and
  towns ([planned](peoples-and-settlements.md#the-settlements), #381), then [the roads](#the-roads) (#382). A building generator and the world manager come after the
  terrain. Of the terrain, the coarse map and the
  [detailed ground](#the-detailed-ground) below are built (#265, #266, #273), and
  so are the painted [regions](#the-grounds-regions) for
  [Terrain3D](#the-ground-in-the-game), which draws the ground in the game (#264,
  #267), and the [water](#the-water) (#268). One can already
  [walk on it](#a-walk-on-the-continent), in a scene of its own.
- **The direction for playing in it** (decided, not built): our own **world
  manager**, which loads only what is near the player, and house **interiors
  without a loading screen** ([Towns and houses](towns.md#inside)).

### The layout spec

[`data/world/layout.json`](../../data/world/layout.json) describes the
continent. `WorldData` does not read it; the tool below does, and checks it.

- All coordinates are the game's **world coordinates in metres**, `[x, z]`: +x
  is east, +z is south, the origin is the middle.
- `size` (of the square world), `sea_level`, `seed`, and the heights above
  which the ground is bare rock (`rock_above`) and snow (`snow_above`).
- `fixed_points`: places the layout must respect, each with an `id`, a `name`,
  its place `at` and optionally `about`. One under water is an error. Mossbrook
  is the first: on the west bank of a slow river, the Elderwood on the hills to
  its north, a pass on its south road. `tools/worldgen/check_world.py`
  checks that, on the built map. Its position is the
  village's place in the world; the village scene has not moved.
- `features`: each has an `id`, a `type`, a `name` and optionally `about` (a
  note), and what its type needs. An **area** is an `outline` (three or more
  points) or a `center` and a `radius`.

| Type | Fields | What it does |
|---|---|---|
| `coast` | area, `height` | Land. The ground rises to `height` over 4 km from the shore. Islands are coasts too. |
| `mountains` | `line`, `width`, `height` | A range along the line; `height` is about what its highest peaks add. |
| `hills` | area, `height` | Hills up to that height. Heath, where nothing else grows. |
| `flatland` | area | Calms the ground. Plains: farmland. |
| `desert` | area | Low dunes, and desert. |
| `forest` | area | Forest; the ground stays as it is. |
| `marsh` | area, `height` | Brings the ground down to about that height, within 350 m of its edge. Marsh. |
| `lake` | area, `depth` | A lake, level with the lowest ground on its shore. |
| `pass` | `line`, `width`, `height` | Cuts a way through hills or mountains, down to that height. |
| `river` | `source`, and optionally `course` and `valley`, `joins`, `ships_from` and `ship_width`, `arm_of` and `share` | A river from there down to a lake, the sea or another river. |

- **A river finds its own way** downhill from its `source`. With a source in a
  lake it is that lake's outflow. A `course`, points `[x, z, height]` that never
  rise, makes it go somewhere: it cuts a valley, `valley` metres wide, down to
  those heights, and the river stays in it. The heights should be lower than
  the ground round them; where the ground is lower already they do nothing.
- **A tributary** `joins` the river with that id: it ends there, and it is an error when it
  doesn't get there. Without `joins` the tool finds out by itself where rivers meet, and
  the shorter one joins the longer one; but a tributary with a `course` needs it, because
  its valley ends at the other river.
- **A river for ships** (#303) has `ships_from`, the place `[x, z]` from where they can sail
  it, and `ship_width`, how wide it is there and how wide at the coast, before its mouth
  opens (`[110, 150]`). It must end in the sea. From that place on it keeps to its `course`,
  apart from its bends, so it needs one.
- **An arm** is a river that leaves another: `arm_of` is the id of that one, `share` how much
  of all its water the arm takes, 0 to 1, and `source` where it leaves. What the arms leave
  goes on under the river's own name. An arm keeps to its `course` too, and needs one; it
  has no arms itself. Three arms or more that reach the sea, the river itself included, are
  a delta. The land between them is a `marsh`.
- `settlements`, optionally: see [below](#the-settlements).
- **Shapes are bent by noise**, by about 250 m and at most 640 m, so
  nothing looks drawn with a ruler. Within 1.5 km of a fixed point that
  fades out, to nothing at the point itself, so what lies beside it in the
  layout lies beside it on the map.

A spec that is wrong fails with a line for each problem, naming the feature: a
type or field it doesn't know, a point outside the world, a fixed point under
water, land at the edge of the world, a course that goes uphill, lakes too
close together, a tributary that doesn't reach its river, arms that take all the water,
and so on.

#### The settlements

`settlements` in the layout are the places where people live (#381): which there are,
and why, is in [Peoples and settlements](peoples-and-settlements.md). The code is
[`settlements.py`](../../tools/worldgen/settlements.py). Each has:

| Field | What it is |
|---|---|
| `id`, `name` | As of a feature. An id is used once in the whole layout; only a settlement at a fixed point has the id of that, and its place. |
| `kind` | `city`, `town`, `camp` or `grove`. |
| `at` | Its middle, `[x, z]`. |
| `radius` or `outline` | Its footprint: metres round `at`, or three or more points round it. That is [its land](towns.md#its-land), not its built-up area (#490). |
| `people` | Its main peoples, one or more of `human`, `elf`, `dwarf`, `gnome`, `goblin`, `dryad` and `fairy`. |
| `others` | Who else lives there; may be empty. |
| `why` | One sentence: why it is there. |
| `tribe`, `in_use` | Only of a camp, which needs them: whose it is, and whether that tribe lives in it now. |
| `underground` | Optional: `true` when it lies under the ground above it. |
| `water` | Optional: the place of its water, `[x, z, metres round it]`, partly in the footprint or against it: [a small lake](#the-small-lakes) lies there, with palms and gardens. No building goes there. |

- **They change nothing of the map**: no height, river or biome. So a new one makes
  `build_ground.py` erode nothing again.
- **Their places are those of the built map**, and are not bent as the shapes of
  the features are. Choose one by looking at the map, not at the outlines.
- **It is an error**, with a line that names the settlement, when its middle is in the
  sea, a lake or a river, more than half of its footprint is under water, two
  footprints overlap, or a kind or a people is unknown.

`roads` in the layout says only what the land can't tell of [the roads](#the-roads); the code is
[`road_plan.py`](../../tools/worldgen/road_plan.py). Each entry has:

| Field | What it is |
|---|---|
| `between` | The ids of two settlements: there is a road from the one to the other. |
| `through` | Optional: points `[x, z]` that it passes, in that order. |
| `never` | Optional, `true`: no road goes straight from the one to the other. With a single settlement in `between`, none goes there at all. |
| `about` | Optional: why. |

There are two: Mossbrook's road over the South Pass, and no path to Hollowheart. As the settlements,
they erode nothing again.

### The coarse map

```sh
tools/worldgen/build_world.py          # everything, into world_build/ (gitignored)
tools/worldgen/build_world.py --docs   # and the overview and the features for the docs
```

It needs `python3` with numpy, and Pillow for the pictures, and takes about
12 s (2026-12-26, with other work on 1 to 2 cores). The code is in [`tools/worldgen/`](../../tools/worldgen/build_world.py):
`layout.py` (the spec), `noise.py`, `terrain.py` (the layers), `rivers.py`,
`courses.py` (how the [rivers](#the-rivers) grow and wind) and `render.py`. It writes,
at 16 m a pixel (1024 × 1024; `--pixel` changes it):

- **The layers**, as numpy `.npy` files with the north-west corner first:
  `height` (32-bit float metres; under a lake, its bed), `land` (1, and 0 for
  sea), `biome`, `water` (none, sea, lake, river), `water_level` (metres, NaN
  where it is dry) and `feature` (which feature a pixel is part of: water first,
  then the smallest that covers it).
- **`map.json`**: what the numbers in the layers mean, the heights of rock and
  snow, and each river (with its points: `river_columns` says what the numbers of one
  are), lake, pass (with the points of its line), fixed
  point and settlement as data.
- **The previews**: `relief.png`, `biomes.png` with a legend, `overview.png`
  with the settlements, a mark for each kind, and the roads by their importance (once the detailed ground is
  built with these settlements), `features.png` with every feature's name
  and id, both with a kilometre grid, and `summary.txt`.

How it works, and what later steps can count on:

- **Deterministic**: the same spec gives the same bytes, whatever the order of
  its features.
- **Local**: a change to a feature changes the height only near it, because
  the noise depends only on the position and the seed, and every shape fades
  out to nothing. How near: within 640 m of the shape (the bending), plus
  300 m for a lake, which blends its surroundings down to its shore, and 4 km
  for a coast. Changing the `seed` changes everything.
- **Rivers are not cut into the height layer.** A river can change its whole
  course when something upstream changes, and that would break the rule above.
  In a hollow it rises to the lowest rim and cuts through it; so its water
  level, in `water_level` and `map.json`, never rises, and may lie below the
  ground (`deepest_cut`). The detailed ground has the bed cut there.
- Where rivers meet, the shorter one joins the longer one, unless the layout says which
  one it `joins`.
- **`water` has a river as wide as it is**, where that is more than a pixel. In `map.json` a
  river also has `arm_of`, `share` and `ships_from`: the number of its first point where
  ships can sail, or null.
- **In the previews** the rivers are as wide as they are, plus 8 m on each side so that the
  small ones show. Where ships can sail they are dark, with dashes along the middle.
- **They start small, grow and wind**: see [The rivers](#the-rivers).
- **Biomes** come from the areas, forest over desert over hills over flatland,
  and grassland elsewhere; rock and snow come from the height.
- Whether the layers are committed is decided when the game starts to use them.

**The built map is output: no gate and no CI run builds or measures it**
([Asset lifecycle](assets.md#terrain-and-other-built-worlds)). After a change to
the layout, build it and check it by hand:

```sh
tools/worldgen/build_world.py
tools/worldgen/check_world.py    # rivers, features, Mossbrook's surroundings
```

Look at the previews too. At the end build it with `--docs`, and commit those images (`world_overview.jpg` and `world_features.jpg` in `docs/images/`) with the
layout. The overview shows the roads only when the detailed ground is built with the same settlements, so build that first.

Of the rivers it checks that each runs down, on the ground, to the water it ends in; that
none crosses itself or another, runs into the water of one it doesn't meet, or comes within
40 m of a fixed point; that a river for ships is at least 100 m wide and 4 m deep from
`ships_from` to the sea and falls at most 6 m in a kilometre; that no river gets narrower
but where an arm leaves it; and that a delta has three arms or more, which reach the sea
and carry together what the river had.

The tool's own tests,
[`tests/assets/test_worldgen.gd`](../../tests/assets/test_worldgen.gd), build a small
made-up world, and another with a river for ships and its delta. They run when something in `tools/worldgen/` changes, and are
pending where numpy is missing, as it may be in CI.

### The detailed ground

```sh
tools/worldgen/build_ground.py                # the whole continent: 13 to 14 minutes, or 3 to 4 when only the brooks, the settlements or the roads changed
tools/worldgen/check_ground.py                # is it right? 20 s
tools/worldgen/build_ground.py --only x3z3    # one tile, to look at a change (repeatable)
```

After a build, look at `world_build/ground/relief.jpg` too.

It turns the layout into the ground of the whole continent, with a height every
**2 m** (#265). It builds the coarse map too, so the two always belong together,
and writes into `world_build/ground/` (gitignored, 1 GB):

- **`height_x<column>z<row>.npy`**: 8 × 8 tiles of 2048 m, x0z0 in the
  north-west (`relief.jpg` has their names). Each has 1025 × 1025 heights in
  32-bit float metres, row 0 in the north, at **whole multiples of 2 m** with
  both edges included: the first of tile `x3z5` is at (3 × 2048 − 8192,
  5 × 2048 − 8192). Neighbours have the same heights on their common edge.
  Under water it is the bed.
- **`water.json`**: each river as a line of points 4 m apart, the same as in `map.json`,
  and the level of each lake. Each point has its place, the level of the water, and how wide
  and how deep the river is there (`river_columns` names them); the last number, `bank`,
  is how many metres from the line the ground is above the water on both sides. It also has
  [the brooks](#the-brooks), whose points are in **`streams.npy`**.
- **`roads.json`** and **`roads.npy`**: [the roads](#the-roads), and a point of each every 2 m.
- **`drained_<tile>.npy`** and **`wetness_<tile>.npy`**, as large as the heights: how much water
  runs through each place, and how wet it is. See [Drainage and wetness](#drainage-and-wetness).
- **`uncut/`**: what [the ways up](#the-passes-and-the-summits) and [the small lakes](#the-small-lakes) changed, as it was before, for the trees.
- **The previews**: `relief.jpg` and `slope.jpg` of the continent at 8 m a
  pixel, and `tile_<name>.jpg` with both for one tile at 2 m. In the slopes
  green is under 25°, yellow to orange up to 45°, and red is too steep to walk.
- `ground.json` (which layout and tool each tile was built from), and
  `continent.npy` and `eroded/`, for the next run.

How it works (`erode.py`, `waters.py`, `courses.py`, `tiles.py` and `runoff.py` in
[`tools/worldgen/`](../../tools/worldgen/build_ground.py)):

- **Erosion with [Landlab](https://landlab.github.io/)**, as in
  [the experiment](#detail-for-the-ground): once over the whole continent, at 16
  and then 8 m a pixel, and then at 4 and 2 m for each tile on its own, with
  256 m of its surroundings. Where two tiles meet, they go over into each other
  across 64 m.
- **The ranges are lifted while they are worn down** (#266), as real mountains
  are; see [below](#the-mountains).
- **The hollows of the coarse map are filled** first, to where they run over, and
  become plains that rise gently from there. What is left of a hollow is drained
  through a cut in its rim, as deep as the hollow: until #273 they were filled up
  to 15 m, and the deeper ones on the plains, of up to 40 m, got a gorge with low
  scarps along it. Only in the ranges is 15 m the limit (`HOLLOW`), so that their
  valleys stay.
- **The water is cut in after that**, at the levels of `map.json`: river beds,
  banks and lake shores. Beside a river or a lake the ground is raised where it
  would be lower than the water. **A lake gets deeper away from its shore** (#274):
  where the eroded ground comes up to its level, that is pressed down to a bed of
  its own, which slopes from the edge to about a third of the layout's `depth`
  some 150 m out, and rolls. Deeper ground stays as it is, and there are no
  islands. All land is above the sea and all sea bed below
  it, so the coast is where the coarse map has it. A large river gets a
  [valley of its own](#large-rivers).
- **The brooks come last** (#291), over the whole continent at once: see [below](#the-brooks).
- **[The roads](#the-roads) are laid after the brooks** (#382), on the finished ground.
- **Level plots for towns** can go between the erosion and the water, in
  `shape_tile()`: a tile's eroded ground is kept in `eroded/`, so such a step
  doesn't have to erode it again.
- **The same input gives the same bytes**, whatever the number of tiles at
  once. What was eroded from the same layout and tool is used again, so a build
  that was stopped goes on where it was (`--force` erodes it anew), and a change to the brooks or the roads
  erodes nothing. `--only` erodes only those tiles. The brooks run over all of the ground, so they are
  laid anew over whatever is there, and a tile that was never eroded is as coarse as the continent:
  they are only right when all tiles are built. The tool and the check say
  which tiles are of an earlier layout or tool.
- **Time and memory**, on the owner's machine: 8 min 15 s with five tiles at
  once and 16 GB, measured before #304. With that and three tiles at once it took 12 min 7 s, and the
  brooks add about 1 minute. On 2026-12-26 all of it took 13 minutes and 10.2 GB with `--jobs 3`. The roads (#382) take 40 to 75 s more, nearly all of it to find the ways. With everything eroded, a
  build takes 2 min 48 s to 3 min 39 s and 4.6 GB (2026-12-26, three at once, with other work on the machine; 2 min 5 s before
  the roads). The
  pass over the continent takes 2 minutes of it and 6.3 GB, and each tile 3.1 GB.
  `--memory` (16 GB if not given) and `--jobs` set how many tiles it erodes at once.
- **`check_ground.py`** checks what no gate does: every tile, the
  common edges, that each river lies in its bed and between its banks down to
  its end, that none gets narrower or shallower on its way (but where an arm leaves it), is as
  wide at its source as at its end, turns sharply or crosses itself, that ships have a channel
  4 m deep and 30 m wide, in one piece, all the way from where they can begin to the open sea,
  that each arm is under water from bank to bank down to the sea, that rivers have one level
  where they meet and part, without dry ground in it, that every [brook](#the-brooks) runs down
  between its banks to the water that it flows into and crosses no other, that every tile has its
  drainage and wetness, that [the roads](#the-roads) are right, that the fixed points are dry, that lakes
  hold their water and have no shoals (nothing under less than 0.6 m
  of water 56 m from the shore), the coast, that the highest peak is
  within 5 % of the coarse map's, that no place on the line of a pass is as steep as
  45°, and that at least 70 % of the mountains is under 45°: of the 2 × 2 km of the
  Frostspine that #246 compared, or of another square (`--crop`). It also prints
  how many brooks each biome has and how far it is to running water there,
  the height of each range, how much of the land can be walked, and whether steep
  ground faces the grid's eight directions more than others.

It needs a virtual environment of about 0.9 GB outside the repo, with a Python
of its own, because an upgrade of the system's Python breaks one that uses that.
The tool goes on in it by itself (or in `$RPG_WORLDGEN_VENV`); the coarse map
does without:

```sh
D=~/.cache/rpg-worldgen
python3 -m venv $D/uv && $D/uv/bin/pip install uv
$D/uv/bin/uv venv --managed-python --python 3.14 $D/ground
$D/uv/bin/uv pip install --python $D/ground/bin/python -r tools/worldgen/requirements.txt
```

Its tests,
[`tests/assets/test_worldgen_ground.gd`](../../tests/assets/test_worldgen_ground.gd),
build a small island, and are pending without that environment, as in CI. Another small island,
with a river for ships, its delta and a brook that joins it, is that of
[`tests/assets/test_worldgen_delta.gd`](../../tests/assets/test_worldgen_delta.gd), which goes
on to its water and to a swim in it.

#### The rivers

A river starts small and grows with the land that drains into it, and it winds (#290). Until
then each was 14 m wide and 1.5 m deep from its source to its mouth. The code is
[`courses.py`](../../tools/worldgen/courses.py); it works on the coarse map, because the
erosion needs the beds before it begins.

- **How much water**: a flood rises over the coarse map from the sea, the lakes and the
  rivers, and each pixel drains to what reaches it first. A river has all the land beside it
  so far, gets clearly wider where another joins it, and starts with all that ran into the
  lake when it leaves one.
- **How wide and deep**: `width_of()` and `depth_of()` make the size of that land alone, so
  they hold for any smaller stream too. The width goes by its root, about 6 m for 1 km², and
  the depth by the width. Real figures would give narrow rivers on so small a continent, so
  these are exaggerated. A river never gets narrower on its way, not in a gorge either; only
  where an arm leaves it.
- **A river for ships** (#303) is wider than its land makes it, because on so small a
  continent that never gives one. The layout says how wide it is where ships can begin and at
  the coast. Between those it grows with the water it gets, so most where a tributary
  joins it. Before that place it widens over 14 m for each metre that it gains. Its depth goes
  by its width, as everywhere: 4.1 m at 100 m, 5.5 m at 150 m. It falls ever more gently on
  its way to the sea, by at most 5.5 m in a kilometre, so it has no rapids. Going up from there
  it may fall more with each metre, and ever faster so: the gorge goes over into it without a step, and a
  source far up in the mountains stays where it is (#304).
- **Arms**: water is counted as width times depth. An arm takes its share of that, and the
  river goes on with the rest: one of 150 m that gives away 48 % is 102 m wide after that.
- **Where a river joins another** it comes down to the level of that one over its last 150 m, or
  1.8 times the width of that. It comes in at a slant, down the river, and an arm leaves at one
  (#304). As long as any of its water lies in that of the other, it has the level of that. The
  river gets wider, or narrower for an arm, over 1.5 times its width, without a notch in its bank.
- **The mouth** gets wider over the last stretch, and once more right before the coast, but no
  deeper. The bed goes on under the sea until the sea itself is deeper, at most 900 m, and turns
  away from the coast.
- **The course** is the traced one without the steps of its pixels, in bends whose length
  goes by the width (about 13 times), and in longer ones through the valley. **No two bends are the
  same** (#304): each is up to twice as long or as short as that, and larger or smaller, and leans to
  one side; with bends all of one length a small brook went in a zigzag. Where a river falls
  fast it is straighter. It keeps to its valley, off ground that is much higher or lower than
  its water, and 110 m from a fixed point, and never turns more sharply than about its own
  width.
- **The banks**: steep (40°, which can just be walked) along a small stream and one that falls
  fast, and low (13°) along a middling slow one. Those of a [large river](#large-rivers) differ.
- **A brook on the 2 m grid**: a bed narrower than the grid would have gaps. So it is at least
  1.4 m to either side of the line, a little more than half the diagonal of a cell: then the
  height nearest to the line lies in it everywhere, and so does one beside each diagonal step.
  With steep banks the water is about 3 m wide there, also where `width` says 2.4 m.
  `build_water.py` checks every half a metre that it is not cut off.
- **Asking for it**: `Waters.rivers_at()` when the world is built, and in the game
  [`WaterLevel`](#the-water-level).

##### Large rivers

With the banks of a small river, one of 100 m wide lay in a trench. So a river of 90 m or more, and
every arm of a delta, has a cross-section and a valley of its own (#304; "Large rivers" in
[`waters.py`](../../tools/worldgen/waters.py)). Between 40 and 90 m the one goes over into the other.

- **The bed** is deepest in the channel, which runs along the outside of a bend, and shallow along
  the sides. It has holes and shoals. On the inside of a bend it comes up so gently (4°) that
  there is a bar; on the outside it goes down steeply (27°).
- **The banks** are low: 11° on a straight stretch, 3° behind a bar, and 35° outside a sharp
  bend. The edge of the water is no even line, and a straight stretch has bars and steeper banks too.
- **The flood plain** is flat ground just above the water, half to 1.7 times as wide as the river on
  either side, 1.2 m above it and up to 0.45 m higher right beside it, as floods leave it. It has
  long low swells. In a marsh it lies only 0.6 m above the water, and at the coast it goes down to
  the beach. Streams come through it to the river.
- **The valley** opens out before the erosion begins, with sides of about 32° and spurs
  in them. The erosion then works on those as on any slope, so they are no planed walls.
- **The sea off a marsh** is shallow (`FLATS` in `terrain.py`): 0.3 m at the shore and 1 m deeper for each
  220 m, for some 400 m. That is the mud that the river brings, in which its channels go on.

##### The river systems

Decided with the owner on 2026-12-24 (#303): the rivers of #290 are good, but there were only
middling ones, ten of them. So there are large rivers for ships now, river systems and a delta.
The smaller ones are [the brooks](#the-brooks).

- **The Moss** is as it was from its source to below Mossbrook. Ships can sail its last
  3.9 km, from where it leaves the gorge of the Gear Hills, 8 m above the sea. There it is
  110 m wide, and just above its delta 150 m. The gorge is where they must stop: there lies
  [Gearhaven](peoples-and-settlements.md#the-settlements), as planned in #381.
- **Its delta** has four arms, in the **Moss Fens**, low islands and marsh barely above the
  water, for which the coast goes some 500 m farther out there. The Withy Arm in the west and the
  Heron Arm in the east take 20 % of the water each, and the small Eel Arm 8 %. Ships take
  the river itself, which is still 101 m wide and 4.2 m deep.
- **The Verdigris** is new, in the south-east: from the Ironback round the Ochre Waste, of
  which it only passes the edge, to the sea behind the cape. Ships can sail its last 5.2 km,
  from 9 m above the sea; it is 105 to 125 m wide there, before its mouth opens. It has no
  delta: one is enough.
- **Middle rivers**, on every coast and in every plain: the Rime, the Skerry Water and the
  Hoarwash in the north, the Slate River in the east, the Sedge in the south-west and the
  Hazel in the west, and those that feed the two large ones.
- **What stayed**: the mountains, the hills, the lakes, the pass, the fixed point and the coast, but
  at the delta. A new river with a course cuts a valley, as every one does. The Mirror River,
  the Frostwater and the Gloam are a little smaller, because others now take a part of their land.

| | At its source | At its end, or the coast | Drains | Its tributaries |
|---|---|---|---|---|
| The River Moss, what its arms leave | 2.4 m wide, 0.3 m deep | 154 m wide, 4.2 m deep | 28.2 km² | from the west Fallow Beck and the Withy Brook, from the east the Mirror River, the Barley Water and the Cog Burn |
| The Verdigris | 2.4 m wide, 0.3 m deep | 187 m wide, 4.8 m deep | 11.3 km² | from the west Cinder Beck and the Southing, from the east Rust Beck and Gannet Brook |
| The Mirror River, out of Mirrormere | 22 m wide, 1.4 m deep | 28 m wide, 1.6 m deep | 22.1 km² | Elder Beck |
| The Frostwater, into Mirrormere | 2.4 m wide, 0.3 m deep | 14 m wide, 1.0 m deep | 5.7 km² | Downs Beck |
| The Gloam, out of Frosttarn | 15 m wide, 1.1 m deep | 31 m wide, 1.3 m deep | 12.4 km² | from the north Fell Beck, from the south Heron Beck |
| The Hazel | 2.4 m wide, 0.3 m deep | 27 m wide, 1.2 m deep | 9.0 km² | from the north Crag Beck, from the south Linnet Brook |
| The Cog Burn | 2.4 m wide, 0.3 m deep | 16 m wide, 1.1 m deep | 7.1 km² |  |
| The Barley Water | 2.4 m wide, 0.3 m deep | 13 m wide, 0.9 m deep | 4.7 km² |  |
| Fallow Beck | 2.4 m wide, 0.3 m deep | 13 m wide, 0.9 m deep | 4.7 km² |  |
| The Withy Brook | 2.4 m wide, 0.3 m deep | 13 m wide, 0.9 m deep | 4.7 km² |  |
| The Reed River, out of Reedwater | 11 m wide, 0.8 m deep | 20 m wide, 0.9 m deep | 4.7 km² |  |
| The Slate River | 2.4 m wide, 0.3 m deep | 16 m wide, 0.8 m deep | 3.2 km² | from the north Tansy Beck, from the south Anvil Beck |
| The Rime | 2.4 m wide, 0.3 m deep | 15 m wide, 0.8 m deep | 2.7 km² | Larch Beck |
| The Sedge | 2.4 m wide, 0.3 m deep | 14 m wide, 0.8 m deep | 2.3 km² | from the west Rush Brook, from the east Lapwing Brook |
| The Hoarwash | 2.4 m wide, 0.3 m deep | 8.8 m wide, 0.5 m deep | 0.8 km² |  |
| The Skerry Water | 2.4 m wide, 0.3 m deep | 8.1 m wide, 0.5 m deep | 0.7 km² |  |
| The Ironwash | 2.4 m wide, 0.3 m deep | 10 m wide, 0.6 m deep | 1.2 km² |  |
| The Fir Burn | 2.4 m wide, 0.3 m deep | 8.9 m wide, 0.5 m deep | 0.9 km² |  |

The others are 2.4 m wide at their source and 3 to 13 m at their end.

The River Moss is 12 m wide at Mossbrook. The numbers are at the top of `courses.py`:
`WIDE` for wider rivers, `MOUTH` for their mouths, `BENDS` and `VALLEY_BENDS` for how
they wind.

#### The brooks

Decided with the owner on 2026-12-26 (#291): between the rivers there are brooks of about 1 m wide,
with real water in them, too small for a map of the world. Nobody draws them. They are worked out
from the finished ground, in [`streams.py`](../../tools/worldgen/streams.py), so a new layout has
brooks of its own. The settings are in [`data/world/streams.json`](../../data/world/streams.json).

- **Rain** falls on every place, as much as `rain` says for its biome, and runs down over the ground,
  2 m by 2 m. Hollows run over. Where the water of 6,000 m² of full rain has come together there is a
  **rill**, and where that of 26,000 m² has, a **brook** begins (`rill`, `stream`). So `rain` sets how
  dense they are: 1 in woods and on rock and snow, 0.8 on heath, 0.45 on grassland, 0.35 on the plains,
  0.3 in the marsh, 0.04 in the desert. In a mountain range it is `mountains`, 1, on any ground.
- **A brook runs down to the first water it comes to**: a river, a lake, the sea or a longer brook.
  So nothing crosses. Within 12 m of a river it turns to that. It keeps 70 m from a fixed point.
- **It grows** by the same rule as [the rivers](#the-rivers), but from 0.35 m at its spring to 1 m
  after 30 m. The widest are 11 m at their end.
- **It winds** without any regularity, more on level ground, but in no bend so tight that its bed would cut into
  its own bank. On a slope it falls in pools and small steps of up to 0.75 m, and its water in smaller ones between
  stones ([The steep brooks](#the-steep-brooks)). It has a bed, banks that rise gently
  at first and then steeper, and a small valley of its own, 9 m to either side.
- **It comes up in a small pool**, 1.7 m wide and 4.5 m long, that lies in stones and mud (#307).
- **A rill has no water**, which is a choice: it is a gully of 0.1 to 0.3 m deep with stones and bare
  earth in it, that is darker and smoother because it is wet.
- **Each has an id**, by where it ends (`brook_-762_-834`), and a place for its spring, its middle and
  its end in `water.json`, with what it flows into, its length, width, depth and the land it drains.
  The 31 largest have a name, by a place that they run through: `names` in the settings.

What there is, of 847 brooks (883 since [the small lakes](#the-small-lakes) divide some) and 426 km in all, half of it at most 1.6 m wide. "Away" is how far it
is to a brook or a river on average:

| | Brooks | Length | For each km² | Away |
|---|---|---|---|---|
| Grassland | 549 | 280 km | 3.2 km | 103 m |
| Woods | 161 | 76 km | 3.4 km | 86 m |
| Heath | 68 | 24 km | 2.1 km | 121 m |
| Rock | 28 | 18 km | 2.3 km | 102 m |
| Plains | 28 | 19 km | 1.5 km | 138 m |
| Desert | 7 | 3.7 km | 0.5 km | 357 m |
| Marsh | 5 | 2.1 km | 0.6 km | 91 m |
| Snow | 1 | 3.0 km | 0.9 km | 153 m |

**The water is a ribbon** ([`ribbons.py`](../../tools/worldgen/ribbons.py)). The heights are 2 m
apart, so water that begins and ends at those, as that of the rivers does, is about 3 m wide at least.
The hollow of a brook still is that wide, but not what one sees of [its bed](#beds-banks-and-coasts). But its water is a mesh of its own along the line, 1.5 m a step,
as wide as the brook is, with both edges down in the bed. It costs 4.9 million triangles for the
whole continent, of which only those within 1.4 km are read and drawn: see [The water](#the-water).

##### The steep brooks

Where a brook falls by more than about 4 m in 100 m it is a **torrent**, wholly so from 13 m on
(#367): it falls from pool to pool, over ledges and between stones. Of the 426 km, 214 have something of
it and 151 are wholly so. Before that its
water was one white sheet from bank to bank, on a line of points 1.5 m apart, and it hung up to 2 m above the
bottom of its gully, because the tool that cuts the bed cuts it deeper than it needs where it is steep.
[`torrents.py`](../../tools/worldgen/torrents.py) works it out from the ground, when the water is
built. The ground itself is as it was.

- **The water lies at the bottom of the gully**, 10 to 50 cm deep in its middle. Its banks are where the rock comes
  up out of it, and not where a mesh ends.
- **Ledges** hold it up by 10 to 32 cm, 1 to 10 m apart, the closer the steeper it is, and no two are as
  far apart or as high. None runs straight across: it bends up and down the brook, in a curve (with each vertex by
  itself it had sharp teeth, that looked like glass from upstream). Between two ledges the water is nearly level, and where the bottom rises there is a longer pool.
- **Stones** lie on most ledges and beside the water, from 20 cm to 1.2 m wide: 402,000 in all with those of the steep rivers, in
  `stones.bin` ([`brook_stones.gd`](../../scripts/world/brook_stones.gd)). They have three shapes, made
  when the game starts, in the rock texture of the ground. They are dark where they are wet, and mossy in the
  woods and on grass (`MOSS` in `build_water.py`).
- **One can't walk through the large stones** (#371): those that stand 30 cm or more out of the ground, 44 % of them. One walks round
  them, or jumps, and can stand on them. The smaller ones one walks over as if they were not there.
  - Each has a convex shape, of its own corners, but only round the player: in blocks of 8 × 8 m, up to 14 m away. One block is made in each
    physics step, the nearest first, and what lies within 3 m at once, before the player's own step. So they are there for
    one who runs, and for one who is put somewhere else.
  - **It costs next to nothing.** Running about in three of the stoniest places (up to 123 solid stones), without → with them: a physics step's scripts take
    0.14 → 0.15 ms, at most 2.4 → 2.0, and the memory grows by 0.9 MB. (Before, with Godot Physics, it was 0.35 ms, at most 1.5.) A block takes 0.5 to 1 ms, the largest, of 26 stones, 1.5 ms (2026-12-26, one
    run or two, on the owner's laptop).
  - **Nobody gets stuck**: in 200 random walks of 30 s and 500 places in the five stoniest squares, there was always a way out, in 9 cases by a jump only.
    With Godot Physics one in five walks ended between two stones or in a bare gully ([Jolt](tech.md)).
- **Its look** is in [`water.gdshader`](../../scenes/world/water.gdshader): a pool is clear and dark, with the foam of
  the last fall floating out into it, and a fall is strands of white with the rock between them. The higher the
  fall, the whiter. All of that follows the brook and not the map, at one speed, so nothing draws it out.
- **From far away** a torrent is a thin, broken thread with the rock of its bed in it, and it changes
  little by little into the darker brook at the foot of the slope: the less steep it is, the fewer white threads it has (#372).
- **Wide water has no stairs** (#370): where it is more than 3 m wide, a ledge straight from bank to bank looks built. There it
  runs askew, by up to some metres, and is lower where it lies farther down the gully. The pools differ more in length, and few ledges are
  without a stone.

###### The steep upper part of a river

A river of [the layout](#the-rivers) begins 2.4 m wide, as a large brook, and 25 of the 40 fall fast from their source on. That part
is a torrent too, 16.3 km in all (#370). Until then it was one sheet on the 2 m grid: from far away a dark blue band down the
mountain, most clearly the upper Moss.

- **How far**: from its source to where it falls by less than 5 m in 100 m for the next 120 m (`stretches()` in `torrents.py`). It is no
  part of a river that is more than 10 m wide, that comes out of a lake, or in which another river comes in. So the
  gorges and the confluences are as they were.
- **It has the ribbon of a brook** there, with the same ledges, stones and look, in the bed that the river has already. Its course and its width are
  those of the river, and its level is too, but for the ledges: about 70 % of its length within 20 cm, and over 99 % within half a metre. Only
  above a few falls of 1 to 2 m it is higher.
- **It goes over into the calm river** along its way, over 26 m: it has got the river's bluer colour by then, the river's own surface comes up
  under it over 14 m, and then the ribbon fades away over that in 12 m. Below that every vertex of the river is where it was.
- **One sees it from 6 km** and not 1.4 km, as it is up to 9 m wide.
- **It costs next to nothing**: at 1920 × 1080 on the owner's laptop, before → after, looking up the Moss 6.3 → 6.0 ms a frame, up
  Fell Beck 7.2 → 7.3, up the Slate River 8.3 → 8.4, and on the Moss from 200 m above 9.0 → 8.9 (2026-12-26, one
  run each, one after the other; a second run after it was the same for the first two and slower for the others, with other work on the machine).

###### A steep stretch farther down a river

Three rivers fall fast once more after a calm stretch of more than 120 m, and are a torrent there too (#372): the Rust Beck over 115 m,
where it comes down 28 m, the Slate River over 130 m and the Larch Beck over 70 m.

- **Which**: a stretch that falls by more than 8 m in 100 m over 40 m of its length at least, and by more than 10 somewhere, in a river of at most 10 m wide
  (`FARTHER_DOWN` in `torrents.py`). The Heron Beck and the Cinder Beck have one of less than that, and keep some flecks of white.
- **It comes out of the calm river as it goes back into it**: over the same 26 m, the other way round. The ribbon fades in over the river's own
  surface, which then goes down under it. There is no ledge in those metres, at either end, and both waters are within 1 cm of each other.
- **It has ledges from a fall of 6 m in 100 m on**, where a brook has them from 10 on: else the upper half of the Slate River's had none.
- **The Slate River is 9 m wide there**, twice as wide as most torrents. Its ribbon has twelve vertices across, and its ledges run askew
  by about 2 m at most: with more, one lay along the river like a slab of dark glass.
- **A river of more than 10 m wide** has [rapids](#the-rapids-of-the-wide-rivers) there instead.
- **It costs next to nothing**: at 1920 × 1080 on the owner's laptop, before → after, looking up the Rust Beck 4.6 → 4.5 ms a frame, up the Slate
  River 7.1 → 6.9, up the Larch Beck 4.1 → 4.3, and on the Slate River from 60 m above 8.7 → 8.8 (2026-12-26, with nothing else on the machine).

###### The rapids of the wide rivers

Where a river of more than 10 m wide falls by more than 8 m in 100 m over 40 m of its length at least, it has **rapids** (#374). Ledges from
bank to bank, as those of a torrent, would be a row of weirs there. There are three: the Mirror River at 552 to 614 m and at 2291 to 2391 m from its
source, 22 and 28 m wide, and the Verdigris at 838 to 1045 m, 14 to 32 m wide. The Gloam falls as fast for 14 m only, and keeps some flecks
of white.

- **Boulders stand in the river**, 0.8 to 2.3 m from their middle to their side, in groups of one to six and none in a row, with smaller stones along the banks: 687 in
  all. A way that winds down between them stays free, so one can swim down it. Some lie just under the water.
- **How the water runs round them is worked out**, by the shallow-water equations on a grid of 25 cm
  ([`shallow.py`](../../tools/worldgen/shallow.py), about 15 s for all three). So it piles up before a boulder, falls away beside it, leaves a hollow behind it
  and slides down the free way in long tongues. The level of the river stays what it was on average, and its bed and its banks do too.
- **Waves stand in it** where it runs fast, one behind the other, 3 to 6.5 m apart: as long as a wave is that runs up the river as fast as the water comes down.
- **The foam** comes from where fast water runs into slower water, behind the boulders and on the crests. It drifts down with the current and
  thins out. Where none comes the water is dark and smooth.
  One hardly sees through the water of rapids, or the side of each low boulder would shine through the crest before it, as in a shell of glass.
- **Its surface** is a mesh with a vertex every 50 cm ([`rapids.py`](../../tools/worldgen/rapids.py)), 115,000 triangles in all, in place of the river's own. It goes
  over into that over 26 m at either end, as a torrent does. Where a brook comes in, nothing stands and the water is as it was.
- **[`WaterLevel`](#the-water-level) reads the same mesh**, so a swimmer goes up and down with what one sees. The current is up to 4 m/s, more than a swimmer
  can do, but beside a boulder at most 0.8, or it would hold them in a gap that is too narrow for them.
- **The boulders are solid**, as [the stones of the brooks](#the-steep-brooks) are, and in a file of their own, `boulders.bin`: one sees them from
  900 m and not 110 m.
- **What it costs**: at 1920 × 1080 on the owner's laptop, without → with, beside the Mirror River 5.1 → 5.1 ms a frame, from 38 m above it 9.8 → 10.2, beside
  the Verdigris 9.1 → 9.4 and from 40 m above it 8.6 → 9.3. Over 17 views it is 0.3 ms more on average and 0.9 at most, straight down on the Mirror
  River; two runs of the same differ by up to 0.5 (2026-12-26, one run with it and two without). `water.bin` grows by 4.8 MB.
- **Not solved yet**: the waves themselves stand still, and only their ripples and foam run. There is no spray in the air. A swimmer who pushes on into a corner between two boulders can be held there for some seconds.

##### Drainage and wetness

Two layers of the whole continent, for what comes after: the paint of the ground, which reads both
([The land decides](#the-land-decides)), [the beds and banks](#beds-banks-and-coasts) and plants. Each is a numpy file for each tile, with one number for each height.

- **`drained_<tile>.npy`** (32-bit float): the m² of full rain whose water runs through that
  place. On a slope it is spread out, and from a rill on it is a line of single places. In a river, a
  lake or the sea it is only what comes in right there, not what the river carries.
- **`wetness_<tile>.npy`** (one byte): 0 is dry and 255 is soaked, or under water. It goes by how
  much water comes down to a place against how steep it is there, and by how far and how high it is
  from water: up to 22 m away, and 1.2 m above it.

#### The roads

[`roads.py`](../../tools/worldgen/roads.py) lays a road network over the finished ground (#382), by the settings in
[`data/world/roads.json`](../../data/world/roads.json). Nobody draws it: the land decides, and
[the layout](#the-settlements) says only what the land can't.

- **Which there are**: a city or town is joined to its nearest neighbours, unless one comes there already over
  other roads in less than 1.45 times (`detour`) what the direct way costs. So every city and town on the same land can be
  reached from every other. Gull Isle has no road: Gullwick is reached by ship (`by_ship`). A camp of
  goblins gets a track from the nearest road, a grove of dryads a deer path, and a grove of fairies nothing:
  no road comes within 45 m of one, or goes through any grove.
- **Where they run**: the cheapest way over a grid of 8 m, in 16 directions. A metre costs more on a slope (twice as much
  at 5.5 % along the road), in a wood, a marsh or snow, beside a river, and across water; there is a bit of noise in it, so
  that they wind on a plain. **Where a road lies already it costs a third**, so roads run together and fork. The ways between
  the cities are laid first. They keep 20 m from lakes and the sea, and away from the mouths of [caves](#a-cave).
- **What they are**:

  | Importance | Between | Steepest |
  |---|---|---|
  | `main` | cities, and the towns on the way from one to another | 12 % |
  | `lesser` | the other towns | 15 % |
  | `track` | a road and a camp | 22 % |
  | `path` | a road and a grove of dryads | not levelled |
  | `path` | over a mountain, or to a [summit](#the-passes-and-the-summits) | 35 % |

  | Surface | Where | Width |
  |---|---|---|
  | `cobbles` | between a city of humans and a town at most 2.2 km from it | 5.4 or 4.4 m |
  | `earth` | elsewhere, with two ruts | 5 or 3.8 m |
  | `trail` | to a town or city of elves, unless it comes from a city with humans | 2.4 or 2 m |
  | `track` | to a camp: mud, stones and ruts | 2.3 m |
  | `deer_path` | to a grove of dryads | 1.6 m of trodden grass, with a bare line of half a metre in it |
  | `mountain_path` | [over the mountains](#the-passes-and-the-summits) | 2.2 m of trodden grit, with a bare line of 1.4 m in it |

  The roads of gnomes are 0.78 times as wide. None can be narrower than 1.45 m, or the vertices couldn't say where it is.
- **Across water**: every crossing is in `roads.json`, a `ford` or a `bridge` with its place (`at`), the `width` and `depth` of
  the water, its level, how high the road is there, how long it is (`span`), and its `direction` in degrees from north over
  east. A road turns square to the water: at least 45°, most of them over 80°. What can be waded is a ford (up to 3 m
  wide and 0.4 m deep on a main road, 9 m and 0.75 m on a lesser one), the rest a bridge. **The bridges are not
  built yet**, only marked: the road ends at the water's edge at the height of the deck. One of them, over the
  Verdigris at Copperquay, crosses a river that ships sail (`ships`), so it has to open.
- **How they lie in the land**: along its line a road follows the ground, smoothed, and never steeper than its limit; on
  a slope that cuts or raises the ground by up to about 6 m (7.7 m at most, in a bank). Across, the road and 1.5 m
  beside it are level, and banks go over into the land, at most 32° up and 24° down where they begin. Within a few
  metres of water the ground stays as it is, so no bed is filled.
- **They come after the brooks**, and not between the erosion and the water as the issue proposed: rain runs along a
  levelled road, so the brooks would have flowed in the roads. Now a road knows every brook and crosses it squarely,
  and all 847 brooks stay where they were.
- **A road ends at the edge of a settlement's footprint**, or just past the river that lies there, as at Copperquay. In one by a forest it goes on as [a path](#the-land-round-a-settlement) (#442). Streets are for later.
- **`roads.json`** has each stretch between two forks or settlements: `from`, `to`, `importance`, `surface`, `width`, `length` and
  `crossings`. Its points are `count` rows of `roads.npy` from `first` on: x, z, height, width.
- **How they are painted**: a [ground](#how-a-ground-is-mixed) for each surface, on every vertex up to 3.3 m beside it. The
  vertices are 2 m apart, wider than a path, so the colour map's **red** says how far the middle of the road
  is, in halves of its width up to 4, and the shader draws the edge between them, as with [the beds](#beds-banks-and-coasts).
  Noise wears it away: grass grows into the road here, and there people walk beside it. Whatever else reads the grounds
  near a road asks `GroundMix.across_road()` which of the two a place is, as the prints and what the wind blows do. Red was the warm tint of the land
  until then; the shader makes that itself now. The [grass](#the-grass) stops at the road and is trodden short beside it.
- **Through the desert** (#397) the earth roads and the goblin tracks have grounds of their own, `desert_road` and `desert_track`,
  both of the family `desert_road`: dry, pale ruts of pressed sand and gravel, no turf, and the rippled sand of the desert
  blown over the middle and the sides. `paint.py` paints them where more than about half of the land is `desert` or
  `desert_pan`, before rock, scree and banks lie over it; noise of 9 m makes the border ragged. No road of another surface
  comes there. All their textures are those of the desert and the coast.
- **`check_ground.py`** checks that every town is reached, how steep each road and its ground are, that the ground lies at its height,
  that none runs through a lake, a bed, a settlement or a grove, and that each place where it meets water is a ford or a bridge.
- **As built** (2026-12-26): 124 km in 156 stretches, 38 km of them main roads, 75 km lesser ones, 9 km tracks and 2 km paths;
  10 km are cobbles, 98 km earth and 6 km trail. They cross water at 146 fords and 28 bridges; 10 of the fords
  and 16 of the bridges are over rivers. No main road is steeper than 12 %, no lesser one than 15 % and no track than 21 %.
- **To look at them**: `--at ground_road_cobbles`, `ground_road_earth`, `ground_road_trail`, `ground_road_track` and `ground_road_deer_path`, and
  `ground_road_desert` and `ground_track_desert` for those through the desert, in [the walk](#a-walk-on-the-continent). **The owner approved how they look**, and the cobbles, on 2026-12-26;
  and those through the desert (#397) on 2026-12-27.

Their tests, [`tests/assets/test_worldgen_roads.gd`](../../tests/assets/test_worldgen_roads.gd), settle the small island.

#### The mountains

Erosion alone took 130 m off the highest peak, and left smooth faces with
straight lines along the grid. Since #266 (`erode.py`):

- **Torrents cut the ranges**, and only those: a second erosion that hardly
  depends on how much water a stream has, so there are gullies up to the crest,
  with ridges between them.
- **The ranges are lifted** in every step of the 16 and 8 m stages, until they are
  as high again as in the coarse map. They get a little wider there, or their faces
  would be too steep to walk. The layout is as it was.
- **The rock differs** from place to place, over short distances too, and is harder
  on the highest peaks. Slopes slide until they are as steep as their rock can
  stand, which is measured in 16 directions, so that the grid doesn't show.

| | Coarse map | Erosion alone (#265) | Now (#266, #273) |
|---|---|---|---|
| Frostspine, highest | 952 m | 835 m | 976 m |
| Ironback, highest | 967 m | 829 m | 898 m |
| Western Crags, highest | 386 m | 319 m | 387 m |
| Under 45°, in 2 × 2 km of the Frostspine | | 80 % | 73 % |
| Under 45°, all land | | 96 % | 94 % |
| Under 25°, all land | | 81 % | 76 % |
| The south pass, steepest | | 25° | 28° |

**For craggier or smoother faces**, change the 4 m and 2 m values of `TORRENTS`.
Craggier costs ground that can be walked. In trials on the same 2 × 2 km of the
Frostspine, 4.0 and 2.0 (with steeper short slopes, `SHORT`) left 36 % of it under
45°; 1.8 and 0.9 (with less steep ones) gave 80 % and smoother faces. Now they are
2.5 and 1.2. How the mountains look is for the owner to judge.

#### The passes and the summits

The erosion left the snow out of reach: over slopes of 30° or less one came to 417 m and to none of the snow, which begins at 640 m, and at 480 m in the shade;
over 35° to 548 m. Since #441 paths go over the ranges and up to two summits, past level places in the snow.
[`climbs.py`](../../tools/worldgen/climbs.py) cuts them into the finished ground at the end of `build_ground.py`, by
[`data/world/climbs.json`](../../data/world/climbs.json), which holds for the layout that lies beside it:

| Way | From, to | Length | Highest | What it is like |
|---|---|---|---|---|
| The Hoar Cleft | Tarnhold, Hoarhaven | 4.0 km | 492 m | up beside the Hoarwash, and through a crack between two crags; below the snow |
| The Snow Cup Pass | the road of Kilncote, that of Saltgarth | 5.7 km | 741 m | a wide saddle of snow over the springs of the Snow Cup |
| The Long Shoulder | the Underfrost, the coast by the Skerry Lights | 6.0 km | 782 m | up to a wide white floor, and down over the steps of a long shoulder |
| The Iron Saddle | Stonybridge, Washford | 4.4 km | 562 m | through a hollow where snow lies in the shade, and over a ridge of bare rock |
| The Frosthorn | from the Snow Cup Pass | 1.1 km | 974 m | along the ridge to the highest place that one can walk to |
| Windhorn | from the Iron Saddle | 0.9 km | 775 m | along the ridge, through a gap full of snow |

- **Cut into the finished ground, and not eroded with it.** A `pass` in the layout moves the rivers that rise in the range, and with them every brook,
  its banks and the ground down to the sea, so the forests too. Cut after the brooks and the roads, the ways change 0.45 km² of the 157 km² of land:
  all 847 brooks, the rivers and the roads stay as they were, and a build after a change takes the time of a change of the roads.
- **The flats come first** ([`flats.py`](../../tools/worldgen/flats.py)): the floor of a pass, a field in the snow, a cleft, a summit. Each is a line of places with a
  height and a width, level along it but for a roll of a metre or two; its sides are ragged, above it stands a wall with ribs, below it the ground goes down to
  what was there, and 130 m from its sides nothing has changed. By the water, on a road and in a settlement the ground stays as it is.
  **Anything that presses a place into the finished ground can use it**: `Flats(world, water, roads, grid, ground).press(flat)`. A flat can have
  `hollows`, bowls in which water could lie; three have one: the saddle of the Snow Cup at (-1392, -4858), 2 m deep and 38 m wide,
  the White Floor at (2403, -4842), 1.5 m and 30 m, and the gap under the Windhorn at (4287, -440), 1.3 m and 22 m.
- **The way of a path is sought as [that of a road](#the-roads)**, between the points that the settings name, but each turn costs something, so that it climbs in
  long legs. It is never steeper than 35 %, nearly level round a sharp turn, and level across, with banks of rock. It begins at a road, which gets a fork there.
- **It wades through the brooks.** Up here those are torrents that fall 0.5 to 1 m in a metre, so a path crosses each on a step of it, up to 22 m from where it would have come by; it goes
  down between high banks, and it fills the holes in the bed right under it, which can be 2 m deep. Seven of these fords have a [bridge of living roots](#the-bridge-willows) over them (#464), among them the one through the Icicle Beck near Tarnhold, the widest.
- **It is a road for all that comes later**: in `roads.json`, with its `id`, its `name` and the surface `mountain_path`, so trees, rocks, dead wood, crystals and
  grass keep off it. It is painted as grit with rubble beside it, and where snow lies, that lies over it too (`loose`), trodden thin in its middle.
- **The forests grow on the ground as it was before.** For their rare trees chance is drawn for one candidate after another, so a few trees fewer at the foot of a path would
  put every rare tree of the Elderwood elsewhere. So `build_ground.py` keeps what the ways changed in `ground/uncut/` (the heights, what drained there and the roads);
  `build_trees.py` places all by that, and then takes away what stands on a path or on a bank that is too steep now, and dead wood on ground that moved.
  The rest stands on the new ground ([`test_worldgen_trees_ways.gd`](../../tests/assets/test_worldgen_trees_ways.gd)).
- **`check_ground.py`** checks that no place on a path is steeper than 30°, but at a ford, and that one comes to every flat over such ground; and it says how
  wide each is. **`walk_climbs.gd`** has the real player walk them, without a jump, both ways, and names each place where they stick:

  ```sh
  XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_climbs.gd                                    # and -- --back 1
  XDG_DATA_HOME=DIR/xdg xvfb-run -a godot --path . --fixed-fps 60 -s tools/worldgen/walk_climbs.gd -- --only windhorn --out DIR     # a picture every 150 m
  ```
- **The `places`** of the settings are in the list of [the walk](#a-walk-on-the-continent), as a pass, a summit or a field: `--at snow_cup_pass`, `--at frosthorn`.

Their tests, [`tests/assets/test_worldgen_climbs.gd`](../../tests/assets/test_worldgen_climbs.gd), cut a pass and a summit into the small island.

#### The small lakes

A hundred small lakes and ponds, 17 to 250 m long and half of them shorter than 40 m, a good part of them in the forests (#443), so that one meets water that is no river, and no two alike. They are in
[`data/world/small_lakes.json`](../../data/world/small_lakes.json), beside the layout that they fit; [`small_lakes.py`](../../tools/worldgen/small_lakes.py) presses them into the finished ground at the end of
`build_ground.py`, after [the ways up](#the-passes-and-the-summits):

| Where | Kinds |
|---|---|
| Elderwood, Southwood | dark lakes with an islet and ponds, leaning oaks and birches over them and trunks in them; chains of pools down a brook |
| Brookwood | two mill ponds, and pools in its brooks |
| Gloamwood | the black pools of the swamp (#436) and two lakes nearly as black, with bellwillows |
| Northfirs | bog pools among young birches, and two clear lakes |
| The mountains | tarns, clear and deep, three of them by the passes; ice lies on the shore of those in the snow |
| The lowlands | oxbows by the slow rivers, ponds by villages, wide and shallow lakes on the heath, pools in the brooks of the meadows |
| Marsh and coast | pools with many arms in the Moss Fens, lagoons behind a beach |
| Ochre Waste | an oasis in each town and camp and in the Wadi Garden, and five between the dunes, of which some are hard to find |

- **`kinds`** say how such a lake looks: how deep, how steep its bed and its banks are, how black or how clear its water is, which shores of [beds and banks](#beds-banks-and-coasts) it favours, what it does to the ground
  round it (`round`, as [the parts of a forest](#the-parts-of-a-forest) do: the green of an oasis ends 8 to 25 m from the shore), how far the wood opens, and which trees stand by it and lie in it.
- **`by_hand`** has 33 with a name and a line on why one goes there. `line` is the middle of the lake, `x`, `z` and half how wide it is there; noise makes bays and points of that, so none is a circle. `from` and `look` are where one stands to see it.
- **`found`** are the others. [`find_small_lakes.py`](../../tools/worldgen/find_small_lakes.py) looks for them by the `rules`, on the ground as it was before: in hollows, on level and damp ground, along the brooks, in the glades of a kind. It writes them down, and from then on they are
  fixed; a new rule moves none of the others. After a change of the ground, look at them again, or find a rule's anew with `--anew`:

  ```sh
  tools/worldgen/find_small_lakes.py --verbose                # what it would find, in 15 s to 2 minutes
  tools/worldgen/find_small_lakes.py --write --anew tarn
  ```

- **After a change to them** build the ground again, and all that [comes after it](#building-the-world).
- No bed is lower than the sea. **One without a brook** lies a hand lower than the lowest ground beside it, and that shapes its shore up to 46 m away. **One on a brook** has the level at which that leaves it: the brook ends in it, another begins in it (`begins_in` in `water.json`), and the beds of both are cut to its level.
  Rivers, roads and other lakes stay as they are, and so does the ground 46 m from a lake.
- **The water is that of [the large lakes](#the-water)**, made by `build_water.py`: one wades, swims and splashes in it, and its shore has its grounds, its [plants](#the-water-plants) and its look [under water](#under-water) by the same code. Only the colour differs: where a vertex of a river says how wide that is, one of a small lake says how
  black it is, or how clear.
- **The water of a settlement** is in the layout: [`water`](#the-settlements), a place that later buildings leave free. The lake lies in that, and names the settlement (`in`). Plants and palms grow there, though nowhere else in a settlement.
- **The forests grow as if there were no lake**, on the ground in `uncut/`, as for the ways up, so nothing else moves. Then [`lake_shores.py`](../../tools/worldgen/lake_shores.py) takes away what stands in the water or within some metres of the shore, plants what likes the water, in groups with open shore between them,
  and lays trunks in it with their foot on the bank. Each lake draws by its own id. By a lake in open land the trees are a set of their own, `lakesides`.
- **Round the lakes of a kind** [rocks](#the-rocks) and [wonders](#mushrooms-crystals-and-ice) can have a region: `"area": {"lakes": ["oasis"], "within": 27}`. So the palms and the flowers of the oases are there, and the ice by the tarns.
- **`check_ground.py`** looks at all of them: each is one water, no circle, with its bed below its level and its shore above it, on no road, and away from fixed points, caves and settlements, but in the one that it is the water of. It also says how far it is to water. The maps of `build_world.py` and `relief.jpg` show them. **`walk_lakes.gd`** has the real player
  go through them, in at one side and out at the other:

  ```sh
  XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_lakes.gd -- --ways 2                  # all, from the south and from the north; about 2.5 minutes
  XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_lakes.gd -- --only mill_pond --ways 4   # from each side
  ```

**How far it is to water**: with the brooks and the rivers, one runs there (at 4 m/s) in a minute from 96 % of the grassland and the forests, and in three from anywhere on the continent; that was so before too. To a lake or a pond it is now much nearer,
from half of each kind of land at most:

| | Forest | Grassland | Marsh | Plains | Heath | Desert | Mountains |
|---|---|---|---|---|---|---|---|
| Before | 2.1 km | 2.2 km | 4.4 km | 900 m | 2.6 km | 780 m | 2.2 km |
| Now | 400 m | 650 m | 370 m | 590 m | 840 m | 270 m | 720 m |

**To look at them**, by their ids in [the walk](#a-walk-on-the-continent), such as `--at burners_mere`: `burners_mere`, `listening_water` (Elderwood), `lantern_pond` (Southwood), `nightwater`, `rains_mirror` (Gloamwood), `larch_water`, `cold_mirror` (Northfirs), `mill_pond`, `upper_pond` (Brookwood),
`snow_cup_tarn`, `white_eye`, `wind_basin` (by the passes), `sedge_mere`, `barley_mere`, `lost_bend`, `many_arms`, `gull_mere`, `rime_lagoon`, `sandpiper_lagoon`; in the settlements of the desert `hare_well`, `shadow_water`, `drum_crescent`, `spoon_pond`, `green_eye`, `long_pool`, `glass_basin`, `gate_basin` and
`garden_pool`; and the wild oases `mirage`, `fennecs_cup`, `queens_tear`, `sentinels_pool` and `last_shade`.

**What they cost**, at the start places of ten of them on Medium: 5.1 to 8.7 ms of the GPU for a whole frame. At the two dearest, against the world without them (2026-12-28, with the owner's settings by turns, on the owner's laptop, which didn't let its GPU run at full speed):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| `cold_mirror` | 7.9 → 8.7 ms | 21.0 → 23.7 ms |
| `nightwater` | 8.4 → 8.5 ms | 28.1 → 30.6 ms |

Their tests: [`test_worldgen_lakes.gd`](../../tests/assets/test_worldgen_lakes.gd) presses three into the small island, and [`test_worldgen_trees_lakes.gd`](../../tests/assets/test_worldgen_trees_lakes.gd) two into a wood.

### Building the world

The continent is built by eleven tools in `tools/worldgen/`, one after another, into `world_build/`. This is the order, with what each goes by. What has to be built again after which of them, and what checks it, is in
[`CLAUDE.md`](../../CLAUDE.md#build-time-tools) (#555), and the details are in each one's section.

| | Tool | Section | Settings, in `data/world/` | It comes after | Memory, up to |
| - | - | - | - | - | - |
| 1 | `build_world.py` | [The coarse map](#the-coarse-map) | `layout.json` | | |
| 2 | `build_ground.py` | [The detailed ground](#the-detailed-ground) | `layout.json`, `streams.json`, `roads.json`, `climbs.json`, `small_lakes.json` | the layout: it builds the coarse map itself | in its section |
| 3 | `build_water.py` | [The water](#the-water) | | the ground, and nothing else | |
| 4 | `build_trees.py` | [The trees](#the-trees) | `forests.json`, `fallen.json`, `clearings.json` | the ground | in its section |
| 5 | `build_groves.py` | [The trees of the open land](#the-trees-of-the-open-land) | `groves.json`, `root_bridges.json`, the regions in `meadows.json` | the trees: it adds to their files | in its section |
| 6 | `build_rocks.py` | [The rocks](#the-rocks) | `rocks.json` | the ground and the trees | 4 GB |
| 7 | `build_wonders.py` | [Mushrooms, crystals and ice](#mushrooms-crystals-and-ice) | `wonders.json`, `guard_trees.json`, `resting_places.json` | the trees and the rocks | 3.5 GB |
| 8 | `build_fields.py` | [The farmland](#the-farmland) | `farmland.json`, and the plan in `towns/<settlement id>.json` | all of those | 1.3 GB |
| 9 | `build_towns.py` | [The towns](#the-towns) | `towns/<settlement id>.json` | all of those | |
| 10 | `build_regions.py` | [The ground's regions](#the-grounds-regions) | `ground_causes.json` | the ground, the parts of the forests, the fields and the towns | 7.5 GB |
| 11 | `build_meadows.py` | [The meadows](#the-meadows) | `meadows.json` | all of those: last | 5.5 GB |

**Some settings are read by more than one of them**, and a change to those begins at the first that does:

- `ground_causes.json`, `beds_and_banks.json` and the list `painted` in `ground_mix.json` say what is painted where, and the trees, the groves, the rocks, the wonders and the meadows go by that. So when such a change is to stay, build from the trees on; to look at the ground alone, `build_regions.py` is enough.
- `caves.json` is read from the ground on: no road goes over their mouths, and nothing stands in them.
- The landmarks in `rocks.json` are kept free by the trees, and `fallen.json` is read by the groves and the wonders too. `small_lakes.json` and the layout are read by most.

The `walk_*.gd` tools send the real player through what was built. Run them headless with `--fixed-fps 60`, as their sections show: without it they are very slow.

How long each takes is in [A few tiles at a time](#a-few-tiles-at-a-time). What to reserve for one with `heavy-run` is in [`CLAUDE.md`](../../CLAUDE.md#parallel).

### A few tiles at a time

Nobody has to wait for the continent to see one tree (#483). What is new goes through three steps, and only the last one needs all of it:

1. **How it looks** is designed and judged in a small scene, by day and at night, without a built world: [To look at one by day and at night](trees-and-foliage.md#to-look-at-one-by-day-and-at-night).
2. **Where it stands** is tried in the running game, on the one to three tiles that show it. The tools below take `--only` with the name of a [tile of the ground](#the-detailed-ground), as often as there are tiles. They build those in the world that is there and leave the others as they are.
3. **The whole continent** is built once per batch, when its issues are together. There the `check_*` tools run, and what holds for all of it is looked at, such as "every pass has one". An issue that is worked alone does this itself, at its end.

So for a new kind of tree, which goes last in the `kinds` of `forests.json`, whether it grows in a forest or in the open land:

```sh
xvfb-run -a godot --path . -s tools/render_tree_pictures.gd -- --only ID   # its pictures from afar
godot --headless --import                                                  # after every tool that made something for it: Godot has to know its new textures
tools/worldgen/build_trees.py --only x3z3                                  # in a forest: forests.json says where
tools/worldgen/build_groves.py --only x3z3                                 # in the open land and by the roads: groves.json says where. And after build_trees.py, for the same tiles
godot --path . scenes/debug/world_walk.tscn -- --at -1163,-858 --hour 23   # and look: P has the places, F flies
```

- **It needs a world that is built.** A new worktree has none, and copies that of another checkout in a second or two: `cp -a --reflink=auto <checkout>/world_build .`
- **The tile** at x and z is `x<column>z<row>`, with column = (x + 8192) / 2048 and row = (z + 8192) / 2048, rounded down: `-1163,-858` is in `x3z3`.
- **In the desert** all that grows, the trees too, is of [`wonders.json`](#the-ochre-waste): there it is `tools/worldgen/build_wonders.py --only x6z5` alone, and no pictures from afar.
- **Only the tool whose settings changed has to run** for a try; for a tree in the open land that is `build_groves.py` alone. What another tool put there stays where it was, so a new tree can stand in a rock, and the walk can say that the mushrooms are of other trees. When that is in the way
  of judging it, run those tools for the same tiles too, in the order of the table.
- **To begin again**, put the settings back as they were and run it for the same tiles: what stands there is as before.

| Tool | Whole continent | `x3z3` | `x3z3`, `x4z3` and `x3z4` | What a tile has, against a build of all from the same data |
| - | - | - | - | - |
| `build_ground.py` | 13 to 14 minutes | [not measured again](#the-detailed-ground) | | the same erosion; the rest goes over all of the ground |
| `build_trees.py` | 243 s | 50 s | 87 s | the same, but for what is chosen in the whole of a forest: see below |
| `build_groves.py` | 43 s | 33 s | 38 s | the same. It plans all of the open land each time, and grows only what is in the tiles. The lone magical trees there come last, by what stands in the other tiles now |
| `build_rocks.py` | 97 s | 8 s | 13 s | the same |
| `build_wonders.py` | 63 s | 13 s | 21 s | the same. When the trees of other tiles are new since, it says which to add |
| `build_fields.py` (#496) | 28 s, with Honeywell alone; 75 to 95 s with Reedby and Goldthorpe (2027-01-01), 135 s beside other work with all of Goldthorpe's houses | | | the same: a town is laid out whole, when a field or a footpath of it is in the tile |
| `build_towns.py` (#493) | 4 to 9 s; with Honeywell laid out 60 to 85 s (#497); 41 to 102 s with all three towns whole, by what else runs (#505) | | | the same: a town is laid out whole, when something of it is in the tile |
| `build_regions.py` | 39 s | 5 s | 10 s | the same |
| `build_meadows.py` | 21 s | 18 s | 23 s | the same bushes. The map of the parts is laid out for all of the land each time, so flowers and grass are everywhere as in a build of all |

Measured once, on 2026-12-30, on the owner's machine with other work on 4 to 8 of its 24 cores. `x3z3` has the most trees of all, 100,000 of the Elderwood. In #483 the build of all became faster too: the trees took 676 s before it and the seven tools after the ground 30 minutes, with more other work going on,
and those now take 10 minutes, or 17 beside a run of the gates.

**What is chosen in the whole of a forest** a tile can't know: which old trees are [hollow](#hollow-trees), where [the rare](#rare-trees) and [the magical ones](#the-magical-trees) stand, those with a name, and [the forsaken places](#the-forsaken-places). So a build of all writes down
what it chose, in `trees/raw/choices.json`, and a tile uses that:

- **As long as the settings of such a step are the same**, the tile has the same ones, whatever else changed. Where the tree that was to become one is gone, because a layer changed, there is none.
- **When they changed**, the tile chooses for itself, among what it has: as many groups as fall to it by how much of the forest it has, and at least one. The tool says so. So judge there how they stand, and not how many there are nor in which places: the build of all chooses anew.
- **The parts, the glades and the forsaken places** can't change in a tile, because all trees and the painted ground go by them: the tool stops and says that this needs a build without `--only`. `build_trees.py --only-parts` draws only the map of them, in 10 s.
- **A forest that is new** needs a build of all once, and so does a kind that is taken off the list while it stands in other tiles.

**Without `--only`, and why**:

- `build_world.py`: the coarse map is one piece, in which every river depends on all the land above it, and takes 12 s.
- `build_water.py`: it changes only when the ground does. A river or a lake lies in many tiles with one surface, and the tool checks that the water of the whole continent fits the ground, in 1 to 2 minutes.
- The `check_*` tools look at all of it, in seconds.

**How it stays the same**: whatever stands somewhere goes by its place and a seed, so a tool works out the tile with as much land round it as decides on it, and keeps what is in the tile: a thing belongs to the tile in which its square of the file lies. For the forests that is
512 m of land (`ROUND_TILE`), of which trees grow in the inner 256 m and dead wood lies in the inner 128 m; for the others less. [`some_tiles.py`](../../tools/worldgen/some_tiles.py) has what the tools share, [`choices.py`](../../tools/worldgen/choices.py) the choices of the forests.
A tool that gets a longer reach needs a wider margin. In #483 all 64 tiles of the trees were built like that, each by itself, and gave the very bytes of the build of all; the tests of each tool do so on a kilometre with four tiles
([`test_worldgen_trees_tiles.gd`](../../tests/assets/test_worldgen_trees_tiles.gd), and `test_a_tile_is_as_in_a_build_of_all_and_the_others_stay` in those of the others). `--only` needs a world that was built whole, for the same ground; without one, or with a tile that isn't there, the tool stops and says so.

### The ground's regions

```sh
tools/worldgen/build_regions.py                       # after build_ground.py and build_trees.py: about 40 s
godot --headless -s tools/worldgen/check_regions.gd   # is it right? 5 s
```

It turns the detailed ground into the files Terrain3D reads, painted (#267), in
`world_build/terrain/` (gitignored, **355 MB**). It needs no display and no GPU,
but the environment of the detailed ground, and Godot with the project imported:

- **`terrain3d_<x>_<z>.res`**: a region of 256 × 256 vertices, 2 m apart, for
  each 512 × 512 m that is not all deeper than 40 m under the sea: 774 of the
  1024. It holds the heights, which grounds lie where, a shade, and five numbers for the shader:
  how damp a place is, how much loose soil and leaves gathered there, how many stones, [how far the water
  is](#beds-banks-and-coasts), and [how far the middle of a road](#the-roads).
- **`terrain.json`**: the spacing, the size of a region, the names of the
  grounds by number, and which ground it was made from. It is written last: a
  folder without it is not whole.

**To load them**, a `Terrain3D` gets `vertex_spacing`, then
`data_directory`, before it enters the scene tree (1.1.0 crashes otherwise), and
its textures and material from `GroundMix.lay_on()`. See
[`tools/worldgen/built_regions.gd`](../../tools/worldgen/built_regions.gd).

**What lies where** ([`tools/worldgen/paint.py`](../../tools/worldgen/paint.py)): the grounds of
the biomes round a place compete, and [the land decides](#the-land-decides) which is the strongest. The rest
lies over them, each over the ones before it:

| Ground | Where |
|---|---|
| `grassland` | Grassland, and the hollows and wet places of most other biomes |
| `plains` | Plains; and dry ridges and slopes to the south in grassland |
| `heath` | Heath, and more and more of it from a third of the way up to the layout's `rock_above` |
| `leaf_wood`, `fir_wood` | Forest, with small meadows: firs where it is cold, from about 285 m of height, and lower the farther north (50 m for each km), in hollows and on slopes to the north, else leaf trees |
| `marsh` | Marsh, with patches of grassland |
| `desert`, `desert_pan` | Desert, with hard, cracked ground in its hollows |
| `earth` | Patches in most biomes, mostly on knolls; slopes from about 25°; the outer banks of bends |
| `beach`, `shingle`, `sea_rock` | The [coasts](#beds-banks-and-coasts), up to some 3 m above the sea; the first two also on the shores of lakes |
| `scree` | At the foot of cliffs; instead of earth on slopes in the mountains, from about 190 to 90 m below `rock_above`; and in hollows above that line |
| `rock` | Slopes from about 34° (all rock from 42°), and above `rock_above`, higher where it is level |
| `snow` | Above `snow_above`, but for slopes steeper than about 44 to 54° |
| `boulders`, `river_stones`, `river_sand`, `mud_bed`, `leaf_mud`, `wadi` | The [beds](#beds-banks-and-coasts) of rivers, brooks and lakes, only under water; that of the sea is `beach` |
| `gravel_bar`, `sand_bar`, `mud` | Banks: gravel, sand and mud beside [such beds](#beds-banks-and-coasts); mud on the coast of a marsh; and gravel in the rills |
| `cobbles`, `road`, `trail`, `track`, `deer_path`, `desert_road`, `desert_track`, `mountain_path` | The [roads](#the-roads), each on both sides of its middle; `desert_…` in the desert |

- **The names are those of `painted`** in
  [`data/world/ground_mix.json`](../../data/world/ground_mix.json), and a ground's number
  is its place in that list (at most 32, and there are 32). They are kinds of ground, not textures: how one
  looks is [mixed](#how-a-ground-is-mixed) from several, and can change without a new
  build. After a change to the list itself, build the regions again (two minutes): until
  then the walk says so and doesn't start.
- Terrain3D blends two grounds at each vertex. The two that weigh most there are used.
- Of the land, 36 % is grassland, 12 % rock, 10 % the floor of woods (2 % of firs), 9 %
  plains, 8 % scree, 5 % bare earth, 5 % heath, 4 % desert, 2 % snow, 1 % marsh, 2 % beds, 2 % beach, and 1.6 % other
  coasts and banks. Before #307 the beaches were 4 % and the stones of rivers 3 %.
- **`check_regions.gd`** loads the regions as the game does, and compares
  `get_surface_height()` with the detailed ground at 2 million vertices (it may be
  1 cm off, and is the same), and which regions are there. It also prints what
  lies on the land and on its steep part.
- **Pictures**: [`tools/worldgen/render_regions.gd`](../../tools/worldgen/render_regions.gd)
  draws a mountain, a plain, a forest, a desert and the coast, or any other place
  (`--view`), in about 10 s; it needs a GPU:

  ```sh
  xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . -s tools/worldgen/render_regions.gd -- --out DIR
  ```

Its tests,
[`tests/assets/test_worldgen_regions.gd`](../../tests/assets/test_worldgen_regions.gd),
paint a small island, and are pending without the environment, as in CI.

#### The land decides

Since #306 what the land is like at a place decides which ground lies there, and noise only breaks up
the edges. [`causes.py`](../../tools/worldgen/causes.py) works out ten **causes**, each from 0 to 1, and
**[`data/world/ground_causes.json`](../../data/world/ground_causes.json) is the one place for their
settings**: where each begins and is all there (`from`), and what it does.

| Cause | Where | What it does |
|---|---|---|
| `wet` | By water, and where much water comes down on little slope ([wetness](#drainage-and-wetness)) | Turf and marsh, no dry plains or heath; damp, dark ground with more moss |
| `hollow` | Lower than the land within some 10 to 70 m | Fine soil gathers: turf, leaves, little rock; damp. High up, snow stays and scree lies |
| `ridge` | Higher than the land round it | Dry plains, bare earth, stones; rock begins 60 m lower and snow 90 m higher |
| `cliff_foot` | Where the stones of a slope above it, that lie still at 28.5°, would reach | Scree |
| `fallen_stones` | The same at 22°, so farther out | Single stones on whatever lies there |
| `north` | Slopes to the north | Damp and mossy; firs and snow go down 45 and 80 m farther |
| `south` | Slopes to the south | Drier: more plains and earth; snow ends 70 m higher |
| `high` | From about a third of the way up to `rock_above` | Meadow goes over into heath, with more stones |
| `deep_wood` | Where nearly all the land round it is wood | Leaves and needles lie thick |
| `edge_of_wood` | Where some of it is, and less than three quarters | They get thin, and soil shows |

What a cause can do, with a number that may be below 0:

- **`favours`**: how much stronger a ground gets where the cause is. The one that is strongest at a place lies there.
- **`damp`, `loose`, `stones`**: go to the ground's shader, which mixes the textures of a ground by them
  (`wet`, `loose` and `stones` of [a layer](#how-a-ground-is-mixed)).
- **`rock`, `snow`, `firs`**: metres by which it lowers the line above which those begin; **`steep`**: by how many
  degrees a slope has to be steeper to be rock.

[The parts of a forest](#the-parts-of-a-forest) do the same as a cause, each where it lies (#424).

`biomes` in the same file gives each biome its `cover`, the `patches` of other grounds in it (the lower the number,
the fewer) and how `damp` it is.

- **Borders are wide and ragged**: the share of each biome is spread over 125 m to both sides, so two of
  them interlock in patches over some 100 to 250 m, instead of meeting at a line. At the edge of a forest and between its parts
  the ground goes by [the borders](#the-borders) (#440).
- **What is painted at a place depends on that place only**: a region works its causes out from the ground up to
  112 m past its sides, so there are no seams, and the same input gives the same regions.
- **To see the causes**: a picture of each for the whole continent, in about 70 s, or a sheet of one place:

  ```sh
  tools/worldgen/preview_causes.py                              # world_build/causes/*.jpg
  tools/worldgen/preview_causes.py --at 1200,-300 --metres 600  # at_1200_-300.jpg there
  ```

- **After a change** to the settings, build the regions again and look at them in the walk.
- [`tests/assets/test_worldgen_causes.gd`](../../tests/assets/test_worldgen_causes.gd) has a small made-up
  ground for each cause, and is pending without the environment.

The 3D grass goes by the same `damp`, `loose` and `stones` ([the grass](#the-grass), #365).

#### Beds, banks and coasts

Since #307 the water and the land round it decide what lies in it and beside it.
[`beds.py`](../../tools/worldgen/beds.py) works it out, and
**[`data/world/beds_and_banks.json`](../../data/world/beds_and_banks.json) is the one place for the settings**.
In it every ground has a score at each place, from numbers for how fast the water falls, how wide it is, and how much
of each biome is round it. The highest lies there; where two are nearly as high they lie mixed, in tongues along the
water. So a river goes over from one bed to the next over some hundred metres, and nobody draws where.

| Bed | Where |
|---|---|
| `boulders` | Steep water, from a fall of about 1 in 10: boulders, coarse stones between them |
| `river_stones` | The foothills, and where a river falls faster for a while, as in a gorge: round cobbles and gravel |
| `river_sand` | Slow water, most of all on the plains; and beaches of lakes |
| `mud_bed` | The slowest water, in the marsh and the delta; the deep part of a lake |
| `leaf_mud` | Slow and narrow water in a wood: dark mud and brown leaves |
| `wadi` | Any water in the desert: pale sand with ripples and some stones |

- **Banks** (`banks`) go with the bed `beside` them, the `inside` and the `outside` of a bend, and how high `above`
  the water they reach. Gravel and sand lie as bars on the inside, and bare earth on the outside. Mud lies beside mud.
  Between them the turf goes down to the water. How wide a bank is changes all the time, from nothing to a few metres,
  so there is no strip. In a gorge rock comes down to the water.
- **A lake** (`lakes`) has the shore of the land there, sand, shingle, mud or the pale sand of the desert, and goes over to
  mud deeper down.
- **The coast** (`coasts`) goes by the land behind it: a wide beach before level land, shingle before hills, rock where
  they are steep, and mud where a marsh comes down to the sea, all along [the delta](#large-rivers). Offshore it is sand.
- **A rill** has bare earth, and gravel where it is steep, with gaps where grass grows over it.
- **The edge of the bed is sharper than the grid.** The heights and the paint have a value every 2 m, and a brook is
  1 m wide. So near water each vertex has both what lies in the water and what lies beside it, and in the blue of the
  colour map **the place across the water**: 0 in the middle of a brook, 1 at the edge, up to 6. That is
  right between the vertices too. The ground's shader shows the one below 1 and the other above it, with a
  ragged edge, and makes the first centimetres outside it wet. The grass stands up to the same edge.
- **Not here**: loose boulders, as models. What lies there is only paint. On the banks stand
  [rushes](#tufts-on-the-other-grounds), and by slow water [the water plants](#the-water-plants).
- [`tests/assets/test_worldgen_beds.gd`](../../tests/assets/test_worldgen_beds.gd) has small made-up rivers, brooks, coasts
  and a lake, and is pending without the environment.

**What it costs**: whole frames in the walk, in ms, before → after, at 1920 × 1080 with the default settings on the
owner's laptop (2026-12-26). It is about 0.5 ms more on average, and 1.2 ms at most. That is a rough figure: one run before,
against the quietest of four after, which was just before the last small changes to the rills and the water's edge. In the
other three another render ran on the same GPU, and they were 1.1 to 1.8 ms above the run before on average:

| | Before | After |
| - | - | - |
| Spring | 6.2 | 6.5 |
| Brook in the mountains | 6.2 | 6.3 |
| Brook in a wood | 6.9 | 7.8 |
| Brook in grassland | 7.1 | 6.8 |
| The wadi | 5.2 | 5.2 |
| The Moss: foothills, wood, vale | 6.5 · 7.0 · 5.8 | 7.0 · 6.9 · 6.2 |
| The Moss: gorge, lowland, delta | 7.3 · 5.6 · 6.2 | 7.3 · 6.8 · 6.3 |
| Under water: the Moss, Mirrormere | 6.0 · 4.4 | 6.0 · 5.6 |
| Coasts at eye level | 3.8 to 5.7 | 4.6 to 6.4 |
| From 100 to 200 m up | 7.1 to 8.6 | 7.7 to 9.8 |

**Not solved yet**: on steep ground a small brook still looks like a sheet of white laid over the rock (#367), for the ground under it
has a height only every 2 m. The line of the coast itself is smooth, also where it is rock.

#### The ground's textures

Thirty-one textures, in `assets/ground/`, made by
[`tools/generate_grounds.py`](../../tools/generate_grounds.py) from CC0 scans (#277, #282, #305, #307, #382).
Each is two tiles of 1024 × 1024: colour with height, and normal with roughness.
Terrain3D can have 32, so there is room for one more.

| For | Textures |
| --- | -------- |
| Beach | firm sand; coarse sand with grit; the wind's ripples (30 m wide); shells and small stones |
| Grassland and bare earth | firm soil; cracked soil; crumbs and pebbles; moss and short turf |
| Mountains | the face of the stone; a cliff's cracks and ledges (20 m wide); scree; broken stones; blocks in rubble |
| Desert | small ripples; cracked mud; reddish gravel |
| Plains and heath | straw and dry litter |
| Woods | small leaves; large brown leaves; needles; moss; roots with needles |
| Rivers and coasts | gravel; round pebbles; large round cobbles; shingle of small pebbles; smooth wet mud; coarse wet sand with stones |
| Snow | soft snow; lumpy snow |
| Roads | cobbles |

**The first 26 are `approved`**, by the owner on 2026-12-25, as only the owner approves them, and so are the cobbles of
the paved roads (#382), on 2026-12-26; the four for beds, banks and coasts (#307) on 2026-12-30. The eight
textures before these, painted by a script in dabs of paint (#267), were not approved, and are gone:
their blades of grass were longer than an arm, and their tiles showed as squares.

```sh
tools/generate_grounds.py --only rock_face && godot --headless --import
godot --headless -s tools/check_asset.gd -- --only rock_face_albedo
tools/generate_grounds.py --only ground_textures --sheet FILE    # the list, and a sheet of all beside their scans
```

- **The scans** are of Poly Haven and ambientCG, listed in the tool with their author, their
  real width and a SHA-256 of each file; the downloads (500 MB) stay in
  `~/.cache/rpg-worldgen/scans/`. ambientCG gives no width for two of them, which is judged by
  eye, and marked so.
- **Look at a scan's normal map before choosing it**, lit from the side: many sands, muds and
  snows are full of prints of modern shoes or tyres, which show as soon as the light is low.
  And look at how it was made: some "scans" of ambientCG are procedural.
- **Stylised**: slow stains are taken out, as they would show the tiles, of the leaves and
  such once more at the end; fine noise is calmed with a filter that keeps edges; shapes
  are made clearer; and the colours move most of the way to a palette. The knobs are `LOOKS`
  in the tool.
- The tiles are lossy WebP, 42 MB in all, and the import compresses them for the GPU, all in the
  same way, which Terrain3D needs: 2.7 MB each pair, 70 MB in all.
- `ground_textures.tres`, by the same tool, lists them with their size on the ground.
  `ground_material.tres` is written by hand: it has our shader and the noise.

#### The direction for the ground

The owner's direction of 2026-12-23 (#276). The grounds themselves follow it since #305:
each kind is [a mix of several textures](#how-a-ground-is-mixed), and since #306
[the land decides](#the-land-decides) what lies where; since #307 also [by the water](#beds-banks-and-coasts).
What a single
material should look like is in [Painterly, for a material](art-direction.md#painterly-for-a-material).

- **Variation is what matters most**, on every kind of terrain. A kind of ground is
  a family of 2 or 3 textures that are constantly mixed, not one texture.
- **Layers at several scales**, on top of each other: a large-scale layer that isn't
  seen as a texture varies the ground and hides the tiles.
- **The land decides what lies where**: wet hollows, dry ridges, scree at the foot of
  a cliff, which way a slope faces. Noise only breaks up the edges.
- **River beds follow the river and its surroundings**: boulders and coarse stones in
  steep streams, gravel in the foothills, sand, silt or mud in slow rivers, dark mud
  and leaves in forest, pale sand in desert. One river changes along its course.
  Stones are not the bed of every river.
- **Coasts vary too**: wide sand, shingle, and rock where hills meet the sea.
- **Grassland**: the ground is soil, without painted blades. The grass is 3D and
  stands on it, mostly short, with knee-high patches here and there. Beyond the
  distance at which grass is drawn, the ground takes on its colour.
- **Other grounds that show green have separate tufts**, with bare ground between them, never a thin
  lawn (#330).

#### How a ground is mixed

[`data/world/ground_mix.json`](../../data/world/ground_mix.json) says it, and
[`GroundMix`](../../scripts/world/ground_mix.gd) gives it to a shader of our own,
[`ground.gdshader`](../../scenes/world/ground.gdshader), in place of
Terrain3D's. The shader knows no ground by name: **a new ground is a family in that file,
and its textures**.

- **A family is a stack of layers.** The first lies everywhere. Each of the others lies
  where noise is high enough, on the share of the ground that its `cover` says. The noise
  has five sizes: from patch to patch it is about 0.3, 0.5, 1.6, 6.5 and 22 m, and a patch is
  about half as wide, so from 15 cm to 11 m. Each layer has its own part of each. The finest
  are tufts, crumbs and pebbles; the finest three are strong in some places and weak in others.
- **Edges follow the relief** of the textures: what stands out shows, so sand fills the gaps
  between stones and soil lies in the cracks of rock. That holds between two families too.
  What is painted is read a little beside its place, so the 2 m grid of the
  regions doesn't show.
- **With the distance** each noise ends where it gets finer than a pixel, and still counts
  for how much there is of a layer, so the ground keeps its mean colour.
- **It is calm when the camera moves** (#311). An edge gets as much wider as it moves about
  within a pixel: by how far the noises and the heights of the textures go up and down there,
  against how gradually there is more of that layer (`blur_of()` in the shader). So it is sharp
  near by, and it doesn't depend on the ground. A wider edge is a fade that turns into an edge as
  one walks to it; a narrower one flickers. Where families meet, the order in which the shader
  finds them must not matter, for it changes from one square of the 2 m grid to the next.
- **No tiles**: each texture is laid in hexagons that are turned and shifted by chance.
  Noise of 410 and 2300 m makes the whole lighter, darker, warmer and cooler. The noises of 1.6 and 6.5 m
  repeat every 7.3 and 29 m, which showed from 200 m up as a fine grid: every ten metres or so they now go over
  into another part of their tile, turned (`unrepeated_noise()`, #306). And where a texture's tile is only a few
  pixels, it is its mean colour.

`painted` lists the grounds that the regions are painted with, and says for each which
`family` it is, how `bare` that is (0 to 1), and its colour `afar`, for what grows there, with
an `afar_strength`: grassland and the plains have the colour of grass from afar. `afar_dry` is that colour where the
land is dry, if it is another one there. `grass` (0 to 1) says how much
grass stands on it, and `tufts` that it stands in [tufts](#tufts-on-the-other-grounds) and of which kind; `by_water`
is the kind that stands in a closed cover of grass on wet banks. `bed` above 0 says
that it lies only [in the water](#beds-banks-and-coasts). `tracks` is the kind of [print](#tracks-in-snow-and-sand) that
feet leave in it, and `tracks_wet` that where the sea keeps it wet; without them they leave none.
`loose` is what [lies loose](#glints-and-what-the-wind-blows) on it, glints and blows; without it nothing does.
`road` is the usual width in metres of [a road](#the-roads), and `worn` where
that is worn to the bare ground: how far from its middle and how wide, as parts of half its width, and how
many metres deep. There, and only there, the ground is as `bare` as it says. The settings of a family:

| Setting | What it does |
| ------- | ------------ |
| `cool`, `warm` | the colours, times its own, into which it goes over |
| `tone` | how much lighter and darker it gets, in each of the five sizes, the finest first |
| `by_region` | how much it takes the colour that [the rocks](#the-rocks) of its region have (0, the default, to 1) |
| `bands`, `band_metres` | how much its colours lie in level bands, as in rock, and how thick those are |
| `damp` | how dark it gets in damp hollows |
| `shore` | how wet it gets by the sea; 1 unless it says otherwise |

And those of a layer:

| Setting | What it does |
| ------- | ------------ |
| `texture`, `times` | its texture, and how many times its real size it is laid |
| `hexagon`, `turn` | the size of the hexagons, in tiles, and how far they are turned (1 is all round; little for ripples and cracks) |
| `cover`, `sizes` | on what share of the ground it lies, and how much of each of the five sizes of noise is in its patches, the finest first |
| `soft` | how gradually there is more of it |
| `relief`, `bump` | how much its heights count at the edges, and how strong its bumps are |
| `sides` | laid from all sides, for steep ground |
| `shades` | it only makes what lies below it lighter and darker, as ripples do |
| `slope` | from which slope there is less of it, and from which none, in degrees |
| `bare`, `shore` | how much more of it there is on bare ground, and where the sea wets it |
| `wet`, `loose`, `stones` | how much more of it there is where the land is damp, where loose soil and leaves gathered, and where stones lie, by [the causes](#the-land-decides); below 0 less there, and more where it is dry, bare or clear |
| `line` | a line along the sea: its height, its width and its strength |
| `tint` | its colour, times that of the texture |
| `from` | from how many metres away it shows |
| `holds` | how much of a [print](#tracks-in-snow-and-sand) it takes, and how much of it [glints and blows](#glints-and-what-the-wind-blows) where the ground has that: 1 unless it says otherwise, 0 for stones |
| `own` | how far it keeps its own colour where the rest of its family goes by the [rock of the region](#the-rocks): 1 for the snow on a path, which would be pink on the Ironback |

At most 12 layers in a family, 25 families and 128 layers in all; since #441 all 25 families (`MAX_FAMILIES`), all 128 layers and all 32 painted grounds are taken. A pixel only pays for the layers that show in it.

**What the causes cost** (#306): whole frames in the walk, with the grass, before → after, in ms, at 1920 × 1080 with
the default settings on the owner's laptop (2026-12-26, one run each, with other work on the machine). At eye level
it is 0 to 0.6 ms more, but for the snow, of which there is more in view now, and from the air 0.1 to 1.6 ms, mostly for
the noises that no longer repeat:

| | Eye level | From 50 m | From 300 m |
| - | - | - | - |
| Grassland | 3.8 → 4.0 | 7.7 → 8.8 | 8.4 → 9.3 |
| Plains | 5.3 → 5.9 | 8.6 → 9.6 | 7.9 → 8.8 |
| Heath | 5.9 → 5.8 | 7.9 → 8.7 | 7.7 → 8.6 |
| Leaf wood | 5.1 → 5.0 | 8.5 → 10.1 | 7.6 → 8.9 |
| Fir wood | 6.5 → 6.5 | 8.3 → 8.3 | 8.7 → 9.3 |
| Desert | 3.3 → 3.5 | 6.4 → 7.5 | 6.5 → 7.6 |
| Rock | 5.1 → 5.2 | 4.9 → 5.0 | 7.2 → 7.6 |
| Snow | 2.9 → 3.8 | 4.2 → 5.8 | 5.0 → 6.1 |
| Marsh | 5.4 → 5.6 | 8.1 → 9.7 | 7.8 → 9.1 |

How calm it is has not changed: when the camera walks at eye level, 0 to 0.3 % of the pixels flicker, and 0.9 to 1.2 %
where grassland, its borders with heath, or the marsh are.
The beds, banks and coasts of [#307](#beds-banks-and-coasts) are as calm, measured with the water hidden, which moves by
itself: boulders, the wadi, shingle and a rock coast 0.0 %, leaves and mud in a wood 0.2 %, mud of the delta 0.5 %, and where grass stands beside the
water (a spring, a brook in grassland, sand of a brook) 0.8 to 1.1 %.

**What it cost with #305, and how calm it is.** Of the GPU, at 1920 × 1080 on the owner's laptop (RTX 5070
Laptop, 2026-12-25), before (the eight painted textures, with Terrain3D's own shader) → after, at
eye level · near the feet · from 50 m up. SDFGI stands for the owner's settings, which also have
SSAO, SSIL, SSR and volumetric fog. The last two columns are
[measured](#pictures-of-the-grounds) when the camera walks at eye level, in % of the pixels: what
changes clearly also counts where the ground gets more detail as one comes nearer.

| ms a frame | default settings | SDFGI | changes clearly | flickers |
| ---------- | ---------------- | ----- | --------------- | -------- |
| Beach | 2.2 → 4.2 · 1.8 → 3.8 · 4.2 → 7.4 | 6.1 → 9.5 · 5.7 → 8.9 · 9.1 → 14.5 | 0.2 % | 0.2 % |
| Grassland | 2.0 → 3.8 · 1.9 → 3.5 · 3.4 → 6.5 | 6.2 → 9.4 · 5.9 → 8.5 · 8.2 → 13.3 | 0.0 % | 0.0 % |
| Plains | 2.6 → 5.0 · 2.0 → 3.4 · 3.7 → 6.8 | 7.1 → 10.9 · 5.9 → 8.4 · 8.5 → 13.6 | 0.7 % | 0.0 % |
| Heath | 2.8 → 5.4 · 2.2 → 4.4 · 3.4 → 6.3 | 7.7 → 12.0 · 6.4 → 9.9 · 8.2 → 12.8 | 0.5 % | 0.0 % |
| Leaf wood | 2.1 → 3.8 · 2.0 → 3.5 · 3.8 → 6.7 | 6.1 → 8.9 · 5.9 → 8.4 · 8.6 → 13.4 | 0.1 % | 0.0 % |
| Fir wood | 3.2 → 5.8 · 1.9 → 3.4 · 3.5 → 6.5 | 8.0 → 12.5 · 5.9 → 8.4 · 8.3 → 13.2 | 0.3 % | 0.1 % |
| Desert | 1.9 → 3.7 · 1.8 → 3.7 · 3.3 → 6.2 | 5.7 → 8.7 · 5.6 → 8.6 · 8.0 → 12.8 | 0.1 % | 0.0 % |
| Hard ground in the desert | 2.2 → 4.4 · 1.9 → 4.0 · 3.7 → 6.6 | 6.2 → 9.8 · 5.7 → 9.1 · 8.4 → 13.4 | 0.2 % | 0.0 % |
| Bare earth | 2.8 → 5.4 · 2.5 → 4.9 · 4.6 → 9.3 | 8.0 → 12.2 · 7.5 → 11.3 · 10.1 → 18.4 | 0.0 % | 0.0 % |
| Brook | 2.4 → 4.8 · 2.3 → 5.0 · 4.1 → 8.0 | 6.7 → 10.6 · 6.8 → 11.1 · 9.1 → 15.6 | 6.1 % | 5.5 % |
| Scree | 2.8 → 5.8 · 2.1 → 4.2 · 3.4 → 8.7 | 8.5 → 14.2 · 6.5 → 9.6 · 8.6 → 18.2 | 0.5 % | 0.1 % |
| Mountain | 2.2 → 4.6 · 2.1 → 4.2 · 3.2 → 6.7 | 7.7 → 13.2 · 7.2 → 11.4 · 8.7 → 15.8 | 0.6 % | 0.0 % |
| Snow | 1.9 → 3.5 · 1.9 → 3.7 · 3.4 → 6.3 | 6.9 → 10.5 · 7.1 → 10.5 · 8.7 → 14.4 | 0.1 % | 0.0 % |
| Beach and grassland | 2.5 → 4.7 · 2.2 → 4.6 · 4.1 → 7.4 | 6.8 → 10.5 · 6.5 → 10.2 · 9.0 → 14.4 | 0.3 % | 0.1 % |
| Beach and leaf wood | 3.1 → 6.1 · 2.1 → 4.5 · 4.3 → 7.4 | 7.9 → 12.8 · 6.4 → 10.1 · 9.2 → 14.4 | 4.1 % | 0.3 % |
| Rock and grassland | 2.6 → 5.9 · 2.2 → 5.0 · 3.9 → 9.3 | 8.3 → 15.0 · 7.0 → 11.7 · 9.1 → 19.7 | 0.2 % | 0.0 % |
| Grassland and plains | 2.5 → 5.1 · 2.2 → 4.5 · 3.9 → 7.4 | 6.9 → 11.1 · 6.4 → 10.0 · 8.8 → 14.4 | 0.5 % | 0.0 % |
| Grassland and heath | 2.5 → 5.4 · 2.2 → 5.0 · 3.8 → 7.3 | 6.8 → 11.5 · 6.5 → 10.9 · 8.6 → 14.3 | 0.6 % | 0.0 % |
| Grassland and leaf wood | 2.5 → 5.0 · 2.2 → 4.4 · 3.6 → 6.9 | 7.0 → 11.3 · 6.4 → 9.9 · 8.4 → 13.6 | 0.0 % | 0.0 % |
| Heath and leaf wood | 2.1 → 3.9 · 2.3 → 4.6 · 4.1 → 7.9 | 6.3 → 9.7 · 6.6 → 10.3 · 9.1 → 15.6 | 0.2 % | 0.0 % |
| Leaf wood and fir wood | 2.2 → 5.1 · 2.0 → 4.7 · 3.6 → 8.1 | 6.6 → 11.7 · 6.0 → 10.5 · 8.4 → 16.1 | 0.1 % | 0.0 % |
| Bare earth and grassland | 2.8 → 5.2 · 2.2 → 4.3 · 3.9 → 7.1 | 7.8 → 11.8 · 6.8 → 10.0 · 9.0 → 14.2 | 0.0 % | 0.0 % |
| River and grassland | 2.3 → 4.1 · 2.1 → 3.6 · 3.7 → 6.8 | 6.8 → 9.8 · 6.3 → 8.6 · 8.5 → 13.6 | 24.1 % | 24.1 % |
| River and leaf wood | 3.5 → 6.9 · 2.3 → 4.8 · 3.6 → 6.7 | 8.3 → 14.2 · 6.7 → 10.6 · 8.4 → 13.6 | 20.0 % | 20.8 % |
| Desert and grassland | 2.8 → 5.5 · 2.2 → 4.9 · 3.8 → 7.3 | 7.2 → 11.7 · 6.5 → 10.8 · 8.6 → 14.4 | 0.5 % | 0.1 % |
| Desert and rock | 2.4 → 5.0 · 2.3 → 4.9 · 4.3 → 8.5 | 7.5 → 12.5 · 7.3 → 12.0 · 9.7 → 17.5 | 0.1 % | 0.0 % |
| Desert and a lake's shore | 1.8 → 4.2 · 1.8 → 4.6 · 3.7 → 7.3 | 5.4 → 9.4 · 5.6 → 10.3 · 8.5 → 14.5 | 0.0 % | 0.0 % |
| Scree and rock | 2.5 → 4.9 · 2.6 → 5.4 · 4.4 → 9.7 | 7.8 → 12.9 · 8.1 → 13.7 · 9.8 → 20.3 | 2.3 % | 0.2 % |
| Rock and snow | 2.3 → 5.8 · 2.3 → 5.7 · 3.7 → 8.0 | 7.4 → 14.0 · 7.5 → 14.0 · 9.1 → 17.0 | 10.4 % | 0.0 % |

- **The defaults are the preset Medium.** There a GPU of the RTX 4050 class, estimated as 1.8 times
  slower and not measured, would need 6 to 12 ms at eye level and 11 to 18 ms from 50 m up. Only
  where scree or grassland meets rock, from the air, is that at or just over the 16.7 ms of
  [the floor](art-direction.md#ambition-and-hardware). With SDFGI the mountains take 16 to
  20 ms from the air on the laptop itself. And that is of a world
  with nothing on the ground. [Grass](#the-grass) adds 0.2 to 1.1 ms there on Medium, and [tufts](#tufts-on-the-other-grounds) up to 0.4 ms; measure it again when there are trees.
- **What makes it dearer** is how many layers and families show in a pixel. The beach, the grassland
  and the mountain cost what they did with #311, 0 to 0.4 ms more at the defaults because there are
  more families round them; rock and grassland from the air takes 0.8 ms more, because
  scree now lies between them.
- **Of the GPU's memory**, the walk's textures take 1003 MB, and took 897 MB with the eight.
- **By a river the water moves**, which is what is counted there. Where snow lies on rock, and leaves
  on sand, much changes and nearly nothing flickers: the edges between light and dark get sharper as
  one comes nearer.

**Not solved yet**: the shape of the ground is smooth, and on very steep rock the textures look
drawn out when seen along the slope. Rock is busy from 50 m up. Edges of turf and moss are
sharp near by where no [grass](#the-grass) stands.

#### Pictures of the grounds

[`ground_places.gd`](../../scripts/debug/ground_places.gd) has a place for each ground, and one
for each common border between two. All are in the walk, such as `--at ground_desert`. This takes
their pictures, at eye level, near the feet, from 10 m and 50 m up, and of 10 m of ground straight
from above, and prints the frame times:

```sh
XDG_DATA_HOME=$HOME/.cache/rpg-worldgen/render xvfb-run -a -s "-screen 0 1920x1080x24" \
  godot --path . -s tools/render_grounds.gd -- --out DIR --settings defaults --settings sdfgi
```

How calm the ground is when the camera walks over it is measured with `--flicker`, which
also writes the frames of the walk:

```sh
XDG_DATA_HOME=$HOME/.cache/rpg-worldgen/render xvfb-run -a -s "-screen 0 1920x1080x24" \
  godot --path . -s tools/render_grounds.gd -- --out DIR --flicker --settings defaults --view eye
```

It compares each frame with one of four times the pixels, and gives two percentages of the pixels
([`ground_flicker.gd`](../../tools/ground_flicker.gd)). The first also counts where the ground
gets more detail as one comes nearer; the second only what really flickers. Measure it
when a film of a change to the shader or the mix shows flicker (#393): both should stay near those of the
table [above](#how-a-ground-is-mixed).

### The grass

3D grass on the grassland of the open world (#283), and in [tufts](#tufts-on-the-other-grounds) on the
other grounds that show green (#330). **The owner approved the grass of the grassland** on 2026-12-25
("grass looks great"), and the tufts later that day ("tufts look good"), so both are there by default. The owner's
direction: mostly short, with patches to the knee here and there, and "fine grained randomisation". No
asset file is part of it: the meshes are made by a script, and the rest is numbers.

- **The land says where it stands** ([`GrassMap`](../../scripts/world/grass_map.gd)): on the grounds whose
  `grass` in [the mix](#how-a-ground-is-mixed) says so, not in water nor within 3 m of the sea, and up to the edge of [any other](#beds-banks-and-coasts), thinner on slopes from 26°
  and none from 42°. It is thin where the ground's own noises lay bare soil instead of turf. It is worked
  out for each vertex of the ground, in a window of 384 m that moves with the camera, for at most 1.5 ms a
  frame, row by row, because by a river one block takes longer than that.
- **It goes by the same causes as the ground** (#365): how damp a place is, and where stones lie and loose soil
  gathered, is what [the causes](#the-land-decides) paint there, and it follows it as the ground's shader does. Where
  no cause says anything it is as the owner approved it.
  - **Dry** (knolls, slopes to the south): half as high, 5 to 15 cm, with narrower blades, thin where the ground is bare
    or stony, and yellow, with much straw and some seed heads. Some patches are greener and others more bleached.
  - **Damp** (hollows, slopes to the north, by water): higher, broader and greener, tall in many patches but never all
    over, with [rushes](#tufts-on-the-other-grounds) on wet banks.
  - **From afar** the ground takes on the same colour: it turns as much warmer or cooler with the damp, and where it is dry
    it goes over into `afar_dry`. So nothing changes its colour as one walks to it. Between thin dry
    blades the ground shows through more.
- **Short grass is about 6 to 30 cm high, tall grass 35 to 60 cm**, which is the player's knee; seed heads stand a
  little higher. Tall patches come where the ground is damp and where a
  noise says so. Among it stand flowers in six colours, in drifts, by [the part of the land](#the-meadows) (#416),
  weeds with broad leaves and, in tall grass, seed heads.
- **Which tufts are drawn is worked out on the GPU**, each frame
  ([`grass_tufts.glsl`](../../scenes/world/grass_tufts.glsl)): it goes through the cells of four grids, the
  finest with one every 7 cm and each of the next twice as wide, and writes those that the camera sees into
  MultiMeshes that are drawn indirectly ([`GrassField`](../../scripts/world/grass_field.gd)). Place, height, width,
  colour and kind come from the cell's number and the ground's noises, so the same seed always gives the
  same field, and no grid shows.
- **The GPU is asked for it only when a frame is drawn** (#449), and so it is with all that is listed there each frame (what lies on
  the ground, the plants, the trees) and with the [tracks](#tracks-in-snow-and-sand). While the window is minimised the game goes
  on but Godot draws nothing, and keeps what it is asked for the GPU until it does: asked in every `_process()`, that was 4 GB
  after 17,000 frames, more than Godot can count, and it aborted. So new work for the
  [`RenderingDevice`](https://docs.godotengine.org/en/stable/classes/class_renderingdevice.html) in each frame goes through
  [`BeforeDraw`](../../scripts/world/before_draw.gd).
- **It has no edge**: every tuft has a distance of its own at which it shrinks away, and before that the ground
  between the blades takes on their colour (`afar_with_grass` in the ground's shader). Without grass
  the ground is as it was.
- **Gusts cross the field**, and bend it and make it lighter as they pass, more or less as [the wind](wind.md) is strong; each blade trembles in its own time. Within
  half a metre of the player's feet it bends aside.
- **Its light is the engine's own** ([`grass.gdshader`](../../scenes/world/grass.gdshader)), as the ground's, because
  the one goes over into the other. Leaves, props and people in [the painterly
  light](art-direction.md#the-painterly-light) match it (looked at in #317). It throws no shadows.

**Our own drawing, not Terrain3D's instancer** ([the trial](../../tools/trials/grass/instancer.gd)). On 200 × 200 m,
of the GPU at 1920 × 1080 on Medium, on the owner's laptop (RTX 5070 Laptop, 2026-12-25):

| | eye level | from 50 m up | to fill it | memory, and the GPU's |
| - | --------- | ------------ | ---------- | ---------------------- |
| No grass | 3.3 ms | 6.9 ms | | |
| Terrain3D's instancer, a tuft every 16 cm | 13.8 ms | 11.9 ms | 34 s | 1.4 GB, 1.7 GB |
| Ours, a tuft every 7 cm near by | 5.2 ms | 7.0 ms | 0.6 to 1.9 s | about 15 MB of the GPU's |

The instancer keeps every tuft of the field, draws whole tiles of 32 m and cannot thin out within one. A
first version of our own that did the same on the GPU, in tiles, cost 3 ms at a third of the density: the
time goes to the vertices, also of blades that nobody sees. That is why it now lists the tufts first.

**What it costs**, of the GPU, without → with grass, median of 3 runs by turns; "short" is `ground_grassland`,
"tall" is `ground_meadow`:

| ms a frame | short: eye level · feet · 50 m up | tall: eye level · feet · 50 m up |
| - | - | - |
| Low, 1920 × 1080 | 2.1 → 2.2 · 2.0 → 2.1 · 3.0 → 3.0 | 2.4 → 2.1 · 2.1 → 1.7 · 3.2 → 3.2 |
| **Medium**, 1920 × 1080 | 3.3 → 4.4 · 3.2 → 4.0 · 6.5 → 6.7 | 4.4 → 5.5 · 3.3 → 3.9 · 7.1 → 7.3 |
| High, 1920 × 1080 | 8.3 → 11.0 · 7.4 → 9.0 · 12.4 → 13.2 | 9.5 → 12.6 · 7.6 → 9.7 · 13.3 → 14.0 |
| Ultra, 1920 × 1080 | 13.2 → 19.9 · 12.0 → 15.7 · 18.1 → 20.5 | 15.1 → 21.9 · 12.4 → 18.1 · 19.4 → 21.2 |
| The owner's: Medium with SDFGI, SSAO, SSIL, SSR, contact shadows, fog and FXAA, 2560 × 1440 | 14.9 → 17.9 · 13.7 → 15.9 · 21.5 → 21.6 | 16.7 → 19.4 · 14.2 → 17.0 · 22.6 → 22.8 |

- **Density and distance follow the setting "Model detail"** (`QUALITY` in `grass_field.gd`): the last tufts
  stand 68, 95, 125 and 145 m away on Low, Medium, High and Ultra.
- **Medium is the preset for a modest gaming laptop**. An RTX 4050 Laptop, estimated as 1.8 times slower and not
  measured, would need 7 to 10 ms at eye level and 12 to 13 ms from 50 m up, within
  the 16.7 ms of [the floor](art-direction.md#ambition-and-hardware). On Low the grass costs nothing: it hides
  ground that is dearer to draw.
- **On the processor** it takes 0.5 ms a frame on average while one runs at 6 m/s, and 4 ms at worst. A flight at 60 m/s is
  too fast for it: there the grass far away comes late.
- **The finest size of the ground's mixing has no setting** (asked in #282): with grass on, leaving it out of the shader
  saves 0.1 to 0.3 ms of 4.7 to 6.7 ms on Medium, 0.0 to 0.1 ms on Low, and 0.7 to 0.8 ms of 19 to 22 ms with the owner's
  settings. That is 1 to 4 %, for what gives the ground its edges near by.

**How calm it is.** [Measured](#pictures-of-the-grounds) as the ground is, but in the wind, 1.0 to 1.2 % of the pixels flicker at eye
level on the default settings, against 0.0 % of the ground alone: tips of blades near by and at some 10 to
50 m. Farther away it is 0.8 % in the meadow. So a blade is never thinner than a few pixels, and the blades differ less from each other the
farther they are. (Many more pixels "change clearly", 20 to 66 %, for with four times the pixels the blades are drawn thinner.)
With MSAA 8× nearly nothing is left of it (0.1 %). With contact shadows on, as the owner has them, the measure says 18 to 38 %,
but it can't be used there: those shadows are as long in pixels, so half as long in the picture it
compares with. Frame by frame, with the camera still, about as many pixels jump as with the defaults.

**What following the causes costs** (#365), before → after, of the GPU on the default settings at 1920 × 1080, one run each
(2026-12-26, the owner's laptop, with other work on the machine): between 0.6 ms less and 0.4 ms more, where the dearer ground
shows between thin grass. The flicker, in the same order, is of all pixels:

| | Eye level | Flicker |
| - | - | - |
| Dry knoll (`ground_dry_knoll`) | 5.7 → 6.2 ms | 0.5 → 0.5 % |
| Slope to the south (`ground_grassland`) | 5.7 → 5.6 ms | 1.4 → 0.8 % |
| Wet hollow (`ground_wet_hollow`) | 9.9 → 10.0 ms | 1.8 → 1.4 % |
| Meadow (`ground_meadow`) | 7.2 → 6.6 ms | 1.1 → 1.3 % |
| Brook in grassland, with moving water (`ground_brook`) | 6.4 → 6.4 ms | 2.5 → 2.8 % |
| Marsh (`ground_marsh`) | 4.4 → 4.4 ms | 0.9 → 0.9 % |

On the processor the map takes a third of the time it took, for it no longer looks for hollows and water round each
vertex: 100 to 210 ms for a whole window, against 300 to 650 ms.

**Not solved yet**: only the player bends it, not NPCs.

#### Tufts on the other grounds

The owner on 2026-12-25: "other terrains which show greenery mixed with brown or yellow [...] have no grass
at all. Maybe grass should exist there, but more sparse, like only some tufts?" So those grounds have
separate tufts (#330), as [the mix](#how-a-ground-is-mixed) says: `grass` is the share of the places,
one on every 56 × 56 cm, that has a tuft where the ground is green, and `tufts` the kind.

| Ground | Tufts | Why |
| - | - | - |
| Plains | many, 12 to 46 cm, straw and dull green, some with seed heads | dry open land |
| Heath | many, 12 to 42 cm, stiff and brownish | rough land |
| Marsh | many, 14 to 62 cm, upright and dark, as rushes | wet land |
| Floor of leaf wood, of fir wood | few, 10 to 30 cm, dark | little light; the trees are still to come |
| Bare earth, also the banks of rivers up to the water | few, 8 to 26 cm | poor soil |
| Scree and rock | few, 7 to 22 cm, on the turf in the cracks, none from 42° | hardly any soil |
| Beach | some, 25 to 80 cm, pale dune grass, from 1.7 m above the sea on (#337) | behind the beach the sand holds |
| Desert, desert pan, river stones, snow | none | they show no green |

- **A tuft stands where the ground shows green**: on the patches of the layer that its kind names (`on`),
  which the GPU works out as the ground's shader does; elsewhere only a few do (`strays`).
- **It is a clump of many blades**, high in the middle and leaning out. The 64 cells of the four grids on
  its 56 cm all go to it, so it is full near by, and far away one of them is left, with
  wider blades. So it costs no cells that are not used, and is seen as far as the grass is.
- **From grassland into another ground** the sward thins out over the whole stretch where both are painted, in
  patches, and gets shorter and drier, while the tufts of the other ground set in.
- **The ground keeps its own look**: the tufts take their colour from their kind and from the light, shade and
  hue of the ground there, and go over into the ground's colour from afar as they get smaller.

- **Where it is damp** the tufts are higher and greener, and where it is dry lower and older, and there are more or fewer as
  [the causes](#the-land-decides) put more or less turf or moss there (#365).
- **Rushes stand on wet banks in the grassland** (`by_water`, kind `bank`, #365): in groups with gaps, up to 85 cm high,
  within some 2 m of a brook, or 1 m above the water of a river or a lake.
  A clump takes a part of the cells of the sward round it, so it costs none.

The settings of a kind, under `tufts` in the file:

| Setting | What it does |
| ------- | ------------ |
| `on`, `strays` | the texture of the layer on whose patches it stands, and how many of its tufts stand elsewhere |
| `high`, `wide` | the lowest and highest, and the narrowest and widest (from its middle), in metres |
| `full`, `blade` | how many of its blades the widest has, and how wide a blade is, against the grassland's |
| `lean`, `sways` | how far the blades lean out, and how much they give to the wind |
| `fresh`, `old` | the colours between which each tuft has its own |
| `dry`, `heads` | the share of its blades that is straw, and of the tufts that has seed heads |
| `above` | from how many metres above the sea on it stands, and from where on all of it; everywhere unless it says otherwise |

**What they cost**, of the GPU, without → with, in ms a frame, median of 3 runs by turns (2026-12-25, the owner's
laptop; the settings are those of [the grass](#the-grass)):

| | Low | Medium | High | Ultra | The owner's, 2560 × 1440 |
| - | - | - | - | - | - |
| Plains, eye level | 2.5 → 2.5 | 4.8 → 5.2 | 10.2 → 11.0 | 16.0 → 17.7 | 17.9 → 18.8 |
| Plains, feet | 2.1 → 2.1 | 3.5 → 3.6 | 7.7 → 8.0 | 12.1 → 12.8 | 14.4 → 14.9 |
| Plains, 50 m up | 3.1 → 3.1 | 6.9 → 7.0 | 13.0 → 13.3 | 18.8 → 19.5 | 22.6 → 22.7 |
| Heath, eye level | 2.8 → 2.7 | 5.3 → 5.6 | 11.3 → 12.1 | 17.0 → 18.4 | 19.7 → 20.4 |
| Heath, feet | 2.5 → 2.5 | 4.3 → 4.5 | 9.2 → 9.6 | 13.7 → 14.8 | 16.8 → 17.4 |
| Heath, 50 m up | 3.0 → 3.0 | 6.4 → 6.4 | 12.2 → 12.3 | 17.9 → 18.3 | 21.6 → 21.6 |
| Leaf wood, eye level | 1.9 → 2.0 | 3.7 → 3.8 | 8.3 → 8.4 | 13.2 → 13.4 | 14.5 → 14.7 |
| Fir wood, eye level | 2.9 → 2.9 | 5.9 → 6.0 | 11.7 → 11.9 | 17.9 → 18.5 | 20.4 → 20.6 |
| Bare earth, eye level | 2.7 → 2.7 | 5.2 → 5.2 | 11.4 → 11.4 | 17.3 → 17.4 | 19.7 → 19.7 |
| Scree, eye level | 3.4 → 3.3 | 5.9 → 6.0 | 13.3 → 14.5 | 18.9 → 20.4 | 23.0 → 24.1 |
| Rock, eye level | 2.6 → 2.6 | 4.4 → 4.4 | 12.4 → 12.4 | 18.2 → 18.2 | 22.4 → 22.3 |

**How calm they are**, measured as the grass is: 0.1 % of the pixels flicker on the plains, 0.2 % on the heath and
the scree, and at most 0.1 % on the others. Where grassland meets heath it is 1.1 %, as on the grassland; the wider
the sward's thinning out, the more it is.

**Not solved yet**: tufts throw no shadows.

### What lies on the ground

Shells, driftwood, weed and pebbles lie loose on the beaches of the open world (#337), so that they don't look swept clean.
**The owner approved the beach**, with its dune grass, on 2026-12-27 ("looks good on the beach"); the look of the shingle coast is not approved
yet. No asset file is part of it: a script makes the shapes
([`StrewnMeshes`](../../scripts/world/strewn_meshes.gd)), and what lies where is data, in
[`strewn.json`](../../data/world/strewn.json).

| Ground | What lies there | Where |
| - | - | - |
| Beach | shells, whelks, dried seaweed, sticks, driftwood; pebbles | along the high-water line, about 1 m above the sea; pebbles in patches |
| Shingle coast | round pebbles, seaweed, sticks, driftwood | the same |

The dune grass behind the beach is one of the [tufts](#tufts-on-the-other-grounds).

**Tried and left out**: stones, twigs, leaves, cones and lumps of snow on snow, in the woods, in the desert and on scree and rock. The owner
hardly noticed them there (2026-12-27).

- **The land says where it lies**, by the same map as [the grass](#the-grass) and the same causes as the ground: there are more
  pebbles where the ground is stony. The high-water line is that of the ground's own layer of shells, so both lie together. Nothing
  lies in water or within a few metres of the sea, on [a road](#the-roads), at a cave's mouth or on a steep wall.
- **In groups and in many sizes**: each kind lies in patches of half a metre to ten metres, with a few strays between, and many are small and few
  large.
- **It belongs to the ground**: each thing sinks in a little and has the ground's colour at its foot. Wood lies mostly
  along the shore, as the water left it.
- **It lies on the triangles of the ground's mesh**, not on the mean of its vertices, which is up to some centimetres off:
  a shell would float.
- **Nothing of it is solid**: they are things one walks over, and [the feet](player-character.md#feet-on-the-ground) go through it.
- **The GPU lists it each frame**, as the grass ([`StrewnField`](../../scripts/world/strewn_field.gd), and the version `strewn` of
  [`grass_tufts.glsl`](../../scenes/world/grass_tufts.glsl)): it goes through the cells of three grids, one every 16 cm up to 18 m away, every
  40 cm up to 50 m and every 1.6 m up to 125 m. A kind goes in the widest grid that has room for as many as lie there. The same seed gives the same
  things in the same places.
- **It has no edge**: a thing shrinks away when it is about 3 pixels large, 330 times its size away.
- **Density and distance follow "Model detail"**, as the grass does: half as many and 0.6 times as far on Low, up to 1.35 times as many and 1.4
  times as far on Ultra. On Low they throw no shadows; on the others only driftwood does.

The settings of a kind, under `things` in the file; `grounds` says which kinds lie on which ground:

| Setting | What it does |
| ------- | ------------ |
| `shape` | one of the shapes of `StrewnMeshes`: `pebble`, `fan_shell`, `spiral_shell`, `driftwood`, `seaweed`, `twig` |
| `each` | how many lie on a square metre in the middle of a patch |
| `cover`, `strays`, `field` | the share of the ground that has patches; how many lie elsewhere, against those in a patch; and which of four fields of noise the patches go by: kinds with the same one lie together |
| `size`, `flat` | the smallest and largest, in metres; and how flat it is, times its shape's own height |
| `sink`, `tilt`, `flips` | how deep it lies in the ground, as a part of its height; how far it leans; and the share that lies upside down |
| `along` | how much it lies along the slope, 0 to 1 |
| `colours` | the two between which each has its own |
| `dusty` | up to which part of its height the ground's colour goes |
| `stones` | how much more of it there is where [the causes](#the-land-decides) put stones |
| `slope` | from how many degrees on there is none |
| `line`, `up_to` | a line along the sea: its height, its width and how much of it lies only there, 0 to 1; and from how many metres above the sea on there is none |

A kind with new settings needs no code; a new shape needs a mesh, and its number in the shader. On all grounds together there is room for 48.
The test asks that the grids have room for all kinds of a ground on Medium. High and Ultra have more of each, so where all lie
thickest, the last ones in a ground's list come a little short there.

**What it costs on the beach**, of the GPU, without → with (2026-12-27, the owner's RTX 5070 Laptop, mean of 3 turns of 60 frames each):

| ms a frame | eye level | feet |
| - | - | - |
| Medium, 1920 × 1080 | 4.6 → 4.8 | 5.2 → 5.3 |
| The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 | 17.7 → 18.1 | 19.8 → 20.2 |

The dune grass is in both; with it, the beach takes 0.2 to 0.3 ms more than before #337 on Medium, one run each.

[`tests/test_strewn.gd`](../../tests/test_strewn.gd) has a small ground of its own. Where things lie is worked out only with a display, so for that run it
under `xvfb-run`, without `--headless`. `tools/render_grounds.gd` [takes the pictures](#pictures-of-the-grounds).

**Not solved yet**: the wind moves none of it.

### The trees

Since #408 trees stand on the continent, placed by data: **240,000 in the Elderwood**, and 155,000 bushes and saplings below them (28,000 and 57,000 fewer until its [borders](#the-borders) became wide, #440). They were made in one piece first, some 500 × 500 m round the path from
Mossbrook to the Old Grove, and the owner approved that on 2026-12-27 (dense enough, the mix and the groups right, good from afar, and then the shade by day and at dusk) and
asked for the rest in the same way. Since #424 they go by [the parts of the forest](#the-parts-of-a-forest). For such a first piece of the next forest, give it `"only"` in the data: the outline of the piece.

```sh
tools/worldgen/build_trees.py    # after build_ground.py: 4 to 6 minutes for all forests, and up to 11.5 GB
tools/worldgen/build_groves.py   # always after it: the trees of the open land, 45 s
```

After both, all that [comes after them](#building-the-world) is built again, the regions too: the ground is painted by the parts of the forest, its glades and [the land round the settlements](#the-land-round-a-settlement).

It writes `world_build/trees/` and [`world_build/parts/`](#the-parts-of-a-forest), which are output, as the ground is. After another ground, run it again: the walk says so when the trees are of an earlier one.

#### What grows where

[`data/world/forests.json`](../../data/world/forests.json) says it, and a new kind or forest needs only data there. **A new kind goes last in `kinds`**: its number there is in the chances of the layers, so one in the middle changes approved trees after it. A forest has the id that it has in the layout, and its
outline there says which land is its own.

- **`kinds`**: a species of `data/trees/` each, with how wide its crown is (`crown`, metres from the middle), how much ground it keeps free round its trunk (`free`), its
  sizes against the species as it is built, and what it `likes`: any of [the causes](#the-land-decides) that also decide on the ground (`wet`, `high`, `north`, `ridge`, `hollow`…), and
  `edge` (of the wood), `light` (out from under older crowns) and `by_old` (right beside an older tree). So birches stand at the edge and high up, and beeches on the north side.
- **`forests`**: the palette of its [leaf colours](trees-and-foliage.md#leaf-colours), its seed, and its **layers**, one after another: in the Elderwood the old
  trees, the young ones, the hazels, the bushes and the saplings (#409), and at the end more hazels and brambles for the parts that are full of them (#424). A layer goes by the ones before it, so a new one at the end leaves those as they are. Of each layer:
  - `pitch`: there can be a tree in each square of so many metres, and `share` is how many of those become one;
  - `kinds`, with how common each is. The few hollow oaks here are the first of [the hollow trees](#hollow-trees);
  - `apart`: how near two of the layer may stand, as a share of their crowns;
  - `stands`: how wide the noise is by which one family (oak, beech, birch) is strongest, and how strongly: that makes the groups of one kind, with the odd one out;
  - `thin`: how wide the places are where this layer is missing, and on which share of the land (what grows below it fills them; the open places are [the glades](#the-glades)); `groups`: how wide the groups in which this layer stands are, on which share of the land, and how many stand outside them;
  - `more`: by which causes there are more, and `kin`: how strongly the young ones are of the family of the old tree beside them;
  - `rows`: for what people planted (#410): its rows lie so many degrees from the west-east line and so many metres apart, with one tree each `pitch` metres. A kind can say its `family`, where that is not the
    first word of its name: the three ages of a coppice are three families, so they stand in patches.
- **`grounds`**: how many trees each painted [ground](#the-grounds-regions) bears, and **`steep`**: from how many degrees on there are fewer, and from where on none.

- **`ivy`**: which kinds become the kind with ivy (`on`), on which share of them, and in patches as `groups` has it. It moves no tree.
- **`shapes`**: which other kinds stand for a kind, for more variation: [shapes of the same kind](#shapes-of-the-same-kind).
- **`parts`**: where the forest is otherwise, and how: [the parts of a forest](#the-parts-of-a-forest). What they don't say is as the layers above have it.
- **`edge`**: how it thins out into the open land beside it: [the borders](#the-borders) (#440). A forest without it ends where its ground does, as the mountain firs and the coppice at Hazelwick.
- **`glades`**: its open places: [the glades](#the-glades).
- **`fallen`**: [the dead wood and the boulders](#dead-wood-and-boulders) where the forest has no parts.
- **`hollow`**: what can become [a hollow tree](#hollow-trees), and how far two are apart.
- **`rare`** and **`named`**: [the rare trees](#rare-trees), and those that have a name.
- **`area`**: the outline of a wood that is not in the layout, such as the coppice round Hazelwick (#410) and the firs of the mountains (#411). It keeps clear of the forests, for which nothing changes.
- **`heights`**: between which heights it grows (#411): four numbers in metres, where it begins, from and up to where all of it is there, and the tree line. Noise moves them by up to some 70 m, so the wood
  thins out into single trees. Scree and rock bear few trees or none besides, so the mountain firs need no parts of their own.
- **`stunted`**: high up its trees stay low (#472). Between the two `heights`, in metres and as ragged as those above, more and more of them are the smaller kind that theirs `becomes`, and all go down to `size` times what they were. It is settled after everything
  else and moves no tree; those with a name stay as they are. In the Gloamwood no giant stands on the crags in the west, from about 125 to 185 m on: at 55 to 78 m they made mountains of 350 m look like hills.
- **`grows_in`**: settlements that are no obstacle to it, for a grove (#411): the Winter Mothers in the Northfirs, the Rainmother in the Gloamwood (#412) and the Lantern Oaks in the Southwood (#413).

**There can be 192 kinds** in all forests together (`MOST_KINDS`, 128 before #439; 134 are taken since #414, 147 since #455, 154 since #456, 157 since #457, 162 since #458 and 166 since #464), as many as `tree_far.gdshader` has room for, and the map of the roof reaches over the whole continent (#411).

**None stands** in or right by a river, a brook or a lake, on a road, in a settlement (but for a few on [the common](#the-land-round-a-settlement) of one in a forest, #442), within 16 m of the mouth of a cave, or on a steep wall. Two trunks always leave room to walk through.

**A new forest at the end of the file, with new kinds at the end of the list, moves nothing** in the forests before it (#411, #412): not even at a border that they share. To check it, compare `trees.bin` before and after.

Everything follows from the place and the seed, for the whole forest at once: the same data gives the same trees, and a piece has the trees that the whole forest has there. `build_trees.py`
places them ([`stands.py`](../../tools/worldgen/stands.py)), and [`finish_trees.gd`](../../tools/worldgen/finish_trees.gd), which it runs in Godot, sinks each trunk into its slope and works out the colours. Then
[`canopy.py`](../../tools/worldgen/canopy.py) makes the map of [the roof](trees-and-foliage.md#under-the-trees). Godot has to have the models and their textures imported: after new ones, run `godot --headless --import` first, or it stops there and says so. Some tiles alone: [A few tiles at a time](#a-few-tiles-at-a-time).

#### Shapes of the same kind

A forest's `shapes` says for a kind which others can stand in its place there, and how common each is (#439), such as `"oak_tall": {"oak_tall": 0.8, "oak_crooked": 1.2, "oak_forked": 1.0}`. A kind that is to stay among them is named too.

- **It moves nothing**: it is settled last of all, by the place of each tree, and changes only which model stands there. The hollow trees and those with a name stay as they are, and so do the parts, the glades and the dead wood.
- **Neighbours differ**: a shape is less likely by each of the eight nearest trees that have it, most by the nearest. One with ivy counts as the kind that it is `like`.
- **The leaves keep their colour**, which comes from the place too.
- The Elderwood and the Brookwood have them for all their common trees; the birches of the Northfirs, the few oaks round Hazelwick, and the small oaks and beeches of the Southwood have some of them.

**What they cost** (2026-12-28, GPU time of a frame at 14 h, without the shapes → with them, where the most grown trees stand within 60 m):

| At, and looking to | Medium, 1920 × 1080 | The owner's settings, 2560 × 1440 |
| - | - | - |
| the Elderwood (`-1989,-2071,90`) | 9.0 → 8.1 ms | 26.1 → 26.3 ms |
| the Brookwood (`-1227,608,60`) | 5.3 → 4.5 ms | 22.6 → about 19.5 ms (18 to 21, as another render ran beside it) |

So they take no more time. Each kind takes about 3 MB of graphics memory for its pictures from afar, some 56 MB for the 18 that have pictures of their own, and 1.2 MB in the repo. A higher limit costs nothing until there are more kinds.

After a change, build the trees and then the [mushrooms on the trunks](#mushrooms-crystals-and-ice) again. The ground doesn't change, so its regions stay.

#### In the game

[`TreeField`](../../scripts/world/tree_field.gd) draws them, in the walk and in the game. All trees are in one buffer on the GPU, which lists in each frame
([`trees.glsl`](../../scenes/world/trees.glsl)) what the camera sees, in three levels of detail and as [pictures from afar](trees-and-foliage.md#from-afar), and what throws a shadow.
So it costs the CPU next to nothing, and more of them mostly cost where they are seen.

- **A tree higher than 36 m** has its levels and its picture farther away, in proportion to its height (#412): one stands at the foot of a giant while its crown is 40 m up.
- **Distance and density follow the setting "Model detail"** (`QUALITY` in `tree_field.gd`). On Medium a tall tree goes over to the next level at 28 and 62 m, and into a picture at 115 m, and from 700 m
  on there are fewer and wider trees. The forest itself is seen as far as the land is. The trees higher than 36 m, about 900 on the continent, all stay, each as wide as it is: one knows them, and wider ones made
  the mountain they stand on look small (#472).
- **Far away they stand on the ground as it is drawn** (#472), and so do the rocks, the dead wood, the wonders and the bushes. Terrain3D draws the land with a vertex every 32 m at 2 km, so a ridge between two of them is drawn up to 13 m lower
  there than it is, and at 3 km up to 28 m: what stood at its real height hung in the air above it. `raised_at()` in `trees.glsl` works out the drawn height as [`ground.gdshader`](../../scenes/world/ground.gdshader) does, to about 0.3 m. Within some 100 m of
  the player nothing moves, and while one walks nothing jumps: at most 5 cm in 2 m. It takes no time that can be measured (2026-12-29: 9.9 and 30.3 ms at `-2874,-641`, looking to 250°, before and after). A change to the vertices of that shader, or another Terrain3D, needs the same change there;
  `tests/test_far_ground.gd`, on a display, says whether they still fit.
- **Trunks are solid** within 24 m of the player, up to 2 m high, a few in each step; those within 5 m are there at once, and all of them where one is put down.
  A hollow tree, and one with [buttress roots](trees-and-foliage.md#the-trees-of-the-gloamwood), is solid as it is drawn.
- **What is low is not drawn far away**: saplings and brambles, below 2.5 m, are gone 90 to 180 m away on Medium, by their height.
- Things that grow by the trees can ask `near()` for the trees round a place, `kind_of()` and `transform_of()`.

#### What the trees cost

GPU time of a frame without → with the trees, the middle one of three turns, [with the GPU at work all the time](settings.md#measuring-what-a-frame-costs), on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render
going on), with the undergrowth, the [parts](#the-parts-of-a-forest) and the glades, before the [dead wood and the boulders](#dead-wood-and-boulders):

| At, and looking to | Pictures drawn | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - | - |
| the most trees within 115 m, when there were no parts (`-1200,-3000,90`) | 36,100 | 7.4 → 8.3 ms | 22.7 → 24.0 ms |
| the most within 60 m, then (`-125,-1650,90`) | 18,600 | 7.6 → 6.3 ms | 22.2 → 21.3 ms |
| a brook in the wood (`-1863,-3730,90`) | 32,500 | 7.4 → 6.2 ms | 23.7 → 20.2 ms |
| the edge, from Mossbrook's side (`-900,-470,323`) | 74,200 | 6.1 → 5.9 ms | 19.7 → 19.2 ms |

So the trees take at most 1.3 ms more, and in most places less than the ground and the grass that they hide. An RTX 4050 Laptop, estimated as 1.8 times slower and not measured, would need 11 to 15 ms on Medium, and with
[clouds](settings.md#clouds) up to 4 ms more: about the 16.7 ms of [the floor](art-direction.md#ambition-and-hardware), which allows 33 ms in the heaviest places. The CPU takes 0.7 to 2.1 ms for the whole frame. What the other presets take is in [Settings](settings.md#what-the-presets-cost-on-the-continent): Low about half of Medium or less.

**Times of the forest from before #421 are rough**, those of the [parts](#what-the-parts-cost), the [glades](#the-glades), the [undergrowth](#the-undergrowth) and the [dead wood](#dead-wood-and-boulders) among them: `render_forest.gd` then measured a GPU that rested most of the time.
It gave Medium up to 2 ms less than one that is at work all the time takes, and Low sometimes more than Medium.

#### To look at it and to test it

Walk there with `godot --path . scenes/debug/world_walk.tscn -- --at -1163,-858 --look 10`: on the path into the wood. From the hill at `-1150,-1420` (`--look 180`) one looks out over it, out of a glade that was put there for that (#423), and
`old_grove`, `hollowheart`, `elder_cradle` and `kilncote` lie in it.

[`tools/render_forest.gd`](../../tools/render_forest.gd) takes pictures and films in it, with the player who walks, and measures what the trees cost (`--time 1`, and with `--fallen 0` too what the dead wood and the boulders do). A view is one of its own, or `x,z,degrees`:

```sh
XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
    -s tools/render_forest.gd -- --out DIR --view deep --hour 14 --hour 20 --settings owner --seconds 10
```

[`tests/assets/test_worldgen_trees.gd`](../../tests/assets/test_worldgen_trees.gd) places trees on a small ground of its own, with a road, water, settlements, a cave and a wall in it. It sees that a wood ends at its tree line and grows in no settlement but a grove (#411).
The `test_worldgen_trees_*.gd` beside it, for the parts and glades, the dead wood, the hollow and rare trees and the settings, use the same ground; they were one script of 265 s, and run side by side since #411.
[`tests/assets/test_worldgen_trees_shapes.gd`](../../tests/assets/test_worldgen_trees_shapes.gd) sees that other shapes move no tree and that neighbours differ (#439).
[`tests/test_tree_field.gd`](../../tests/test_tree_field.gd) walks into trunks and between them; which trees are drawn it sees only with a display (`xvfb-run`, without `--headless`).

### The parts of a forest

A forest is not the same all over (#424): it has **parts** of some hundreds of metres, each with a character of its own, by which trees stand there, what grows below them, the ground and the light. What each
part of the Elderwood is like is in [The nature of the continent](nature.md#the-parts-of-the-elderwood). What is missing in a part tells it from the others as much as what grows there.

![The parts of the Elderwood](../images/elderwood_parts.jpg)

**They are data**: `parts` of a forest in [`forests.json`](../../data/world/forests.json), so the next forest needs only that; the Brookwood was the first (#410), and the Northfirs (#411), the Gloamwood (#412), [the desert](#the-ochre-waste) (#415) and the Southwood (#413) came after it. All forests together can have 95 parts and kinds of glades (`PlantField.MAX_PARTS`), of which 89 are taken. Of each part:

| Setting | What it says |
| - | - |
| `share` | its share of the forest, against that of the others |
| `likes` | what land it likes, and how much: any of [the causes](#the-land-decides), and `level`, `by_water`, `by_road` and `by_sea`, up to some 600 m from it (#413). Below 0 it keeps away from it |
| `at` | places where it lies whatever the land is like, each `[x, z, metres]` |
| `layers` | what is other in each of the forest's [layers](#what-grows-where): times its `share` and its `apart`, its `kinds`, `groups` (the share of the land with groups, and how many stand outside them), `thin` (the share where it is missing), and how much `larger` its trees are |
| `ivy` | times how many trees have it, and its `groups` |
| `plants` | the small plants, each with what is other than in [`undergrowth.json`](../../data/world/undergrowth.json): `each`, `cover`, `strays`, `over`, `wood`, and how much `larger` they are |
| `ground` | what it does to the ground: the same as [a cause](#the-land-decides), so `favours`, `damp`, `loose`, `stones`. The grass follows. Where `stones` is well below 0, black water stands all year (#412), see below |
| `bears` | how many trees a ground bears there, where that is other than `grounds` says |
| `palette` | the [leaf colours](trees-and-foliage.md#leaf-colours) of its trees, where they are not those of the forest: a palette of `leaf_palettes.json` (#413) |
| `glades` | which kinds of [glades](#the-glades) it has, and how many of each in a square kilometre |
| `fallen` | which sets of [dead wood and boulders](#dead-wood-and-boulders) lie there, and how many of each |
| `hollow` | how many [hollow trees](#hollow-trees) there are in a square kilometre (`each`), and how common each shape is (`kinds`) |
| `sharp` | `true` where people made its border, or where it was put down by hand: it doesn't mix with what lies round it ([the borders](#the-borders)) |
| `made` | `true` for what lies only [round a settlement](#the-land-round-a-settlement) (#442): it has no share of the forest |
| `grazed` | `true` where people and their animals keep the grass short, as on a common |

**What a part does not name doesn't grow in it**: a layer with `kinds` has only those, and of the small plants only those that it lists. A layer that all parts but one leave at nothing, as `briars`, is that part's own.

**Where they lie**: the land decides. [`forest_parts.py`](../../tools/worldgen/forest_parts.py) looks at what it is like over some 40 m, adds a noise of some 500 m for each part, and the strongest lies there. How strong each
is besides is worked out, so that each gets its `share` of the forest; those with `at` come first. A piece below 2.4 ha goes to what lies round it. The same seed gives the same parts. `build_trees.py` does this before it
places the trees, and writes `world_build/parts/`:

- **`<forest>.jpg`**, the map above: look at it after a change, before anything else (`build_trees.py --only-parts` makes only the parts, in 10 s);
- `<forest>.npy` and `parts.json`: the number of the part each 4 m, and what the numbers are.

**The borders are wide** (#440): the trees, the plants and the ground of two parts mix over 30 to 60 m to both sides, in tongues. See [The borders](#the-borders).

**Other steps go by them too:**

- in the game, `trees.parts` ([`ForestParts`](../../scripts/world/forest_parts.gd)): `at(place)` is the id of the part there, such as `"beech_halls"`, or `""` outside the forests, and `forest_of(number_at(x, z))` the forest;
- in Python, `forest_parts.read(folder)`: `at(forest, x, z)` gives numbers, and `number(forest, part)` which is which;
- in a shader that has `GrassMap.gathers`, its fourth byte is the number, each 2 m, or in a glade that of its kind, which are higher; `ForestParts.settings_of(number)` is what the data says of it.

**The pools of the Gloamwood's swamp and the dark pools of the Northfirs** (#436) are glades with [a small lake](#the-small-lakes) in them, of real water: 17 of the 20 and 9 of the 11. The others lie on a road or a brook, and are wet hollows. **Black water without a bed** (#412) is still there for a ground that wants it, but nothing on the continent
uses it: where a glade or a part has `"stones"` below -0.3, [`ground.gdshader`](../../scenes/world/ground.gdshader) draws dark, level water, a finger deep, where the ground is nearly level. To the game that is ground. [`tests/test_standing_water.gd`](../../tests/test_standing_water.gd) sees that it is dark.

**A ground that isn't a biome's own needs a place in it**: the `patches` in [`ground_causes.json`](../../data/world/ground_causes.json). A forest has clearings that the coarse map calls grassland, so what a part favours to lie there has to be named for `forest` and for `grassland`.

**One gets through all of them.** Brambles are the only ones in one's way: they stand at least so far apart that the player fits between any two, so one winds one's way through. None is on [a road](#the-roads), and their part keeps away from roads.

#### What the parts cost

GPU time of a frame before #424 → with the parts, all trees and plants drawn, two runs one after another on the owner's laptop (RTX 5070 Laptop, 2026-12-27, no other render going on):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| the bramble wilderness with the most trees and bushes within 115 m (`-28,-1604`) | 6.9 → 5.5 ms | 19.9 → 18.3 ms |
| the densest hazel thicket (`-2120,-1716`) | 6.4 → 5.4 ms | 19.3 → 16.5 ms |
| the densest bluebell wood, by a thicket (`-2504,-1672`) | 7.2 → 5.6 ms | 20.0 → 17.5 ms |
| ferns up to the waist (`-2868,-3072`) | 6.6 → 5.6 ms | 18.3 → 15.6 ms |
| where the most trees stood before (`-1200,-3000`) | 6.9 → 6.6 ms | 20.1 → 19.6 ms |

So it is no dearer than before, and measured 0.2 to 2.8 ms less, of which part may be the GPU's clock, which was low and not steady (see [the trees](#what-the-trees-cost)). There are fewer saplings in all (61,000, and 151,000 before), and in most
parts fewer young trees. Over the whole forest the crowns cover 59 % of the ground, and 65 % before: the halls are nearly as dark as that land was, and the brambles, the wet hollows and the ancient heart became lighter.

#### To look at the parts and to test them

`godot --path . scenes/debug/world_walk.tscn -- --at -1380,-1720 --look 315`, and then straight on for 980 m, goes through six parts in under eleven minutes: beech halls, a wet hollow, a hazel thicket, a bluebell wood,
fern oakwood and birch heights. Each at its best: beech halls `-2600,-2328` (`--look 90`), fern oakwood `-2868,-3072` (60), bluebell wood `548,-3036` (200), hazel thicket `-3120,-2792` (45), birch heights `-1324,-1428` (30),
wet hollows `-460,-2188` (0), bramble wilderness `-1816,-1624` (0) and the ancient heart `-2304,-1900` (200).

[`tests/assets/test_worldgen_trees_parts.gd`](../../tests/assets/test_worldgen_trees_parts.gd) lays out three parts on its small ground: the same seed gives the same, each has its share, and what one leaves out does not grow in it.
[`tests/test_undergrowth.gd`](../../tests/test_undergrowth.gd) does the same for the small plants, [`tests/test_tree_field.gd`](../../tests/test_tree_field.gd) walks between brambles, and
[`tests/test_forest_parts.gd`](../../tests/test_forest_parts.gd) asks which part is where.

### The borders

Since #440 nothing on the continent ends at a line where everything changes at once, but for what people made. The owner found the cross-over between areas too abrupt.
[`borders.py`](../../tools/worldgen/borders.py) says how much of what there is at each place, and all else goes by that.

**A forest thins out into the open land** over some 60 to 150 m, with bays and tongues in its outline, and past that stand groups and single trees up to some 200 m out. The old trees go first, then the young ones, and the bushes last, so there is a belt of low
growth before the wood. What is left stands in groups, each layer in others. The leaves on the ground end in patches there, and the undergrowth gives way to the flowers, the bushes and the grass of
[the open land](#the-meadows). It is not the same everywhere: the width goes up and down between 0.6 and 1.35 times what the data says, and by a cliff, on scree, by a lake or the sea the wood stays as it is. A road or a river that runs in it makes no edge.

`edge` of a forest in [`forests.json`](../../data/world/forests.json) has the settings:

| Setting | What it says |
| - | - |
| `inside`, `outside` | from how many metres in the wood it gets thinner, and how many metres past its old edge nothing closed is left |
| `strays` | how many metres out groups and single trees still stand |
| `lasts` | of a layer between which shares of the thinning its trees go: `[0.3, 1.0]` is later than `[0, 0.7]` |
| `smaller` | how much smaller than in the wood the trees are at the end |
| `rim` | what is other in the layers there, as [a glade](#the-glades) has it: birch, hazel and young trees that crowd to the light |
| `grounds` | which open grounds bear its trees there, and how many |

**One part of a forest goes over into the next** over 30 to 60 m to both sides. A tree or a plant goes by the part of a place that far away, half by chance and half by a noise that makes tongues; the paint goes by the same tongues. Each border is wide in one place and narrow in another. A part that is `sharp`
keeps to some 11 m: the felled grounds, the coppices, Thimble Dell, the ancient heart, and the groves of the Winter Mothers, the Rainmother and the Lantern Oaks.

**A region goes over into the next** with each thing at another line: the painted ground interlocks over [100 to 250 m](#the-land-decides), a flower or a bush goes by the part up to 30 m away, the small flowers in the grass up to 20 m, and the rocks up to 45 m.

**Round a settlement** a forest gets thinner because people fell in it: [the land round a settlement](#the-land-round-a-settlement) (#442).

**What was there stays.** A forest is grown twice: first as it always was, with sharp borders, which settles which trees are hollow or rare or have a name, and where the dead wood lies; then again with wide ones. The second counts only near a border
([`regrown.py`](../../tools/worldgen/regrown.py)). So deeper in a forest nothing moved, and the hollow, the rare and the named trees stand where they stood, with what is right round them.

**Toward anything else that has a shape** a wood can thin out in the same way, as round a town: `borders.Thinning(grid, seed)` has `toward(outside, begins, ends, last)`, where `outside` says how many metres each place lies outside the shape, and the others at how many metres from it the wood begins
to thin, where it is gone, and up to where single trees stand. Several count together, the strongest at each place. `stays(x, z, layer, lasts)` then says which trees are left. `build_trees.py` makes that of the edge in `borders_of()`: another `toward()` on it, there, is all that a new shape needs, and the ground,
the undergrowth and the meadows follow. So the edge keeps clear of [the landmarks](#the-landmarks): within 45 m of one it has no tree.

**What was built**: `world_build/parts/edges.json` and `<forest>_edge.npy` say how much of a wood is gone at each place, and how much of it there is outside its old edge; the ground (`build_regions.py`) and the meadows go by those. To the game a place at the edge where the open land has won is `ForestParts.OPEN` in
the map of the glades: `grows_by()` is 0 there, while `at()` still names the part.

**To look at them**, start with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES` and go straight on, round a trunk or a rock where one stands in the way. The real player walked each of these on 2026-12-28; 320 m take some 3 minutes and 20 seconds at a walk, and 50 seconds to a good minute at a run.

| From | To | `--at` | `--look` | Metres |
| - | - | - | - | - |
| the flower meadows south of the Elderwood | the hazel and the oaks | `-1150,-560` | `0` | 320 |
| the North vale | the Elderwood | `-704,-3519` | `218` | 320 |
| the hills | the Brookwood's birches and heather | `-3194,191` | `128` | 320 |
| the northern grassland | the Northfirs, and a bog in them | `4007,-6297` | `187` | 320 |
| the grass by the Gloamwood | its tree ferns | `-3935,-2538` | `257` | 320 |
| a bare slope | the Southwood's oaks and larkspur | `-624,4539` | `222` | 320 |
| the fern oakwood (Elderwood) | a hazel thicket | `-3123,-2483` | `8` | 220 |
| the birch heights (Elderwood) | the bluebells | `-2053,-2373` | `97` | 220 |
| the heather edge (Brookwood) | the oak pasture | `-2353,1022` | `51` | 220 |
| the windfall (Northfirs) | the birch bog | `4805,-4597` | `134` | 220 |
| the alder swamp (Gloamwood) | the giants' halls | `-4601,-2199` | `123` | 220 |
| the flower meadows (Southwood) | the pine shore | `1228,5661` | `159` | 220 |
| the Moss vale | the Long Acres | `1054,-130` | `135` | 300 |
| the foot of the Ironback | the dry south | `4940,2251` | `111` | 300 |
| Goldmead | the sedge land | `-3666,3953` | `154` | 300 |
| the Brook Hills | the Gear Hills | `-124,1922` | `175` | 300 |

**What they cost**: GPU time of a frame before #440 → with them, on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render going on):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| before the Elderwood's edge (`-1150,-700,0`) | 7.0 → 7.5 ms | 21.5 → 22.7 ms |
| deep in it, where nothing changed (`-1200,-3000,90`) | 8.3 → 8.2 ms | 24.6 → 24.4 ms |
| its edge, from Mossbrook's side (`-900,-470,323`) | 6.0 → 5.3 ms | 19.4 → 19.7 ms |
| before the Northfirs (`4007,-6200,187`) | 6.4 → 6.5 ms | 21.6 → 21.9 ms |
| between two parts of the Elderwood (`-3123,-2483,8`) | 7.8 → 6.6 ms | 22.2 → 21.9 ms |
| on a moor north of the Brookwood (`-2128,204,60`) | 8.1 → 8.0 ms | 23.4 → 23.7 ms |

So a frame takes at most some 0.5 ms more on Medium, and 1.1 ms on the owner's settings. On Medium the GPU's clock was not steady at four of the six, so what looks cheaper there may not be. The CPU's time stayed the same: 5.4 to 5.7 and then 5.8 ms before the Northfirs, where it was most.

[`tests/assets/test_worldgen_trees_borders.gd`](../../tests/assets/test_worldgen_trees_borders.gd) grows a small wood with an edge and without: there is no wall of trees left, the old trees end before the young ones, deeper in all is as it was, and the hollow and the named trees stay. It mixes two parts, and sees
that a sharp border stays sharp.

### The land round a settlement

A settlement in or by a forest was a circle cut out of it, with the closed wood right behind. Since #442 the people who live there use that wood, and nothing shows how far their houses may stand.
[`clearings.py`](../../tools/worldgen/clearings.py) lays it out for `build_trees.py`, by [`clearings.json`](../../data/world/clearings.json).

![Larchwick from above, before and after](../images/larchwick_clearing.jpg)

Larchwick from above, before #442 and with it. Red are the stumps; the felled land in the south-west was there already (#411).

- **The common**, where the houses will be: short grass with daisies, a few old trees, some stumps and stacks of wood. It has a shape of its own: the footprint, and round that more or less far, farther along the roads and the brooks and on gentle land, with bays, and tongues of wood
  between them. The roads go on over it as paths, up to where they meet; a river has no bridge there yet.
- **The worked wood** round that, over 150 to 500 m, by the size of the place, and farther along the roads. Trees were taken from it, the more the nearer the houses are, and many left a stump. Wood is stacked mostly beside the roads. Between those trees lie pieces of 50 to 80 m that were felled as a whole: lately (stumps, foxgloves and brambles), some
  years ago (a thicket of young trees), or again and again as a coppice. Nobody leaves dead wood there: it is burnt.
- **No two are the same**, by who lives there and from what:

| Settlement | How it uses its wood |
| - | - |
| Larchwick | saws and sells it: the widest, most of it felled, and stacks of trunks |
| Gloammouth, Burnmouth, Tarnhold, Mossgill, Fellgate | build boats, houses and pits with it, Fellgate with more coppice |
| Evenbough | has no cleared ring: great trees stand between the houses. Coppices and a few small felled pieces lie past those |
| Kilncote | fells hardly any that live, as its Pact asks: coppice, no dead wood, and the most stacks |
| Brookholt, Acornby, Mossbrook, Heronby | take single trees and keep coppices; at Acornby the old oaks stay, for the pigs |
| Hazelwick | has its hazel coppice, which now lies along its road and its brook, in lobes |

- **Groves are left wild.** Nobody fells there. The Old Grove, Hollowheart and the Elder Cradle are [glades](#the-glades) now, smaller than their footprint and of an uneven shape, and Thimble Dell and the Winter Mothers have a less even one. The other glades never were circles, and stay as they are.
- **What stays**: the hollow, the rare and the named trees, also where all round them is felled, and all wood farther away. The forest [grows first without all this](#the-borders), as it always did.

**The settings** of a settlement, each with a value of its own in `clearings.py` (`PLACE`) for what isn't said:

| Setting | What it says |
| - | - |
| `opens` | from how many to how many metres past its footprint the common goes on. Below 0 it ends inside it |
| `by_road`, `by_brook` | how many metres more along those |
| `cuts`, `far_by_road` | over how many metres past the common the wood is worked, and how many more along a road |
| `takes`, `stumps` | the share of the old trees that is gone next to the common, and how many of those left a stump |
| `fells`, `piece`, `ages` | the share of the land there that was felled as a whole, how wide such a piece is, and how common each kind of it is |
| `open` | which part the common is, for one that is not as others are (`among_trees` at Evenbough) |
| `stacks`, `paths` | how much wood is stacked there, and whether it has paths |

`forests` in the same file says for each forest which of [its parts](#the-parts-of-a-forest) those are (`made` in `forests.json`), from which layers trees are taken, and in which parts nobody fells. `stumps` says which stump a felled tree leaves.

**To make another open place with an uneven shape**, `clearings.outside_of()` says how many metres each place lies outside one, `cells_of()` divides land into pieces, and a `Felling` takes trees and remembers which. A glade with `uneven` above 1 has deeper bays.

**After a change** to `clearings.json`, build [the trees](#the-trees) and all that comes after them.

**To look at it**, start with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES` and go straight on. The real player walked each of these that far on 2026-12-29, at 1.6 m a second; after that, a tree or water can be in the way:

| Towards | `--at` | `--look` | Metres | One passes |
| - | - | - | - | - |
| Larchwick | `4124,-6105` | `147` | 420 | a birch bog, a thicket, a felled piece, the common |
| Gloammouth | `-5757,-3530` | `172` | 330 | alders, thinned duskleaves with stumps and stacks, the common by the sea |
| Fellgate | `-5120,-2620` | `97` | 380 | the alder swamp, a coppice, the common |
| Evenbough, from the south | `-6072,-1640` | `120` | 250 | duskleaves, a felled piece, and then the great trees between which the houses will stand |
| Evenbough, from the north | `-5672,-2300` | `185` | 280 | a thicket, and the same great trees |
| Tarnhold | `-2370,-3700` | `210` | 290 | the open land north of it, the common |
| Kilncote | `-1900,-3662` | `90` | 210 | hazels, a coppice, young trees |
| Hazelwick | `-2071,-881` | `266` | 190 | the hazel coppice along its road |

**Not there yet**: bridges for the paths that end at a river, such as at Larchwick, and the houses.

**What it costs**: GPU time of a frame before #442 → with it, on the owner's laptop (RTX 5070 Laptop, 2026-12-29, no other render going on):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| on Larchwick's common (`4349,-5773,209`) | 6.9 → 7.0 ms | 21.3 → 22.9 ms |
| in a felled piece by Gloammouth (`-5687,-2790,340`) | 5.3 → 6.7 ms | 18.9 → 20.5 ms |
| at Evenbough, where nothing stood and now great trees do (`-5672,-2210,180`) | 4.9 → 7.2 ms | 19.0 → 22.2 ms |
| in young trees by Tarnhold (`-2252,-3440,0`) | 5.9 → 5.9 ms | 20.7 → 22.0 ms |
| on Kilncote's common (`-1500,-3700,180`) | 5.4 → 6.1 ms | 18.5 → 20.3 ms |

So such a place now takes as much as [the forest](#what-the-trees-cost) round it does, and no more.

[`tests/assets/test_worldgen_trees_clearings.gd`](../../tests/assets/test_worldgen_trees_clearings.gd) grows a small wood round a hamlet with and without it: the opening is no circle, the nearer the hamlet the fewer old trees, stumps and stacks lie there, and farther away nothing is another.
[`tests/test_grass.gd`](../../tests/test_grass.gd) sees that the grass on a common is short, and [`tests/test_undergrowth.gd`](../../tests/test_undergrowth.gd) that its flowers have no edge.

### The glades

A forest has open places (#423): **grass and flowers under the sky, and no tree of any layer but one that is meant to stand there**. The Elderwood has 231 of eight kinds, on 2 % of its land,
from a gap where one old tree fell to a meadow of some 100 m. They are the pale spots on [the map of the parts](#the-parts-of-a-forest). They were taken out of the closed wood: between them it is as dense as before
(crowns cover 59 % of it). On a straight walk one comes within 40 m of one after 100 m half of the time, and within 560 m nine times in ten.

**They are data**: `glades` of a forest in [`forests.json`](../../data/world/forests.json). `apart` is how many metres there are between two at least, `rim` how wide the edge round them is, `ways_in` how
many ways into each there are and how many metres they go on, and `kinds` has the kinds. How many there are of each kind is up to [the part](#the-parts-of-a-forest). Of each kind:

| Setting | What it says |
| - | - |
| `size` | the smallest and the largest: metres from the middle to the edge. Most are nearer the smallest |
| `likes` | what land it likes, as a part has it |
| `long`, `by_brook` | how many times longer than wide it is, and whether it lies along a brook |
| `at` | those placed by hand, whatever the land is like, each `[x, z, size]` |
| `around` | how wide the edge round it is, in metres, where that is not the forest's `rim` |
| `middle`, `larger` | the kinds of which one tree stands in it, and how much larger that is |
| `rim` | what is other in the forest's layers round it, as a part has it: there birch, hazel and young trees crowd to the light |
| `plants` | the small plants, as a part has them, but in the open they need no trees round them |
| `ground` | what it does to the ground, as a part has it, and instead of what the part does |
| `fallen` | which sets of [dead wood and boulders](#dead-wood-and-boulders) lie in it, and how many of each in one glade |

- **Where they lie** ([`glades.py`](../../tools/worldgen/glades.py), which [`forest_parts.py`](../../tools/worldgen/forest_parts.py) runs): the largest are placed first, each where the land suits it best and the others are far, so that no wide stretch
  has none. Only in closed wood, at least 26 m from its edge, a river, a lake or a settlement, and not on slopes above 19°. The same seed gives the same.
- **Each has a ragged outline** with bays. Crowns reach over it, for at most half of their width.
- **The ways in**: from some sides one sees the glade between the trunks. There, for 22 m, only the old trees stand, without young ones or bushes below them.
- **The ground and the grass follow**, since `build_regions.py` paints by them. A glade is grass up to its edge, and there it goes over into the fallen leaves within 4 m.
- **What was built**: `world_build/parts/glades.json` has them all, and the game has them with the trees: `trees.parts.glades` is the list (kind, place and size), and `trees.parts.glade_at(place)` the kind of the one there,
  or `""`. In Python: `glades.read(folder)`, whose `over(grid)` says how far each place lies outside the nearest.

**To look at them**, each some 60 m before the glade, with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`, and then straight on: a hollow oak in the ancient heart `-1149,-1139` (`--look 280`), a meadow
`-1444,-2478` (80), one big oak among bluebells `-1110,-3004` (110), along a brook `-78,-2552` (310), a dry knoll `-2096,-1939` (140), a small lawn `104,-2415` (240), and a gap in the oakwood `-2366,-3048` (270).

**What they cost**: GPU time of a frame before #423 → with the glades, all trees and plants drawn, two runs one after another on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render going on, but
another project's tests on the CPU):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| in a meadow (`-1364,-2464`) | 6.8 → 6.4 ms | 19.2 → 19.5 ms |
| at the look-out (`-1150,-1420`) | 7.0 → 6.3 ms | 19.8 → 17.3 ms |
| in the wood near a lawn (`48,-2447`) | 7.0 → 7.0 ms | 17.0 → 17.4 ms |
| where the most trees stood (`-1200,-3000`) | 6.9 → 6.8 ms | 19.1 → 19.7 ms |

So it is no dearer than before, within what two runs differ, and cheaper at the look-out.

[`tests/assets/test_worldgen_trees_parts.gd`](../../tests/assets/test_worldgen_trees_parts.gd) makes glades on its small ground: no tree of any layer stands in them, the same seed gives the same, the ground in them is grass, and the wood far from them is
as it is without them. [`tests/test_undergrowth.gd`](../../tests/test_undergrowth.gd) looks for flowers in the middle of one, and [`tests/test_forest_parts.gd`](../../tests/test_forest_parts.gd) asks which one is where.

### The undergrowth

Ferns, nettles and flowers on the floor of the woods (#409), and between them [the bushes, the saplings and the ivy](trees-and-foliage.md#the-undergrowth), which are placed with
[the trees](#the-trees). Which of them grow at a place is up to [the part of the forest](#the-parts-of-a-forest) (#424); where a forest has no parts, they all follow the settings below.

- **The GPU lists the small plants each frame**, as it does what lies on the ground: [`PlantField`](../../scripts/world/plant_field.gd), and the version `plants` of
  [`grass_tufts.glsl`](../../scenes/world/grass_tufts.glsl). It goes through three grids: a cell each metre up to 110 m away, each 50 cm up to 60 m and each 30 cm up to 64 m. One walks through all of them.
- **They grow by the trees that stand there**: the map of [the roof](trees-and-foliage.md#under-the-trees) says how light a place is, and how much wood is round it. Where there is no roof round about, there are none.
- **None grows** in water, on [a road](#the-roads), in a settlement (but in Thimble Dell and the other groves that are [a glade](#the-glades), #410, and on [the common](#the-land-round-a-settlement) of one in a forest, #442), within 9 m of the mouth of a cave or on a steep wall. `GrassMap.gathers` has that for each 2 m.
- **They have no edge**: a plant shrinks away with its distance, about 72 times its size away; and before that there are fewer and larger ones, so that a carpet stays closed.
- **"Model detail"** sets how far one sees them (0.55 times on Low, 1.4 times on Ultra) and where they get their lighter mesh. On Low there are fewer, without shadows.

**After a change to the trees**, run `tools/worldgen/build_trees.py` (and `build_regions.py` when [the parts or the glades](#the-glades) are others). That is all: it places the bushes and saplings by the new light, and makes
the new map of the roof, by which the small plants and the grass's shade follow when the game starts.

What grows where is [`undergrowth.json`](../../data/world/undergrowth.json). `grounds` says how much of it all each painted ground has, and `plants` has of each kind:

| Setting | What it does |
| - | - |
| `each` | how many stand on a square metre in the middle of a patch |
| `cover`, `strays` | the share of the land that has patches, and how many stand elsewhere, against those in a patch |
| `field`, `patch` | which of four fields of noise the patches go by, and how large they are, 0 (a few metres) to 1 (some tens) |
| `over`, `wood` | between how much roof right over it it grows, 0 to 1, and between how much of it within some 17 m |
| `damp`, `slope` | how much more there is where it is damp, and from how many degrees on there is none |
| `size`, `colours` | the smallest and largest, against its mesh, and what its colours are times |
| `varies`, `seen`, `shadow` | how much its flowers differ, how many times farther than others it is seen, and whether it throws shadows |

**No two plants are quite the same green** (#513, asked for by the owner on 2026-12-31): a kind has its own colour, and each plant is a little lighter and yellower or darker and bluer than that, with now and
then one that is drying up. Most of it goes by the soil, so by patches of some metres and tens of metres, and by how damp it is, because neighbours share those; the rest is the plant's own. It hangs on its place alone, so a plant keeps its
colour from near to far. The compute shader works it out (`tone_of()`), and [`plant.gdshader`](../../scenes/world/plant.gdshader) colours the leaves by it, never the flowers, as [in the gardens](plots.md#what-grows). **`tones` says how much**, one number for each of the
three, beside `plants` or `flowers` or `grows`: `undergrowth.json` for the woods, `meadows.json` for the meadows, and `farmland.json` for [the crops](#the-farmland), which have the least, so that a field stays one crop. At 0 all of a kind are alike; the game reads it, so
nothing has to be built.

**What the tones cost** is within what two runs differ: no textures, draws or triangles, and in ms of the GPU before → after (the owner's laptop, 2026-12-31, two runs each before and one or two after, by turns; other work kept some of the cores busy, but no other render ran):

| At | Medium, 1920 × 1080 | The owner's settings, 2560 × 1440 |
| - | - | - |
| in the wheat (`-3035,1519`, `90`) | 6.8 and 6.6 → 7.0 and 6.9 | 15.5 and 15.2 → 15.2 |
| the lupin field (`1276,-3064`, `180`) | 6.7 and 6.7 → 6.8 and 6.7 | 17.8 and 17.5 → 17.4 |
| ferns up to the waist (`-2868,-3072`, `60`) | not measured in this form | 19.5 and 21.6 → 21.6 |

A first form, with random numbers and noises of its own that the shader had to keep, took up to 0.8 ms more on Medium in two runs out of four. So the tone is made from numbers that are needed there anyway.

`each` decides in which grid a kind goes, and all kinds of a grid together have to fit in it; the test says when they don't.

How far they can go, a closed carpet or ferns up to the waist, was tried in #409; [the parts of a forest](#the-parts-of-a-forest) use it. Waist-high ferns need the room of the young ferns, so not
both are dense in one place.

#### What the undergrowth costs

GPU time of a frame before #409 → with all of it (small plants, bushes, saplings and ivy), two runs one after another on the owner's laptop (RTX 5070 Laptop, 2026-12-27, no other render going on):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| the most trees within 115 m (`-1200,-3000`) | 7.4 → 7.4 ms | 20.9 → 20.9 ms |
| the most trees within 60 m (`-125,-1650`) | 7.0 → 6.8 ms | 20.0 → 20.6 ms |
| the path from Mossbrook (`path`) | 6.7 → 6.7 ms | 19.2 → 18.5 ms |
| deep in the wood (`deep`) | 6.9 → 7.1 ms | 19.7 → 19.5 ms |

So it is within what two runs differ, up to 0.7 ms: the GPU's clock was not steady (see [the trees](#what-the-trees-cost)). The small plants by themselves, by turns in one run, took 0 to 0.3 ms on Medium and nothing that could be
measured with the owner's settings. **The extremes** at `deep`, by turns in one run: a closed carpet of bluebells (9,100 drawn) 6.8 → 8.4 ms and 18.9 → 21.0 ms; ferns up to the waist everywhere took no more time than none.

[`tests/test_undergrowth.gd`](../../tests/test_undergrowth.gd) has a small wood of its own, with a glade, a road, settlements and the sea; where plants stand it sees only with a display (`xvfb-run`, without `--headless`).

### Dead wood and boulders

Fallen trees, stumps, branches, exposed roots and mossy stones lie in the woods (#400): some 39,500 pieces in the Elderwood. They are placed with [the trees](#the-trees), by `tools/worldgen/build_trees.py`, and what they look like is in
[Trees and foliage](trees-and-foliage.md#dead-wood-and-boulders).

**They lie in sets, so that each place has a reason**: a tree that the storm threw over has its root plate and a branch or two beside it, a tree that broke is its snag with the trunk beside it, and a large boulder has smaller ones round it.
[`fallen.json`](../../data/world/fallen.json) has the sets. How many there are is up to [the part of the forest](#the-parts-of-a-forest) and [the kind of glade](#the-glades), in `forests.json`, so **the next forest needs only
`"fallen"` there**: a set with a number, which is how many to a hectare, in a glade how many in one, and for a set that goes by the old trees the share of those that have it. What a part doesn't name doesn't lie in it.

| Set | What it is | Most in |
| - | - | - |
| `uprooted` | a whole tree with its root plate | the bramble wilderness; and one in each windfall glade |
| `snapped` | a snag, the trunk beside it, branches | the bramble wilderness, the birch heights |
| `old_logs` | lengths of old trunk with moss | the bramble wilderness, the wet hollows |
| `stumps` | broken off low, long ago | the hazel thicket, the bluebell wood |
| `rocks`, `stones` | a large boulder with others round it; a few small ones | the wet hollows, the ancient heart, the birch heights, the dry knolls |
| `crags` | one boulder as large as a small house, 3 to 5 m high and up to 10 m long: 28 in all | the wet hollows, the ancient heart; a few on the heights and as a landmark in a glade |
| `boughs` | fresh branches under an old tree | everywhere, few in the beech halls |
| `roots` | roots over the ground, at the foot of an old tree | the ancient heart, the beech halls |
| `sawn` | stumps with a flat cut, and here and there a log (#410) | the felled ground of the Brookwood, and [round the settlements](#the-land-round-a-settlement) |
| `stacks` | cordwood between two stakes (#410) | the felled ground, the coppices, and [round the settlements](#the-land-round-a-settlement) |
| `fir_uprooted`, `fir_hung`, `fir_snapped` | a fir with its root plate, one that broke and hangs on its stump, a snag with a length of trunk (#411) | the windfall of the Northfirs; the gaps that a storm made |
| `fir_logs`, `fir_boughs` | old lengths of trunk with moss; branches | the windfall, the dark firs |
| `fir_sawn`, `log_stacks` | stumps with a flat cut; a pile of trunks, with a pole or two beside it | the felled ground round Larchwick, the yards of the woodcutters |
| `mossy` | a boulder with others round it, as `rocks`, but with more moss; laid `last`, so that nothing else moved for it (#417) | the dark firs of the Northfirs; a few on the beech slopes of the Brookwood |
| `fallen_giant` | 34 m of a giant, onto which one steps at its far end, and walks up (#412) | six glades of the Gloamwood, by hand |
| `giant_logs`, `giant_boughs` | what broke off a giant, with moss | the giants' halls, the fern sea |
| `duskleaf_down`, `duskleaf_logs` | an uprooted duskleaf; logs and branches | the duskleaf wood |
| `alders_down`, `alder_logs` | a snag with its trunk before it; logs | the alder swamp, the black pools |

Of each set the file says:

| Setting | What it says |
| - | - |
| `by` | `land` (the default), or `old_trees`: then it lies `at` so many metres from the middle of one. With `fits` it is a part of that tree, and as large as the number for its species says |
| `likes`, `patches` | by which [causes](#the-land-decides) there is more, and how wide its patches are, on which share of the land, and how many lie outside them |
| `lies` | `storm`: all over the forest about the same way, which `storm` sets (degrees from east over south, and how much that differs). `across` the slope, as what rolled and stayed. Or `any` |
| `over` | in a glade: how many metres of a piece that lies as the `storm` threw it are before the glade's middle: 5, and 15 of a giant (#412) |
| `moss` | the least and the most, 0 to 1. A damp place and a north slope have more |
| `moves` | up to how many metres from where the chance puts it a set of the land looks for room: 3, but 14 for the huge boulders, for which there is a gap between the trees only here and there |
| `last` | it is laid when [the hollow trees](#hollow-trees) are settled, and keeps clear of the way to their openings: so for the huge boulders nothing else moved, and only two saplings gave way |
| `pieces` | one after another: the `kinds` with how common each is, `kin` (of the family of the old trees there, where it can be), how many (`count`), how far from the first (`at`), and the `size` |

And of each of the `kinds`, which are the assets: how far it reaches along (`long`) and to both sides (`wide`), whether it is `loose` (one steps over it) or `stands`, how uneven the ground under it may be (`even`, 0.24 m unless it says otherwise), and how `high` it is against its size.

- **There is always a way past** ([`fallen.py`](../../tools/worldgen/fallen.py)): between a solid piece and a trunk or another set there is over a metre, or no gap at all. A set is tried in ten ways, and left out where it has no room. So in dense wood
  there are fewer than the number asks for: in the hazel thicket only one stump in six finds a place.
- **It lies on the ground**: a trunk leans as the land under it does, and doesn't lie where that is uneven by more than 24 cm, or steeper than 27°. A fallen fir, 15 m long, may lie over 50 cm, and a giant, 34 m long, over 90. None lies where no tree may stand: water, roads, settlements, caves.
- **The trees stay as they are**, but brambles and saplings right where a piece lies give way: 5,600 of 314,400 in the Elderwood. The small plants leave the place under it free (`GrassMap.gathers`).
- **The same seed lays the same**, and a new set at the end of the file leaves the sets before it where they are.

**In the game** [`FallenField`](../../scripts/world/fallen_field.gd), a part of `TreeField`, draws them as the trees are, on the GPU, in three levels of detail. A piece shrinks away with its distance: on Medium a stone of a metre is gone after some
50 m, and a trunk after some 200. "Model detail" sets that, and how many branches and roots there are (half on Low). What is solid is there on any setting, within 16 m of the player.

**One stands on what one sees.** A boulder, a stump and an old log are solid as their nearest mesh is, triangle for triangle. At first each had one convex shape round a coarse copy of 260 triangles, of which one had lost a quarter of its height: the owner sank
into some mossy rocks, on the largest by up to a metre. Trunks and thick branches have a row of convex shapes along them, as thick as the bark is between its ridges and its cracks. All pieces of a kind share their shapes, each in its own size.

**What they cost**: GPU time of a frame without → with them, by turns in one run, on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render going on, but a virtual machine of another project):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| the most trees near by (`-1030,-985`, the view `dense`) | 5.3 → 5.5 ms | 15.6 → 15.5 ms |
| the ancient heart, with the most of these pieces (`-1166,-1166`) | 5.1 → 5.1 ms | 14.7 → 14.6 ms |
| the bramble wilderness (`-2514,-1640`) | 6.0 → 5.7 ms | 17.5 → 16.3 ms |

So it is nothing that can be told from what two turns differ (see [the trees](#what-the-trees-cost)): some 150 of them are drawn at a time.

**To look at them**, with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`: a snag with its trunk, and an uprooted oak behind it, in the bramble wilderness `60,-1655` (`--look 345`), two great trunks there
`-2514,-1640` (240), a fallen oak in the ancient heart `-1166,-1166` (225), a beech in the halls `-799,-2742` (255), and a boulder in a wet hollow `163,-1614` (315). A huge boulder stands in the ancient heart `-1326,-965` (6), and one in a meadow `-2693,-3061` (0).

[`tests/assets/test_worldgen_trees_fallen.gd`](../../tests/assets/test_worldgen_trees_fallen.gd) lays them on its small ground: the same seed gives the same, there is room beside each, and they go by the parts and the glades.
[`tests/test_fallen_field.gd`](../../tests/test_fallen_field.gd) runs into a trunk and a boulder, and between them, and
[`tests/test_fallen_solid.gd`](../../tests/test_fallen_solid.gd) has the player stand on every solid kind, as small and as large as it is laid, and run at the huge ones and away again.

### The rocks

Rocks lie outside the forests that have trees (#417), some 810,000 of them, from stones of a hand to blocks as large as a house, so that one can tell by them where one is. What they look like is in [Trees and foliage](trees-and-foliage.md#rocks).

```sh
tools/worldgen/build_rocks.py    # after build_ground.py and build_trees.py: about 100 s
tools/worldgen/check_rocks.py    # looks at every one of them, and counts them by region
```

They keep clear of the roads, the water, the settlements and the forests that have trees, so run it again when one of those changes.

**They go by region, and each region has parts of its own character**, some hundreds of metres wide, so that a region is not the same everywhere. [`rocks.json`](../../data/world/rocks.json) has them all:

| Region | Its rock | Its parts |
| - | - | - |
| Frostspine | grey granite, with snow on it where that lies | fields of blocks, falls below the cliffs, tors on the rises, spires, and lone boulders |
| Western Crags | the same, mossier | blocks that split as in a quarry, tors, slopes of boulders, and pasture with a few |
| Tarnhold and the Slate River | dark slate, whose plates and ribs all point one way | scree of plates, a "graveyard" of standing plates, ribs with now and then a needle, and hardly any |
| Ironback | rusty ironstone in level beds | red falls, ledges with bands, knobs, buttes, and hardly any |
| Ochre Waste | striped sandstone, with sand against its foot | gardens of hoodoos, yardangs along the wind, low domes, and much open sand |
| Rocky coasts (where the ground is rock by the sea, mostly in the north-west) | black, wet, with weed below the tide | stacks in the sea, beaches of round boulders, tilted ledges, and quiet stretches |

- **Open land that only has parts**, as [the Ochre Waste](#the-ochre-waste), keeps its rocks. **A forest with trees has its own**, from `"fallen"` in `forests.json` ([Dead wood and boulders](#dead-wood-and-boulders)): `build_rocks.py` leaves it out. So when a wood gets its trees, give it `"fallen"` there, and run `build_rocks.py` again. Leave its region in
  `rocks.json`, as that of the Brookwood, the Northfirs, the Gloamwood and the Southwood is: the highest number of a set in any region sets how close its places lie everywhere, so without it the rocks of other regions would move.
- **One region goes over into the next** (#440): a set goes by the region of a place up to 45 m from it. By the water a region ends at its edge.
- **They lie in sets, so that each place has a reason**: a large block with what broke off it, plates that lean one way, a tower among its own rubble. Of what fell, the pieces lie down the slope from the first, the small ones farthest. A set says how it `lies`
  (`any`, `down` the slope, or the `way` of its region), by which [causes](#the-land-decides) there is more (`likes`), its `patches`, and its `pieces`, as for the dead wood; the number of a set in a part is how many to a hectare.
- **Each sits in the ground**: it is let down until no side of its foot is above it, and leans partly as the ground does. Where that takes half of it, or the ground is steeper than 47°, none lies.
- **There is a way past**: between two solid ones there is room for a player, or they touch.
- **None lies** on a road, in water (but for those of the coast), in a settlement or before a cave. What `check_rocks.py` finds of that on the whole continent is an error.
- **The same seed lays the same.** The continent is laid in pieces of 1 km at once, and where two meet, a set of the one gives way to a set of the other.

**In the game** [`RockField`](../../scripts/world/rock_field.gd), a kind of `FallenField`, draws them, on the GPU, in three levels of detail. Far away they lie on the ground as it is drawn, [as the trees do](#in-the-game). A rock of a metre is gone after some 100 m on Medium, shrinking away, a block as large as a house after 600 m, and an arch after 2.8 km.
What is lower than 16 cm is not solid: one steps over it. The others are solid as they are seen, on any setting; the small ones within 7 m.

**What they cost**: GPU time of a frame without → with them, by turns in one run, where the most lie, on the owner's laptop (RTX 5070 Laptop, 2026-12-28; no other render at the start, and work on the processor beside it):

| At | Medium, 1920 × 1080 | The owner's settings, 2560 × 1440 |
| - | - | - |
| a slope of the Western Crags (`-4320,-800`) | 6.8 → 6.8 ms | 24.1 → 24.2 ms |
| a red fall in the Ironback (`5216,-224`) | 9.6 → 9.6 ms | 28.2 → 28.5 ms |
| the foot of the Frostspine, over a valley full of them (`352,-3808`) | 6.0 → 7.4 ms | 20.2 → 21.2 ms |

Some 400 of them are drawn at a time. They take 0.4 s when the game starts, and 42 MB on disk.

#### The landmarks

Eleven rocks are put down by hand (`"landmarks"` in `rocks.json`), where they show from afar; nothing else lies within 40 m of them, or 8 m on the coast. In [the walk](#a-walk-on-the-continent) each is a place, in the list and by its id: `--at sun_gate`.

| Landmark | Where |
| - | - |
| The Sun Gate, `sun_gate` | an arch in the Ochre Waste |
| The Idle Stone, `idle_stone` | a boulder on a thin neck, farther east in the desert |
| The Rust Gate, `rust_gate` | an arch on the ridge where the Ironback ends in sand |
| The Giant's Door, `giants_door` | a granite arch before the woods, not far from the road at Mossgill |
| The Nodding Stone, `nodding_stone` | a balancing boulder in the pastures below the Western Crags |
| The King's Cairn, `kings_cairn` | a tor of 12 m on a hill by the road, south of the Frostspine |
| The Slate Finger, `slate_finger` | a needle at Tarnhold |
| The Slate Sail, `slate_sail` | another on the edge above the Slate River |
| The Fell Arch, `fell_arch` | in the surf of the north coast |
| The Old Sailor and the Sailor's Wife, `old_sailor`, `sailors_wife` | two stacks before the west coast |

#### To look at the rocks and to test them

With `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`, or `--at` and a landmark:

| Rocks | At |
| - | - |
| granite | tors by the Elderwood `1231,-3249` (260); spires `1803,-3197` (20); a fall `-4166,-5340` (240); the Western Crags `-5537,-209` (180) |
| slate | Tarnhold `-2088,-3977` (80); standing plates by the Slate River `6373,-1844` (140) |
| ironstone | ledges and a fall `4617,2319` (200); buttes `5404,-1410` (60) |
| sandstone | hoodoos `4725,4072` (200); yardangs `3358,5217` (0) |
| coast | ledges and stacks `-5868,-4656` (40) |
| mossy | the Gloamwood `-4273,-2263` (215); the Northfirs, on a slope of the dark firs `3422,-5671` (345); the Brookwood, on a beech slope `-2565,1228` (150) |

`tools/render_forest.gd` films and measures them (`--view X,Z,DEGREES`, `--time 1 --rocks 0`).

[`tests/test_rocks_solid.gd`](../../tests/test_rocks_solid.gd) has the real player stand on every kind, as small and as large as it is laid, and walk against the large ones; [`tests/test_rock_field.gd`](../../tests/test_rock_field.gd) the rest of the game's side;
and [`tests/assets/test_worldgen_rocks.gd`](../../tests/assets/test_worldgen_rocks.gd) lays them on a small ground.

### Mushrooms, crystals and ice

What one comes upon now and then (#419): small mushrooms in troops and in rings, brackets on trunks, mushrooms as large as a tree, crystals that glow, and ice. How they are made is in
[Trees and foliage](trees-and-foliage.md#mushrooms-crystals-and-ice).

```sh
tools/worldgen/build_wonders.py    # after build_trees.py and build_rocks.py: about a minute
tools/worldgen/check_wonders.py    # looks at every one of them, and counts them by region
```

Run it again when the trees or the rocks change: brackets grow on the trunks.

**[`wonders.json`](../../data/world/wonders.json) says which there are, where and how many**, in the way that `rocks.json` does for [the rocks](#the-rocks), by the same code (`rocks.py`). So they lie in sets too, sit in the ground, and keep away from roads,
water, settlements and caves. What is different:

- **They stand between what is there** and move none of it: a small one up to a trunk or a stone, a large one with room round it, and none before a hollow tree.
- **A region can be a `"forest"`**: then its parts are [those that the forest has](#the-parts-of-a-forest), `"glade_<kind>"` or `"glade_*"` are its glades, `"by_<kind>"` is the edge of such a glade, 7 m wide, and `"*"` is every other part. **While a forest has no trees there is nothing of it**: run `build_wonders.py` again after
  `build_trees.py`. The walk says so when they are of other trees.
- **A forest reaches past its outline**, the Southwood by up to 500 m on its shore, so the `"area"` of that region has lines along its edges beside the outline, and its part `"*"` is empty: nothing of it stands in the open land.
- **At the foot of giants** (`"foot"`), and of the lantern oaks: up to 3.4 m from the roots of the trees that the region names under `"feet"`. Their roots reach 2 to 11 m, each way another distance, so Godot measures them on the mesh; the same for the trunk of a fallen giant, which is not straight.
- **Nothing stands in black water that is [drawn on the ground](#the-parts-of-a-forest)**: for all else that is ground.
- **A grove that counts as a settlement** keeps them out, unless the region names it under `"grows_in"`, as the Gloamwood does the Rainmother and the Southwood the Lantern Oaks.
- **A set can lie in a `"ring"`**, with nothing in the middle, or be one that `"faces"` down the slope, as a frozen fall does.
- **`"brackets"`** says in each part of a forest on which share of the old trees there are some, on 1.6 times as many of the fallen trunks and stumps, and how many of them glow. Only the mesh of a tree says where its bark is, so Godot looks for that (`place_on_wood.gd`). A forest can have several of these, and
  one with `"top"` grows on top of what fell: rows of glowcaps along the fallen giants.
- **The highest number of a set in any part sets how close its places lie everywhere.** So a forest that needs more of a set than any other has gets one of its own, at the end of the list; then nothing moves elsewhere.
- **`"places"`** are put there by hand, and in the walk's list.

| Where | What |
| - | - |
| Elderwood | each part has its own: chanterelles and boletes in the beech halls, violet caps among the bluebells, redcaps under the birches, glowcaps in the wet hollows and in the ancient heart, which has ember-crystal too; rings mostly in the glades |
| Brookwood | redcaps, boletes, violet caps and chanterelles everywhere, with now and then a young russet; rings of redcaps in the glades |
| Gloamwood | the most that glows: bells and mushrooms in tiers, glowcaps and bonnets at the foot of the giants; the same round the black pools and the Rainmother's grove; rows of glowcaps on the fallen giants; brackets on giants, duskleaves, alders and willows, most of which glow; some mere crystal, most in the swamp and by the pools; rings in the glades |
| Southwood | few, and each part its own: boletes, chanterelles and now and then a redcap in the oak park; violet caps in the wine wood, with rings in its lawns; the most in the beech hollow, chanterelles, bonnets, some glowcaps and mushrooms in tiers, and the only brackets that glow; a rare ring in the flower meadows; a few boletes and sun crystal on the pine shore; glowcaps at the feet of the lantern oaks, but nothing on the lawn in their middle |
| Northfirs | redcaps, boletes and bonnets, brackets on the firs, larches and pines, a few glowcaps, and hardly any frost crystal |
| Moss Fens | glowcaps, and bells that glow |
| Frostspine, where snow lies | blue ice, spires, hanging ice or frost crystals, each in parts of its own, and hardly any in between |
| Ironback | sun crystal, and ember-crystal in veins |
| Western Crags | amethyst |
| the Trial Cave | ember-crystal and amethyst on its floor (`"crystals"` in `caves.json`) |

**In the game** [`WonderField`](../../scripts/world/wonder_field.gd), a kind of `RockField`, draws them. The large ones are solid as they are seen; one walks through the small mushrooms and the brackets. No grass grows where they would be hidden by it. All of them are
there on any setting: a ring with gaps is none.

**At night** what glows shines brighter, with a shine round it that shows from farther than it does itself, and it is drawn three times as far away as something else of its size. The nearest light the ground round them too: at most 2, 3, 5 or 6 lights at once, on
Low to Ultra, without shadows, within 42 m; what stands together shares one, and a light goes out before it comes up somewhere else. Those of [the trees that glow](trees-and-foliage.md#the-trees-of-the-southwood) come beside them: 2 on Low, 6 above.

**What they cost**: GPU time of a frame without → with them, by turns in one run, at night, when they shine, on the owner's laptop (RTX 5070 Laptop, 2026-12-28; no other render at the start, and work on the processor beside it):

| At | Medium, 1920 × 1080 | The owner's settings, 2560 × 1440 |
| - | - | - |
| the Lantern Bells (`-1318,-3444`) | 8.3 → 8.6 ms | 25.5 → 25.9 ms |
| a wet part of the Elderwood, where the most stand that glow (`-1504,-1020`) | 8.3 → 8.3 ms | 21.1 → 21.1 ms |
| the Fen Lanterns (`-92,6262`) | 6.6 → 6.7 ms | 17.7 → 17.8 ms |

By day it is less than 0.1 ms on Medium. They take 1.6 MB on disk.

#### To look at them and to test them

With `godot --path . scenes/debug/world_walk.tscn -- --at PLACE` for those that were put there by hand; `--hour 0.5` makes it night, and `--no-wonders` leaves all of them out:

| Place | What |
| - | - |
| `russet_court`, The Russet Court | russets as large as trees in a glade of the Elderwood |
| `lantern_bells`, The Lantern Bells | bells that glow, by a wet hollow in the north of the Elderwood; best at night |
| `old_tables`, The Old Tables | mushrooms in tiers, near the Old Grove |
| `fen_lanterns`, The Fen Lanterns | bells in the open Moss Fens; best at night |
| `ember_hearth`, The Ember Hearth | ember-crystal by the Hollowheart; best at night |
| `cave_embers`, The Embers by the Trial Cave | a cluster before that cave |
| `winter_porch`, The Winter Porch | a ledge with hanging ice, in the Snow Cup |
| `frost_crown`, The Frost Crown | frost crystals, in the Snow Cup |

`tools/render_forest.gd` films and measures them (`--view X,Z,DEGREES`, `--hour 0.5`, `--time 1 --wonders 0`).

[`tests/test_wonders_solid.gd`](../../tests/test_wonders_solid.gd) has the real player stand on every large kind, as small and as large as it is there, and walk against it; [`tests/test_wonder_field.gd`](../../tests/test_wonder_field.gd) the rest of the game's side;
and [`tests/assets/test_worldgen_wonders.gd`](../../tests/assets/test_worldgen_wonders.gd) places them on a small ground with a wood.

### The Ochre Waste

What grows and stands in the desert (#415): cacti, date palms, thorn trees, glassthorns, bushes, flowers, termite mounds, bones and dead wood. What they are is in [Trees and foliage](trees-and-foliage.md#cacti-and-other-plants-of-the-desert), and what each part is like in
[The nature of the continent](nature.md#the-parts-of-the-ochre-waste). Nothing new places them:

- **The desert is a forest without trees** in [`forests.json`](../../data/world/forests.json), `ochre_waste`: `"layers": []`, an `area`, and [parts](#the-parts-of-a-forest) and [glades](#the-glades), which paint the ground and say where what lies.
  `build_trees.py` makes its parts and places no tree in it, and [the rocks](#the-rocks) lie there as before.
- **All that stands there is of [`wonders.json`](../../data/world/wonders.json)**, in sets for each part, the palms and the thorn trees too: they are far between, and with the wonders each has its own place and size, and is as solid as it is seen.
  They are seen from up to 1.7 times as far as a stone of their size (`SEEN_FARTHER` in [`WonderField`](../../scripts/world/wonder_field.gd)), because a cactus that stands alone is what one walks to.

What this needed of the settings:

| Setting | What it says |
| - | - |
| `"over": true`, of a region | it lies over the other regions, with sets of its own only. The crystals of the Ironback go on into the desert, and none of them moved. What it lays keeps away from theirs |
| `"seed"`, of a set or a place | its draws hang on this number and not on how many there are before it, so sets can be added in any order. Give each new one its own |
| `"needs"`, of a set | on which land alone it lies, as a region has it: the cacti only on sand, `{"sandy": [0.3, 0.6]}`, since the desert goes over into grass at its edge |
| `"cover"`, of a place | what lies against the foot of its pieces: `"snowy"` when it isn't said |
| `"why"`, of a place | a line of its story, for who writes or tells about it; it goes into `wonders.json` of the built world too (#459) |
| `"lies": [x, z, look]`, of a place | then its `"from"` and the `"at"` of its pieces are metres to the right and ahead of there, for who looks that way, and `"way"` turns from that too. So one can lay out a garden and then turn and shift all of it (#450) |

The region names the Wadi Garden under `"grows_in"`, as [the Gloamwood](#mushrooms-crystals-and-ice) does its grove. A part or a glade of it has `"stones"` of -0.25 at the least: from -0.3 on, black water stands there.

**What was there stays**: no rock, no tree and none of the other wonders moved when the desert got its plants (compared one by one, 2026-12-28).

**It stays a desert**: from any place on it (looked at every 60 m) there is something higher than a man to walk to, half of the time within some 20 to 40 m, and a cactus of 8 m shows from some 700 m; but on the open dunes there is hardly a bush, and the rocks are nearly all that one meets.

**Five places are put there by hand**, by name in [the walk](#a-walk-on-the-continent):

| Place | What |
| - | - |
| `long_rest`, The Long Rest | the ribs and the skull of something 24 m long, on the bone plain east of Sandglass |
| `old_sentinel`, The Old Sentinel | a cactus of 12 m, at the edge of the dunes south-east of Hare Wells |
| `amber_queen`, The Amber Queen | a glassthorn of 8 m, among small ones; best in the evening |
| `nine_towers`, The Nine Towers | termite mounds of up to 9 m, west of Green Shelf |
| `sleeping_coil`, The Sleeping Coil | a coil cactus of 6 m, with young ones, on the stony flats |

**What mages made** stands there by hand too (#459), as places of the same file ([what they are](trees-and-foliage.md#the-water-trees-and-the-burning-bush)). The seven water trees by the roads are where it is farthest to water, 260 to 530 m, some 8 m from the road with their tap towards it:

| Place | What | Where |
| - | - | - |
| `first_water`, The First Water | with a bucket | north of Dustgate, where the road comes out of the hills |
| `mule_trough`, The Mule Trough | with a trough | east of Dustgate |
| `old_mends`, Old Mends | mended | at the fork in the middle of the Waste |
| `slow_tap`, The Slow Tap | with a bucket | on the way to Drumsand |
| `lean_water`, The Lean Water | mended | on the way to Green Shelf |
| `caravan_trough`, The Caravan Trough | with a trough | north-east of Sandglass, on the way to Copperhithe |
| `copper_road_tap`, The Smith's Tap | with a bucket | farther along that way, east of Cinder Camp |
| `untapped_tree`, The Untapped One | without a tap | 440 m from any road, north of Sandglass |
| `burning_bush`, The Fire That Was Left On | the bush that burns | on a rise between Hare Wells and Long Shadow, 230 m from the nearest road. The ground hides it from only four in ten places on the roads within 1.5 km |

Three more are the last piece of a garden: at Dustgate, Hare Wells and Cinder Camp. For all of these a dozen flowers and tufts of grass went, and nothing else moved.

**What it costs**: GPU time of a frame without → with all wonders, by turns in one run, on the owner's laptop (RTX 5070 Laptop, 2026-12-28; no other render at the start, and work on the processor beside it):

| At | Medium, 1920 × 1080 | The owner's settings, 2560 × 1440 |
| - | - | - |
| the Wadi Garden, where the most stands (`4130,3010`) | 6.6 → 7.3 ms | 20.9 → 21.9 ms |
| a cactus garden (`3000,3330`) | 6.6 → 7.3 ms | 19.1 → 19.9 ms |
| the glassthorn grove of the Amber Queen (`4128,4950`) | 6.0 → 6.7 ms | 17.4 → 18.6 ms |
| thorn scrub (`4960,5040`) | 5.0 → 5.8 ms | 15.4 → 16.3 ms |
| close by the burning bush at night, `--hour 22` (`3161.5,4164.5`, 20; 2026-12-30) | 5.7 → 6.4 ms | 18.2 → 20.5 ms |
| the same by day | 5.1 → 6.2 ms | 17.7 → 19.9 ms |
| close by a water tree (`2413,3316`, 108; 2026-12-30) | 4.7 → 4.8 ms | 17.0 → 17.3 ms |

#### The gardens by the water

The water is why people live in the desert, and here one sees that they use it (#450): each of the nine settlements that has [its own water](#the-small-lakes) keeps a few beds there. They are places of `wonders.json` that `"lies"` somewhere, all with `"garden"` in their
id and by name in [the walk](#a-walk-on-the-continent); what they are made of is in [Trees and foliage](trees-and-foliage.md#the-gardens-of-the-desert).

| Place | Settlement | What |
| - | - | - |
| `sandglass_garden`, The Glass Beds | Sandglass | the largest: a sweep that fills a ditch, seedlings under glass, greens, onions, a fig |
| `dustgate_garden`, The Muleteers' Plots | Dustgate | a sweep and a ditch, onions, beans and greens, a pomegranate, and jars for who travels on |
| `hare_wells_garden`, The Hares' Bed | Hare Wells | melons and herbs, watered from jars: there is little water |
| `long_shadow_garden`, The Salt Gatherers' Plots | Long Shadow | two fallow beds and a pomegranate, for who comes back |
| `drumsand_garden`, The Feast Melons | Drumsand | three round beds of melons and a pomegranate |
| `spoon_bend_garden`, The Spoon Beds | Spoon Bend | a short ditch, beans, greens and herbs, under spoons against the birds |
| `green_shelf_garden`, The Left Melons | Green Shelf | melons that go on by themselves, a fallow bed, a fig, and the spoons that were left |
| `cinder_camp_garden`, The Shade Rows | Cinder Camp | two rows of beans on poles by a short ditch, and a large fig |
| `wadi_garden_beds`, The Fey Beds | the Wadi Garden | small beds in a ring round a pomegranate, of a size for the fey |

- **Within the circle of the `water`**, which houses keep off, on its edge towards them: so the gardens can stay when the houses come. At Dustgate that side is too steep, and at Green Shelf lower than the pool, so there they lie at the end of it.
- **Water runs along the shore and not up from it**: a ditch lies level, and somebody lifts the water into its head, with a sweep or a jar.
- **Few and small**: 3 to 13 pieces in some 12 by 8 m. The land behind the beds is left open. Three have a [water tree](#the-ochre-waste) beside them (#459).

**What it costs**: hardly anything. Measured as above (2026-12-29), without → with all wonders, which are the palms and flowers of the oasis too:

| At | Medium, 1920 × 1080 | The owner's settings, 2560 × 1440 |
| - | - | - |
| the start of the Glass Beds | 4.5 → 4.3 ms | 15.6 → 16.2 ms |
| close by its beds (`4497.5,3676.6`, 120) | 6.3 → 6.1 ms | 21.4 → 21.5 ms |
| the Fey Beds | 7.7 → 8.5 ms | 25.4 → 27.1 ms |

#### To look at the Ochre Waste and to test it

`godot --path . scenes/debug/world_walk.tscn -- --at 4000,3300 --look 260`, and then straight on for 1.5 km, goes through all seven parts: the green banks of the Wadi, a stony flat (after 120 m), a bone plain (210), open dunes (360), a cactus garden (780), a glassthorn grove
(1,020) and thorn scrub (1,070). Each at its best:

| Part | At |
| - | - |
| open dunes | `5000,4300` (`--look 40`) |
| cactus garden | `3000,3330` (350) |
| stony flats | `4596,4905` (240) |
| green banks | the Glasswater `4354,3735` (300) |
| bone plain | `5128,4768` (168) |
| thorn scrub | `5330,3460` (300) |
| glassthorn grove | `4128,4950` (340); against the sun with `--at 4152,4922 --look 262 --hour 17.5` |
| the Wadi Garden | `4130,3010` (60) |
| a seep | `4947,5030` (0) |
| a water tree | `5054,3276` (116) |
| the burning bush | `3160.9,4166.5` (20), with `--hour 22`; from afar `2887,3941` (128) |

[`tests/test_wonders_solid.gd`](../../tests/test_wonders_solid.gd) has the real player stand on every cactus, trunk, mound and bone and walk against it, [`tests/test_gardens_solid.gd`](../../tests/test_gardens_solid.gd) does so with all that is in the gardens, and walks over their beds, [`tests/test_wonder_field.gd`](../../tests/test_wonder_field.gd) walks through a tuft and against a column, and
[`tests/assets/test_worldgen_wonders.gd`](../../tests/assets/test_worldgen_wonders.gd) lays a region over another on a small ground, in the parts of open land without trees.

### The guard trees

[Guard trees](trees-and-foliage.md#the-guard-trees) (#460) stand where something is worth guarding, thirteen on the whole continent, each put there by hand in [`data/world/guard_trees.json`](../../data/world/guard_trees.json):

| Id and name | What it guards | Shape | Where | Strikes |
| - | - | - | - | - |
| `guard_old_tables`, The Table Warden | the giant mushrooms of the Old Tables | b | `-1282,-887` | 7.0 m |
| `guard_russet_court`, The Doorman | the ring of the Russet Court | a | `-1336,-2500` | 7.6 m |
| `guard_ember_hearth`, Cold Hands | the Ember Hearth | b | `-2256,-2153` | 6.7 m |
| `guard_old_way_in`, The One Who Waits | the gatetree of the Old Way In | c | `-1266,-2342` | 8.3 m |
| `guard_giants_door_left`, Knock | the Giant's Door | c | `-828,-3531` | 8.5 m |
| `guard_giants_door_right`, Knock Again | the Giant's Door | a | `-858,-3546` | 8.2 m |
| `guard_thimble_dell`, The Dell's Thumb | the way into Thimble Dell | a | `-1898,976` | 7.4 m |
| `guard_tinkle_copse`, The Fifth Farmer | Tinkle Copse, from the west | b | `2746,518` | 7.6 m |
| `guard_heron_ring`, The Ferryman's Mistake | Heron Ring, from the north-west | c | `-892,6523` | 7.9 m |
| `guard_first_lamp`, The Lamplighter's Friend | the First Lamp, from the south | a | `900,5324` | 7.8 m |
| `guard_rainmother`, The Umbrella | the Rainmother | c | `-5322,-1429` | 8.3 m |
| `guard_last_listener`, The Collector | the Last Listener and its coins | b | `-1588,-3402` | 7.0 m |
| `guard_nodding_stone`, The Other Opinion | the Nodding Stone | a | `-3909,90` | 7.2 m |

Each is a place [in the walk](#a-walk-on-the-continent) by that id: one then stands 9 m outside its ring.

- **The file** says of each its `id`, `name` and `why` (a line of its story), what it `guards`, its `kind`, its `size`, and where it `lies`: x, z and the way in which one looks who comes for what it guards. `litter` is what lies in every ring, with `at` as shares of the reach.
- **[`guards.py`](../../tools/worldgen/guards.py) reads it**, for three builders. `build_wonders.py` puts them down, as places of the wonders. `build_regions.py` paints the ring as bare, dry earth, with a ragged edge. `build_meadows.py` keeps the bushes out. After a change to the file, run those three, in the order regions, wonders, meadows.
- **The whole ring has to be free** of trees, rocks, dead wood, roads, water and settlements, and the ground there about level. Where it isn't, `build_wonders.py` prints `NO ROOM` and leaves that tree out, and `check_wonders.py` fails. Its ring is painted even so.
- **The game knows** from `wonders.json` of the built world, under `landmarks`, where each stands, what it `guards` and how far it `strikes`; in play each is a `GuardTree` in `WonderField.guards`, with that reach.

**No tree and no rock had to go for them**: they stand where the ring was free of those, and of the wonders that were there. In a ring no bush or tuft of grass grows any more.

**What it costs** to stand under one while it strikes, with the dust of two blows in the air: GPU time of a frame without → with the tree and its dust, by turns, on the owner's laptop (RTX 5070 Laptop, 2026-12-30). Other work kept the processor busy, so the GPU was at work for only a part of the time and these are not exact:

| At | Medium, 1920 × 1080 | The owner's settings, 2560 × 1440 |
| - | - | - |
| `guard_rainmother`, in the Gloamwood | 8.4 → 7.9 ms | 25.4 → 24.6 ms |
| `guard_ember_hearth`, in the Elderwood | 7.4 → 7.3 ms | not measured |

So a limb hides more than it costs. In [the small scene](trees-and-foliage.md#to-look-at-one-by-day-and-at-night), where it hides nothing, the tree takes 0.2 ms and the dust 0.3 ms on Medium. Its movement takes about 0.1 ms of the processor, for the one or two that are near.

### The trees by the roads

[Signpost trees and umbrella trees](trees-and-foliage.md#the-trees-by-the-roads) (#463) are put down by `build_wonders.py`, so it runs again after a change to the roads or to the settlements, and `build_meadows.py` after it: no bush grows within 3.2 m of a signpost, or under the roof of an umbrella tree.

**A signpost tree at every fork** where three roads or more meet, a deer path not counted: sixty, with 209 names. [`signposts.py`](../../tools/worldgen/signposts.py) works out where each stands and what it says:

- **None of the names is written down.** They follow from the built roads and the layout: along each road the nearest city, town or camp to which that road is the best way, and along the main roads the next city too, up to five.
- **It stands** beside the roads, 1.5 to 11 m from the middle of the fork, clear of trunks, rocks, water and the lamp trees. Where there is no room the build prints `NO ROOM`, and where a road leads nowhere that another one doesn't `NO NAME` (one road each at `fork_22`, `fork_64` and `fork_65`).
- **It tells the truth**: `check_wonders.py` works out anew, from the roads alone, whether each branch points along a road and whether that road goes to what it says, by a way that is at most a quarter longer than the best one. It fails when one lies.

**By hand** they are pieces of a place in [`wonders.json`](../../data/world/wonders.json), as all others:

| Key of the piece | What it is |
| - | - |
| `"signs"`, of a signpost | what it says. `"roads": true` gives it the names of the fork within 20 m of it, whose own tree then stays away; `"arms"` is a list of others, and either can be left out |
| `"says"` and `"points"`, of an arm | the name, and the way it points in degrees from north over east. Nobody checks those: a tree can be wrong, and all its branches can point the same way |
| `"arm"` and `"letters"`, of an arm | if need be the branch, such as `signpost_arm_old`, and how high its capitals are, in metres |
| `"opens"`, of an umbrella tree | `"rain"`, or `"dry"` for one that opens when it doesn't rain |

**The Stubborn Signpost** (`stubborn_signpost`, at `fork_14`) has the three true names of its fork, and points across the fields to Applewick, which burned down long ago.

**The umbrella trees** stand at ten places by the roads, twelve in all:

| Id and name | Where | Trees |
| - | - | - |
| `dripless`, The Dripless Halt | `-85,2462` | b |
| `dry_company`, Dry Company | `1766,355` | b and c |
| `late_opener`, The Late Opener | `1096,-2261` | a |
| `cobblers_rest`, Cobbler's Rest | `2330,-987` | a |
| `mossbrook_roof`, The Halfway Roof | `-1932,-917` | b |
| `heronby_shade`, The Folded One | `-3214,-1110` | a |
| `two_pedlars`, The Two Pedlars | `-5125,994` | c and a |
| `withy_roof`, Withy Roof | `-2973,2457` | b |
| `mule_umbrella`, The Mule's Umbrella | `934,4626` | a |
| `last_dry_spot`, The Last Dry Spot | `1760,5918` | c |

These eleven are places [in the walk](#a-walk-on-the-continent); the signposts at the other forks are not. To look at them in the game:

```sh
godot scenes/world/continent.tscn -- --at=2641,183.5 --look=203 --hour=14                  # the stubborn one
godot scenes/world/continent.tscn -- --at=2968,-1089 --look=190 --hour=14                  # an ordinary one
godot scenes/world/continent.tscn -- --at=2330,-998 --look=181 --hour=14 --weather=rain    # an umbrella tree: it is open when one comes; U changes the weather
godot scenes/world/continent.tscn -- --at=1768,356.5 --look=300 --hour=14 --weather=rain   # under the roof of the first of two
```

**What they cost**: nothing that can be told. GPU time of a frame without → with them, by turns, on the owner's laptop (2026-12-30): one signpost with four names, near by, 9.0 → 8.7 ms on Medium at 1920 × 1080 and 26.7 → 26.6 ms on the owner's settings at 2560 × 1440; two open umbrella trees above one, in the rain, 8.3 → 8.3 ms (the GPU was at work for only half of that time, so this one is not exact) and 26.6 → 26.9 ms. Nothing had to move for them.

### The resting places

Sixteen [resting places](nature.md#plants-of-the-resting-places) (#465) lie by the roads and tracks, each put there by hand in [`data/world/resting_places.json`](../../data/world/resting_places.json); [what stands there](trees-and-foliage.md#the-resting-places) are wonders. Each has a bed bush, a kettle gourd or a weathervane thistle, or two of those, with something to sit on and the ash of a fire:

| Id and name | Where | What it has | To look at it in the game |
| - | - | - | - |
| `dripless_rest`, The Coachmen's Bed | beside `dripless` | bed a, gourd b; log | `--at=-89.1,2467.3 --look=347` |
| `second_opinion`, Second Opinion | beside `late_opener` | thistle b; stumps | `--at=1089.6,-2267.8 --look=96` |
| `cobblers_tea`, The Cobbler's Kettle | beside `cobblers_rest` | gourd a; stone | `--at=2335.8,-992.1 --look=178` |
| `halfway_bed`, Halfway to Bed | beside `mossbrook_roof` | bed b, thistle c; stumps | `--at=-1924.1,-921.9 --look=192` |
| `withy_kettle`, The Patched Kettle | beside `withy_roof` | gourd c; stumps | `--at=-2974.9,2463.3 --look=76` |
| `mules_bed`, The Mule's Bed | beside `mule_umbrella` | bed c; log | `--at=941.6,4628.5 --look=337` |
| `last_warning`, The Last Warning | beside `last_dry_spot` | thistle a, gourd b; stone | `--at=1758.8,5926.4 --look=320` |
| `snowmelt_kettle`, Snowmelt | in the snow, by the path to Underfrost | gourd c; log | `--at=2497.1,-5196.9 --look=320` |
| `saltgarth_watch`, The Saltgarth Watch | by the sea, east of Saltgarth | gourd a, thistle b; stone | `--at=-535.6,-6825.1 --look=28` |
| `five_more_minutes`, Five More Minutes | in the wood between Mossgill and Coldford | bed b; stumps | `--at=704.8,-3433.5 --look=186` |
| `trailside_down`, Trailside Down | by the coast trail west of Evenbough | bed a, thistle a; stone | `--at=-6130.3,-1332.5 --look=312` |
| `gale_and_kettle`, The Gale and Kettle | the east coast road north of Washford | gourd b, thistle c; log | `--at=6518.6,-755.2 --look=116` |
| `the_optimist`, The Optimist | the Ochre Waste, south-west of Sandglass | thistle c; stone | `--at=4141.4,4216.9 --look=180` |
| `tollmans_nap`, The Tollman's Nap | the cobbled road from Barleymoot to Cogwater | bed c, gourd a; stumps | `--at=1588.9,2950.5 --look=148` |
| `lapwing_lodging`, Lapwing Lodging | the poppy fields north of Lapwing Green | bed b, gourd c; log | `--at=-3989.5,3168.9 --look=180` |
| `two_opinions`, The Two Prophets | between Sedgeford and Sedgemouth | thistle a, thistle b; stumps | `--at=-4464.6,5049.1 --look=108` |

Start with `godot scenes/world/continent.tscn --` and what the table says, and if need be `--hour=22` or `--weather=clear`. **U** goes on to the next weather, after clear, wind and mist rain: a thistle then closes, and rings, before the first drops.

- **The file** says of each its `id`, `name` and `why` (a line of its story), where it `lies` (x, z and the way in which one looks who comes from the road), how many metres round that the ground is `trodden`, and its `pieces`, each with its `at`, metres to the right and ahead, and its `way`: 0 has the front of a bed or a gourd towards the road.
- **[`rests.py`](../../tools/worldgen/rests.py) reads it**, for three builders. `build_wonders.py` puts them down. `build_regions.py` paints the trodden ground bare. `build_meadows.py` keeps the bushes out.
- **Where one piece has no room**, between trees, rocks, roads, water and settlements, `build_wonders.py` prints `NO ROOM` and leaves that whole place out, and `check_wonders.py` fails.
- **The game finds them by id**: `WonderField.rest_plant(BedBush.BEGINS, "mules_bed")`, or the nearest with `rest_plants_near()`. The second of a kind at one place has `_2` after its id. The built world lists them under `rests`.
- **A gourd can stand anywhere**: as a piece of a place in `wonders.json` it has the id of that place, and `"boils": "over"` there makes it one that has boiled over for years.

**Nothing had to move or go for them.** **What they cost**: nothing that can be told. GPU time of a frame without → with them, by turns, on the owner's laptop (2026-12-30), at `dripless_rest` with its bush and its gourd: in the bush 9.3 → 8.7 ms on Medium at 1920 × 1080; before it 8.8 → 8.9 ms (the GPU was at work for only half of that time, so this one is not exact), and before it 35.1 → 34.8 ms on the owner's settings at 2560 × 1440 (turns between 30 and 36 ms, because other work ran beside it). In the bush that was not measured on those settings.

### The Nearly Garden

[The garden of a mage and a tinkerer](nature.md#the-nearly-garden) (#466) is one place of `wonders.json`, `nearly_garden`, laid out by hand: some 25 × 18 m, with its gate to the south, at -272, 2064. [What stands in it](trees-and-foliage.md#the-nearly-garden) are wonders. It is in the walk's list (`--at nearly_garden`).

- **One doesn't see it from a main road.** The nearest road, a main one, passes at 320 m, behind a hill. Over the ground alone, without the trees between, the nearest point of one from which any of it is in sight lies 1,660 m away, and there its highest tree is a few pixels.
- **`"says"`** is a key of its pieces that have plates of brass: a list, with a text for each plate, one for a `failed_label` and two for the `failed_gate`, and `\n` for a new line. `build_wonders.py` stops when their number is wrong. Such a piece can stand at any other place too.
- **The game finds its pieces by id**, as those of the resting places: `WonderField.rest_plant(WildHedge.BEGINS, "nearly_garden")`.

```sh
godot scenes/world/continent.tscn -- --at=-272,2079 --look=0 --hour=14        # before the gate; --hour=22 for the lamp
godot scenes/world/continent.tscn -- --at=-271.5,2066 --look=325 --hour=14    # inside: the gourd, the water tree, the hedge
godot scenes/world/continent.tscn -- --at=-266.5,2069.5 --look=95 --hour=14   # under the umbrella tree, before the bed that nobody noticed; U changes the weather
```

**What it costs**: nothing that was measured. GPU time of a frame without → with all wonders in sight, by turns, on the owner's laptop (2026-12-30): before the gate 9.2 → 8.2 ms on Medium at 1920 × 1080 and 25.3 → 25.2 ms on the owner's settings at 2560 × 1440; inside 7.4 → 7.0 ms and 23.8 → 21.4 ms. That it is less with them was not looked into; it may be that they hide some of the leaves and grass behind them.

### Hollow trees

A hollow tree is a hiding spot (#426): for the player who looks into it, and later for what hides there. The Elderwood had 51, all of one shape; the owner expected more, and now it has 236, in five shapes
([what they look like](trees-and-foliage.md#hollow-trees)):

| Shape | Room for | Where | How many |
| - | - | - | - |
| An oak with a high opening (`oak_hollow`) | a person | most parts, and the still glades | 53 |
| A hollow beech (`beech_hollow`) | a person | beech halls, hazel thicket | 38 |
| An oak with a low opening (`oak_hollow_low`) | something small | oakwood, bluebell wood, hazel thicket, wet hollows, the ancient heart | 42 |
| A split trunk, open on two sides (`oak_hollow_split`) | a person | all but the beech halls | 49 |
| A broken, dead trunk, open to the sky (`oak_hollow_broken`) | a person | everywhere, most on the birch heights | 54 |

- **Which trees**: [`hollows.py`](../../tools/worldgen/hollows.py) makes some of the old trees hollow when all else has its place. So no tree and no piece of dead wood moved for them. Each part of the forest says how many
  it has and of which shapes, the most in the ancient heart; the forest says what can become what (`becomes`) and how far a new one is from the next at least (`apart`, 55 m). They spread evenly, and two of one shape are farther
  apart still. An old hollow oak that the layers grew can get another shape, but not one in the middle of [a glade](#the-glades).
- **The Gloamwood** (#412) has 32 hollow giants, half of them broken, each with room for a person.
- **The Southwood** (#413) has 32: 13 lantern oaks, which glow inside too and have room for a person, and oaks and beeches as in the Elderwood.
- **Where the opening looks** is by chance, so now and then away from the path. But there is always a way to it, without a trunk, a boulder or a bank before it, and the ground there is nearly level.
- **Always the same**: the same data gives the same trees and the same ids.

**The list for the game** is `trees.hollows`, a [`HollowTrees`](../../scripts/world/hollow_trees.gd), from `world_build/trees/trees.json`:

- `near(place, reach)` gives those round a place, the nearest first; with `HollowTrees.PERSON` or `HollowTrees.SMALL` after it only those with that much room. `named(id)` gives one, and `all` has all;
- each has its `id` (`elderwood_-1149_-1139`, by its place in metres), its `forest`, `part` and `kind`, the `place` on the ground inside, how `wide` (from the middle) and how `high` it is free there, what it `holds`
  (a person or only something small), and `looks`: the way out of its opening, or of both. `is_open_to(place)` says whether somebody there is in it or before an opening.
- [`finish_trees.gd`](../../tools/worldgen/finish_trees.gd) measures that room on the wood that stops the player, so what one puts there doesn't touch it.

Nothing hides in them yet: animals, monsters and travellers are for later.

**What lies in them**: in about one of five there is a material to gather, by [`hollow_finds.json`](../../data/world/hollow_finds.json): an owl feather, glowmoss or a glowcap, which give a little light. The others are empty, so
that looking stays exciting. Which ones have something follows from their ids, so it is the same in every game. [`HollowFinds`](../../scripts/world/hollow_finds.gd) lays it there while the player is near. One gathers it through the
opening, not through the wood; the next day it has grown back, as [everywhere](items.md), and what was gathered is saved.

**How often one passes one**, worked out over 4,000 straight ways of ten minutes, for those within 40 m: 1.5 on a walk (1.6 m/s), 3.2 of them in the ancient heart, and 2.9 for who also runs now and then (3 m/s on average). The next one is mostly of another shape: in 7 % it is the same.

**All with room for a person can be walked into**, at every size at which they stand. Until #428 the oak with a high opening (`oak_hollow`) was too tight for the player's body where it stood small.

**To look at them**, with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`: an oak with a high opening in a glade of the ancient heart `-1219,-1138` (`--look 342`), a hollow beech in the beech halls `-1939,-2579` (331), a low opening `-941,-1063` (336), a split trunk `-954,-1029` (3) and a broken one `-2253,-2102` (272).

**What they cost**: nothing that can be told, for there are as many trees as before: 6.1 → 5.9 ms of the GPU for a frame in the ancient heart (`-2354,-2098`), on Medium at 1920 × 1080 (one run each, 2026-12-28). On the
owner's settings it is not measured.

[`tests/assets/test_worldgen_trees_rare.gd`](../../tests/assets/test_worldgen_trees_rare.gd) makes some on its small ground: all are in the list with room in them, the same data gives the same, and the rest of the wood stays as it was.
[`tests/test_hollow_trees.gd`](../../tests/test_hollow_trees.gd) walks into each shape and out again with the player and their camera, and gathers what lies there.

### Rare trees

The special trees of a forest (#410): which there are and how often one meets one is in [The nature of the continent](nature.md#how-common-the-special-trees-are), and what they look like in
[The rare trees](trees-and-foliage.md#the-rare-trees). [`rarities.py`](../../tools/worldgen/rarities.py) places them **after the others, and nothing moves for them**: every other tree, piece of dead wood, hollow tree and glade is as it would be
without them. So the Elderwood, which the owner had approved, stayed as it was.

`rare` of a forest in [`forests.json`](../../data/world/forests.json) has of each:

| Setting | What it says |
| - | - |
| `kinds` | its shapes, and how common each is. No shape comes twice in a row |
| `groups`, `apart` | how many groups the whole forest has, and how many metres they are apart at least |
| `count`, `within` | how many trees a group has, from the least to the most, and up to how many metres from its first one |
| `becomes` | the old trees whose place it takes. Without it, it is added where there is room for it |
| `near` | lines, or single points, and up to how many metres from them it can be. The nearer, the better |
| `parts`, `likes`, `beside` | how common it is in each part; what land it likes: the causes, and `light`, `edge`, `by_glade` and `by_water`; and the boulders that it likes to stand by |
| `with` | what grows at its foot: a `kind`, how many, and from how far to how far |

- **Emberroots** stand along four veins of ember-crystal, drawn by hand; the richest runs under the Old Grove, as [the world](../WORLD.md) has it. Each takes the place of an old tree. In the Elderwood there are 43 groups.
- **Palewoods** are not placed in this way: they have [forsaken places](#the-forsaken-places) (#454).
- **Rowans** are added at the edges, by glades, crags and boulders and on the heights: 307 in the Elderwood and 53 in the Brookwood, never in a glade, in a way into one, or before the opening of a hollow tree.
- **`named`**: a tree with a name is put by hand: its `id`, `name`, `why`, `kind`, `size` and the place `at` which it stands, or as near to it as it can. It takes the place of an old tree near by, but with `"here": true` it is added right there, as the Winter Mothers in their glade. `trees.json` has them in its list `named`, and
  [the walk's list of places](#a-walk-on-the-continent) too, so `--at forge_mother` puts one before it.

| Tree | | Where |
| - | - | - |
| The Forge Mother (`forge_mother`) | the oldest emberroot, right over the richest vein | by the Old Grove |
| The Last Listener (`last_listener`) | a split palewood; the charcoal burners leave it a coin | by Kilncote |
| The Red Lady (`red_lady`) | a rowan as old as the oaks | the middle of the Elderwood |
| The Long Strider (`long_strider`) | a striderwood in mid-step; the foresters say that it stood nearer to the brook once | the west of the Elderwood |
| The Old Way In (`old_way_in`) | a gatetree over a row of stones that nobody laid; something once went through, and left it open | the middle of the Elderwood |
| The Old Shepherd (`old_shepherd`) | the widest oak of the pasture; a flock fits under it | the east of the Brookwood |
| The Grey Mother (`grey_mother`) | the beech from which the slopes were sown | the north of the Brookwood |
| Widdershins (`widdershins`) | the only twistwood that turns against the sun; who walks round it three times the wrong way gets an old wish back | the south of the Brookwood, in a group of its own |
| The Patient Kettle (`patient_kettle`) | a cogwood over a boiler that a tinkerer left there while he fetched one small part from Gearhaven | the middle of the Brookwood, in an opening |
| The Foreman (`old_foreman`) | the cogwood that came up through the first mill of the tinkerers, took it off the ground and has not put it down | the Gear Hills, by the road along the gorge of the Moss |
| The nine Winter Mothers (`winter_mother_eldest`, `_hush`, `_rime`, `_twain`, `_lantern`, `_skirts`, `_lean`, `_barrow`, `_youngest`) | huge, blue-white firs, each with a story of its own | their grove, at the edge of the Northfirs |
| The King's Mast (`larch_mast`) | the straightest larch of the north | the middle of the Northfirs |
| Old Crookback (`old_crookback`) | a pine that points the way to the mountains | by a dark pool, in the east of the Northfirs |
| The Rainmother (`rainmother_eldest`), and the Rain's Daughter, the Grey Widow and the Listener (`rain_daughter`, `rain_widow`, `rain_listener`) | giants, the oldest trees of the west | their grove, in the north of the Gloamwood |
| The Chime Mother (`chime_mother`) | the widest of the bellwillows | by a pool near Evenbough |
| The Old Blue Man (`blue_old_man`) | the oldest duskleaf | the middle of the Gloamwood |
| The First Lamp (`first_lamp`), and the Lamplighter and the Kneeling Oak (`lamplighter`, `kneeling_oak`) | the oldest lantern oak, from which the others were lit; one can walk into it | their grove, in the Southwood |
| The Swineherd (`swineherd`) | a wide oak that feeds more pigs than any farmer | by Acornby |
| The Vintner (`vintner`) | an oak from which the rain drips red | the wine wood, in the west of the Southwood |
| The Old Pilot (`old_pilot`) | a bent pine by which the fishers steer | the shore of the Southwood |

**How often one meets one** within 40 m in the Elderwood, worked out over 4,000 straight ways: 1.6 times a rowan on ten minutes of walking (1.6 m/s). In half an hour at 3 m/s on average 2.4 groups of emberroots;
without going to look for them, one half hour in twelve passes none. Of the palewoods there are fewer since #454, but one sees
them from farther: on ways that turn to stay in the wood, 1.1 of their places in half an hour, and three half hours in ten pass none within 40 m.

**To look at them**, with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`:

| | Where |
| - | - |
| Emberroots, best at night | `-2286,-2954` (`--look 180`), `-3190,-1957` (`165`), or `forge_mother` |
| Palewoods | [the forsaken places](#the-forsaken-places), or `last_listener` |
| Rowans | `-2561,766` (`210`) and `-1191,1471` (`180`) in the Brookwood, `604,-1987` (`210`) in the Elderwood, or `red_lady` |
| The parts of the Brookwood | heather edge `-2596,1408` (`45`), gorse there `-2259,1031` (`210`), oak pasture `-1180,1012` (`300`), beech slopes `-2204,572` (`200`), felled ground `-2616,940` (`90`), coppice just cut `-1600,976` (`114`) and grown `-1655,1496` (`270`), Thimble Dell `-1850,1030` (`0`) |
| The coppice of Hazelwick | `-2380,-900` (`78`), and grown `-2360,-712` (`330`) |
| The Brookwood from afar | `-2080,1850` (`0`) |
| A walk through all six parts | `-2390,1500` (`45`), and 900 m straight on: heather edge, oak pasture, beech slopes, felled ground, Thimble Dell, coppice |

**What they cost**: GPU time of a frame without → with all the trees, by turns in one run, on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render going on, but builds of other work on the CPU):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| rows of grown coppice (`-1655,1496`) | 4.8 → 5.4 ms | 22.9 → 16.1 ms |
| gorse and heather (`-2259,1031`) | 4.7 → 4.9 ms | 15.7 → 14.9 ms |
| the oak pasture (`-1180,1012`) | 4.6 → 4.7 ms | 13.8 → 14.6 ms |
| a group of emberroots at 22:00, with their lights (`-2286,-2954`) | 8.3 → 9.1 ms | 15.1 → 19.4 ms |

So the Brookwood costs no more than [the Elderwood](#what-the-trees-cost). Two turns differ by some milliseconds with the owner's settings, so the 22.9 ms says nothing by itself. By the emberroots a frame is the dearest of these, about
as dear as the densest places of the Elderwood; how much of that is their four lights was not measured.

[`tests/assets/test_worldgen_trees_rare.gd`](../../tests/assets/test_worldgen_trees_rare.gd) puts some in its small wood, where all the rest stays as it was, and
[`tests/assets/test_worldgen_trees.gd`](../../tests/assets/test_worldgen_trees.gd) plants a coppice beside it;
[`tests/test_tree_field.gd`](../../tests/test_tree_field.gd) sees that the nearest emberroots give light.

#### To look at the Northfirs, and what they cost

[The Northfirs](nature.md#the-parts-of-the-northfirs) (#411) have 186,000 trees and bushes, 70,000 of them heather and 29,000 fir saplings, and 19,000 pieces of dead wood. Each of these places was looked at in the running game, with
`godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`:

| | Where |
| - | - |
| A walk through six parts | `4929,-4709` (`--look 325`), and 790 m straight on: windfall, the Winter Mothers, birch bog, dark firs, pine heath, felled ground |
| The Winter Mothers | in the grove `4800,-4975` (`0`), also at dusk; from afar, over the birches `5080,-4980` (`274`); each by its name, as `winter_mother_eldest` |
| The parts | dark firs `4468,-4592` (`225`), larch slopes `3716,-4320` (`315`) and `5090,-3704` (`210`), pine heath `4416,-5020` (`200`), windfall `4836,-4780` (`90`), birch bog `4844,-4268` (`180`), felled ground `4408,-5484` (`270`), high firs `3584,-4876` (`0`) |
| Trees | hollow firs `4054,-4983` (`270`) and, broken, `4310,-5245` (`300`); old, crooked pines `4506,-4890` (`150`); junipers `4502,-4908` (`300`); dead pines `4998,-4360` (`320`); `larch_mast` and `old_crookback` |
| Fallen firs | one that hangs on its stump `4924,-4715` (`325`), one with its roots `4485,-4849` (`90`), a stack of trunks `4552,-5464` (`90`) |
| The firs of the mountains | `-4640,-3300` (`60`) and `5150,-600` (`120`) |

**What they cost**: GPU time of a frame without → with all the trees, the middle one of three turns with the GPU at work all the time, on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render going on, but tests of other work on the CPU):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| the most trees within 70 m, in the birch bog (`4844,-4268`) | 7.5 → 6.1 ms | 22.7 → 21.9 ms |
| the dark firs (`4468,-4592`) | 6.4 → 11.7 ms | 20.4 → 24.8 ms |
| the windfall (`4929,-4709`) | 5.3 → 6.5 ms | 17.9 → 20.8 ms |
| before the Winter Mothers (`4800,-4975`) | 4.3 → 5.9 ms | 15.3 → 18.8 ms |
| over the larch slopes (`3716,-4320`) | 8.8 → 7.1 ms | 28.6 → 25.2 ms |

**The dark firs are the dearest wood on the map**: one looks between the trunks over the whole forest, and 106,000 pictures of trees are drawn. An RTX 4050 Laptop, estimated as 1.8 times slower and not measured, would need 21 ms there on Medium: more
than the 16.7 ms of [the floor](art-direction.md#ambition-and-hardware), but within the 33 ms that it allows in the heaviest places. On Medium the GPU rested for a part of the time in the bog and over the larch slopes, so those two are rough.

#### To look at the Gloamwood, and what it costs

[The Gloamwood](nature.md#the-parts-of-the-gloamwood) (#412) has 64,000 trees and bushes, half of them giant ferns and only 1,000 of them grown giants, and 7,700 pieces of dead wood and boulders. Each of these places was looked at in the running game, with
`godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`:

| | Where |
| - | - |
| A walk through all five parts, 870 m | from `-6092,-1622`: south-east (`--look 135`) for 125 m, through duskleaf wood and into the fern sea at `-6002,-1537`; east (`90`) for 180 m, into the alder swamp and to a black pool at `-5822,-1533`; east-south-east (`104`) for 270 m, through the giants' halls to `-5555,-1455`; south-east (`130`) for 60 m to `-5511,-1417`; then east (`90`) for 215 m, to the foot of the Rainmother. The slopes on it are gentle; one only goes round trunks |
| The Rainmother | in her grove `-5281,-1368` (`300`), and before one of the oldest giants `-5324,-1409` (`48`); or each by its name |
| The parts | giants' halls `-5380,-2960` (`300`) and `-5512,-1546` (`106`), duskleaf wood `-4510,-2440` (`20`), fern sea `-4275,-1625` (`60`) and `-5405,-2560` (`10`), alder swamp `-5855,-2770` (`234`), and a black pool in it `-5884,-2690` (`190`) |
| Fallen giants | `-5700,-1395` (`200`), and in a wide lawn `-4590,-2300` (`115`) |
| Hollow giants | `-4227,-1891` (`127`) and, broken, `-5383,-1681` (`190`) |
| Bellwillows | `-5557,-1478` (`291`), `-5501,-2754` (`34`), by a pool `-5679.5,-2349` (`150`), or `chime_mother` |
| Other trees | a giant with vines `-5388,-2985` (`264`), giants and their saplings `-4493,-2119` (`134`), blue duskleaves `-6100,-1700` (`80`), forked ones `-5205,-2832` (`181`), tall giant ferns `-4610,-2740` (`211`), alders with several trunks `-3699,-1840` (`310`), willows by a brook `-5286,-2767` (`18`) |

**What it costs**: GPU time of a frame without → with all the trees, the middle one of the turns, on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render going on, but tests of other work on the CPU). It was measured before the swamp got its wet ground and black pools, which moved some of the trees, and not again since:

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| the most trees within 70 m, in the fern sea (`-5345,-2552`) | 6.0 → 5.3 ms | 18.2 → 18.7 ms |
| the fern sea with bellwillows (`-4275,-1625`) | 6.7 → 6.6 ms | 20.3 → 22.2 ms |
| the duskleaf wood (`-4510,-2440`) | 8.2 → 7.1 ms | 25.3 → 24.9 ms |
| the giants' halls (`-5512,-1546`) | 8.0 → 7.2 ms | 22.8 → 23.4 ms |
| the alder swamp (`-5855,-2770`) | 3.7 → 6.3 ms | 14.0 → 20.0 ms |
| the Rainmother's grove (`-5281,-1368`) | 4.6 → 7.4 ms | 15.5 → 20.5 ms |

So no place of it is as dear as the dark firs of [the Northfirs](#to-look-at-the-northfirs-and-what-they-cost). An RTX 4050 Laptop, estimated as 1.8 times slower and not measured, would need about 13 ms in the dearest of these on Medium,
within the 16.7 ms of [the floor](art-direction.md#ambition-and-hardware). Why a frame is sometimes dearer without the trees was not looked into: they also hide the grass and the ground behind them, and on Medium the GPU may not work all the time.

#### To look at the Southwood, and what it costs

[The Southwood](nature.md#the-parts-of-the-southwood) (#413) has 21,000 trees and bushes, a third of the Gloamwood's, and 5,600 pieces of dead wood and boulders. Each of these places was looked at in the running game, with
`godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`:

| | Where |
| - | - |
| A walk through all six parts, 1,080 m | from `1684,5672`: north-west (`--look 305`) for 345 m, from the pine shore through the oak park into the wine wood, to `1400,5476`; north-north-west (`332`) for 380 m, through flower meadows to the beeches by a brook at `1222,5143`; then west-south-west (`244`) for 350 m, through wine wood and oak park to the First Lamp. One only goes round trunks |
| The Lantern Oaks | the First Lamp, which one can walk into, `902.5,5308` (`341`), or `first_lamp`; an oak full of moss `973.5,5180.5` (`233`); a low, wide one outside the grove `555,5460` (`0`); two of the oldest `866,5351` (`325`). Best at night, when one sees the grove from `1035,5080` (`205`), 260 m away |
| The parts | oak park `1766,5156` (`345`), pine shore `1893,5535` (`0`) and `1840,5640` (`298`), wine wood `335,5180` (`180`) and a lawn in it `1540,4815` (`350`), beech hollow `208,5440` (`200`) and, by a brook, `1223,5112` (`0`), flower meadows `1250,5760` (`20`) and `1480,5120` (`350`) |
| Spreading oaks | `1160,4775` (`10`), `swineherd` or `vintner` |
| Pines of the coast | bent `old_pilot`, an umbrella `1270.6,6171.4` (`0`) |

**What it costs**: GPU time of a frame without → with all the trees, the middle one of the turns, on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render going on, but other work on the CPU):

| At | Medium, 1920 × 1080 | The owner's settings (as for [the grass](#the-grass)), 2560 × 1440 |
| - | - | - |
| the most trees within 70 m, in the wine wood (`738.6,5692`, `60`) | 5.2 → 5.8 ms | 17.1 → 20.6 ms |
| the wine wood in the west (`335,5180`) | 4.4 → 7.6 ms | 14.8 → 20.3 ms |
| the grove (`889,5316`, `40`) | 6.0 → 5.3 ms | 18.6 → 17.3 ms |
| the pine shore (`1840,5640`) | 4.5 → 5.2 ms | 16.3 → 17.7 ms |
| the oak park (`1766,5156`) | 5.2 → 6.1 ms | 19.0 → 21.2 ms |
| the flower meadows (`1250,5760`) | 7.1 → 7.0 ms | 19.0 → 19.8 ms |
| the beech hollow (`208,5440`) | 4.4 → 6.4 ms | 15.0 → 18.6 ms |

An RTX 4050 Laptop, estimated as 1.8 times slower and not measured, would need about 14 ms in the dearest of these on Medium, within the 16.7 ms of [the floor](art-direction.md#ambition-and-hardware). At night the lights of the grove come on besides; that was not measured.

### The magical trees

The striderwoods, the gatetrees and the dewlights of the Elderwood (#455; what they are is in [the invented trees](nature.md#invented-trees), how they are made in [The trees that aren't of this earth](trees-and-foliage.md#the-trees-that-arent-of-this-earth)).
[`magical.py`](../../tools/worldgen/magical.py) puts them in the finished wood, after its borders, its forsaken places and its small lakes, so that **nothing that the owner approved moves for them**: no tree, no dead wood, no glade, no hollow tree. Only the old trees whose place a striderwood takes are gone.

`magical` of a forest has the settings of [`rare`](#rare-trees), and these:

| Setting | What it says |
| - | - |
| `steepest` | the steepest ground that they stand on, in degrees. `rare` has it too |
| `one_way` | those of a group look the same way, about |
| `over_ways` | they stand over a way into a glade, so many metres outside it, and are turned across it |
| `whole` | there is no smaller group than the least of `count`: where there is no room for so many, there is none (`rare` has it too) |
| `round` | the id of one of the `named` trees: the first group stands round it, though it is of another kind |
| `stones` | what lies in a row on both sides of that way: its `kinds`, `size`, `step` from one to the next, `off` the middle of the way, how far they `run` into the wood and towards the glade, and which share is `gone` |

- **Striderwoods** take the place of an old tree with 4.6 m of free ground round it, on ground of at most 8 degrees, so that all their feet are in it, and with no water and no road within 5.4 m: 51 in the Elderwood, in 45 places, alone or in twos that go the same way. The ferns between their roots are placed each for itself, on the ground.
- **Gatetrees** stand over one of the three ways that lead into every glade: 43. Both trunks need room, nearly level ground, and a way that is free of trunks and boulders for 7.5 m before and behind them. None stands at a forsaken place, or at the glade of a settlement.
- **Dewlights** are added by brooks and in wet hollows: 171 in 56 places, two to five together.
- **Twistwoods** are added in the lighter places of the Brookwood: 76 in 16 groups of three to seven, one of them round Widdershins, which goes the other way.
- **Cogwoods** are added there too, alone, about 330 m or more apart: 6 of them. **Those of the Gear Hills** come from `magical` in [`groves.json`](../../data/world/groves.json): [`lone_wonders.py`](../../tools/worldgen/lone_wonders.py) puts them there when
  all other trees of the open land stand, and again nothing moves for them. 14 stand alone, 210 m or more apart, at 11 to 60 m from a road, with nothing between them and it, no crown and no hill, and they turn the broad side of their machine to it. The nearer to the gorge of the Moss, the more there are (`near`).
  The first is the one with a name (`named`).
- **How often one meets one** in the Elderwood: in half an hour, on a way that turns and stays in the wood, one comes within 40 m of 3.2 places with one of these at a walk of 1.6 m/s (0.9 with striderwoods, 1.0 with a gatetree, 1.3 with dewlights; 4 % of such walks pass none), and of 5.9 at 3 m/s. Computed from the placed trees, over 1,000 ways.

**What those of the Elderwood cost** (2026-12-29, the GPU's time for a frame, in the same view with the trees of before and with these, while other work kept the processor busy):

| View | Medium, 1920 x 1080 | The owner's effects, 2560 x 1440 |
| - | - | - |
| Five dewlights near by at 23:00 | before 8.1 and 8.6 ms, now 9.0 and 8.8 | before 25.5 and 24.3 ms, now 22.4 |
| Two striderwoods at noon | before 8.2 and 7.1 ms, now 7.0 and 7.4 | before 22.5 ms, now 27.1 |

So less than 1 ms on Medium at the dewlights, and no clear difference at the striderwoods. With the owner's effects the same view differed by several ms from run to run, up and down, which hides what these add.

**What those of the Brookwood and the Gear Hills cost** (2026-12-29, measured in the same way, at 13:00, two runs of each, before → now):

| View | Medium, 1920 x 1080 | The owner's effects, 2560 x 1440 |
| - | - | - |
| Seven twistwoods near by | 5.7 and 5.6 → 5.3 and 6.3 ms | 19.4 and 19.5 → 20.8 and 20.7 ms |
| The Patient Kettle, from 12 m | 6.0 and 4.8 → 6.3 and 5.4 ms | 20.5 and 20.5 → 21.6 and 21.6 ms |

So less than 1 ms on Medium, where the runs differ by as much, and 1.1 to 1.3 ms with the owner's effects, right before them.

**To look at them**, with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`, and `--hour 23` for the night:

| What | `--at` | `--look` |
| - | - | - |
| The Long Strider, at the edge of a large glade | `long_strider` | |
| Two striderwoods that go the same way | `-1146.1,-2892.9` | 15 |
| A striderwood among ferns | `-2632.6,-3110.9` | 255 |
| The Old Way In, a high gatetree | `old_way_in` | |
| A gatetree with stones; go through it at night | `-1059.4,-2499.1` | 195 |
| Dewlights by a brook | `-1711.1,-1960.9` | 210 |
| The Long Strider and a gatetree across the glade, from 90 m | `-1644.7,-1962.1` | 350 |
| Widdershins and the twistwoods round it (Brookwood) | `widdershins` | |
| Seven twistwoods, seen from 30 m; go straight on, between them | `-1360,592` | 297 |
| The Patient Kettle, a cogwood in an opening (Brookwood) | `patient_kettle` | |
| The Foreman (Gear Hills); go under its frame | `old_foreman` | |
| The Foreman from across the road, behind the poplars | `85,2697` | 88 |
| A cogwood with a large wheel, on the slope over the gorge | `15,2937` | 249 |
| A cogwood with a boiler, along a paved road | `1476,3222` | 322 |

### The forsaken places

Where the spirits have left the wood, palewoods are what remains, in **a dead clearing of their own** (#454). Before, they took the place of old trees in the closed wood, 53 groups of them, and between birches nobody saw them.
Now the Elderwood has 27, and the one of the Last Listener. [`forsaken.py`](../../tools/worldgen/forsaken.py) lays them out.

- **Each is [a glade](#the-glades)** of the kind `forsaken`, 22 to 38 m across and up to twice as long as wide, with deeper bays than others have. The game and the ground have it as they have any glade: `trees.parts.glade_at(place)` says `"forsaken"`.
- **The wood gives way**: from 36 m outside on there are fewer trees, so that light falls on the white wood, and at the rim stand [withered ones](trees-and-foliage.md#the-rare-trees), low and half dead. **No birch** stands within 27 m, and of all
  places that would do, those with few birches round them come first.
- **The ground is dead**: bare earth and dry leaves, hardly any grass and no flowers of its own, with white trunks, limbs and splinters on it. It is no new kind of painted ground, only the ones there are.
- **Three to six stand in it**, the larger the place the more, and one of them is the tall one.
- **They keep clear** of the hollow, the rare and the named trees, of the other glades, of roads, water and settlements, and lie near the diggings: round Kilncote, below Tarnhold, at the edge by Mossbrook, and where the veins of ember-crystal end.
- **Nothing else moves**: a forest grows without them first, and farther than 42 m from each it stays as it was.

`forsaken` of a forest in [`forests.json`](../../data/world/forests.json) has:

| Setting | What it says |
| - | - |
| `glade` | the kind of glade that they are, which has their size, what grows at the rim (up to `around` metres from the edge), what lies there and what it does to the ground |
| `groups`, `apart`, `near`, `parts`, `likes` | how many there are and where, as with the rare trees |
| `kinds`, `tall`, `count` | the dead trees and how common each is, the one that each place has one of, and how many stand in the smallest and in the largest |
| `hides` | the families of trees that would hide them, which don't stand near |
| `takes` | from which layers of the wood trees are taken round it, and between which shares |
| `named` | the trees with a name that have such a place, its `size`, and the `count` of others that stand there too |

**To look at them**, each about 40 m before the place, with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`, and then straight on; add `--hour 19.7` for dusk, or `23` for the night:

| | Where |
| - | - |
| Six among the nettles and brambles | `234,-2947` (`--look 220`) |
| Five behind the ferns | `694,-1904` (`60`) |
| Five over a slope of bluebells | `-1778,-2424` (`300`) |
| Four in a bluebell wood with many birches | `-3080,-1505` (`270`) |

**What they cost**: nothing, for there are fewer trees. GPU time of a frame before → with them, by turns, on the owner's laptop (RTX 5070 Laptop, 2026-12-29, no other render going on, but its GPU ran at about half its speed all the time, so
only compare them with each other): in the first of these places (`208,-2916`) 15.7 → 14.2 ms on Medium at 1920 × 1080 and 40.0 → 38.7 ms with the owner's settings at 2560 × 1440; at the second start place 13.0 → 12.2 and 35.1 → 34.0 ms.

[`tests/assets/test_worldgen_trees_forsaken.gd`](../../tests/assets/test_worldgen_trees_forsaken.gd) makes some on its small ground: the wood keeps away and no birch is near, the dead trees and their splinters are in them, the other special trees stay, and
farther away nothing is another.

### The water plants

Reeds and bulrushes in the shallows, lilies on the water, and irises and starmallow on the banks (#418). How they are made is in [Trees and foliage](trees-and-foliage.md#the-water-plants).

- **Each stretch of a shore has one character**, of some 85 m (`length`), and near its ends they mix. [`Shores`](../../scripts/world/shores.gd) picks it by chance, by the shares that each water has.
- **The first of `waters` that a place is in counts.** So [the small lakes](#the-small-lakes) have their own, by their kinds, and the Moss Fens, also on the wet land between their arms; and the brooks and rivers of the forests and the mountains have none. Neither the sea has any, nor a river within
  60 m of it, nor one so low that the waves of the sea run up it.
  The outline of the Moss Fens reaches out into the sea: only what lies above those waves counts for wet land.
- **The GPU lists them each frame**, as [the undergrowth](#the-undergrowth): [`WaterPlantField`](../../scripts/world/water_plant_field.gd), and the version `water` of
  [`grass_tufts.glsl`](../../scenes/world/grass_tufts.glsl). For each vertex `GrassMap.waters` has how deep the water is, how fast it runs, and the number of the shore.
- **None grows** in fast or deep water, on [a road](#the-roads), in a settlement but round its [`water`](#the-settlements), within 9 m of the mouth of a cave or on a steep bank. Ships need 4 m of water, and no plant stands in more than about 2.2 m.
- **One sees them across a lake**: beyond some 100 to 170 m whole stands of 4 m take over, up to 470 m away. Those go by a map of their own ([`ShoreMap`](../../scripts/world/shore_map.gd)), with a place every 4 m.
- **One wades and swims through them.** Stalks and leaves go aside, and so do the reeds between the camera and the player, or one would not see the player in a belt.
- **"Model detail"** works as it does for the undergrowth.

It is all in [`water_plants.json`](../../data/world/water_plants.json):

| Setting | What it does |
| - | - |
| `plants`: `size`, `field`, `patch`, `colours`, `varies`, `shadow` | as for [the undergrowth](#the-undergrowth) |
| `current`, `slope` | from how many m/s, and from how many degrees on, there is none |
| `floats` | it lies on the water |
| `taller`, `edge` | how many metres it is higher for each metre of water, and how gradually its patches end |
| `grounds` | how much grows on each painted ground, out of the water |
| `shores`: `each`, `cover`, `strays`, `larger` | for each plant along that shore: how many on a square metre of a patch, the share of the shore with patches, how many elsewhere, and how much larger they are |
| `depth` | the least and the most water it stands in; below 0 is how high above the water |
| `land`, `land_cover` | in a marsh, where there is no water: how many, against `each`, and the share of the land |
| `waters`: `in`, `width`, `on_land`, `shores` | areas of the layout (without any it is everywhere), the width of the river, whether it counts for dry land, and the share of each kind of shore |
| `waters`: `small_lakes` | instead of those: the kinds of [the small lakes](#the-small-lakes) that it is for, wherever they lie; these come first |

Where several plants want the same place, the first in `plants` has it: so there are few lilies among dense reeds. The shader has room for exactly these seven plants, two stands and 15 kinds of shore, of which 9 are used.

[`tests/test_water_plants.gd`](../../tests/test_water_plants.gd) checks it on a small lake of its own; where they stand is only tested with a display. To look at them:

```sh
godot scenes/debug/world_walk.tscn -- --at -3900,2916 --look 330   # a wall of reed on Reedwater
godot scenes/debug/world_walk.tscn -- --at -4200,1876 --look 140   # a bay with lilies
godot scenes/debug/world_walk.tscn -- --at -262,6700 --look 225    # irises in the Moss Fens
godot scenes/debug/world_walk.tscn -- --at -220,6580 --look 200    # reeds by an arm of the Moss
```

#### What the water plants cost

GPU time of a frame without → with them, by turns in one run on the owner's laptop (RTX 5070 Laptop, 2026-12-28, no other render going on, but other work on the CPU). The plants make a frame cheaper, because they
hide water and ground, which cost more to draw. The order of the turns makes no difference:

| At | Medium, 1920 × 1080 | The owner's settings, 2560 × 1440 |
| - | - | - |
| before the wall of reed (`-3900,2916`) | 7.7 → 7.1 ms | 23.9 → 21.4 ms |
| at its foot (`-3900,2904`), some 2,000 reeds and 380 stands | 8.1 → 6.6 ms | 25.2 → 19.4 ms |
| the irises in the Moss Fens (`-262,6700`) | 5.7 → 5.5 ms | 18.6 → 17.3 ms |
| the south shore of Reedwater, across the lake (`-4000,2872`) | 8.5 → 8.0 ms | 25.7 → 24.3 ms |

These times are of the drawing alone. Listing the plants takes some 0.05 ms more a frame. The map of what is far away takes the CPU 9 ms for each 32 m that one walks, at most about 0.7 ms a frame
but for the last block it begins.

### The trees of the open land

Small woods, rows, orchards, loose groups and single trees outside the forests (#414). Which kinds stand in which region is in [Nature](nature.md#the-trees-of-the-open-land).

```sh
tools/worldgen/build_groves.py    # right after build_trees.py: about 45 s, and up to 6 GB of memory
tools/worldgen/check_groves.py    # goes over every tree: 5 seconds
```

[`tools/worldgen/build_groves.py`](../../tools/worldgen/build_groves.py) puts them, by [`groves.json`](../../data/world/groves.json), **in the same files as the trees of the forests**, `world_build/trees/`, so whatever reads those has them: the game, the rocks, the
wonders and the meadows, which keep clear of them. Run it after each `build_trees.py`, and again as often as you like: it begins with the forests alone, which `build_trees.py` leaves in `trees/raw/`, and never moves one of their trees. What comes after
the trees has to be built again then. `world_build/groves/` has a map to look at, `groves.jpg`, and a list of every wood, row, orchard and group with its place, `groves.json`. `--only x3z3` places those of [some tiles](#a-few-tiles-at-a-time) of the ground, and `--only-parts` draws only the map.

- **The land decides**: the regions are those of [the meadows](#the-meadows), but each has parts of its own for its trees, laid out in the same way by another seed. So a poppy field can have poplars in one place and none in another.
- **A small wood** is an island of 7 to 80 trees with an irregular edge, some of them long, some with a glade. Its trees, the young ones and bushes under them and the dead wood and stones there are placed [as those of a forest](#the-trees), in layers, so
  it looks like one from inside. From three quarters of the open land it is less than 400 m to one. Where fewer than seven old trees find room, there is none.
- **A row** is a run of one kind along a road, a brook, a river or the edge of a field, on one side or both, with gaps where an old tree is gone, and now and then a young one in its place. Those by the water are loose and mixed. There are more
  along the roads near a town.
- **The fields** all lie the same way over about a kilometre, which the rows and the orchards go by.
- **An orchard** lies on level ground, in straight lines. A town of humans or gnomes can have some round it.
- **A loose group** has 3 to 10 trees, most of one kind, on a rise, at a crossroads or near a bridge.
- **Near a forest** the woods can be of its kinds (`near_forests`), up to 850 m away.
- **They keep clear** of roads, water, settlements, caves, steep slopes, the forests and each other, by the same rules as the trees of the forests.
  Land that a town keeps [`free`](towns.md#how-a-town-is-laid-out) is cleared at the very end (#505), so that no other tree moves for it; the tool says how many go.
- **No land is planted twice.** Where a forest [thins out](#the-borders), its groups and single trees stand in the open land, and small woods grow round those: they keep away from the closed wood only. Of a forest's own land they take what is more than half open at its
  edge, and never what people made there: the commons, the felled grounds and the coppices [round a settlement](#the-land-round-a-settlement).
- **Their colours** are those of a [palette](trees-and-foliage.md#leaf-colours) for each region.
- **From afar** the forests leave out many of their trees, but where there are only thirty one would see that. So a tree here has a lower chance to be left out (`seen_afar`).
- **A new recipe or part moves nothing** that doesn't go by it: everything follows from the seed, its name and its place, never from a number in a list.

| In `groves.json` | What it does |
| - | - |
| `layers`, `woods` | the layers that a small wood can have, with the keys of those [of a forest](#what-grows-where); and the kinds of woods: their `size` (metres from the middle), how `long`, how `ragged`, what they `like`, how many have a `glade`, which kinds are in which layer, and what lies there (`fallen`) |
| `rows` | `step` from tree to tree, `off` from the edge of the road or the water, the length of a `run`, the share on `both` sides, how many are `gone` or `renewed`, and how `loose` it is |
| `orchards`, `groups` | how `wide` and `long`, and the `step`; how many trees (`count`) and how many of them are `alike` |
| `regions` | each with its `palette`, what is `everywhere`, and its `parts`: a `share` and what it `likes`, or a place by hand (`at`); and of `woods`, `groups`, `lone` trees, `fields` and `orchards` how many there are on a square kilometre (`each`), of `roads` and `water` the `share` with a row |
| `towns`, `near_forests`, `by_hand` | the orchards round the towns; the woods near a forest; and those that are put somewhere |
| `magical`, `named` | [what is not of this earth](#the-magical-trees) and stands alone where one sees it from a road: its `region`, `kinds` and `count`, how far `apart` and `from_road`, the `steepest` ground, how many metres are `clear` round it, and what it stands `near`; and those with a name |
| `lamps` | [the lamp trees](#the-lamp-trees): the roads they stand `along`, the `step` from one to the next at a gate and at the end of their `reach` (metres of road from a city and from a town), how far `off` the edge of the road, how common each of the `kinds` is, and which are `sound` enough for a gate, a fork or a bridge |
| `keeps`, `grounds`, `steep` | how far all of it keeps from what, on which painted ground it grows, and how steep it can be |

#### The windharps on the passes

On every way up of [`climbs.json`](../../data/world/climbs.json), by each of its level places, stand one or two [windharps](trees-and-foliage.md#the-windharp) (#457), put there by hand in `"across_wind"` of
[`groves.json`](../../data/world/groves.json). `build_groves.py` places them with the other trees outside the forests:

- **The `wind` of a way** is where it comes from there, in degrees from north over east. All windharps on that way stand across it and lean to where it goes. It blows about along the path, so one sees their broad side on the way up.
- **Where they stand** was worked out from the ground: which places that one can walk to are seen against the sky from the most of the path below, 100 to 500 m before one is there. In the narrow Hoar Cleft that is only from 100 m on.
- **Their boughs too keep off the path**, the water and the settlements, and the ground is no steeper than 36°. The build stops, and says which it is, when one can't stand where it was put.
- **No large rock stands within 13 m of one** (`build_rocks.py`), so that they stand free.
- **They are seen from however far away**, while of other small trees most are left out there.
- One with an `id`, a `name` and a place `from` which one sees it is in the list of the walk: Old Wintersong, on the Frosthorn.

Places to look at them from, with `--at X,Z --look DEGREES`: `-820,-4806` 87 and closer by `-726,-4814` 70 (Old Wintersong), `-1352,-4864` 0 (the Snow Cup), `-2376,-4754` 8 (the Hoar Cleft), `2442,-4808` 335 (the Long Shoulder), `4362,-728` 47 (the Iron Saddle) and `4300,-362` 167 (the Windhorn).

#### The lamp trees

Along the main roads near the cities and towns stand [lamp trees](nature.md#trees-that-mages-made) (#458). [`lamp_trees.py`](../../tools/worldgen/lamp_trees.py) puts them there for `build_groves.py`, by `"lamps"` in [`groves.json`](../../data/world/groves.json):

- **They come last of all trees**, and nothing moves for them or gives way: each stands between what is there. Where its own place is taken it stands up to 8 m farther along the road, on the other side, or up to a metre farther from it.
- **How far they go** is measured along the main roads from the nearest gate: 1000 m from a city, 480 m from a town. At the gate there are 26 m from one to the next, at the end 60 m.
- **Some have a place of their own**: a pair before each gate, one where main roads meet, and one at each end of a bridge or a ford through a river, also far from a town. The others stand at even distances between those, on one side of the road or on both in turn.
- **At those places stands a sound one.** Of the others about one in six leans, grew wild or is dead.
- **They keep off** all roads, water, settlements, caves, trunks and dead wood, and stand clear of most of the crown of a tree beside them. In a closed wood they may stand nearer to it, as the road does.
- There are **789** on the continent. For 14 there is no room; the build says where. They are at Copperquay, whose gate is at the end of a bridge of 159 m, and at the northern gate of Stillmere, where the shore begins right beside the road.

`check_groves.py` fails when one stands beside no main road, or when a city or a town with such a road has no lamp before any of its gates.

Places to look at them from, at night (`--hour 23`), at dusk (`--hour 20.3`) and by day, with `--at X,Z --look DEGREES`:

| From | `--look` | What one sees |
| - | - | - |
| `1477,994` | 230 | an open road to Barleymoot, 330 m before its gate: from light to light |
| `1321,1215` | 183 | the gate of Barleymoot, with lamps under old oaks |
| `1145,-1258` | 147 | the road from the north to Stillmere, along the shore |
| `1353,-321` | 90 | an avenue in autumn colours by Stillmere, with lamps between its trees |
| `1541,-309` | 335 | where roads meet, under poplars |
| `-5646,-2357` | 201 | the gate of Evenbough in the Gloamwood |
| `552,-398` | 70 | the roads round Stillmere from afar, as rows of small lights |

**What they cost**: GPU time of a frame at night without the lamp trees → with them and their lights, on the owner's laptop (RTX 5070 Laptop, 2026-12-30, no other render going on), with `tools/render_forest.gd --time 1`:

| At | Medium, 1920 × 1080 | Medium with the owner's effects, 2560 × 1440 |
| - | - | - |
| where roads meet by Stillmere (`1541,-309,335`), with the most lamps near by | 5.8 → 6.2 ms | 21.0 → 21.7 ms |
| the road along the shore to Stillmere (`1145,-1258,147`) | 6.1 → 6.5 ms | 20.8 → 21.4 ms |

A second run with them gave the same, but for one of 7.2 ms on Medium where the roads meet. By day the lights are out, and what is left is the few small trees.

#### The bridge willows

Over nine brooks, where a path or a track had a ford that was deep, steep or awkward, two trees hold a [bridge of living roots](nature.md#trees-that-mages-made) (#464), 10 to 13 m long. [`root_bridges.json`](../../data/world/root_bridges.json) says where each is, how far it reaches and
where its trees stand. How they are made is in [Trees and foliage](trees-and-foliage.md#the-bridges-of-roots).

- **The ground, the brook and the path stay as they are.** The ford is still there, under the bridge.
- **[`RootBridges`](../../scripts/world/root_bridges.gd) puts the bridges in the world**, in the game and in the walk. The ground is a map of heights, so who asks what is under somebody gets the floor of the bridge from `GroundHeight.floor_under()`: a game saved on a bridge goes on there.
- **[`root_bridges.py`](../../tools/worldgen/root_bridges.py) places their trees** for `build_groves.py`, the very last of all. What stands or lies in the way of a bridge or in the trunk of one of its trees goes, and the build says what: two coppice stools in the Gloamwood. It stops when that would be a tree with a name.
  Rocks, wonders and bushes are placed after them and keep off paths, water and trees by themselves. `check_groves.py` fails when a bridge is without a tree.
- **After a change** to where one is: `tools/generate_root_bridges.gd` for that one, then `build_groves.py` and what comes after it.

| Name | Where | What | From | `--look` |
| - | - | - | - | - |
| The Long Handshake | over the Icicle Beck below Tarnhold | willows, 13 m | `-2390.4,-3589.8` | 119 |
| The Salt Birches | on the path to Hoarhaven | birches, 13 m | `-2438.4,-6165.7` | 89 |
| Elder and Younger | at the foot of the Long Shoulder | willows, 12 m | `2331.8,-3792` | 164 |
| The Postman's Birches | near the north beach | birches, 10 m | `1615.6,-6167.2` | 54 |
| The Goat's Bridge | on the way up to the Snow Cup Pass, over a steep gully | birches, 10 m | `-1179.8,-4050.3` | 143 |
| The Unpaid Bill | on the path from Stonybridge into the Ironback | willows, 10 m | `3578.2,-1045.9` | 4 |
| The Held Breath | below the Iron Saddle, over a deep gully | birches, 10 m | `3994,-668.6` | 17 |
| The Dry Feet | in the Gloamwood, on the way to the grove of the Rainmother | willows, 10 m | `-5506.9,-1432.5` | 132 |
| The Difference of Opinion | on the goblins' track to Lid Rock: the one with the kink | willows, 12 m | `-5756.6,-76.4` | 353 |

In the walk each is a place too: `--at tarnhold_roots`.

[`walk_bridges.gd`](../../tools/worldgen/walk_bridges.gd) sends the real player over all of them in both directions, in the middle and pressed against either rail, and at each from eight sides, in about 70 s for three at a time. On 2026-12-30 none stuck, fell through or had to climb a step.

**What they cost**: a bridge near by makes no difference that can be measured. GPU time of a frame without → with it, at `2331.8,-3792` (`--look 164`), on the owner's laptop on 2026-12-30: 8.5 → 8.5 ms on Medium at 1920 × 1080, 25.0 → 24.8 ms with the owner's effects at 2560 × 1440. All trees in sight there, of which its two are the only ones near by: 7.9 → 8.5 ms and 22.3 → 24.7 ms.

#### Places to look at the trees of the open land

Start with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES` and go straight on. The real player walked at least 55 m straight on from each on 2026-12-29; a new wood, rock or part can move what is there.

**Three walks**, each 900 m, some ten minutes at a walk and three at a run:

| From | `--look` | Through |
| - | - | - |
| `1035,-870` | `191` | the Moss vale: copses, a cherry lane, lawns with an avenue of oaks, and the willow mead |
| `2293,2111` | `223` | the Long Acres, with their cherry orchard, spinneys, single oaks and a wind belt, into the Gear Hills |
| `-2874,-641` | `226` | from the willow mead and a copse of the Moss vale up to the oak dens and the pine tops of the western crags |

**Each kind of place**: an avenue `1115,-1704` (`270`), poplars at the edge of fields `-4032,141` (`15`), pollard willows between fields `-4337,5466` (`330`), an apple orchard `-1458,3993` (`210`), trees along a brook `-2106,-5830` (`255`), a small wood `435,-270` (`270`), a loose group `-5910,740` (`105`),
and by hand Tinkle Copse `2934,577` (`300`).

| Region | A place in each part, with `--look`; the first is the nearly bare one |
| - | - |
| Goldmead | open fields `-3391,917` (`270`), poplar fields `-4032,141` (`15`), spinneys `-2232,2928` (`270`), willow brook `-5758,3252` (`210`) |
| Brook Hills | bare hills `516,980` (`195`), beeches on the tops `-2250,264` (`45`), copses `-372,470` (`120`), alders `-2514,45` (`270`) |
| Moss vale | lawns `-2084,-790` (`0`), copses `-2511,31` (`345`), cherry lanes `1115,-1704` (`270`), willow mead `-53,339` (`315`), birches `435,-270` (`270`) |
| Long Acres | bare `1859,427` (`270`), oaks `1723,1736` (`135`), wind belts `2766,1943` (`315`), spinneys `2072,1815` (`345`), round Tinkle Copse `2934,577` (`300`) |
| North vale | pasture `1824,-3359` (`315`), birch land `2028,-3422` (`60`), firs and larches `-2561,-3727` (`15`), alders `1197,-3582` (`75`) |
| Eastern Downs | open down `2476,-2180` (`300`), thorns `2997,-2373` (`337`), rings of beeches `3186,-1553` (`270`), woods in the combes `2289,-3236` (`15`) |
| Frostspine | bare slopes `-2106,-5830` (`255`), islands of firs `-5876,-3931` (`330`), rowans, high up in the snow `1608,-4717` (`270`) |
| North coast | windy grass `-1488,-6774` (`0`), bent birches `-2837,-5932` (`195`), pines `-161,-6416` (`270`), alders `-2498,-5988` (`135`) |
| Western crags | poor grass `-3502,-766` (`315`), rowans `-5910,740` (`105`), oaks in the dens `-4239,156` (`270`), pines on the tops `-3638,-62` (`270`) |
| Gear Hills | open hills `525,3117` (`315`), orchards `-1458,3993` (`210`), hazel woods `-1347,4877` (`285`), beeches `929,2746` (`165`), poplar lanes `600,3241` (`195`) |
| Sedge land | open sedge `-1750,4082` (`165`), orchards `-2037,3057` (`30`), rows of willows `-4337,5466` (`330`), spinneys `-3380,4136` (`270`) |
| Dry south | dry grass `2330,5137` (`0`), umbrella pines `2674,4930` (`270`), oak pastures `3213,5297` (`105`) |
| East coast | open coast `6045,-2933` (`285`), copses `6490,3593` (`345`), bent pines `6255,3648` (`75`), alders and willows `5930,-2332` (`0`), the Verdigris `5211,5856` (`90`) |
| Ironback | bare slopes `5638,-2018` (`300`), pines `3326,1838` (`15`), rowans `3559,-987` (`225`), parasol trees `5248,2171` (`285`) |
| Moss Fens | open fen `61,6249` (`270`), bellwillows `1334,6163` (`240`), alders `-15,6485` (`270`) |
| Cold shore | bare `-4213,-5534` (`45`), bent trees `-4018,-5611` (`225`) |
| Warm shore | bare `-4451,5773` (`270`), umbrella pines `-3144,4368` (`270`), bent pines `-6169,4821` (`120`) |

#### What the trees of the open land cost

GPU time of a frame without any trees → with them, on the owner's laptop (RTX 5070 Laptop, 2026-12-29, no other render going on), with `tools/render_forest.gd --time 1`, at the places with the most trees outside the forests. "The owner's" are Medium with the owner's effects.

| At | Medium, 1920 × 1080 | The owner's, 2560 × 1440 |
| - | - | - |
| Skerry Lights, 231 birches (`1488,-5985,180`) | 12.8 → 12.5 ms | 35.7 → 34.8 ms |
| before the largest birch wood (`2075,-3449,60`) | 7.8 → 7.3 ms | 25.2 → 24.9 ms |
| among the orchards of the sedge land (`-2037,3057,30`) | 5.7 → 5.1 ms | 18.1 → 16.8 ms |
| in a birch wood of the Moss vale (`330,-300,250`) | 6.2 → 6.4 ms | 17.2 → 21.7 ms |

From outside a wood costs nothing: it hides the grass and the ground behind it. At Skerry Lights a frame takes that long without the trees too.

[`tests/assets/test_worldgen_groves.gd`](../../tests/assets/test_worldgen_groves.gd) tests the tool on a made-up kilometre.

### The meadows

Flowers and bushes of the open land (#416). Which kinds there are, and what each region has, is in [Nature](nature.md#the-open-land). As in the forests, a region is laid out in **parts** of some hundreds of metres, and
in each a few kinds dominate. Between a third and a half of each region is a plain part, with next to nothing.

[`tools/worldgen/build_meadows.py`](../../tools/worldgen/build_meadows.py) lays out the parts and places the bushes, by [`meadows.json`](../../data/world/meadows.json), and writes `world_build/meadows/`: the map of the parts
(`meadows.jpg` is a picture of it) and the bushes. Run it last, after the trees, the rocks, the wonders and [the fields](#the-farmland), and again when one of those, the ground, the water, the roads or the settlements changes.
It needs the bushes imported (`godot --headless --import`).

- **The land decides**: each region's parts are laid out [as those of a forest](#the-parts-of-a-forest), by what they like (`high`, `ridge`, `south`, `wet`, `level`, `by_road`, `by_sea` and so on). A place is in the region whose area is nearest, but
  a strip of 150 m along the sea has a region of its own, colder in the north. Where a forest or the desert has parts, the open land has none, but its parts go on into the edge of a forest that thins out ([the borders](#the-borders)). [The small lakes](#the-small-lakes) count as
  water too: round the larger ones the land can be of a part that likes `by_water`.
- **By hand** are only Poppy Ring, Snow Cup, Tansyfield and the Foam Garden. They have a sharp edge, and flowers also where the layout has a grove.
- **The bushes** are drawn [as the trees are](#the-trees), by a `TreeField` of their own. They keep clear of roads, water, settlements, caves, trees, rocks and each other, and stand in groups, whose place hangs on the noise and never on their number.
  **Hedges** go along both sides of the roads, in the parts that have `hedges`, with gaps, and between [the fields](#the-farmland).
- **The GPU lists the flowers each frame**, as [the undergrowth](#the-undergrowth): [`MeadowField`](../../scripts/world/meadow_field.gd), and the version `meadow` of [`grass_tufts.glsl`](../../scenes/world/grass_tufts.glsl), in three grids: a cell each
  metre up to 170 m away, each 50 cm up to 150 m and each 30 cm up to 110 m. They shrink away with their distance, so none pops up. There are few under the crown of a tree. The parts go over into each other over some 30 m to both sides (#440).
- **The grass goes by the part too**: how many small flowers it has, in which of six colours, and how high it is, so that low flowers such as clover don't drown in it.
- **[`Meadows`](../../scripts/world/meadows.gd)** tells which part is where.

The player walks through the flowers, which bend aside, and through the low bushes, which don't: `gorse_low`, `heather` and `juniper_low`. The wood of the others is solid.

| In `meadows.json` | What it does |
| - | - |
| `flowers` | the settings of [the undergrowth](#the-undergrowth), and `road`: from how many metres beside a road up to how many it grows |
| `grounds` | how much grows on each painted ground |
| `tones` | how much the leaves [differ in tone](#the-undergrowth) from plant to plant, 0 to 1 |
| `bushes` | of each kind how much room it needs (`free`), its `size`, and how `steep` it can stand |
| `hedge` | along roads of which surface, of which bushes, how far off the road, how close, and how long its stretches are |
| `regions` | each with its `area`, what grows in all its parts (`everywhere`) and its `parts` |
| a part: `share`, `likes`, or `at` | how much of the region it has and which land; or a place by hand, as `x, z, metres`, with `ring` for one with a hole |
| `flowers` | any setting of a flower that is other here, `larger`, and `bare_too`: how much of it grows on ground that bears nothing else, such as snow |
| `small`, `grass` | how many of the grass's own flowers (`much`) and in which colours; how high the grass is, against elsewhere |
| `bushes` | `each`: how many on a hectare; `groups`: how wide they are, on which share of the land, and which share stands elsewhere |

The flowers, `small` and `grass` are read by the game: after a change to those nothing has to be built.

#### Places to look at the meadows

Start with `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`. All were tried on 2026-12-28; a new lake, wood or part can move what is there. Where no `--look` is given it is `0`, to the north.

**A walk through five parts, 700 m**: from `-990,-138`, `--look 160`, straight on, some two minutes at a run: a wet meadow with starmallow and buttercups along the brook, banks of wild roses, a hollow with foxgloves and bramble,
a heather moor, and scabious on the slope.

**By hand**: Poppy Ring `-4400,1530`, Tansyfield `5956,-2943` (`--look -158`), Snow Cup `-1420,-4690`, the Foam Garden `-3050,7040`. **By a small lake** (#443): `-4452,3982` (`90`), `1750,262` (`210`), `-840,6460` (`285`). **Hedges**: `-4668,1024` (`90`), `1451,1845` (`117`), `-2240,3851` (`-142`). **Moonberries**, with `--hour 23`: `470,-815`,
`6024,-1516`.

| Region | A place in each part |
| - | - |
| Goldmead | plain `-2988,1744`, poppies `-5104,3728`, clover `-2616,2348`, buttercups `-5132,2252`, hedge lanes `-4668,1024` (`90`) |
| Brook Hills | plain `396,1120`, heather `-2128,204` (`60`), gorse `-236,1744`, bramble hollow `-92,512`, scabious `-988,1672` |
| Moss vale | plain `-1528,-176`, bluewick `344,280`, daisies `844,-1232`, wet meadow `580,-748`, roses `40,-144`, moonberries `470,-815` |
| Long Acres | plain `1184,1436`, cornflowers `2252,-716`, sunthread `952,2164`, yarrow `756,1868`, hedge lanes `1451,1845` (`117`) |
| North vale | plain `1096,-3284`, lupins `1276,-3064` (`180`), thistles `1592,-3588`, juniper `-988,-3576`, blue flags `32,-3572` |
| Eastern Downs | plain `2548,-2128`, scabious `3036,-2108`, clover and sunthread `2276,-1748`, juniper `3496,-1764`, thistles `3176,-1012` |
| Frostspine | bare `-1332,-4884` (`300`), crocuses `-5900,-3964`, heather `-1880,-3876`, juniper `-2204,-5712` |
| North coast | plain `1452,-5920`, asters `3468,-6616`, heather `-1196,-6720`, blue flags `-2620,-5900` |
| Western crags | plain `-3568,-1148`, gorse `-5640,-684`, heather `-6384,-1732`, starmallow `-6104,-128`, foxgloves `-3204,-656` |
| Gear Hills | plain `1120,3624`, yarrow `-188,2248`, roses `-1636,4448`, heather `-1096,4128`, thistles `-1732,2684`, moonberries `1204,4012` |
| Sedge land | plain `-5604,4168`, bluewick `-1820,4460`, tansy `-2196,3376`, blue flags `-1804,3652`, brambles `-3316,4252`, hedge lanes `-2240,3851` (`-142`) |
| Dry south | plain `5068,5724`, lavender `2312,4516`, sunthread `2964,5944`, juniper `1932,3096` |
| East coast | plain `6352,2156`, tansy `6584,-2556` (`180`), lupins `6348,-1556`, asters `6156,3052`, moonberries `6024,-1516`, roses `6416,1548` |
| Ironback | plain `3524,392`, heather `3052,2564`, gorse `5264,2168`, asters `3320,-828` |
| Moss Fens | plain `-936,6744`, buttercups `-80,6484`, starmallow `-392,6024`, moonberries `696,6380` |
| Cold shore | bare `-6512,192`, thrift `-5192,-5624`, asters `5808,-3580`, gorse `-1848,-6872` |
| Warm shore | bare `-5896,3260`, foamcups `-3236,6848`, lavender `6348,672`, roses `-5928,3080` |

#### What the meadows cost

What the flowers and the bushes add, in ms of the GPU, on the owner's laptop (RTX 5070 Laptop, 2026-12-28), with `tools/render_forest.gd --time 1 --meadows 0`: three turns with them and three without. No other render ran, but other work kept some
of the cores busy. "The owner's" are Medium with the owner's effects.

| Where | Medium, 1920 × 1080 | The owner's, 2560 × 1440 |
| - | - | - |
| Lupin field, `1276,-3064` (`180`) | 1.8 (4.8 to 6.5) | 1.4 (17.5 to 18.9) |
| Poppy Ring, `-4412,1468` | 0.8 (6.3 to 7.1) | 0.7 (19.4 to 20.1) |
| Hedge lanes, `-4668,1024` (`90`) | nothing (5.8 to 5.5) | nothing (17.7 to 16.3) |
| Heather moor, `-2128,204` (`60`) | 1.8 (6.4 to 8.2) | 1.7 (21.9 to 23.6) |

- **The hedges cost nothing to see**: they hide the grass behind them.
- **It is the flowers that cost, not the bushes**, and the wide drifts of a many-stalked kind most. The heather on the moor took 2.5 ms, until its mesh for afar lost its stalks, which nobody sees from there (220 triangles). With 112 it took 0.9 ms, but the flowers were scraps of paper from 8 m on.
- **Of the CPU** it is too little to tell from the rest, some half a millisecond at most.

[`tests/test_meadows.gd`](../../tests/test_meadows.gd) has a small ground of its own, with two parts and a ring; where flowers stand it sees only with a display (`xvfb-run`, without `--headless`).
[`tests/assets/test_worldgen_meadows.gd`](../../tests/assets/test_worldgen_meadows.gd) tests the tool on a made-up kilometre.

### The farmland

The fields round a town (#496): small and irregular, with hedges, ditches and gates between them, footpaths over stiles and planks, and what a farmer leaves standing. Honeywell and Reedby have them. Round Goldthorpe it is the opposite: [wheat to the horizon](#open-wheat) (#503). What a town
looks like, and why its fields are small or large, is in [Towns](towns.md#its-land).

[`tools/worldgen/build_fields.py`](../../tools/worldgen/build_fields.py) lays them out ([`farmland.py`](../../tools/worldgen/farmland.py)) by [`farmland.json`](../../data/world/farmland.json), and writes `world_build/fields/`. **`<town>.jpg` there is the map of the fields**: look at that first.
`--only x2z4` does only the towns with fields or footpaths in that tile.

- **When to run it**: after the ground, the trees, the groves, the rocks and the wonders, for the fields go round all of those; and then `build_regions.py` and `build_meadows.py`, in that order, which take what it found: the ploughed ground, the ditches and the paths, and what flowers there, with the hedges. So run them,
  with [`build_towns.py`](#the-towns) before those two, after a change to `farmland.json`, and after one to anything before them. For a try, all of them with `--only` for the same tiles.
- **A town gets fields by an entry in `towns`**, and no other way. A town without one has none.
- **Nothing that was there moves.** No tree, rock, road or water is touched, the land stays in its shape but for ditches and banks, and a field ends where one of those is in the way, or where it gets too steep. A row of trees that stood there becomes a border.
- **How they get their shape**: places in rows, each off its row and turned a little, and every bit of land goes to the nearest; the lines bend. Some two are made one, and what is too narrow to turn a plough on is left rough. What grows where goes by what it likes and by its neighbours, so that two of a kind seldom lie side by side.
- **What lies between two** goes by both, with the greediest first: cattle need a hedge or a fence, the town has fences, water has only a strip of grass. A hedge stands on a low bank, and a ditch is dug in the ground itself. Where a yard is closed off all round
  ([Plots](plots.md#when-there-is-a-fence), #547) that is the only fence: the field's goes over to it and stops, and between them is a strip of grass.
- **The footpaths** go the easiest way between their points, and rather along a border than through what grows. They cross a hedge or a fence by a stile, a ditch by a plank and a brook by a bridge; these are walked without jumping. A footpath can end among the fields of the next town (#500): that town, which comes later in the settings, opens what lies in its way and plants nothing on it. They never cross where two borders meet, because two stiles would stand in each other there, and a gate that a path goes through stands open, while one just beside a path is closed (#497). The grass beside a path is trodden short, so that one sees where it goes on.

**In the game**, [`Farmland`](../../scripts/world/farmland.gd) reads it:

- **What grows in rows** is drawn by [`CropField`](../../scripts/world/crop_field.gd), as [the flowers](#the-meadows) are: the GPU lists it each frame ([`crops.glsl`](../../scenes/world/crops.glsl)). It has three grids: tufts up to 32 m away, pieces of a row of 1.1 m up to 125 m, and pieces of 3.4 m up to 300 m. One walks through it and it bends aside, as the tall
  grass does, and the wind goes over it. Each town whose fields are that near has its own lists, so that one walks from the fields of one into those of the next. Farther away [the ground itself](#from-afar) has their colour.
- **What does not grow in rows** (clover, hay, pasture, fallow land) are parts of the meadows: the region `farmland` in `meadows.json`, which has no area of its own.
- **What stands there** is drawn by [`FarmThings`](../../scripts/world/farm_things.gd), as [the rocks](#the-rocks) are, and is solid near the player: hurdles, gates, stiles, planks, bridges, haystacks, haycocks, barns, troughs and scarecrows. They follow the slope.
- **`Farmland.crop_at(x, z)`** tells what is sown at a place.

| In `farmland.json` | What it does |
| - | - |
| `fields` | how `long` and `wide` they are, in metres, from and to; how many are `merged` with another; how far a border `bends` and `wavers`, and over how many metres; the `smallest`, in square metres, the `narrowest`, in metres, and the `steepest`, in degrees |
| `off` | metres that a field, or what grows on it, stays off a `road`, `water`, a `tree`, a `rock`, a `wood` and a `path` |
| `grows` | what can grow on a field: its `ground` (`ploughed`, `green`, `damp` or `fallow`), its `part` of the meadows, what it `likes` (`level`, `steep`, `dry`, `sunny`, `by_water`, `by_town`, `far`), and what goes round it (`beside`: a name in `edges`) |
| of those that are ploughed: `rows` | metres from plant to plant in a row, and from row to row; at least 0.18 |
| `edge`, `wavers` | metres of thinner growth along the rim, and how far a row wavers |
| `size`, `missing`, `colours` | from and to how large they are; how much is missing where the ground is poor; and the two tints between which it varies |
| `high`, `gives`, `afar` | how high it stands, in metres, how far the wind bends it, 0 to 1, and its colour [where the ground takes its place](#from-afar). After a change to one of these run `build_fields.py`, and nothing after it |
| `tones` | how much the leaves of what grows in rows [differ in tone](#the-undergrowth), 0 to 1. A piece of a row, farther away, has the tone of the soil |
| `edges` | for each neighbour (`road`, `town`, `water`, `wild`, or a `beside`) how likely each kind of border is |
| `kinds` | each border: how much it is `raised` (or dug, below 0) and how `wide`, whether it has `bushes`, its `part`, and how a path gets over it (`cross`: `stile`, `plank` or `gap`) |
| `hedge` | of which bushes, how much `larger` than elsewhere, metres from one to the next (`step`), how many are missing (`gaps`), and the `trees` in it, one `every` so many metres |
| `trees`, `lone` | the trees of the hedges with the room they need and their `size`, and which of them stand alone in a field |
| `gate`, `fence` | how wide a gate is and how far `from_corner`; how long a hurdle is |
| `paths` | how `wide` they are, metres of short grass `beside` them, of which `part`, and what each kind of land costs one who seeks the easiest way |
| of a town: `core`, `reach` | metres from its middle up to where the houses and gardens come, from and to, for a town that is not [laid out](towns.md#how-a-town-is-laid-out): of one that is, the fields go round its plots and streets (#497); and how far its fields go |
| `edges`, `hedge_trees`, `lone` | only where it is not as elsewhere (#500): what lies between its fields, as `edges` above; which trees stand in its hedges, and then also along its ditches; and which stand alone |
| `grows`, `things` | which share of its land has what; and how many scarecrows, haystacks, haycocks, barns, troughs and lone trees |
| `paths` | each footpath with an `id` and the points it goes `through`: `x, z`, `"town"` for the edge of the core, or the nearest end of a lane of a town that is laid out, or another town for its nearest road |

Of a town with open land there is [more to set](#open-wheat).

What a crop looks like (`edge`, `wavers`, `size`, `missing`, `colours`) and its `rows` are read by the game: after a change to those nothing has to be built. The models come from [`tools/generate_crops.gd`](../../tools/generate_crops.gd) and
[`tools/generate_farm_things.gd`](../../tools/generate_farm_things.gd), their textures from `tools/generate_crop_textures.py` and `tools/generate_farm_textures.py`. A crop needs four meshes, for farther and farther away, and `CropField.MAX_CROPS` counts them.

**To look at them**: `godot --path . scenes/debug/world_walk.tscn -- --at X,Z --look DEGREES`, and `--no-fields` for a walk without.

| Place | What is there |
| - | - |
| `-3365,1455` (`70`) | the back way into Honeywell, between clover and beans, to a stile. It begins at `-3915,1694`, on the road to Reedby, and goes over a bridge |
| `-3035,1519` (`90`) | in the wheat |
| `-3056,1380` (`20`) | cabbages, with the fields up to the wood |
| `-3240,1420` (`250`) | beans |
| `-3300,1650` (`20`) | the brook, with a hedge |
| `-3060,1185` (`55`) | a bridge and a stile on the path over the brook |

`XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_fields.gd` sends the real player along every footpath and cart track, in both directions, in about 11 minutes (with `-- --only to_the_sea` one of them). Run it when the fields, the ground or a model of a stile changed.
[`tests/test_farmland.gd`](../../tests/test_farmland.gd) has one field and a few things of its own; [`tests/assets/test_worldgen_fields.gd`](../../tests/assets/test_worldgen_fields.gd) lays fields out on a made-up kilometre.

#### Open wheat

Round Goldthorpe (#503) there are hardly any hedges: 76 fields of 237 hectares, nearly all of them wheat, from the river in the north and the wood in the east to the sea, and up the slopes in the south. Why, and who took the hedges out, is in [`docs/towns/goldthorpe.md`](../towns/goldthorpe.md).

- **One field goes on into the next**: what lies between two of them is mostly nothing (`"nothing"` in `edges`). One only sees that the rows go another way, or that one stands a little riper than the other.
- **It is high**: 1.34 times as high as elsewhere (`tall`), about 1.4 m. It comes to the chest of a human, and a gnome is not to be seen in it. His camera is above it, so he sees where he goes.
- **Cart tracks go straight through it, as people make them**: from one end to the other by sight, and so never by a ruler, with a strip of grass beside them.
- **What stands in it** was mostly left over: a few metres of hedge or of bank where two old fields met, a gate that is shut between two bushes with nothing on either side, one small field with its hedge still round it, a barn, and the old pear tree that stands alone.
  The windmill that one sees over it is of the town: it is on the Larkins' [plot](plots.md#a-town-of-wheat-and-horses) (#505). The pear tree (`pear_old`, #564) is 15 m high, so one sees it over the wheat from 250 m and more. It is the only one.
- **Nobody drove it round the trees**: it goes up to every tree, grove and row that was there, and keeps off them, the roads, the water and the small lakes as all fields do.

What a town with open land has in `farmland.json`, beside what every town has:

| Of a town | What it does |
| - | - |
| `outline` | the land that its fields lie in, as places `x, z` round it, instead of `reach`; its edge wanders up to 16 m from the lines between them |
| `lowest` | metres above the sea below which nothing is sown |
| `fields`, `tall` | only what is not as elsewhere: how large its fields are, as `fields` above, and how many times as high something stands |
| `tracks` | each cart track, with an `id` and the points it goes `through`, as the footpaths have them. They belong to the fields, not to the roads: no traveller takes them |
| `sown` | fields of which is set what grows in them, by a place in them |
| `crofts` | small fields in between: `at`, how `long` and `wide`, how far they `turn` (radians), what `grows` there, and their `edge`, a name in `kinds` |
| `traces` | how `many` pieces of old hedge are left, how `long`, how many of them go round a corner, and which `kinds` |
| `old` | the same, put there by hand as a `line`, with a `gate` in its middle or not |
| `placed` | a tree or a thing by hand: `kind`, `at`, its `size` or `turn`, and how many metres stay `free` round a tree |

A town that comes later in the settings keeps its fields 14 m off those of the towns before it.

**To look at it**, with the same command as above:

| Where | What |
| - | - |
| `-4470,1912` (`212`) | on the road from Reedby, just before the river: walk on, and the land opens |
| `-4761,2193` (`238`) | the same road, 400 m farther on: wheat on both sides, and poplars |
| `-4640,3420` (`309`) | in the wheat on the rise in the south, with the sea at the end of it. Here the wind is best, with `--wind storm`, and with `--look 30` across it |
| `-5880,2820` (`110`) | near the sea, and all of it uphill from there. With `--body gnome` one sees nothing of oneself |
| `-5560,2662` (`98`) | the track from the sea to the town |
| `-4782,3370` (`5`) | the track from the south, by the barn |
| `-5425,2345` (`240`) | the pear tree |
| `-5294,2846` (`285`) | the gate that is shut |

#### From afar

Wheat that stops 300 m away would be a ring round the player, and to draw it to the horizon would cost too much. So the ground takes its place there (#503): `build_fields.py` writes for every 2 m (more where the towns lie farther apart) which colour the crops give the land, how high they stand and how far
they bend, in `world_build/fields/afar.bin`; [`CropField`](../../scripts/world/crop_field.gd) gives those maps to [`ground.gdshader`](../../scenes/world/ground.gdshader).

- **The ground gets their colour and rises to their tops** before the last pieces stop: the colour comes between 135 and 240 m away, the height between 186 and 255 m. So nothing sinks or ends there, and the edge of a field against a road or a meadow stays where it is.
- **The waves go on over it**: both shaders have the same `crop_wave()`, letter for letter, and the same slow changes of colour over hundreds of metres, so that it is nowhere one flat tone. A test compares the two texts.
- **The colour is measured, not guessed.** `afar` in `farmland.json` is what the large pieces look like from 60 to 300 m away on the screen, by day, in the evening and at night. It is darker and more yellow than one ear: between the ears one sees shade. After a change to the textures or the `colours` of a crop it has to be looked at again.

#### What the farmland costs

The GPU, in ms, on the owner's laptop (RTX 5070 Laptop, 2026-12-30), with `tools/render_forest.gd --time 1 --fields 0`: three turns without the crops and what stands on the fields, and three with them. No other render ran, but other work kept some of the cores busy.
"The owner's" are Medium with the owner's effects.

| Where | Medium, 1920 × 1080 | The owner's, 2560 × 1440 |
| - | - | - |
| Cabbages, `-3056,1380` (`20`) | 6.3 to 6.2 | 18.1 to 16.5 |
| In the wheat, `-3035,1519` (`90`) | 6.7 to 7.4 | 16.9 to 15.0 |
| In the beans, `-3240,1420` (`250`) | 4.9 to 3.9 | 17.0 to 11.2 |
| The back way, `-3365,1455` (`70`) | 7.4 to 7.6 | 19.6 to 20.6 |

And looking out over the [open wheat](#open-wheat) of Goldthorpe (#503, 2027-01-01), in the same way; "without" is also without the colour that the ground has of it from afar. No other render ran, but another job did.

| Where | Medium, 1920 × 1080 | The owner's, 2560 × 1440 |
| - | - | - |
| In the wheat on the rise, `-4640,3420` (`309`) | 4.6 to 3.8 | 14.2 to 9.0 |
| In the wheat by the sea, `-5880,2820` (`110`) | 4.8 to 4.9 | 14.2 to 11.1 |
| On the road between it, `-4761,2193` (`238`) | 5.0 to 5.4 | 15.2 to 14.8 |
| The track from the sea, `-5560,2662` (`98`) | 5.4 to 5.9 | 16.1 to 14.9 |

- **A field costs at most a millisecond, and mostly less than none**: what grows on it hides the ground and what is behind it. On Medium the GPU had little to do, so its clock may have been low, and those numbers are only a rough guide.
- **Of the CPU** no difference was found between a walk with the fields and one without: 12 to 23 ms both ways, which other work on the machine decided.

### The towns

The houses that stand on the land (#493): one walks in from the road, through the door and up the stairs, without loading. Since #497 a whole town stands there, Honeywell, with its streets, gardens and yards; how such a town is thought out and described is in [Towns](towns.md#how-a-town-is-laid-out). How a house is made, and what there is of it from near and from afar, is in [Houses](houses.md#in-the-world); what a town is, in [Towns](towns.md).

**Which house stands where** is in `data/world/towns/<settlement id>.json`, such as [Honeywell's](../../data/world/towns/honeywell.json). A town gets houses by such a file, and no other way; without one the world is as it was.

| Of each of its `houses` | What it is |
| - | - |
| `house` | which one of `assets/houses/`, by its id |
| `at` | x and z of its middle |
| `faces` | which way its front looks, in degrees from north over east |
| `over` | only over a lake: how many metres it stands over that, on its own piles (#500) |
| `id` | only when the same house stands twice: a name of its own, that no other house of any town has |

[`tools/worldgen/build_towns.py`](../../tools/worldgen/build_towns.py) puts them on the ground that is there ([`towns.py`](../../tools/worldgen/towns.py)), in about 5 s, or 60 s for a town that is laid out, and writes `world_build/towns/`. A house that is new or was built again is also cut into the parts that the game loads
([`finish_towns.gd`](../../tools/worldgen/finish_towns.gd)), in about 4 s.

- **A plan makes it a town** (#497, [`town_plan.py`](../../tools/worldgen/town_plan.py)): with `streets` in its file, each house gets its [plot](plots.md#in-the-world), and the common land is built. Only those plots are built that changed, on all cores: all of Honeywell's in 25 s.
- **What is of the town is painted by it**: its streets are roads for the ground, and between the houses the land is green, as grazed and watered land is, also where it would be dry.
- **After a change to a street, a plot or a green, run `build_fields.py` before it**, for the fields go round the town. It reads the plan itself. So the order is fields, towns, regions, meadows.
- **After a change to land that is kept `free`, begin with `build_groves.py`** (#505), which leaves the trees of the open land out there and says how many, and go on with all below it.
- **A town is as large as its streets** (#505): a house belongs to it when it is in the circle of the settlement, or within 60 m (`FROM_STREET`) of a street of its plan.
- **When to run it**: after the ground, the water, the trees, the groves, the rocks, the wonders and the fields, for it looks at all of those; and again when one of them, a file of a town or a house changed. After a house was built again, run `godot --headless --import` before it. **When it says that what is dug, or a street, changed, run `build_regions.py` and `build_meadows.py` after it**, in that order; else nothing.
- **For a try** `--only x2z4` does only the towns with something in that tile, and the two others take the same. All towns together take seconds, so it is seldom needed.
- **It moves nothing.** It stops, and names the place, when a house would stand in a tree, a rock, a road, water, a footpath, a field or another house, or off the town's land. Then nothing is written, and the towns stay as they were. Turn the house or move it; the core of the fields in `farmland.json` is where there is room.
- **How high it stands**: as high as the highest ground under it, less what fits under its floors. Where the ground falls away, its walls go on down in stones, and steps go down from its doors.
- **What is dug**: only where the ground would stand more than 0.2 m up its walls, or fall away more than 0.8 m under them. Then a level place is cut into the slope, for the house and 1.6 m round it, with a bank behind it. It never takes more than 2.5 m. Where more than 1.8 m would have to go, the lower side is raised instead, by at most 1.4 m, as people do who build on a slope (#497); the Fairweathers' house on the north side of Honeywell stands so. A house is still better turned along the slope. A house that is `sunk` in the town's file is dug so much deeper than that, for who lives in a bank (#579); the bank against its walls belongs to the house.

**In the game**, [`Towns`](../../scripts/world/towns.gd) reads it, and hangs under the terrain as the [caves](#a-cave) do:

- **The floors are ground too**: `GroundHeight.floor_under()` gives the floor of the room somebody is in, also of two over each other, and that of a stair. So a game that is [saved](saves.md) upstairs goes on upstairs, and nobody is put on the roof.
- **The ground is left out in a cellar** (#510) and nowhere beside it: `build_towns.py` writes where, from `House.cellars()`, and [`CellarGround`](../../scripts/world/cellar_ground.gd) does the rest in memory, as the caves do.
  - Terrain3D can only have a hole round a vertex, up to 4 m across. What that takes beside the cellar is put back as a body and a mesh of its own, drawn by [the ground's shader](../../scenes/world/ground.gdshader), so that no edge is seen or felt. The hole goes 0.12 m into the cellar's walls.
  - Farther away than 104 m the ground is drawn whole: its coarser rings would have a hole wider than the house.
  - **No `discard` in the ground's shader.** That would be simpler, and it was tried: it cost 28 ms a frame on Medium and 25 ms with the owner's effects, wherever one stood (2026-12-31).
  - Who asks for the ground's height with `GroundHeight.at()`, or for its slope with `normal_at()`, gets it as if there were no cellar. Terrain3D's own `get_surface_height()` and `get_normal()` give NAN there.
- **The land gives way**: no grass, flowers or litter within its walls; right beside them they grow. Trees, bushes and stones are kept away when it is built.
- **Planks are ground too** (#500): over the lake `GroundHeight.floor_under()` gives the walkway for who is on it, and the bed for who swims under it.
- **The weather stays outside.** What falls stops at the roof, by [the look upwards](sky-and-weather.md) that is also used under a rock; a house that comes nearer and gets solid has it look again.
- **Every house is a place** in the walk's list (P), by its id: one arrives before its front door, or before the gate of its plot. So are the `places` of the town's file. With a room after it one starts inside: `--at hobday.kitchen`. The rooms' ids are in the file of the town's people, in [`data/towns/`](../../data/towns/honeywell.json).

```sh
godot --path . scenes/debug/world_walk.tscn -- --at honeywell_road             # where the road comes in, to walk through the town
godot --path . scenes/debug/world_walk.tscn -- --at honeywell_green --hour 19.6   # on the green, at dusk
godot --path . scenes/debug/world_walk.tscn -- --at honeywell_ford             # from over the brook
godot --path . scenes/debug/world_walk.tscn -- --at honeywell_museum           # before the gate of the museum of beehives
godot --path . scenes/debug/world_walk.tscn -- --at reedby_landing             # where the roads of Reedby end, before the Planks
godot --path . scenes/debug/world_walk.tscn -- --at reedby_planks --hour 20.5  # on the Planks, by the alehouse
godot --path . scenes/debug/world_walk.tscn -- --at reedby_june                # the grazing land in the middle of it, by its board
godot --path . scenes/debug/world_walk.tscn -- --at reedby_strand              # before the walking boat; or --at punctual, at its stairs
godot --path . scenes/debug/world_walk.tscn -- --at goldthorpe_road            # where the north road comes in, past the wheat and into the town
godot --path . scenes/debug/world_walk.tscn -- --at -5300,2905 --look 76       # from the wheat by the sea, with the white Hall over it
godot --path . scenes/debug/world_walk.tscn -- --at goldthorpe_pound --hour 19.3  # on the Pound, at dusk, before the inn
godot --path . scenes/debug/world_walk.tscn -- --at goldthorpe_headland        # before the line of the race track, to run a lap
godot --path . scenes/debug/world_walk.tscn -- --at goldthorpe_stand           # behind its stand; or --at goldthorpe_dip, goldthorpe_ring, goldthorpe_far_bend
godot --path . scenes/debug/world_walk.tscn -- --at hobday --hour 18.5         # before the gate, in the evening
godot --path . scenes/debug/world_walk.tscn -- --at hobday.landing             # upstairs
godot --path . scenes/debug/world_walk.tscn -- --at -3080,1400 --look 261      # from the fields, to walk to it
godot --path . scenes/debug/world_walk.tscn -- --at -3080,1400 --no-towns      # the land without it
```

`XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_towns.gd` sends the real player to every door of every house (`--only hobday` for one, by the id of the house): along the streets from where the road comes in, by the gate of the plot, which it opens, in with the key, up the stair and down, down into a cellar and up again, and out. In the house it goes round what stands there. Where streets end on a square it goes straight over that, and where they end at a footbridge, over the bridge (#505). Over a lake it goes along the walkways, and to a door over the water through the house; to a house for gnomes goes a gnome (#500). A plot without a house, such as the museum, it enters from the road too, and goes to every place that it names (`--only museum`). Run it when a town, a house or the ground changed. With `--time`, under `xvfb-run`, it does so in real
time and names every frame that took too long.

**A walk also fails on what the engine reports** (#530), this one and those over the lakes, the bridges, the footpaths and the climbs (`tools/worldgen/engine_errors.gd`): the player gets into a house whose walls are not drawn too. When the memory of the graphics card is full (`VkResult error -2`), Godot can't make the buffers of what comes near, and goes on without them: walls and doors are missing, and a flood of errors names the models ("Vertex amount (1115) must be a multiple of … (3)", "Parameter "vertex_array" is null"), though nothing is wrong with them. The walk then says that the card was full. It happened while two worlds were drawn at once, so draw one at a time.

[`tests/test_towns.gd`](../../tests/test_towns.gd) has the game on a small world of its own with one house: saving and going on upstairs, the floors, no rain and no grass indoors. [`tests/test_towns_cellar.gd`](../../tests/test_towns_cellar.gd) has the same with a cellar. [`tests/test_towns_near.gd`](../../tests/test_towns_near.gd) has what is there at which distance, and 36 houses side by side. [`tests/test_towns_plots.gd`](../../tests/test_towns_plots.gd) has a plot, a street and the map of the grass. [`tests/assets/test_worldgen_towns.gd`](../../tests/assets/test_worldgen_towns.gd) stands houses on a made-up kilometre, and [`tests/assets/test_worldgen_town_plan.gd`](../../tests/assets/test_worldgen_town_plan.gd) lays out a hamlet there.

#### What the towns cost

The GPU, in ms a frame, on the owner's laptop (RTX 5070 Laptop, 2026-12-30), with `tools/measure_world_walk.gd`, by day; no other render ran, but other work kept some of the cores busy. "The owner's" are Medium with the owner's effects. On Medium the GPU was at work for less than all of the time, so its clock may have been
low and those numbers are a rough guide.

| Where | Medium, 1920 × 1080 | The owner's, 2560 × 1440 |
| - | - | - |
| Before the house, `-3110,1396` (`251`): without it; with it | 6.0; 5.8 | 21.4; 21.6 |
| In its kitchen | 3.2 | 11.1 |
| Upstairs | 3.2 | 10.7 |
| 35 of the Hobdays' house, 31 in view, `-3052,1240` (`220`): without them; with them | 7.9; 7.8 | 24.5; 23.5 |
| The same 35 from their middle, `-3168,1408` (`0`): without them; with them | 7.2; 7.3 | 23.8; 21.4 |
| In the kitchen, with the 34 others round it | 3.9 | 12.5 |
| In the middle of Honeywell, on the green, `-3113,1385` (`312`) (#497): without the town; with it | 7.4; 9.2 | 24.8; 26.9 |
| By the well, `-3107,1376` (`300`): without; with | 7.2; 8.9 | 25.3; 26.5 |
| Where the road comes in, `-3077,1487` (`336`): without; with | 7.7; 9.3 | 25.2; 25.1 |
| On the landing of Reedby, `-4085,1852` (`170`), over the lake (#500, 2026-12-31): with it | 6.9 | 21.6 |
| On the Planks, `-4083.6,1895` (`20`), with the whole town in view: with it | 7.5 | 20.9 |
| On the Pound of Goldthorpe, `goldthorpe_pound` (`334`) (#505): with 14 of its 35 houses built (2027-01-01); with all of it (2027-01-02) | 8.0; 8.4 | 20.9; 21.5 |
| Where the north road comes in there, `goldthorpe_road` (`188`), the same | 6.8; 7.2 | 19.2; 23.8 |
| Before the line of its race track, `goldthorpe_headland` (`70`), with all of it | 7.3 | 21.1 |

- **A town of 35 houses costs nothing that one can measure outside**: they hide as much as they are. Indoors the others take about 1 ms. So 34 m for the rooms is no problem, and needs no shorter distance.
- **A whole town, with its plots, takes about 1.7 ms more on Medium** and 0 to 2 ms with the owner's effects, and 1700 more draw calls (6900 without it, 8600 with it), measured on 2026-12-31 (#497). A frame on Medium went from 8.5 to 9.2 ms to 11.1 to 12.0 ms, with the processor's part, with other work on the machine (a load of 7 to 19). So the plots cost more than the houses: their hedges, fences and beds hide little.
- **Reedby is about as dear as Honeywell**: 2050 draw calls in that view from the Planks. The shadows of the lamps in the trial cave, 3.6 km away, came on top of that until they went out from afar (#522): with that the draw calls there went from 23,900 to 7,200, and a frame, with the processor's part, from about 20 to 10 ms (single runs on Medium at 1920 × 1080, with the GPU partly idle).
- **A walk through it has no jerks**: from the road along the streets to two houses, in and out, on Medium, the middle one of 7288 frames took 16.4 ms and the longest 40.5 ms (`walk_towns.gd --time`, with little else running). Under a load of 13 there were jerks of 40 to 100 ms.
- **Goldthorpe as a whole is no dearer than the other two towns** (#505): 3600 draw calls on the Pound (2600 with the first 14 houses), 3200 from the north road and 2100 at the track. The 21 houses that came after those take 0.4 ms on Medium on the Pound and 0.6 ms with the owner's effects. So the 150 m in which what lies round a house is there (`TownPlot.THERE`) can stay. Dearest is the view from the north road, over the whole length of the town, with the owner's effects.
- **Running through Goldthorpe has no jerks either**, with all its houses: from the north road over the Pound to the Hall, in and out, on Medium, the middle one of 28254 frames took 8.0 ms, 99 of 100 less than 13.4 ms and the longest 49 ms; on the way into its other rooms the longest took 23 ms (`walk_towns.gd --time`, with nothing else running, 2027-01-02). There was one, of 0.1 s, where the rooms of the Hall came: [what is solid is built a little in each frame](houses.md#in-the-world) since. What that tool itself needs to find its way round something, 180 to 370 ms, is not in its times.
- **35 of one house share their meshes.** Of different ones each has about 6 MB of files, of which the 5 MB of the outside and the rooms are only there within 120 and 64 m. What that takes of the memory was not measured.
- **Godot has room for 64 reflection probes, and crashes past that**: it did so with 13 houses side by side (#494). A probe that was drawn once keeps its place for as long as it is in the world, also when it is hidden. A house lights its rooms by them, so `House` has them only while it is shown, and
  frees them after. The rooms are shown of the 20 nearest houses at most (`Towns.MOST_SHOWN`), each with one probe, and only the nearest house has one more for each of its rooms: at most 27 for the Hobdays' seven, 30 for a house of ten, and 36 for a larger one, of which only the 16 rooms nearest to the player have theirs (`House.MOST_LIT`, #504). The caves and the water have 16 in the whole world. A walk through 36 houses wall to wall, with all their doors open and with drawing on, had at most 43 of all of them. On the run through Goldthorpe there were at most 35 (#505).

### Tracks in snow and sand

Feet leave prints in snow and sand, and kick up what is loose (#335). `GroundTracks`
([`ground_tracks.gd`](../../scripts/world/ground_tracks.gd)) does it, for the player and for every NPC near by, on the
walk and in the game.

| Ground | A print | It lasts | At the feet |
| - | - | - | - |
| Snow | 7 cm deep, with a raised, crumbly edge and dragged toes; blue inside, as shade in snow is | 10 minutes | white puffs, that hang for a second |
| Dry sand: the beach, the desert | a dimple of 3 cm whose walls slid in, without a clear shape | 100 seconds | a little sand, that falls soon |
| Wet sand: the beach by the sea, sand banks in rivers | 1.3 cm, sharp, with heel, ball and toes; darker and smoother | 4 minutes, or until a wave comes | nothing |

Rock, soil, grassland and the hard ground in the desert take none. Where two grounds meet a print gets as much shallower as
there is less of the soft one, and on a stone or a crust in the sand there is hardly any of it. [A road](#the-roads) is trodden firm: it
takes none, and right beside it the snow or the sand takes all.

- **Where a foot comes down is read from the bones**, not from the clip: `Footfalls`
  ([`footfalls.gd`](../../scripts/world/footfalls.gd)) sees the ball of a foot come to the ground and stay behind as the body goes on, and lift again. So a
  print has the foot's place and direction in every gait and on both kinds of rig. Who runs presses deeper, and who lands
  deepest. A foot that turns or slides where it stands leaves another print. Whatever stands above the ground, as a stone or a floor, and
  whoever swims or flies, leaves none.
- **The body sinks in as deep as the foot does**, or it would stand on top of its own print. It moves only what is
  seen, not the player's collision. That the feet are on a slope at all is
  [for every ground](player-character.md#feet-on-the-ground).
- **The prints are in a map of heights on the GPU**, round the player: 1024² to 4096² of 1 to 2 cm, so 9 to 25 m far
  ([`tracks.glsl`](../../scenes/world/tracks.glsl) presses them in and fills them up). The map moves as
  [the grass's](#the-grass) does: a place always has the same texel, so nothing swims. The prints fade out before its edge. Those
  outside it are remembered until they have filled up, the last 1500 of them, and pressed in again when the player comes back.
- **The ground's shader draws them** ([`ground_tracks.gdshaderinc`](../../scenes/world/ground_tracks.gdshaderinc)): slope,
  colour and how light gets in, and within 9 m of the eye it looks into a print, whose near wall hides its floor. The ground's
  mesh is 2 m wide, so the outline of a slope has no dents in it. Ripples and crumbs are gone where a foot has been.
- **A puff** ([`foot_puffs.gd`](../../scripts/world/foot_puffs.gd)) is a few soft clouds and some grains, which a shader moves by itself.
- **Nothing is saved**: after loading, the ground is untouched. The prints would have filled up by themselves anyway.
- **The setting "Footprints"** ([Settings](settings.md)) is off, low, medium, high or ultra. Off takes the prints, the puffs and the sinking away.

What a foot does is in data, so another soft ground (mud, ash) needs only an entry under `tracks` in
[`ground_mix.json`](../../data/world/ground_mix.json), and its name at the ground:

| Setting | What it does |
| ------- | ------------ |
| `deep`, `rim` | how deep a walking foot presses, and how high the edge is raised round it, in metres |
| `wall`, `ragged` | how wide its walls are, and how uneven its edge is, in metres |
| `sole` | how clearly it has the shape of a foot with its toes, from 0 (a long hole) to 1 |
| `drag` | how far the toes drag, in metres |
| `sinks` | how deep the body stands in it, in metres |
| `lasts` | the seconds in which a print fills up |
| `puff`, `puff_colour`, `puff_hangs` | how much flies up (0 for nothing), its colour, and for how many seconds, more or less |

**What it costs**, of the GPU, in ms a frame, without → with the prints → with five puffs of snow in the air too, from eye level behind the
player, by turns, the mean of 3 (2026-12-26, the owner's laptop, with other work on the machine):

| | Low | Medium | High | Ultra | The owner's, 2560 × 1440 |
| - | - | - | - | - | - |
| Snow | 3.62 → 3.29 → 3.42 | 6.26 → 6.47 → 6.62 | 15.36 → 15.67 → 15.90 | 20.29 → 20.54 → 21.71 | 26.97 → 26.71 → 26.95 |
| Desert | 2.64 → 2.58 → 2.70 | 4.87 → 4.86 → 5.10 | 10.31 → 10.17 → 10.53 | 15.40 → 15.85 → 16.08 | 18.68 → 18.77 → 18.92 |
| Beach by the sea | 2.87 → 2.91 → 3.01 | 5.49 → 5.49 → 5.80 | 10.58 → 10.69 → 11.10 | 18.38 → 18.25 → 18.57 | 22.94 → 20.94 → 21.19 |

On Medium that is at most 0.2 ms for the prints and 0.3 ms for the puffs of a run. The prints are within the noise: some
of their differences are below 0, on the beach with the owner's settings by 2 ms. Where no print is near the ground's
shader draws as before. The jobs that press prints in and fill them up come on top and were not timed: a print is some
50 × 50 texels, and each frame a 64th of the map is filled.

**How calm they are**, [measured](#pictures-of-the-grounds) as the ground is, on Medium, behind the player: 0.0 % of the pixels flicker in the desert, with the prints and without.

The look test, with pictures or a film of a walk, and the measurements:

```sh
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 -s tools/render_tracks.gd -- --out DIR --at snow --hour 18.3 --film
```

**Not solved yet**: at noon the tracks in snow and on a dry beach are faint, and a puff of snow hardly shows against snow in the sun;
with a low sun both are clear. The owner looked at the prints and the puffs on 2026-12-26 and approved them as they are.
Everyone leaves the print of a bare foot, for there is no footwear yet. The grass doesn't use the map: it bends only for
the player.

### Glints, and what the wind blows

Snow and dry sand glint in the sun, and gusts drive them over the ground (#336). `LooseGround`
([`loose_ground.gd`](../../scripts/world/loose_ground.gd)) does it, on the walk and in the game. **The owner approved the look** on
2026-12-27, from films of the snow and the desert at noon, in low sun and by moonlight: the glints as they are, which are the same in
any wind, and what blows as that of a strong wind.

- **A glint** is a grain that mirrors the light to the eye. The ground's shader
  ([`ground_loose.gdshaderinc`](../../scenes/world/ground_loose.gdshaderinc)) divides the ground in squares of 2 cm, each with a
  grain that leans its own way, and lights the few that lean halfway between the eye and the sun or the moon. So they go out and
  others light up as one moves, and by moonlight they are faint. There are none in the shade: that is why the ground's shader has a
  `light()` of its own, for a shadow lets a quarter of the sun through, in which they would still show. It repeats the light of the
  engine: with the glints off, 12 views of snow, desert, grassland and mountain, at noon, in low sun and by moonlight, were within 1 of 255 of
  those with the engine's own. An upgrade of Godot that changes its light has to be followed there.
- **They are no noise**: a glint is a dot of about two pixels, never less, the squares get larger with the distance, so that there are
  about as many everywhere on the screen, and they fade out before 14 m from the eye.
- **The wind is that of [the grass](#the-grass)**: the same gusts. In a strong wind they cross the land at 5.5 m/s, and only a strong gust drives snow and
  sand along. Standing in one place one sees something blow within 10 m for about 5 s (mostly 3 to 10), and then nothing
  for 8 to 9 s (mostly 3 to 15, at times 40).
- **It goes by [how strong the wind is](wind.md)** (#396): in a calm and in a breeze, which is 70 % of the time, nothing blows. From a fair wind on it is
  more, and more often; in a storm half as much again as in a strong wind, and most of the time.
- **Streaks run over the ground** in it, up to 90 m away, drawn by the ground's shader: lighter where it is thick, with some shade between,
  for snow can hardly be lighter than snow.
- **Low veils go along** ([`blown_veils.gd`](../../scripts/world/blown_veils.gd)): rows of soft clouds, 40 to 110 cm high, which start within
  40 m of the player and follow the ground for 2 to 3 seconds. They fade out at the ground, so there is no edge.
- **Off a ridge** a plume goes on into the air: where the ground falls away behind the wind, up to 350 m away.
- **More where it is open**: a hollow has less than a height.
- **Not indoors**: a veil doesn't set out under a roof, and is gone before it comes to a wall, for it looks for both when it sets out; and there
  are no streaks round who is under a roof or in a cave. The continent has no buildings yet; the tests set a wall and a roof.
- **Settings** ([Settings](settings.md)): "Glints", on or off, and "Blowing snow and sand", off to ultra. Low has neither. With "Reduce motion"
  nothing blows; the glints stay, for they move only as one does oneself.

What lies loose on a ground is in data, under `loose` in [`ground_mix.json`](../../data/world/ground_mix.json), with its name at the
ground: snow, dry sand on the beach and in the desert, and sand that blows over the hard ground there. The wet edge of a beach has none.

| Setting | What it does |
| ------- | ------------ |
| `glints` | how strong its glints are, from 0 to 1 |
| `blows` | how much of it the wind takes along, from 0 to 1 |
| `colour` | its colour in the air |

**What it costs**, of the GPU, in ms a frame while it blows (2026-12-27, on the owner's laptop, one run, without another render). Differences
below about 0.2 are noise:

| | Without | Glints | Blowing | Both |
| - | - | - | - | - |
| Medium, 1920 × 1080: snow on a ridge · desert | 6.1 · 5.4 | 0.0 · 0.0 | +0.3 · +0.4 | +0.1 · +0.2 |
| The owner's settings, 2560 × 1440: the same | 25.7 · 18.0 | 0.0 · +0.1 | +0.3 · +1.2 | +0.5 · +1.2 |

The look test, a film of a walk while a gust comes by, and with `--time` the measurement:

```sh
xvfb-run -a -s "-screen 0 2560x1440x24" godot --path . --fixed-fps 30 -s tools/render_loose_ground.gd -- --out DIR --at snow --hour 17.5
```

**Not solved yet**: the plumes off ridges are faint, and easily missed. On sunlit snow the veils stand out little; they are clearer against
dark ground and in low sun. Who looks along the wind down a steep slope sees them as short bars across it.

### The water

```sh
tools/worldgen/build_water.py    # after build_ground.py: 1 to 2 minutes, and it checks its own work
```

It took 60 to 85 s on 2026-12-26, with other work on 3 to 8 cores.

It makes the surfaces of the lakes, the rivers and the brooks, in `world_build/water/`
(gitignored, 293 MB, of which 259 MB for the brooks, the steep rivers and their stones), from the heights and `water.json` of the
[detailed ground](#the-detailed-ground), whose environment it needs. The sea is not
in them: that is Terrain3D's ocean mesh, with [a look of our own](#the-sea).

- **The water has its vertices where the ground has them**, and goes on to the first
  ones that are dry. So it always ends inside its banks. Only the middle of a lake and of a
  large river has larger triangles, where that is at most 4 mm off. The four lakes and 40 rivers are
  214 meshes, one for each 512 × 512 m with water in it, of 862,000 triangles together, without [the steep parts of the
  rivers](#the-steep-upper-part-of-a-river), which are ribbons, and [the rapids](#the-rapids-of-the-wide-rivers). With the ten
  rivers before #303 they were 94, of 436,000 (16 MB).
- **The brooks are ribbons** (#291; [The brooks](#the-brooks)): 1,719 meshes more with those of the steep rivers and the rapids, one for each 256 × 256 m
  with any in it (64 × 64 m of rapids), of 4.97 million triangles together. They have a material of their own,
  [`brook_material.tres`](../../scenes/world/brook_material.tres), with the same shader: a brook is
  so shallow that one sees its stones everywhere, and its ripples are smaller. Beyond 1.4 km they are
  not drawn: there one of 2 m is less than a pixel wide.
- **The brooks and their stones are only read near the camera** (#367), by
  [`brook_water.gd`](../../scripts/world/brook_water.gd), a mesh in each frame, the nearest first, which takes 0.7 ms and
  at most 1.5 ms. The start takes 60 ms and 72 MB of memory for the lakes and the rivers. With the smaller brooks of
  before #367 it was 135 ms and 205 MB for all of them, and it would have been 230 ms and 400 MB now.
- **A brook becomes the water that it ends in** (#362): another brook, a river or a lake. Its ribbon
  goes on in that, and both surfaces lie there. Over the first metres (1.6 m, and 0.8 m more for
  each metre that it is wide, or up to the middle part of a small brook) its level and its current
  turn into those of the other, it takes a river's bluer colour, and it fades away over the other.
  The fade follows the edge of the other water, unevenly. In a brook it begins only where the
  surface of that is level: nearer the bank the surface goes down into the bed, and from the other
  side one would look over it at a stream that is half gone. So no edge of a mesh shows, no gap
  opens, and the ripples of the side brook die out in the larger one. Each vertex of a brook has two
  numbers for it ("gone" and "river" in `water.json`), and the brooks are drawn after the rivers, and each
  brook after the one that it ends in. Water built before that has to be built again.
- **Where rivers meet and part there is one surface** (#304). Its level, its current, its metres to
  the sea and its width go over from one river to the other, by how far a place lies in each.
- **The build checks itself**, and writes nothing if something is wrong: no water
  ends in the open, there is no step in the water of a river of 40 m or more, and every river has
  water at its level all along. After a new
  ground, build it again; the walk below says so when it is of another ground.
- **To load it**, see [`built_water.gd`](../../tools/worldgen/built_water.gd): a
  `MeshInstance3D` for each mesh of the lakes and the rivers, a node for the brooks, one for their stones and one for the boulders of the rapids, and
  the settings of the sea. The water has no
  collision: the player [swims](player-character.md#swimming) by the
  [water level](#the-water-level).
- **The look** is [`water.gdshader`](../../scenes/world/water.gdshader): ripples that
  run with the river, white where it falls fast, and clear only at the edge, so that
  the stones of a river's bed hardly show. Far away, where the ground is drawn in
  triangles wider than a river, the water is drawn slightly nearer than it is, or
  the ground would cover it in patches. Its edge is then where its own depth, which each
  vertex has, comes to nothing: without that a brook on a far slope was as wide as its mesh (#290).
- **How fast it runs** goes by the root of its fall, and a shallow stream is held back by
  its bed: mostly 0.3 to 1 m/s where one can swim, up to 2.5 m/s in a few places, which is
  less than a swimmer who sprints, and up to 4 m/s in the steep brooks and in the rapids. At its banks a river
  is half as fast as in its middle.
- **How deep the water is**, for its colour and its soft edge, is measured from its
  surface, square to it, to what one sees through it (#293). Measured in height it was
  nothing where a river climbs: there the bed that one sees through the water is higher
  than the water in front of it. It holds from under water too.
- **A river becomes the sea** (#288). Over its last 55 m, or 1.2 times its width if that is more, its
  white dies out and its water takes the colour and the clearness of the sea's
  ([`sea_colour.gdshaderinc`](../../scenes/world/sea_colour.gdshaderinc), which both
  shaders use, with the depth right below it), and over the last 4 m it fades away over
  the sea that lies under it. A river of more than 40 m fades over 0.6 m for each metre that it is
  wider than that, in patches, so 36 m at 100 m (#304): over 4 m that was a line from bank to bank.
  Each vertex has the metres that its water still has to go, along the river, until it
  is 3 cm above the sea. That works for a steep river and for a flat one, where
  the height above the sea would not. It is 0 wherever the water ends in the sea, so no
  edge of a mesh shows. The river keeps the sea covered until then, because the sea has
  a line of foam where the river's bed comes up out of it.
- **The swell of the sea runs up into the river** (#304), whole where that is as low as the sea and
  no more where it is 0.35 m higher. A large river has only centimetres to fall over its last
  hundreds of metres. With a flat surface the waves of the sea came up through it there, or it
  ended in a step. Now it is never lower than the sea, and the two become one surface. Its ripples
  become those of the sea too ([`sea_ripples.gdshaderinc`](../../scenes/world/sea_ripples.gdshaderinc),
  which both shaders use): seen from the side, the ripples decide how bright the water is.
- **Nothing shows through deep water whose bed is lower than the sea** (#304): there the sea
  lies in the bed, under the river, and its foam was a thin line through the middle of the river.

### The sea

[`sea.gdshader`](../../scenes/world/sea.gdshader), on Terrain3D's ocean mesh (#287).
It takes the place of Terrain3D's example shader, whose waves had sharp creases: from
above, the sun's reflection looked like crumpled foil. Our copy of that shader's first
lines places the mesh; Terrain3D's own files stay as they are.

- **Recognisable first, then stylised**, as [for a material](art-direction.md#painterly-for-a-material):
  sand that shows through clear water, then turquoise, then deep blue. The colours are
  richer than a real sea's.
- **Colder towards the north** (#294), so that the ends of the continent feel far apart:
  turquoise off the desert and the south, blue-green halfway, and in the north grey-green
  shallows that hide the bottom sooner, and steel blue. It goes by the z of each pixel,
  gradually over 10 km, so there is no line to see, also not from the air. The colours,
  the clearness and where it changes are the numbers in
  [`sea_colour.gdshaderinc`](../../scenes/world/sea_colour.gdshaderinc), and nowhere
  else: the river mouths read the same ones.
- **Round waves**: a swell of six waves, 0.2 m high at most, that moves the mesh, and
  ripples of noise in five sizes on it. `build_water.py` counts on at most 0.35 m
  (`WAVES`), and a test compares the two.
- **What is smaller than a pixel makes the water rougher**, so the sun is a glitter
  nearby and a soft gleam far away, and nothing flickers.
- **As deep as the ground right below** (#292): the depth, for the colour and the foam,
  comes from Terrain3D's height maps
  ([`ground_depth.gdshaderinc`](../../scenes/world/ground_depth.gdshaderinc), which
  `built_water.gd` feeds; the mouths of the rivers use it too). What lies straight behind the
  water on the screen is no measure: at eye level that is tens of metres farther out, so
  the colour jumped from turquoise to deep blue behind a wave. It only counts where
  something stands in the water, nearer than the bottom. Where it is more than 40 m on, or
  the sky, a plain sand colour takes the place of what one sees there, gradually.
  At the very edge, where the ground is close behind the water, it is measured to that:
  the ground's triangles lie some centimetres off the maps, which gave the edge steps.
- **The swell calms down towards the beach**: from 4 m deep on, to half its height.
- **Clear shallows**: the bottom is dimmed by the metres of water over it, red first, so
  there is no edge where the sea gets opaque. Lines of light play on the bottom.
- **A line of foam ends it** (#278): it closes where the water is a few centimetres deep.
  On a flat beach there is a lace of foam before it, and it comes and goes with the
  waves. Nothing that stands in the water gets foam round it.
- **The mesh has a vertex every 2 m** near the camera, like the ground, so that the
  edge of the sea follows the beach.
- **Not solved yet**: the waves run the same way everywhere, not towards the
  beach, and don't break. The sand does not stay wet behind them. Shadows fall on the
  bottom, not on the water.

It costs as much as the example shader did, at 1920 × 1080 on the owner's laptop, before → after #287
(the height maps of #292 add at most 0.12 ms to each):

| | Default settings, ms | With SDFGI and the other effects, ms |
|---|---|---|
| Straight down on the shore, from 50 m up | 2.9 → 2.9 | 7.6 → 7.6 |
| The shore at a slant, from 50 m up | 4.6 → 4.6 | 9.8 → 9.9 |
| Eye level, towards the horizon | 2.4 → 2.4 | 6.6 → 6.7 |
| The sun's reflection, from 12 m up | 3.7 → 3.8 | 8.6 → 8.9 |

### The water level

[`WaterLevel`](../../scripts/world/water_level.gd) tells where the water is
(#295), as `GroundHeight` does for the ground: `at(place)` gives the kind of
water there (sea, lake or river), its surface, its bed, its depth, its current
and, for a river, its width, or null on dry land. Something is under water when
it is lower than that surface.

- **Lakes, rivers and brooks are looked up in the meshes that are drawn**, so it holds
  for any width and depth. The meshes are kept by squares of 512 m, so that a question looks at a
  few of them and not at all 1,900. One of a brook is read from the file when it is first asked something. Where two lie over each other, as at the end of a brook, the
  higher one counts. The width is a number of each vertex. A mesh is made
  ready when it is first asked something, which takes 2 to 4 ms; after that a
  question takes some microseconds.
- **The sea has the waves that one sees.** The node keeps their time and gives it to
  `sea.gdshader`, because no script can read a shader's own `TIME`. The six waves are here and in
  [`sea_swell.gdshaderinc`](../../scenes/world/sea_swell.gdshaderinc); a test compares them.
- **Where a river meets the sea** the higher of the two counts, as on the screen, and the river
  has a part of the sea's waves, as `water.gdshader` draws them.
- **No water** in a hole in the ground. Past the last region the sea has no bottom. A dry
  hollow below the level of the sea does not exist: the build keeps all land above it, and
  the sea's mesh would fill it.

`add_sea()` in [`built_water.gd`](../../tools/worldgen/built_water.gd) makes it, and `open()`
adds the lakes, the rivers and the brooks.

### Under water

While the camera is under water, [`UnderwaterView`](../../scripts/world/underwater_view.gd)
shows what one sees there (#296). `add_sea()` adds it with the water level, which tells it whether
the camera is under, in what water, and how deep.

- **One quad over the whole picture**,
  [`underwater.gdshader`](../../scenes/world/underwater.gdshader). For each pixel it goes from
  the eye through the water to what is seen there, or to the surface if that comes first.
  The surface is a sum and not a mesh: a plane at the level of the water, tilted as the
  river is, with the sea's own swell on it. So it knows nothing of a river's width or depth.
- **The camera leaves out the water's meshes meanwhile**, by their
  [render layer](#the-water-and-sdfgi). So all of it changes in one frame, and above water
  nothing is different: the pictures are the same to the pixel.
- **Each water has its own colour and clearness.** The sea's are those that one sees from above,
  also where it gets [colder](#the-sea): the script reads them from `sea_colour.gdshaderinc`. A
  lake is clearer the higher it lies, from greenish at the coast to blue-green in the
  mountains, and a river is muddy; those are the constants `TARN`, `POND` and `RIVER`. A river
  becomes the sea over the same metres as on the surface.
- **Darker with depth**, and so also when one looks down.
- **The surface** shows the sky and the sun where one looks up steeply, and mirrors the water at
  a flat angle. Real water shows the sky only from 41° up, which the player's camera hardly
  looks: here a ray bends less, so it begins at about 34°.
- **Light**: the lines on the bed are the ones that one sees from above, and beams come down
  from the surface. Specks drift with the current. At night all of it is dark: the script
  takes the light from the sun (or the moon) and the environment, so that it is the same with SDFGI.
- **What is see-through to the renderer is not in the picture that the quad colours**, and needs
  [`in_water.gdshaderinc`](../../scenes/shaders/in_water.gdshaderinc) in its own shader. The hair
  has it. Any glass, smoke or label that can be seen under water needs it too.
- **Off where it is dry**: in a hole in the ground, also one lower than the sea, and in a
  tunnel under a bed.
- **The player's camera skips the last 7 cm** on either side of the surface
  ([Swimming](player-character.md#swimming)), so the near plane never cuts through it.

What it costs, at 1920 × 1080 on the owner's laptop, against a camera at the same place that
draws the water's meshes instead:

| | Low | Default | With SDFGI and the other effects |
|---|---|---|---|
| The sea, along the bed | 1.1 → 1.3 ms | 1.8 → 2.1 ms | 5.4 → 5.9 ms |
| The sea, up at the surface | 0.8 → 1.1 ms | 1.1 → 1.6 ms | 3.8 → 4.5 ms |
| Mirrormere, along the bed | 1.2 → 1.3 ms | 1.9 → 2.2 ms | 5.7 → 5.9 ms |
| Mirrormere, up at the surface | 1.0 → 1.0 ms | 1.6 → 1.5 ms | 4.5 → 4.3 ms |
| The Gloam River, along the bed | 1.4 → 1.4 ms | 2.1 → 2.3 ms | 6.1 → 6.2 ms |

It gets cheaper with the render scale, and the setting for volumetric fog says how finely the
beams are drawn. To look at it again, and measure:

```sh
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
    -s tools/render_underwater.gd -- --out DIR --hour 12 --hour 23 --time
```

### The water and SDFGI

With SDFGI on, all of the water, the sea, the lakes and the rivers, still mirrors the sky,
and has its light (#297). Up to some 100 m from the camera, Godot puts something else in
place of the sky, with a hard edge where that ends:

- on what takes global illumination, what SDFGI measured nearby. The sea had that, because
  Terrain3D 1.1.0 gives the ocean's mesh the ground's `gi_mode`, not `ocean_gi_mode`;
- on see-through things that take none, the light on whatever lies behind them on the
  screen. The lakes and rivers had that: patches, and dark rivers.

So no `gi_mode` is right for water. What does go over both is a **reflection probe**:
`SkyOnWater`, which [`built_water.gd`](../../tools/worldgen/built_water.gd) adds, has
nothing in it but the sky, and covers everything. It is there only while SDFGI is on (the
group `sdfgi_only` of [`GraphicsApplier`](settings.md)), so without SDFGI nothing changes.

- **The water has a render layer of its own**, 20. The probe is only for that layer, and
  the lights that [fill the shade](settings.md) under SDFGI leave it out.
- **The probe draws the sky once.** Whatever changes the sky has to have the probe drawn
  again; the game does, every 0.02 hours.
- **At night the sky is too dark to light the water** (#379). So in the game the probe gives the
  water the ambient light too, which `SunCycle.light_from_above()` works out, and the water is as light with SDFGI as
  without, by day and at night.
- It is nearly the look without SDFGI: the reflections are the same, and the water's own
  colour is slightly lighter, by about 4 of 255 in red and less in green and blue, because
  a probe has the light of the sky alone, without the environment's ambient colour.

It costs nothing without SDFGI. With it, at 1920 × 1080 on the owner's laptop, with the
other effects on, before → after:

| | ms |
|---|---|
| The northern beach, at eye level | 5.2 → 5.3 |
| The northern shore at a slant, from 50 m up | 9.4 → 9.5 |
| The southern beach, at eye level | 5.8 → 5.9 |
| The southern shore at a slant, from 50 m up | 9.1 → 9.3 |
| Mirrormere, at eye level | 7.5 → 7.6 |

### The shadows of lamps and fires

The trees, the rocks and the plants are drawn in lists, one for each kind and level of detail, as [the trees](#the-trees) are. To the renderer each list is one thing, as large as the world, so it was within reach of every light. A light with
shadows draws what is within its reach once for each of six sides, and so each lamp and each fire had all kinds of the world drawn six times more: about 5,500 draw calls, whatever stood round it (#524).

Now every light with shadows, but for the sun, says where it is ([`ListShadows`](../../scripts/world/list_shadows.gd)):

| | What it has in its shadows | Which do |
|---|---|---|
| `leave_out(light)`, in a house or in a cave | nothing of the lists: none of that stands there | the fires in [the hearths](houses.md#the-light-in-the-rooms), the lamps of [a cave](#a-cave) |
| `have_near(light)`, out in the open | the plants, and the kinds of trees, bushes, dead wood, rocks and wonders of which one stands within its reach | the player's [lantern](day-and-night.md#the-lantern), the light of the burning bush |

- **A new light with shadows has to call one of the two.** [`tests/test_list_shadows.gd`](../../tests/test_list_shadows.gd) fails on a script or a scene that turns shadows on and doesn't. A light without shadows needs neither.
- **What lies round a house** ([plots](plots.md)) is on the same layers as the plants since #504. All walls of a plot are one mesh, so each fire in the house had them drawn six times more: with the eight of the mansion that was 2,500 to 3,600 draw calls more, and 3 to 4 ms of the graphics card.
- **All else** (the walls of a house, furniture, people, the ground) is left out by the renderer itself where it is out of reach, so it needs nothing.
- **Which kinds are near** is looked up on the CPU, by each field for its own, when a light has gone a metre, comes on or goes out. That takes about 0.1 ms, for all fields together. It looks a metre farther than the light reaches, and to the end of
  the widest crown, so a shadow is there before the light gets to it.
- **It works by render layers**: what is listed and throws a shadow is on `ListShadows.LAYER` (16), and what a light in the open has also on `NEAR_LAYER` (15). A light leaves out the first or both with its `shadow_caster_mask`. The other layers in
  use are 17 (what is outside on a house), 18 (who carries a lantern), 19 (the inside of a cave or a house) and 20 (the water); a camera sees 20.

**The shadows are the same as before.** The same frame, drawn both ways, differs in no pixel on Medium before the cave, in the mead house, by the burning bush and in two woods at night with the lantern. With the owner's effects it differs in
0.002 to 0.022 % of the pixels, and the same frame drawn twice in as many. While the player walked (with the lantern through two woods and into the cave to its chamber, without it into the cave again and past the burning bush, and in and round the houses), 3 of
269 frames had a spot that differed, too small to see: the end of a beam, a window and the edge of the player.

**What it costs**: draw calls, and the time of a whole frame in ms, as it was, as it is, and with the shadows of these lights switched off. The player stands still; in the cave, somebody who walks adds up to 350 calls. The middle one of 3 turns, on an
RTX 5070 Laptop on 2026-12-31, with other work on the machine (a load of 3 to 17 on 24 cores):

| Where | Draw calls | Medium, 1920 x 1080 | The owner's effects, 2560 x 1440 |
|---|---|---|---|
| Before the cave, by day, 3 lamps | 23,617 → 6,845; 6,845 | 17.2 → 9.2; 9.1 | 28.6 → 27.5; 27.4 |
| In the mead house by the hearth, 21:00, 4 fires | 31,261 → 9,061; 7,753 | 26.6 → 13.5; 7.5 | 33.2 → 21.5; 17.0 |
| By the burning bush, at night | 12,578 → 7,322; 7,036 | 10.1 → 8.5; 7.8 | 24.1 → 23.7; 22.6 |
| In a wood with the lantern (`-1100,-980`) | 12,312 → 7,134; 6,762 | 9.6 → 9.4; 8.4 | 24.4 → 24.1; 22.8 |
| In a dense wood with the lantern (`-878,-2052`) | 12,361 → 7,261; 6,782 | 10.5 → 10.2; 8.9 | 26.3 → 26.2; 24.4 |

So it helps most where the frame waited for the CPU: in the houses and at the cave. In the woods it waits for the GPU, and there only the CPU has less to do. The GPU's own time saves little: 17.2 → 16.3 ms by the hearth, with the owner's effects and a
frame every 60 ms for both. Compare it only so: at full speed, where the frames come faster than before, the same measurement gave 17.2 → 20.7. Most of the 7,000 draw calls that were left were lists too, of kinds that
stand [nowhere near](#what-is-nowhere-near).

### What is nowhere near

There are some 430 kinds of trees, bushes, dead wood, rocks, wonders and things on the fields, and each has four lists: one for each level of detail and one for its shadows. [To the renderer](#the-shadows-of-lamps-and-fires) each is as large as the world, so all of them were
drawn in every pass, for the camera and once more for each part of the sun's shadows, also where the GPU had put nothing in them: some 5,000 of the 7,000 draw calls of any frame drew nothing (#527).

Now a list is hidden for as long as nothing can be in it ([`ListsNear`](../../scripts/world/lists_near.gd)). In most places 30 to 220 of the 1,736 are shown on Medium.

- **What can be in a list goes by how far it reaches**: how far from the camera the largest of its kind still has that level of detail, or throws a shadow. `reaches()` in [`tree_field.gd`](../../scripts/world/tree_field.gd) and
  [`fallen_field.gd`](../../scripts/world/fallen_field.gd) works that out for each kind and list, from the sizes of the models, the graphics setting and how far the sun's shadows go. So on Medium it is 13 m for the finest level of a bush, and 3.6 km for an arch.
- **It has to say the same as [`trees.glsl`](../../scenes/world/trees.glsl)**, which fills the lists. Change a distance there, and change `reaches()` with it, or something is missing.
- **Nothing comes too late.** The camera looks round anew after 8 m (16 m for the rocks and the wonders, and more for what reaches far), and it looks that much farther than a list reaches. Only the way over the ground counts, so it makes no difference how high the camera is or which way it looks: what is behind it still
  throws its shadow. Wherever it is all at once, it looks round before the first frame there is drawn.
- **It costs no jerk.** It goes by the squares in which a field has its kinds, and not by each tree: 0.8 ms for all fields together where one is put down (at most 1.5, and 2.2 on Ultra), at most 0.4 ms in a frame in which one walks or
  runs and that looks round, and 0.005 ms in the others. These figures come from one run without a display.
- **The pictures of the trees from afar**, and what throws their shadows, are one list each for all kinds together, and always drawn.
- **What grows on the ground** (grass, flowers, ferns, stones) has [lists of its own](#the-grass), which are not looked at here.

[`tests/test_lists_near.gd`](../../tests/test_lists_near.gd) goes up to the largest of each kind from where it can not be seen yet, and works out for each step by itself whether it is in its list. With a display (`xvfb-run`, without `--headless`) it also asks the GPU.

**The picture is the same as before.** In 18 views by day, in a low sun and at night, on Medium, no pixel differed by more than 2 of 255 with all lists drawn and with only these, but for 34 pixels on the green of Honeywell: behind a house two surfaces lie in one
place, and which of them is seen changes with how many lists are drawn, whatever is in them. On all four presets, at noon and in the low evening sun, in 2,600 frames in which the camera was put down somewhere and went on from there at 1.4 to 300 m/s, the GPU had put nothing in any list that was hidden.
Nor did a list make a difference in 195 frames while the player walked, ran out of a wood, and flew over woods, the desert and from Honeywell to Reedby. (Just after one is put down somewhere the picture changes by itself for some frames, mostly on the water, with and without this.)

**What it saves**: draw calls, and in ms the time of a whole frame and the CPU's part in it, as it was → as it is. The player stands still, the middle one of 3 turns, on an RTX 5070 Laptop on 2026-12-31, with nothing else on the graphics card and a load of 3 to 10 on 24 cores (up to 13 for the owner's effects):

| Where | Draw calls | Medium, 1920 x 1080: whole frame | its CPU part | The owner's effects, 2560 x 1440: whole frame | its CPU part |
|---|---|---|---|---|---|
| Before the trial cave, by day | 6,855 → 704 | 9.0 → 8.6 | 4.6 → 0.7 | 27.7 → 27.7 | 10.4 → 1.7 |
| In the mead house by the hearth, 21:00 | 9,201 → 3,114 | 12.9 → 9.1 | 9.1 → 2.4 | 23.8 → 21.4 | 16.5 → 4.6 |
| By the burning bush, at night | 7,605 → 1,815 | 10.6 → 8.2 | 6.9 → 1.6 | 24.1 → 23.8 | 11.4 → 3.1 |
| In a dense wood with the lantern (`-878,-2052`) | 7,231 → 1,632 | 11.3 → 11.1 | 6.5 → 1.8 | 30.7 → 30.6 | 10.7 → 2.8 |
| On the green of Honeywell, by day (`honeywell_green`) | 8,334 → 2,303 | 10.1 → 9.8 | 5.9 → 1.7 | 26.6 → 26.4 | 10.0 → 2.7 |
| On the Planks of Reedby, by day (`reedby_planks`) | 9,696 → 3,556 | 15.6 → 9.2 | 10.8 → 3.0 | 22.3 → 22.1 | 8.9 → 2.9 |

So the CPU has 4 to 8 ms less to do on Medium, and the frame gets shorter where it waited for that. Elsewhere it waits for the GPU, whose own time stays as it was: with a frame every 30 ms, 7.7 → 7.5 ms by the hearth and 8.0 → 7.8 on the green. It takes no other memory of the graphics card: the
lists are there as before, and only not drawn.

### The game on the continent

**Decided by the owner on 2026-12-26 (#378): the game starts on the continent**, and
no longer in the village. The world is what is being worked on, so it is what one sees by
starting the game; towns and NPCs come back later.

- **New game and Continue** open [`scenes/world/continent.tscn`](../../scenes/world/continent.tscn).
  A new game starts at the layout's first fixed point, Mossbrook, on its first morning.
- **What needs no NPC is there**: the character with its looks and clothes, the clock with
  sun and night, the pack (I), the recipe book (B), the settings (Esc) and
  [saving](saves.md) (F5, and on quit), with the place where the player is, also in the
  water or in flight. NPCs, quests, the law and the crafting bench are only in
  [the village](#the-map).
- **The tools of the walk stay at hand** for now: **F** flies and lands, **P** opens the list of
  places, **G** hides the grass, **V** sets [the wind](wind.md), and **K**, **L** and **O** set [the clouds, the sun and the rest of the sky](sky-and-weather.md#to-look-at-it), and **U** the weather. In flight a panel says so; on foot nothing of it shows.
- **`--at=PLACE` or `--at=X,Z`, and `--look=DEGREES`** (from north over east) say where a new game starts, to look at something in it (#463): `godot scenes/world/continent.tscn -- --at=dry_company --hour=19`.
- **F2 writes down what is wrong** there, with a picture and the command that leads back ([Playtest notes](playtest-notes.md), #534), in the walk below too. Only in a debug build.
- **It is the walk below** with a game round it: `Continent`
  ([`continent.gd`](../../scripts/world/continent.gd)) extends its script, so what is
  built for the one is there in the other.
- **Loading** takes 4.5 to 5.5 s from the menu or the creator (2.5 to 3 s of it reading the world;
  the owner's laptop, 2026-12-26). Meanwhile the menu's title stands on the menu's black
  (`LoadingCover`), and the clock stands still. The cover lifts after 45 frames more, when the
  player stands, the grass and the stones near by are there and the light has settled, so that nothing pops up or falls into place.
- **Without a built world**, or with one of an earlier version, a window says which commands
  build it, and leads back to the menu. The save is left as it was. `world_build/` is not in
  git, so a fresh clone starts with that.
- **With SDFGI** the sky that the water mirrors is a probe that is drawn once
  ([The water and SDFGI](#the-water-and-sdfgi)); here it is drawn again every 0.02 hours, or a
  lake would be as bright at night as by day.

Its test, [`tests/test_continent.gd`](../../tests/test_continent.gd), plays through the
menus on a small world that it makes itself.

### A walk on the continent

```sh
godot --path . scenes/debug/world_walk.tscn                              # at Mossbrook
godot --path . scenes/debug/world_walk.tscn -- --at mirrormere           # at a place of the layout
godot --path . scenes/debug/world_walk.tscn -- --at old_grove            # at the edge of a settlement
godot --path . scenes/debug/world_walk.tscn -- --at 1200,-300 --look 90  # at x,z, looking east
godot --path . scenes/debug/world_walk.tscn -- --at ground_desert        # at one of the grounds, or where two meet
godot --path . scenes/debug/world_walk.tscn -- --no-grass                # the bare ground
godot --path . scenes/debug/world_walk.tscn -- --no-trees                # without the trees
godot --path . scenes/debug/world_walk.tscn -- --no-rocks                # without the rocks outside the forests
godot --path . scenes/debug/world_walk.tscn -- --no-meadows              # without the flowers and bushes of the open land
godot --path . scenes/debug/world_walk.tscn -- --at hobday.kitchen       # in a room of a house that stands there
godot --path . scenes/debug/world_walk.tscn -- --no-towns                # without the houses
godot --path . scenes/debug/world_walk.tscn -- --wind storm              # calm, breeze, fair, strong, storm, or 0 to 1
godot --path . scenes/debug/world_walk.tscn -- --hour 23                 # by the sun and the moons at that hour, and it stays that hour
```

A development scene (#268), without saves, clothes or a clock: the built ground with its water,
and the game's own player and controls. [The game](#the-game-on-the-continent) is made of it. [Grass](#the-grass) and the first [trees](#the-trees) grow on it, [rocks](#the-rocks) lie there, and feet leave
[tracks](#tracks-in-snow-and-sand) in snow and sand, which [glint and blow](#glints-and-what-the-wind-blows). Without a built world it says which commands build one.

- **Every fixed point, feature and settlement of the layout is a place**, by its id: the highest
  peak of a range, the shore of a lake or a coast, the bank of a river halfway, and of
  the others the middle. So is every [brook](#the-brooks) with a name, halfway, and every cave, before its mouth; and the passes, the summits and the
  fields in the snow of [`climbs.json`](#the-passes-and-the-summits), and [the small lakes](#the-small-lakes) with a name, from their shore, and every [house](#the-towns), before its front door.
- **At a city, town, camp or grove one arrives at its edge** (#422), looking at its middle: in the south, or else at the
  nearest side, and if need be farther in, where the ground is dry, not steep and free of trees. Mossbrook is a
  fixed point too, where the game starts, so there one arrives in the middle.
- **P opens the list of the places, with a search bar** (#422) that has the focus. Each letter leaves the places with that text in their name, id
  or kind (city, grove, lake, small lake, cave), whatever the case, and an empty bar shows them all. Up and down choose, Enter goes
  there, Escape closes. When nothing matches, it says so. The places to
  [look at the grounds](#pictures-of-the-grounds) are at its end.
- **G takes the grass away** and brings it back; with `--no-grass` there is none.
- **V changes [the wind](wind.md#to-look-at-it)**, from calm to a storm; without it, it goes by the clock.
- **Esc opens [the settings](settings.md)**, as in the game, and **F2** asks what is wrong there, for a [playtest note](playtest-notes.md).
- **`--at X,Y,Z`** puts one exactly there, also upstairs or in a cave, and with `--fly` in the air; `--pitch`, `--zoom`, `--facing` and `--body` say how one looks ([what a note holds](playtest-notes.md#what-a-note-holds)).
- **F flies**, at 60 m/s where the camera looks, and 300 m/s with sprint; jump rises.
  F again lands, or floats where the water is deep. Past the last region there is no ground, so there one flies by itself.
- **[`GroundHeight`](../../scripts/world/ground_height.gd)** gives the height of the
  ground anywhere, for what stands farther from the player than the collision
  reaches (about 128 m). It is `get_surface_height()`, never `get_height()`, and says
  so where there is no ground: in a hole, and outside the regions.
- **The light is the village's, for a view of kilometres** (`light()` in
  [`built_regions.gd`](../../tools/worldgen/built_regions.gd)): less haze, shadows that
  reach 400 m, and a volumetric fog of its own (#279), 0.0003 thick over 400 m. Fog
  gets no thicker beyond its length, so that hides at most 11% of the far land; the
  village's, 0.008 over 96 m, hid 54% and made everything grey-blue from 50 m up.
- **Frame times**, at 1920 × 1080 with the default graphics settings (4× MSAA), of the
  whole scene with the player, on the owner's laptop (RTX 5070 Laptop, on mains,
  2026-12-23): **mountain top 3.4 ms, valley 3.4 ms, coast 2.8 ms**; on the shore of a
  lake 3.2 ms. The cap of 60 fps leaves 16.7 ms. To measure again, with pictures:

  ```sh
  xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . -s tools/measure_world_walk.gd -- --out DIR
  ```

  With `--settings` it [compares presets and settings](settings.md#measuring-what-a-frame-costs).

Its test, [`tests/assets/test_world_walk.gd`](../../tests/assets/test_world_walk.gd),
walks and swims over a small world that it makes itself, and runs in CI too. The water's tests
are in [`test_worldgen_regions.gd`](../../tests/assets/test_worldgen_regions.gd).

### Detail for the ground

**Decided by the owner on 2026-12-23: erosion with Landlab** (B below), not
Terrain Diffusion (A). The tool is [above](#the-detailed-ground) (#265), and has
craggier [mountains](#the-mountains) since #266. What follows is the experiment it was decided on.

The coarse map has a height every 16 m, and the ground needs one every metre or
two. Three ways to get there were run on the same layout (#246), on the owner's
machine (RTX 5070 Laptop, 8 GB).

- **A. Terrain Diffusion** ([the 30 m model](https://huggingface.co/xandergos/terrain-diffusion-30m)):
  an AI model of the real earth, given our heights and climate as a sketch.
- **B. Erosion** with [Landlab](https://landlab.github.io/): water, landslides
  and creeping soil wear the coarse ground down, at 16 and 8 m a pixel for the
  whole continent, then at 4 and 2 m for each tile; the last metre is noise.
  Landlab rather than Fastscapelib, which is GPL and not on PyPI.
- **C. The baseline**: the coarse map with fractal noise.

**Why B**: it keeps the layout, every river of the layout runs in a
valley to its end, tiles fit together, it needs no GPU, and it is made of
nothing but our own data. Its weak side is the mountains: rounder than A's, with
a trace of the grid's directions, and the highest peak is 135 m lower.

![The continent, six ways](../images/terrain_detail_overview.jpg)

Dark blue is water that really gathers on that ground; red is where the layout
wants its rivers and lakes.

| | A 3.75× | A 7.5× | A 15× | A 7.5×, on our layout | B | C |
|---|---|---|---|---|---|---|
| Height: typical gap | 100 m | 61 m | 33 m | 22 m | 21 m | 0 m |
| High ground | 19 % | 57 % | 81 % | 90 % | 87 % | 100 % |
| Highest peak (layout: 967 m) | 541 m | 813 m | 1065 m | 1052 m | 832 m | 967 m |
| Coast moved, median | 304 m | 115 m | 68 m | 208 m | 0 m | 0 m |
| The four lakes hold water, mean | 32 % | 22 % | 24 % | 55 % | 98 % | 100 % |
| Drains | 64 % | 46 % | 41 % | 37 % | 100 % | 57 % |
| Rivers followed, mean of 10 | 10 % | 16 % | 16 % | 30 % | 100 % | 71 % |
| Under 25° / 45°, whole continent at 8 m | 77 / 99 % | 77 / 97 % | 67 / 87 % | 68 / 90 % | 81 / 96 % | 80 / 93 % |
| Under 25° / 45°, mountains at 1 m | 71 / 99 % | 41 / 84 % | 16 / 40 % | 18 / 55 % | 20 / 80 % | 21 / 64 % |
| Under 25° / 45°, lowlands at 1 m | 100 / 100 % | 90 / 100 % | 67 / 91 % | 84 / 99 % | 94 / 100 % | 92 / 99 % |
| Largest gap between tiles | 0.07 m | 0.12 m | 0.13 m | not measured | 0.03 m | 0 m |
| Same result twice | yes | yes | yes | yes | yes | yes |
| Whole continent, at its own pixel | 20 s | 55 s | 191 s | + 8 s | 66 s at 8 m | 1 s at 8 m |
| One 2 × 2 km tile at 1 m from that | 1.6 s | 1.4 s | 0.9 s | 1.3 s | 18 s | 2 s |
| 16 × 16 km at 1 m, estimated | 2 min | 2.5 min | 4 min | 2.5 min | 20 min | 2 min |
| The same per km² | 0.5 s | 0.6 s | 1 s | 0.6 s | 4.5 s | 0.5 s |
| Peak memory, whole continent and two tiles | 3.1 GB | 3.4 GB | 4.6 GB | 1.5 GB after A 7.5× | 5.2 GB | 0.9 GB |
| Peak GPU memory, reserved | 4.0 GB | 4.0 GB | 4.0 GB | as A 7.5× | none | none |

How to read it: *height* compares the ground with the coarse map, both smoothed
over 100 m; *high ground* is the overlap of what lies above the rock line;
*drains* is the share of the land whose water reaches a lake or the sea without
a hollow deeper than 2 m; *rivers followed* lets water go at each source and
asks how much of the layout's river it stays within 48 m of. **B is given the
rivers and lakes, and A and C are not**, so those rows show what would still
have to be added to A and C, not that B finds them by itself. The *gap between
tiles* is between two tiles made separately, or for A, a crop made alone and as
part of the whole. The estimates are those of the two crops times 32, plus the
pass over the continent.

![The mountains at 2 m a pixel](../images/terrain_detail_mountains.jpg)
![In the mountains](../images/terrain_detail_mountains_view.jpg)
![Round Mossbrook at 2 m a pixel](../images/terrain_detail_lowlands.jpg)
![From near the ground in the lowlands, towards the mountains](../images/terrain_detail_lowlands_view.jpg)

In the slope maps green is under 25°, yellow to orange up to 45°, and red is
too steep to walk.

**A: what the squeeze does.** One pixel of the model is 30 m of real earth, so
a continent of 16 km has to be a squeezed bigger one:

| Squeeze | The model's world | Game metres a pixel | Heights divided by | Slopes |
|---|---|---|---|---|
| 3.75× | 61 km | 8 | 3.75 | as on earth |
| 7.5× | 123 km | 4 | 7.5 | as on earth |
| 15× | 246 km | 2 | 7.5 | twice as steep |

- **3.75×** walks well but is not our continent: the ranges are gone.
- **7.5×** keeps the ranges and loses what is small: most lakes, and the Moss's
  valley. **On our layout** (everything wider than about 300 m taken from the
  coarse map again) brings the ranges back, but moves the coast further, and
  drains worst of all.
- **15×** looks best of all, with real ridges and gullies, but only 40 % of
  the mountain crop is under 45°, and a mountain 2 km wide has the shapes of one
  30 km wide. With natural slopes its peaks would have to be 14.5 km high in the
  model's world, which it does not know.
- It fits in 8 GB of VRAM, and nothing was rented. Its objections are the
  layout, the rivers and the licence, not the hardware.
- Its `--snr` setting works **the other way round** than its name says: 0.01
  follows the sketch closely, 2 mostly ignores it. All runs here use 0.02 for the
  height.

**Licences** (checked 2026-12-22; not legal advice):

| | Licence | Can we commit terrain made with it? |
|---|---|---|
| Landlab, Numba (B) | MIT, BSD | Yes: the terrain is made from our layout only. |
| Terrain Diffusion's code and weights (A) | MIT; the model card does not name the licences of the training data | See the data below. |
| Copernicus GLO-30 heights (A's training) | Free to use, change and redistribute, with a notice | Yes, with the notice. |
| ETOPO 2022 (A's training) | NOAA; its page gives a citation, no licence | Probably. |
| [WorldClim 2.1](https://www.worldclim.org/about.html) climate (A's training) | Non-commercial use only; **no redistribution without permission** | **Unclear**: whether that reaches what a model trained on it makes is not settled. |

**What B takes for the whole world**:

- One pass over the continent (66 s, 5.2 GB of memory), then 64 tiles of
  2 × 2 km at 18 s each: about **20 minutes** in one process at 1 m a
  pixel. Tiles don't depend on each other, so several can run at once, at about
  2.6 GB each.
- A tile is eroded with 256 m of its surroundings, which are then thrown away.
  Two tiles made separately differ by 0.03 m at most where they meet; one of
  the two has to win on the shared edge.
- **2 m a pixel loses little**: B's walkable share there is within half a
  percent of that at 1 m, and the last metre is only noise.
- Still to do: the shapes of river banks. Craggier
  mountains at their full height came with #266, and the materials with #267.
- Not tried: erosion on top of A's ground, which might have the best of both. It
  has A's licence question.

#### Repeating the comparison

The scripts are in [`tools/worldgen/experiments/`](../../tools/worldgen/experiments/detail.py).
They need about 7 GB of Python packages, kept outside the repo, and for A an
NVIDIA GPU and 1.1 GB of weights, which the first run downloads. The virtual
environment has its own Python (`uv` installs it), because an upgrade of the
system's Python breaks one that uses that.

```sh
D=~/.cache/rpg-worldgen
python3 -m venv $D/uv && $D/uv/bin/pip install uv
$D/uv/bin/uv venv --managed-python --python 3.14 $D/venv
$D/uv/bin/uv pip install --python $D/venv/bin/python -r tools/worldgen/experiments/requirements.txt
git clone https://github.com/xandergos/terrain-diffusion.git $D/terrain-diffusion
git -C $D/terrain-diffusion checkout e8dcb4b1a834ab2f6b1a6f5256ed7c9f2f3e8230

P=$D/venv/bin/python
$P tools/worldgen/experiments/detail.py run --twice      # about 15 minutes
$P tools/worldgen/experiments/detail.py seams            # do tiles fit?
$P tools/worldgen/experiments/detail.py compare --docs   # numbers, and the images above
```

The results go to `world_build/detail/` (gitignored); `facts.json` there has all
the numbers. The times above were measured on 2026-12-23, with nothing else
running. The experiment is done, so it has no tests any more (#269).

### The ground in the game

**Decided by the owner on 2026-12-23: a mix.** The Godot addon
[Terrain3D](https://github.com/TokisanGames/Terrain3D) for the ground itself
(mesh, levels of detail, textures, holes, collision round the player), with
**2 m between vertices and regions of 256 × 256 vertices** (512 m); our own
tools for what is in it. They cut pads, roads and river beds into the heights,
and paint them, when the world is built, instead of at load as today.

The addon is in the project (#264; its version, what we left out and how to
update it are in [Tech choices](tech.md)), and the continent's
[regions](#the-grounds-regions) are built for it (#267), but the game does not use it
yet: **the village still uses our own `Terrain`** (see [The map](#the-map)).
There is a scene of its own to [walk on the continent](#a-walk-on-the-continent) (#268). What
follows is the trial it was decided on (#247): can Terrain3D (1.1.0) draw and
carry the whole continent, or does our own `Terrain` grow to do it?

- **Why Terrain3D**: the whole continent is in memory at once and loads in
  1.5 s, a frame stays under 4 ms, everything can be done from a script without the
  editor or a GPU, and it holds at 8 km from the origin. Growing our own means
  writing all of that ourselves (see below).
- **Why 2 m**: 1 m takes four times the memory and disk space and shows little
  more, as #246 found too. It would fit, if we ever need it.
- **Why 256**: small regions leave out the most deep sea. 32 × 32 of them, the
  most Terrain3D takes, are exactly our 16.4 km. A larger world would need
  regions of 512.

![A mountain top, a valley, the coast, and the corner of the world from 900 m up](../images/terrain3d_views.jpg)

The ground is the coarse map with noise (way C above) and six textures a script
painted. Rivers and lakes are not in it.

| Whole continent, on the owner's machine | 2 m, regions of 256 | 1 m, regions of 512 |
|---|---|---|
| Regions of 512 × 512 m, out of 1024 | 760 | 761 |
| On disk | 223 MB | 822 MB |
| Making Terrain3D's files from ours | 3 s | 12 s |
| Load, before the first frame | 1.5 s | 6.0 s |
| Memory | 0.7 to 0.9 GB | 2.6 GB |
| GPU memory | 0.6 GB | 2.5 GB |
| Frame, mountain top, without / with the sea | 1.9 / 2.6 ms | 1.9 / 2.6 ms |
| Frame, valley | 2.3 / 2.8 ms | 2.8 / 3.2 ms |
| Frame, coast | 1.9 / 2.5 ms | 2.2 / 2.9 ms |
| Frame, over the sea at the edge of the data | 1.6 / 3.6 ms | 1.7 / 3.6 ms |

Frames are at 1920 × 1080 with 4× MSAA and a sun with shadows, drawn but not
shown, on 2026-12-23 with the laptop **on battery**; on mains the 2 m frames
were 10 to 20 % shorter. The village's square took 1.3 ms in the same way. An
empty scene is 0.2 ms of each, and nothing grows on this ground yet: grass and
trees will cost more than the ground does.

**What we found**

- **From a script**: importing heights (EXR without loss, 16-bit raw to 0.3 mm,
  or straight from numbers), painting textures, cutting a hole, saving and
  loading all work with `--headless`. Only pictures need a GPU. The addon's
  menus and importer are for the editor, and we need none of them. Its option to
  save 16-bit heights is no use to us: above 512 m its steps are 0.5 m.
- **Collision** is there only round one target, by default 64 vertices far
  (128 m at 2 m). Moving it costs 0.5 ms every 32 m walked, and 2 ms after a jump. Collision for
  the whole world works too, but takes 11 s to build (46 s at 1 m).
- **An NPC far from the player falls through the ground**: 20 m in 2 s.
  It has to be put on `Terrain3DData.get_surface_height()`, which costs 1.5 µs
  and is within 6 cm of what a ray hits (2 cm at 1 m). **Not `get_height()`**:
  since 1.1 that is the height of the nearest vertex, up to 0.8 m off, although
  a page of the manual still says otherwise.
- **Holes** work for the eye, for rays and for navigation, and
  `get_surface_height()` gives NaN there, as it does outside the regions. Their
  edge follows the 2 m grid, so a cave mouth needs rocks round it, and walls and
  a floor behind it: through a bare hole you see the sea far below.
- **Navigation**, with the village's settings and only the ground, no houses:
  500 × 500 m takes 4 s to bake, 256 × 256 m 1.1 s, and 128 × 128 m 0.3 s, at
  1 m as at 2 m. On top of that comes getting the triangles from Terrain3D:
  0.1 s for 500 m, 0.5 s at 1 m. The addon's own example does all of it on a
  thread; here it was timed on the main one. So towns are best
  baked when the world is built, and a bake round the player is for the wilds.
- **At 8 km from the origin** nothing jitters. The same ground was put at
  (832, 832) and at (8000, 8000), with a body walking and sprinting over it: it
  never left the floor in either place, and its steps were nearly as even
  (0.8 mm against 0.5 mm of change from one tick to the next). The two walks
  ended up to 0.2 m apart after 80 m, probably because positions are rounded to
  0.5 mm out there. The pictures differ by 0.3 on
  a scale of 255 on average, in the finest blades of the grass and the edge of
  the shadow.
- **The sea**: outside the regions nothing is drawn, and nothing can be stood
  on. The ocean mesh covers it to the horizon, with 10 levels of detail and the
  sky's lower half in the colour of the haze. In its example shader the end of
  the sea bed showed as a straight edge at 20 m deep; with a murkier sea and
  regions down to 40 m it is gone. The mesh has one level, so lakes and rivers
  need water of our own.
- **The look**: it can be stylised. A ground texture is two tiles, colour with
  height and normal with roughness, all of one size (1024 × 1024 here); up to 32
  of them, blended by height, so one shows through the other. A colour map tints
  whole areas, and the shader can be replaced by our own. The eight of #267 came
  from this; since #305 each kind of ground is
  [mixed from several](#how-a-ground-is-mixed). The trial's six are made by
  a script, so there is no licence to mind.
- **Risks**: there is no region streaming; it is planned for 1.2 and exists as
  drafts (#1004 and #1059 there), and at 2 m we don't need it. `rebase()` for
  moving the origin (#1060 there) is still open; we don't need that either. In 1.1.0,
  setting `data_directory` when the terrain is already in the scene tree
  crashes the game with regions of 256; set it before. That is fixed after 1.1.0
  (#1072 there).

![The same ground at 1 km and at 11 km from the origin](../images/terrain3d_edge.jpg)

**Our own code instead.** `Terrain` builds a 512 m chunk of 2 m cells in 0.29 s
(1.2 s with 1 m cells), without any roads or pads in it, on the main thread and
with a height computed for each vertex. From heights that are stored, a smooth
chunk takes 0.04 s (0.13 s) for the mesh, and under 1 ms for a
`HeightMapShape3D`. So chunks round the player are within reach. Still to write
would be: storing and loading chunks on a thread, levels of detail that join
without cracks, a far mesh of the whole continent, a shader that blends painted
textures, holes, and the sea. That is most of what Terrain3D is.

**What adopting it means**

- **Licence**: MIT, so it may be in this public repo, with its `LICENSE.txt`, a
  row in [`CREDITS.md`](../../CREDITS.md) as for GUT, and its notice with the
  game.
- **The repo**: a script that names a `Terrain3D` class does not parse without
  the addon, so every checkout needs it. It is committed, as GUT is, which is
  simpler than downloading it in every checkout and in CI. The whole addon is
  60 MB; the part we keep is 8 MB, about 2.8 MB compressed, nearly all of it the
  two Linux binaries, so each update adds about as much to the history. Building
  the game for another system needs that system's binary.
- **The world's files** (223 MB, and most change with the layout) do not belong
  in git. They are built from the layout, as `world_build/` is.
- **The gates and CI**: with the addon in the project both gates passed and took
  as long as without it (gate 1 29 to 31 s, gate 2 42 s); its first import adds
  2 s. That is with no test using it yet. It loads and works with `--headless`
  in a plain Ubuntu 24.04 container without a GPU, so it should on CI's
  `ubuntu-latest` too.
- **Godot upgrades** wait for a Terrain3D release that supports the new version.

#### Repeating the trial

The trial is a Godot project of its own,
[`tools/trials/terrain3d/`](../../tools/trials/terrain3d/trial.py), which the game
and the gates don't see (its `.gdignore`). `setup` downloads the addon into
it, checked against its SHA-256; nothing it downloads or builds is committed.

```sh
T=tools/trials/terrain3d/trial.py
$T setup
for s in 2 1; do $T world --spacing $s; $T measure --spacing $s; $T ground --spacing $s; $T edge --spacing $s; done
$T own            # our own terrain code
$T docs           # the images above
```

It needs numpy, Pillow, `xvfb-run` and an NVIDIA GPU, and takes about 10
minutes, most of it for the 1 m world. All numbers
end up in its `build/results.json`. The trial is done, so it has no tests any
more (#269).

## A cave

The trial of a space under the ground (#383): one cave, reached on foot from the continent without a loading screen. It
lies at x -835, z 358, east of the South Pass and some 660 m from Mossbrook, "Trial Cave" in the
[list of places](#a-walk-on-the-continent) (**P**): an entrance in a hillside, 40 m of passage that goes down and bends twice and
is 2 m wide at its narrowest, and a chamber 25 m across and 10 m high.

![Going into the cave and out again, by day and at night](../images/cave_views.jpg)

**Can a dwarven city be built this way? Yes**: the ground, the light, the camera and the saves all work under a hill, in the
same scene and without a loading screen. What a city still needs is [below](#what-a-dwarven-city-needs).

**The owner's verdict (2026-12-26): it looks good, and it stays in the world.** Its opening looks clearly man-made, which suits
mine entrances and the like. Why this cave was made is a story still to be written.

### How a cave is made

- **Its place and shape are data**, in [`data/world/caves.json`](../../data/world/caves.json): the mouth, the way in as a line of
  points with a width and a height, chambers, lamps, crystals ([#419](#mushrooms-crystals-and-ice)), and how far daylight comes. Another cave is another entry; the
  file says what each number is.
- **`Caves`** ([`caves.gd`](../../scripts/world/caves.gd)) digs them when the world opens, for the game as for the walk. It cuts the hole in
  the ground in memory, so the built world stays as it is and needs no new build.
- **`CaveShape`** ([`cave_shape.gd`](../../scripts/world/cave_shape.gd)) works out the rock from those numbers, noise and the
  ground's own heights, as one closed skin: the passage, the chamber, and at the mouth an outcrop that ends under the
  ground all round. It is a stand-in for real models: simple rock, with the textures of the ground.
- **`Cave`** ([`cave.gd`](../../scripts/world/cave.gd)) puts that in the world, solid, with its light and lamps.

### What works, and what one has to know

- **Holes in Terrain3D 1.1.0** are a bit of the control map, for each vertex. Our importer of the regions keeps it, the shader leaves out
  what touches such a vertex, and so does the collision, but not all of it: of the four cells round one, two
  keep the triangle at their far corner. Two holes side by side need the vertex between them too.
  The collision has to be built again after a hole is cut (`collision.update()` with `rebuild`).
- **`get_height()` does not know of holes**; `get_surface_height()` gives NaN in all four cells round one.
- **From far away the hole is closed.** The ground has fewer vertices from 192 m on. A hole in one that is left would be 8 m wide
  there, so the hole is only made of vertices that go. In the mouth the ground would then show: a dark
  sheet stands before it from 170 m on.
- **The seam** is rock that lies over the edge of the hole and goes down into the ground past it. It covers those triangles
  too, whether they are there or not: a first version did not, and the sky showed through beside the sill. Beside the hole the cave stays
  25 cm under the ground, or that would hang in it.
- **What asks for the height of the ground** gets the hill over a cave. `GroundHeight.floor_under()` gives the floor of the cave
  that a place is in, and `is_under()` says whether it is in one. The check for falling through the ground, landing, and going on from a save use
  them; `WaterLevel` finds no water in a cave, whatever flows over it. Grass keeps one vertex away from a hole.
- **Light has no idea of a roof**: the sky's light, the lights that fill the shade with SDFGI on, and the quarter of the sun
  that its shadows let through all reach into a cave. So:
  - the rock has the share of daylight in each vertex, and [its shader](../../scenes/world/cave_rock.gdshader) takes only that;
  - what stands in the cave gets its light from reflection probes with nothing in them but an ambient light, one every 5 m and one for
    the chamber. They go over SDFGI too, whose light leaks through thin rock;
  - the sun's shadows get whole and the fill lights go out by where the player is.

  By day and at night it looks nearly the same with SDFGI as without. A little light is left where there is none (`LEAST_LIGHT`), or one would see nothing at all.
- **A lamp with shadows needs a distance at which it goes out** (#522), or it costs as soon as it is in the direction one looks, however far away. The [lamps of a cave](../../scenes/world/cave_lamp.tscn) go
  out from 90 to 120 m from the eye; from the land before the mouth one sees nothing of their light anyway. They have their shadows until they are out, or they would shine through the rock. What they have in
  those is under [The shadows of lamps and fires](#the-shadows-of-lamps-and-fires).
- **The camera** looks 60 cm past the player's shoulder, and in a passage 2 m wide that was inside the wall. It now
  keeps clear of what is beside it, everywhere ([Camera and controls](player-character.md#camera-and-controls)). With that a dwarf and the tallest elf
  walk through without the camera ever in the rock.

### What it costs

Measured on 2026-12-26 on the owner's machine, at 1920 x 1080, by day, with the time that the graphics card needs for a frame:

| Where | Default settings | With SDFGI |
|---|---|---|
| On the hill, 25 m before the mouth | 6.6 ms | 14.2 ms |
| 2 m before the mouth | 6.6 ms | 13.9 ms |
| In the passage, 14 m in | 2.7 ms | 6.6 ms |
| In the chamber, looking back | 3.1 ms | 7.3 ms |

So inside is cheaper than outside, and at the mouth it costs no more than on the hill before it.
The rock is 19,000 vertices and 38,000 triangles. Opening the world takes about 0.12 s longer for it, and 0.5 s of work on another
thread, while the water loads.

### What a dwarven city needs

- **Models instead of noise**: halls, stairs and streets as pieces that fit. Only the hole and what is said above about light and floors carries over; the
  mouth of a city is better a façade in a cliff than an outcrop.
- **Floors over each other.** `floor_under()` knows one floor for each cave at a place. Halls over each other need it to look for the nearest one below.
- **NPCs**: the ground has collision only round the player, and a navigation mesh made from the heights does not go
  inside. The city's own floor is solid everywhere, and needs a navigation mesh of its own, joined to the hill's at the gate.
- **Loading by distance.** This cave is there from the start. A city should only be read when one comes near, on a
  thread, as the [brooks](#the-water) are.
- **Not drawing the hill from inside**, and halls that hide each other (occluders): from inside, the land outside is still drawn, behind the rock.
- **Light of its own.** Lamps do not bounce off the walls: SDFGI is shut out. A room for each hall works, with an ambient light that fits its
  lamps; baked light is the next thing to try.
- **Above the sea.** The sea's mesh goes on under all the land, so in a hall lower than 0 m one would stand in it. Until it gets a hole of its own, build higher.

Its tests are [`tests/test_caves.gd`](../../tests/test_caves.gd), which walks in and out in the game on a small world of its
own, and [`tests/test_cave_shape.gd`](../../tests/test_cave_shape.gd). To look at it again, and measure:

```sh
XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
    -s tools/render_cave_look.gd -- --out DIR --hour 13 --hour 23 --time
```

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
- `data/voices/<id>.json`: what talks and is no resident, now only
  [the burning bush](npcs.md#the-burning-bush) (#462). An NPC's fields without `faction`, `relationships`, `schedule`,
  `inventory` and `body`, and with `calls`: the lines that it says by itself, in lists that
  are all required (`VOICE_CALLS` in `scripts/world/world_data.gd`).
- `data/npcs/<id>.json`: `id`, `name`, `race` (a plain string; the playable
  races are human, elf, dwarf, gnome and goblin, and the rest of the race list is an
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
  `resting_mood` (one of the turn protocol's moods, which its
  [face at rest](npcs.md#moods-and-speech) lightly shows)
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
    that is its base type's. A [dryad](dryads.md#in-the-game) has a `tree` instead of a skin
    colour, hair and equipment.
  - **Every sheet says how the NPC takes pressure**, in a sentence in its
    `personality`: does a threat frighten it, harden it, leave it cold, and does
    it talk afterwards? Nothing enforces it, but it is all that decides who
    gives in to a threat ([Conduct](law.md#conduct)).
  - `model` stays as the fallback for an NPC without a `body`; an NPC with
    one keeps it too.
- `data/towns/<settlement id>.json`: the people of a town and their houses, written before the
  town is built (#491). The game doesn't load it. The format is in
  [Towns and houses](towns.md#how-a-town-is-written-down).
- `data/items/base_types.json`, `materials.json` and `items.json`: the base
  item types, the materials and the ready-made items (see [Items](items.md)).

The first village is **Mossbrook**, in the realm of **Aerendel**, with four
NPCs pulling in different directions over a vote on a crystal mine at the
forest edge. [`WORLD.md`](../WORLD.md) is the readable overview.

## The map

The village map is [`scenes/world/village.tscn`](../../scenes/world/village.tscn).
Until #378 the game was played there; now it is
[on the continent](#the-game-on-the-continent), and the village waits for its place
there. Start it by hand, from the repo root:

```sh
godot scenes/world/village.tscn
```

Everything in it works, but it is not a game from the main menu, so nothing is saved. Its layout follows [`WORLD.md`](../WORLD.md#the-map).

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
  so the trunk and the leaves swap together (#98). The ranges have no margins,
  here or on a tree placed by itself (`LodLevels`,
  `scripts/world/lod_levels.gd`): with them, no LOD was drawn after a camera cut
  to a hand-over (#309). Gears, pipes and a boiler stand round Fizzwick's workshop.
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
