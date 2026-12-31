# Plots

What lies round a house: its edge with a gate, its garden, the yard that its people work in, the
paths they wore, and what stands there. It looks as if everybody went away for an hour. A yard shows
what the household does before one reads a word, and no two are the same.

Who the people are and what they have is in the file of their town
([Towns and houses](towns.md#the-plot)); this file is about how that is described for the game, and how it
is laid out. All 13 households of Honeywell have a plot (#495). They lie round their houses in the world since #497 ([In the world](#in-the-world)).

## To see one

```sh
godot scenes/debug/house_look.tscn -- --house brindle --at gate      # or yard, garden, back, door: the places that the plot names
godot scenes/debug/house_look.tscn -- --house brindle --slope 6      # on land that falls 6 degrees
godot scenes/debug/house_look.tscn -- --house all                    # all of them, along a lane
godot scenes/debug/house_look.tscn -- --house brindle --plot none    # the house alone
```

It is laid out anew each time, in 1 to 3 seconds, so after a change in its file one starts again and
sees it. The rest of the keys and options are in [Houses](houses.md#to-walk-through-one).

## Nothing is straight

People made this without a ruler ([the rule](art-direction.md#made-by-hand-not-with-a-ruler)), so a file only says **where
about** something is. `tools/plots/plot_hand.gd` makes the line of it:

- **Every edge, path, bed and row bends** and wavers, and its posts, stones and plants are never as far apart as the last two.
- **`tidy`**, 0 to 1 (0.35 without a word), is how orderly the household is: how much fences lean and sag, how many plants are missed, how many
  weeds there are. Even at 1 nothing is ruled.
- **The file starts from a good shape too.** Give an outline a reason: Brindle's hedge follows a lane that
  went askew, Lightbourne's wall was drawn in where the ground falls away, Tunstall's hoops stop where he has no more of
  them. `_comment` is the place to say so.
- **The check says what is still too neat**: more than 6 m of a fence that is straight, a right angle in an
  outline, four or more of one thing in a line, on a circle or all as far apart.

## How a plot is described

`data/plots/<household>.json` is the plot of that house. A place is `[x, z]` in metres, seen from the
house: **x is to the right** of who stands before the front door and looks at it, and **z to the front**.
What faces a direction says so in degrees: 0 to the front, 90 to the right.

| Field | What it is |
|---|---|
| `household`, `town` | Whose it is. `house`: which house it is measured with, when that is another. |
| `age`, `tidy` | How weathered everything is, and how orderly, 0 to 1. |
| `paint` | The colour of what is painted; without it that of the shutters. |
| `edge` | What stands round it, in pieces: see [the edge](#the-edge). |
| `paths` | Each a `line`, `wide` metres, `of` `worn` earth, `flags`, `cobbles`, `gravel`, `mud` or `straw`. `ruts`: the track of a cart, so many metres wide. |
| `ground` | A piece of ground `of` one of those, `at` a place with a `size`, or `around` a line. `soft`: how wide its edge is; `much`: how bare it is. `grass`: how high that is there, 1 as elsewhere, for a lawn. Its rim wavers; `wild`: how much. |
| `beds` | Along a bent `line`, `wide` metres (or a list: how wide from its begin to its end); or `at`, `size`, `turn`. A `rim` of `boards`, `stones`, `wattle` or `none`, and its `rows`, each with a `plant`, the `gap` between two, `from` and `to` which part of the row, `sown` when it was scattered, `picked` for what is harvested already, and a `label`. `weeds`: how many, against what is usual. |
| `rows` | A `plant` along a `line`, or `by` an edge (its number), so many metres `aside`. |
| `patches` | A `plant` that grows as it likes, over an area or along a `line`, thicker here and thinner there; `strays`: how far some got. Or only its `grass`. |
| `trees` | Any of `assets/trees/`, by its name, with a `size` against its own. |
| `things` | What stands there: see [the things](#the-things). |
| `stands` | Places with a name, to begin at and to walk to: every plot has a `gate`, `door`, `yard`, `garden` and `back`. |

What it doesn't know it refuses, and says which names it does.

## The edge

A line with openings. Each kind is in `KINDS` in `tools/plots/plot_edges.gd`:

- **One can't get over or through**: `stone_wall` (field stones, to sit on), `dressed_wall`, `wattle`, `hedge`
  (with `leaves` of `beech`, and `holes` that a child or a dog made), `hawthorn` that flowers, `railings`, `pickets`,
  `rails`, `boards`.
- **It only says where the garden ends**: `hoops` of barrels, a `string` between sticks, and the `rope` with knots that
  a man who can't see goes along. One steps over the first two and ducks under the last; only its posts are solid.

It follows the ground, step by step, and goes into it.

### Gates

A gate is `at` a place on the line, `wide` at least 1.2 m, so that the camera comes through too. Its `kind` is
`wattle`, `pickets`, `boards`, `bars`, `iron`, or `gap` for an opening alone. It works as the doors of a
house do, and turns towards the house. `open`: people left it so. `closes_after`: it closes by itself after
so many seconds, when nobody stands in it. `lantern`: one that is lit at dusk.

## The things

`tools/plots/plot_things.gd` has about 70: hives of boxes, logs and straw, what holds something, what one sits and
works at, what is made of fire, what each trade has lying about, and the tools of a garden. A plot says

```json
{"thing": "barrel", "at": [6.6, -14.2], "faces": 90, "how": {"open": true, "holds": "water"}}
```

and what may be said in `how` is written above the function of that thing.

- **More of them**: `groups`, each `at` a place, with a `count` and what it `faces`: they are put down one next to another, at least `apart`
  metres, as there was room. `row` (a `count`, a `step` apart) is for what stands on a shelf or was put side by side for a reason. `with` is a list of what differs from one to the next, `from` and `to` what changes from the first to the
  last.
- **Washing** is a list of what hangs there, `"hangs": ["sheet", "shirt:0.6", "stocking"]`, with the size after it: that of
  the people who live there.
- **On each other**: `bears` is what stands on or in a thing, or under its roof; `grows` is a plant in a tub.
- **Not twice the same**: each is made anew, with its own warp, wear and boards. So the same bench in two
  gardens is not the same bench.

**A new trade** is a new file with things that exist. When a trade needs something that nobody has, it is
one function in that file and one line in its `THINGS`; every plot can then have it.

## What grows

Besides the wild flowers and the crops there are thirteen plants for gardens, by
`tools/generate_garden_plants.gd`: onion, leek, borage, marrow, thyme, marjoram, mint, sage, strawberry, chives,
sweet pea, caraway and garden rose. Each has a light form for farther away than 13 m, and is gone at 75 m.

**No two plants are quite the same green** (asked for by the owner on 2026-12-31). `Plot.tone_at()` gives each a tone by its place: neighbours,
which share soil and water, are much alike, each differs a little from the next, and one in twenty is drying up. It is the 4th
number of the plant's custom data, and [`plant.gdshader`](../../scenes/world/plant.gdshader) colours the leaves by it, not the
flowers: up to 1 lighter and yellower, down to -1 darker and bluer, 1 to 2 drying up. At 0 a plant is exactly as its kind
is. The woods, the meadows and the fields do the same ([The undergrowth](world-building.md#the-undergrowth), #513).

No plant stands in a path, a thing or a wall. The grass of the land is short or gone where people walk, work and
dig; `Plot.grass_at()` says how high it may be.

## The ground

A plot is laid out on whatever ground there is: it asks how high that is at each place. The bare earth is a
thin skin over the land, with a ragged edge. A thing stands on the highest of the ground under it, and its feet reach
down into the lower; where they are too short for the slope, it leans with that.

## What it costs

11,000 to 339,000 triangles for a whole plot, most of them in walls and rows of barrels, with coarser meshes for farther away. All that
is of one kind is one mesh, so a plot takes 10 to 30 draws, and one for each kind of plant in each square of 7 m.
Low things are gone from 62 m on, and what is thinner than a pixel from 34 m: from there it would only flicker.

Merrydew's, the heaviest, takes 0.7 to 1.1 ms of the graphics card on Medium at 1920 x 1080, and 0.4 to 1.8 ms with the owner's effects at
2560 x 1440 (RTX 5070 laptop, 2026-12-31, with and without the plot, from the gate, the yard and 48 m off).

## To check one

```sh
godot --headless -s tools/plots/check_plots.gd                        # all; or --only brindle, or --slope 8
RPG_WALK_PLOTS=all godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_plot_walk.gd -gexit
```

The first says what floats, sinks in, stands before a door, in the house, in a fence or in something else, what is too neat, and what each plot
costs. The second sends the real player through every plot, on level land and on a slope, by the gate to every
place that it names, and fails when one gets stuck or the camera is in something. It takes about 6 minutes.

## In the world

`PlotBuilder.build(description, house, ground)` in `tools/plots/plot_builder.gd` gives a `Plot`
([`scripts/world/plot.gd`](../../scripts/world/plot.gd)), which stands where its house does and is turned as that is. It
can be kept in a scene of its own.

In a town that is [laid out](towns.md#how-a-town-is-laid-out) (#497), `build_towns.py` has it build each plot on the ground that is there, so it follows
the real slope, and keeps it as `world_build/towns/<id>_plot.scn`. Only what changed is built again. The common land, with its paths, the well
and the trees, is made in the same way in pieces of 44 m: a plot without a house.

- **It comes and goes with the player**: [`TownPlot`](../../scripts/world/town_plot.gd) reads it in other threads, from 150 m on, one plot in a frame.
- **The grass goes by one map of the whole town**, a place every 25 cm ([`TownGrass`](../../scripts/world/town_grass.gd)), because on the map of the ground, with one every
  2 m, a path would be a blur. [`grass_tufts.glsl`](../../scenes/world/grass_tufts.glsl) reads it, for the grass, the flowers and the litter. Two towns that are both within 260 m of the player would need a second one.
