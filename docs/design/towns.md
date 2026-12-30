# Towns and houses

How a town is thought up, what stands on its land, and what its houses are like.
Which towns there are, where they lie and who lives there is in
[Peoples and settlements](peoples-and-settlements.md#the-settlements).

Decided with the owner on 2026-12-30 (#490), unless it says otherwise. **No town is built
yet.** The people of [Honeywell](../towns/honeywell.md) (#491) and [Reedby](../towns/reedby.md) (#499) are written, and
the houses of all of Honeywell's households can be walked through (#492, #494; [Houses](houses.md)); the first of them
stands on its land (#493). What is not written here is not
decided; what we know to be open is [at the end](#still-open).

## A town

- **It starts from who lives there.** The households are made up first. The
  houses, yards, trades and quirks follow from them, so one town has a smith and
  another doesn't.
- **The land decides the material, the people decide the shape.** Near Underfrost
  everybody builds in stone and slate, but a human there builds a human house of it.
- **Towns near a city lean towards the style of its people.**
- **One big thing at most**, which one remembers the town by, and a few small
  quirks at its houses. A quiet town can do with something modest. The big thing
  has to be fun to find with nobody there.
- **No people for now.** The towns are built and stay empty; the people move in
  later.

## Its land

- **The circle on the map is the town's land**, not its built-up area: the `radius`
  or `outline` in [the layout](world-building.md#the-settlements).
- **How much of it is built on depends on the town.** A hovel is a few houses in
  the middle of fields; a larger town fills most of its circle.
- **The rest** is gardens, orchards, farmland, or something large and odd.
- **Farmland is small, irregular fields** with hedges and footpaths. Goldthorpe is
  the exception, with open wheat. What a town grows is in its entry in
  [`farmland.json`](../../data/world/farmland.json), and how the fields are laid out in
  [The farmland](world-building.md#the-farmland) (#496). So far Honeywell has them.

## The plot

The unit a town is made of is **the plot**: house, porch, garden and work yard
together. A trade mostly changes the yard and the ground floor. How what lies round the house is described
and laid out is in [Plots](plots.md) (#495). Plots, streets and all else in a town are
[made by hand, not with a ruler](art-direction.md#made-by-hand-not-with-a-ruler).

## A house

- **Grown over time.** A house starts as one room with a hearth, and shows what was
  added later. Each addition has its reason, such as a child or a trade.
- **One family of houses**: a hovel, a farmhouse and a mansion are made in the same
  way, and differ in how far they grew.
- **Some storybook in the roofs**: large, sagging, with fat chimneys.
- **Generated from a description, floor plan first.** Houses are not made by the
  [AI image-to-3D pipeline](art-direction.md). How it works, and the sizes of a human house, are in
  [Houses](houses.md) (#492).

### Inside

- **Every house can be entered**, without a loading screen.
- **Every door is open to the player for now**, those of bedrooms and cellars
  included. Locks come when people move in.
- **A small door stays small**: tall people don't fit in a gnome's house
  ([Sizes, and who can go in](peoples-and-settlements.md#sizes-and-who-can-go-in)).
- **No furniture yet, and no beds.** There is only what belongs to the house:
  hearths, stairs, beams, porches.
- **The floor plan says what each room is for**, and keeps wall space free for the
  furniture of that room.

## The order

Human towns come first, on and round the Goldmead:

| | Town | What it lives from | Its big thing |
|---|---|---|---|
| 1 | **Honeywell**, small | bees and mead | a museum of beehives |
| 2 | **Reedby** | fishing and cutting reed | a walking boat that gnome tinkerers never finished |
| 3 | **Goldthorpe** | rich wheat land and the horse fair | a race track, and a mansion |

**Mossbrook** on the continent waits until this recipe works.

## How a town is written down

Built in #491. Each town has one file, `data/towns/<settlement id>.json`, written before its
houses are made, and a page for the owner, `docs/towns/<settlement id>.md`, linked from
[`WORLD.md`](../WORLD.md#the-people-of-the-towns). The first is
[Honeywell's](../../data/towns/honeywell.json).

- **The file is the source** for the houses, the plots and the layout of the town, and later for the
  sheets of its people. What a generator needs beside it, such as sizes, comes with that generator.
- **The game doesn't read it yet**: its people are in no prompt and nowhere in the world.
- **The ids of people are NPC ids**, unique in the whole world: first name and surname, such as
  `rafe_hobday`. When somebody gets a sheet in `data/npcs/`, it has the same id, name, age and race.
- **Years count back from now**: `years_ago` is 0 for what is being done this year.

[`TownRecords`](../../scripts/world/town_records.gd) reads such a file and checks it, and
[`tests/test_town_records.gd`](../../tests/test_town_records.gd) (gate 2) does so for every town.

### The town itself

| Field | What it is |
|---|---|
| `id`, `name` | Those of the settlement in the layout. |
| `about`, `beginning`, `worry` | What it is, how it began, and what it is worried about. |
| `builds_with` | What the land gives: `footing`, `frame`, `walls`, `roof`. |
| `landmarks` | `{id: what it is}`: the road, the brook, the well. A plot may lie near one. |
| `customs`, `quirks` | `{id, name, what}`; a quirk is something small that one sees, with the `households` where. |
| `has`, `lacks` | What there is, with the `households` that have it; what there isn't, with `how` people manage and the settlement where they go (`go_to`). |
| `big_thing` | The one thing that one remembers the town by: `id`, `name`, `keeper` (a person who lives there), `what`, `story`, and what else it needs. |
| `households` | See below. |
| `ties` | Between two households: `kind` (`kin`, `friend`, `quarrel`, `works_for`, `trades_with`), `between`, the `people` and `what`. With `works_for` the first household works for the second. |
| `beyond` | The same with another settlement, and `trade` for `trades_with`. When that town has a file too, it names a tie of the same kind (`TownRecords.disagreements()`). |

### A household

| Field | What it is |
|---|---|
| `id`, `name`, `about` | |
| `means` | `poor`, `getting_by`, `comfortable`, `well_off` or `rich`. |
| `came` | How many years ago the family came, at most the age of the house. |
| `lives_from` | |
| `people` | `id`, `name`, `age`, `race`, `about`, and where it applies `partner` and `parents` (ids, in any household). |
| `gone` | Who died or left (`how`), and `years_ago`. Their `age` is what it was then. Who moved to a town with a file of its own is only in that one, since an id is used once. |
| `house` | `called`, `kind` (`hovel`, `cottage`, `house`, `farmhouse`, `mansion`, `other`), `door`, `chimneys`, `looks`, `history`. |
| `plot` | Where it `lies`, `near` and `far_from` (households and landmarks), its `edge`, `garden`, `yard` (what it is `for`, what it `has`) and the `state` it is in. |

### The history of a house

A list of steps, the oldest first. The first is the first room, with its hearth. Each has `kind`,
`years_ago`, `why`, its `rooms`, and as needed:

- `against`: the older room it was added to. `side`: at which side of it, `left`, `right`, `front` or `back`, seen by
  who stands before the front door. Only one addition with rooms goes at each side of a room.
- `for`: the people it was made for, who were alive and there, or on their way.
- `stair`: `{kind, from}`, where one goes up or down: `inside`, `outside` or `ladder`. It goes to every floor of the step.
  `through`: or else the older room on the same floor by which one comes in.
- `built_of`: when it is made of something else than the rest of the town. A house over the water has its `footing` here: piles.
- `sized_for`: the race of the household for whose size its rooms are, such as `gnome`; with a `change`, the older room.
- `unfinished`: what is there so far.
- `sags`: of an `upper_floor`, the corner at which the house has come down since, when the story says so: `front_left`,
  `front_right`, `back_left` or `back_right`. `view`: of a `porch` or a `gallery`, what it was built to look at, as `yard` or the
  landmarks name it. Both may be left out.

| Kind | What it is |
|---|---|
| `first_room` | What the house began with. |
| `bay` | The house made longer: the same ridge goes on. |
| `wing` | A part with a roof of its own that meets the old one. |
| `lean_to` | A low part under a single slope. |
| `shed` | A building for goods or animals that stands against the house. |
| `gate_room` | A room over a gate, with nothing below. |
| `upper_floor` | The roof was raised, and a floor put under it. |
| `roof_room` | A room made under the roof that was there. |
| `turret` | A small part that rises above the roof. |
| `cellar` | Under a room. |
| `porch`, `gallery` | Outside, at the door or upstairs. They have no rooms. |
| `change` | Something that was altered: a door boarded up, a hole that became a chimney. |

A room has an `id`, a `name`, its `floor` (0 is the ground, -1 the cellar), its `use` (`living`,
`bedroom`, `guests`, `work`, `shop`, `store`, `animals`, `passage`), and as needed `hearth`, the older room
that it lies `over`, and who `sleeps` in it. Everybody sleeps in exactly one room.

### What stands where

`data/towns/` says who lives in a town and what their houses are like. **Which house stands where** on the land is in a file of its own, `data/world/towns/<settlement id>.json` (#493), beside what else is
laid out on the continent. What it holds, and which tools to run after a change to it, is in [The towns](world-building.md#the-towns).

## Still open

- **How large a fairy is.** [Honeywell's two](../towns/honeywell.md#quillwort-and-nib) live above a room for people
  of ordinary size, in a former dovecote, so they are reckoned to be small.

- **The houses of the other peoples**: what shape elves, dwarves and gnomes give
  theirs.
- **Locks**: which doors are locked once people live there, and when.
- **Furniture**: when it comes, and how it is made.
- **After Goldthorpe**: which towns follow, and how the cities are built.
