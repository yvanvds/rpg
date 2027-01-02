# Towns and houses

How a town is thought up, what stands on its land, and what its houses are like.
Which towns there are, where they lie and who lives there is in
[Peoples and settlements](peoples-and-settlements.md#the-settlements).

Decided with the owner on 2026-12-30 (#490), unless it says otherwise. **[Honeywell](../towns/honeywell.md) is built** (#497): its people were
written first (#491), then came their [houses](houses.md) (#492, #494), its fields (#496) and what lies round each house
(#495). [Reedby](../towns/reedby.md) is built too (#500), and so is [Goldthorpe](../towns/goldthorpe.md), all of it (#505). What is not written here is not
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

### Who lives together

Decided with the owner on 2027-01-02 (#600). The numbers are a guide for all towns together, not a
quota for each.

- **The mix is decided first**, before the households are made up.
- **About one couple in six is same-sex**, women as often as men. They are spread over rich and poor,
  old and young, with and without children.
- **Now and then somebody is trans or non-binary.**
- **Families are made in other ways too**: second marriages, stepchildren, adopted children, friends who
  raise a child.
- **None of this is ever somebody's quirk, joke or problem.**
  [The Tunstalls of Honeywell](../towns/honeywell.md#the-tunstalls) are the example.
- **Age gaps**: most are 0 to 4 years, many 5 to 10, and a few more than that. 20 or more is an
  exception, about one couple in two or three towns. The woman is the older about as often as the man.
  With a long-lived people the stage of life counts, not the years.
- **Partners and parents are at least 18 in human years.** For the other races a multiplier is applied.
- **Couples of two peoples** live wherever more than one people does. What that means, and how long each
  people lives, is in
  [Peoples and settlements](peoples-and-settlements.md#how-long-they-live).
- **Acceptance is the default**, and nothing is written about it. Who thinks otherwise has a reason in
  their own history, which can change. It is no stat.

## Its land

- **The circle on the map is the town's land**, not its built-up area: the `radius`
  or `outline` in [the layout](world-building.md#the-settlements).
- **How much of it is built on depends on the town.** A hovel is a few houses in
  the middle of fields; a larger town fills most of its circle.
- **The rest** is gardens, orchards, farmland, or something large and odd.
- **Farmland is small, irregular fields** with hedges and footpaths. Goldthorpe is
  the exception, with [open wheat](world-building.md#open-wheat) to the horizon (#503). What a town grows is in its entry in
  [`farmland.json`](../../data/world/farmland.json), and how the fields are laid out in
  [The farmland](world-building.md#the-farmland) (#496). So far Honeywell, Reedby and Goldthorpe have them.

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

## How a town is laid out

Built in #497 with Honeywell, by data and tools that the next towns use too. The plan of a town is in
`data/world/towns/<settlement id>.json`, such as [Honeywell's](../../data/world/towns/honeywell.json);
[`build_towns.py`](../../tools/worldgen/build_towns.py) puts it on the ground ([The towns](world-building.md#the-towns)).

**It is drawn by hand, on the map of the ground**, in this order, because shapes come from causes:

1. **The way through.** The road was there first. It goes on into the town as its street, and bends round what is wet, steep or somebody's.
2. **Who came first** has the best place: level, dry, near the water. The others came where there was room, and turned
   their front to the street, the sun, the yard or away from a neighbour.
3. **Who likes and avoids whom**: `near` and `far_from` of each household, and the `ties`.
4. **The lanes** came last, where people walk: from a gate to the well, to the field, to the brook. A lane ends at a gate or a footpath, and not in the grass.
5. **The middle** is what was left between them: a green with the well, a tree and a bench.

No grid, ring, row or arc, and no two distances alike
([Made by hand, not with a ruler](art-direction.md#made-by-hand-not-with-a-ruler)). Compare the directions of the houses, turned to within a quarter: Honeywell's 13
lie between 4 and 88 degrees, and no two are nearer to each other than 6.

| In the file | What it is |
|---|---|
| `houses` | Which `house` stands where (`at`) and `faces` which way. Its plot, `data/plots/<id>.json`, comes along. One that is `over` the lake stands so many metres over it, on its own piles ([below](#a-town-on-a-lake)). One that is `sunk` stands so many metres deeper than its land, in a level place that `build_towns.py` digs for it, as the Fitchews' in the bank of the brook (#579); the earth round its walls is part of [the house](houses.md#what-makes-a-house-its-own) (`banked`). One that is `on` a piece of `free` land, by its `id`, stands on land that was kept for it, as the two at the track do (#570). |
| `plots` | Those that have no house, such as the museum: an `id`, which `plot` of `data/plots/` it is, `at` where its middle is, and `faces`. When it faces 180, x of the plot goes east and z south. `on`: the `id` of the `free` land that was kept for it; on any other it is refused. |
| `decks` | The walkways over a lake, each with a `line`, how `wide` it is and the rest as [on a plot](plots.md#over-the-water). |
| `streets` | Each with an `id`, the `line` that it goes through, how `wide` it is in metres, and its `surface`: `earth`, `trail` or `track`, as the roads have. Between its points it bends and wavers by itself. The first one begins where the road comes in. |
| `bridges` | `from` and `to`: where a footbridge crosses water. A street that crosses without one goes through a ford. |
| `greens` | Land of everybody, `around` which its outline goes: a green or a square. Its grass is kept short, and what was trodden or cobbled on it is in `ground`. The walk to the front doors goes straight over it. |
| `ditches` | What is dug into the ground, for water that isn't drawn: an `id`, the `line` that it goes through, how `wide` (2.5 to 16 m) and how `deep` (up to 1.2 m). Its ends come up, so one that is short and wide is a hole where beasts drink. The ground has a height every 2 m: one that is narrower than 4.5 m hardly shows. |
| `free` | The same for land that is kept free for something else. Nothing of the town, no field, no bush and no tree of the open land comes there (#505), and the trees that the town plants itself are refused there. |
| `things`, `edges`, `paths`, `ground`, `patches`, `trees` | What stands on the common land, described as on [a plot](plots.md#how-a-plot-is-described), but in places of the world. Each has [its own `dice`](plots.md#each-thing-keeps-its-look), but for the trees: leave them out of what is new, and have them written when it is done. |
| `places` | Where one can start a walk: `id`, `name`, `at`, and which way one `looks`. |

- **A path from each gate to the nearest street** comes by itself.
- **It says what is in something else** and then builds nothing: a plot in a street, the brook or another plot, a tree in a street, a thing in a garden.
- **The fields begin where the town ends**: they go round its plots, streets and greens, and the footpaths begin at the ends of its lanes.

**Honeywell**, as an example. The road comes in from the south-east between hedges and poplars, passes the path to the museum and the house of who keeps it, and
bends round the Merrydews, who were there first. The green with the well lies where it bends, with Quillwort's tally house in the
middle of it. From there it goes down to a ford in the brook, with a footbridge beside it. The two houses of mead
do not look at each other, and have the cooper between them. Dunnock lives alone at the end of a path over the brook. **[The museum](../towns/honeywell.md#the-museum)** (#498) lies in a field at the south-west
edge, about 44 by 42 m round `-3156,1467`. The path to it goes behind the Thrupps' and comes in at its east side, at `-3136,1465`.

### A town on a lake

New with [Reedby](../../data/world/towns/reedby.json) (#500), and drawn in the same order. Two roads came to the water and
went no further; what was unloaded between them became the landing. Then:

- **Who came first is on the bank** that stays dry in spring. Who came later, was poor or wanted to be alone drove piles:
  five households live over the shallows, and Bodkin Plum in a crate on a leg.
- **The Planks go where a pile would go in**, so they bend, and are nowhere as wide as a step before. They go from the
  landing past the Daces, the alehouse and the Sallows to Isaac Thole, 75 m out. Behind the alehouse another goes to the
  Stoops, and from there back to the shore by the boatyard.
- **All stands as high over the lake**: the planks 0.55 m (`DECK` in [`town_plan.py`](../../tools/worldgen/town_plan.py)), a
  house as much as its `over` says. Nothing is dug for it, and no stones go under it. A house on the land must stand at
  least 0.15 m over the lake, or the tool says so.
- **The planks of the town are one piece**, with what stands on them and what is moored within 3.6 m of their middle.
- **No reed or lily grows through them**, nor through a house.
- **Its land has ditches with pollards**, where Honeywell has hedges: `edges`, `hedge_trees` and `lone` of a town in
  [`farmland.json`](world-building.md#the-farmland).

**Out of the water** one gets over the landing and the whole shore, and over steps: nine of them on the walkways and
at the houses. The bed is 0.4 m under the water at the shore, 1 m at the alehouse and 1.7 m at Thole's.

**[The walking boat](../towns/reedby.md#the-walking-boat)** (#501) stands on the shore east of the Tumblewicks, round `-4012,1823`, as one of the `plots`: [how it is made](plots.md#the-punctual).
One sees it from the strand, between the houses from the June and the street to the landing, and from the open lake. From the landing itself and from the road in the north, houses and trees stand before it.

### A town with a square

New with [Goldthorpe](../../data/world/towns/goldthorpe.json) (#505). Honeywell is a hamlet round a green, and Goldthorpe is a town, which is a matter of what stands against what:

- **The square was there first**: the Pound, where stray cattle waited, about 84 m long, 42 m wide at the inn and 9 m at the other end, like a sack that is held by its neck. Nobody drew it. It is what nine farms left
  between them, and no side of it is straight. A bit of the wall of the pound itself stands in it, with the grass that the horses can't get at.
- **Round the square the houses stand side by side**, 2 to 7 m from their neighbours and with the front on the street. Each looks a little another way, and some stand a step back. Where a house is missing one looks out over the
  wheat, or into a yard. Farther out they have gardens all round, and at the end of each road there is one alone.
- **One finds it without a map**: all roads come out on it, and where they do one sees across it. The poplars of the north road end at the first houses. The mill, which is the first thing that one sees of the town, stands on
  the road from the east.
- **Rich and poor** have a part each, and the ground decides which. The Hall lies on the rise in the east, with its wheat before it; the houses of who works for it at its gate; the good houses round the square; and the Row in the
  wet land in the west, where a lane goes to it past the back of a saddler. One sees the yellow of the walls [get thinner](houses.md#the-yellow-of-goldthorpe) on the way.
- **The Hall is seen from afar**: from the roads in the north and the east, from the Row and from the track. Its steward's house stands on the other side of the lane, and what trees stood between it and the track were cut down (`free`, `halls_view`), so that who
  watches the races sees the Hall, and the Hall sees the races.

- **A large floor shows who goes over it** (#505). The Pound is one field of clay, so wheels have drawn their tracks over it, from each road to the next and round what stands in the way, and the grass comes in from its edges where no cart turns.
- **The commons between the lanes** aren't mown lawn: trees that the sheep left or that an orchard left over, a few together and then none for a while, with flowers and nettles where they are. Whoever knows the way has trodden a path through. What stands there keeps off the line from the Hall to the track.

**A town's land is a circle on the map, and its houses go where its streets go.** Who lives within 60 m of a street of the plan is of the town (`FROM_STREET` in [`towns.py`](../../tools/worldgen/towns.py)).

**Built so far** is all of it: the plan with its streets, the Pound, and the houses of the 35 households: round the square the Bellwethers' inn, Thimblerigg, the Cobbs, the Selvedges, the Surcingles, the Tollivers, the Peglers,
the Pennyfeathers and the Coalbraids' smithy; Lady Vavasour on the north road, the Larkins with the mill on the east road; the Hall, its steward Grieve, and the Farthingales, who keep its horses. And the trades of the east road (#569): the Felloes, who make wheels, beside the smithy, as they share the pit where the iron goes on;
the Drenches, who doctor horses, and the Deepmortars, who build, farther out on it; and behind the square the Quennells with the school and the Fidgewheels with their clocks. And the near half of the Row (#571): the Maltbys' alehouse, the Swathes, the Sparrows, the Yelms and the Tillotsons. And its far end (#579): the Coulters with the plough stable, the Mudges and Philomena Gleed; on the low path along the brook the Fitchews' hole, and over the brook Hawtrey's farm.
And the last six (#570), who live by the brook and at the track.

**By the brook** (#570) live who need its water or its distance:

- **The Pickersgills** have the corner where the lane to the brook begins, so that who comes by sees the front and not the rest.
- **The Whipples** are across from them, a little lower, with the open side of the shelter to the lane.
- **The Suddabys** have the last house before the water, and two of their lines hang over the lane, higher than a cart.
- **The Hindmarshes** have a path of their own towards the sea, nearly 200 m from the next house. It is wider than it needs to be, and the wheat stands all round them.

**The Row** (#571, #579) is poor by how it is built and kept, and by nothing that says so:

- **Low and close together**, on both sides of a lane that bends. Each house stands at another angle to it, one with its back, and no two fronts are in a line.
- **Of what there was**: sods, barrels, bales, a board of another door. Each house has run out of something else. What is better than the rest was left over at the Hall, or came along from a better house.
- **Hardly any ochre** is left on the walls (`ochre` and `kept` of the [house](houses.md#how-well-the-walls-are-kept)), on one less than on the next.
- **A yard is of the lane** where nobody had a reason for a fence: the alehouse is open to it at two sides, and the Swathes' forty guests stand in it.
- **The threshing floor** ([`goldthorpe_threshing_floor.json`](../../data/plots/goldthorpe_threshing_floor.json)) belongs to all of them, so it is a plot without a house, as [the June](#grazing-land) is. It lies where the wind comes in from the sea, and its chaff lies along the Row, less and less of it.
- **What is large belongs to somebody else**: at the end of the lane the stable is twice as long as the house of who works in it, built of stone and better kept. It is of the Hall (#579).
- **Farther down there is less of it all**: the two houses at the low end are the smallest of the town, one of clay with a roof of sods, one that leans on an elder. The Fitchews have only a front, and the rest is the bank. Each has one thing that is done with care.
- **The low path to the brook has no other houses on it.** Who comes down it sees a green hill with a chimney, and a dormer in it; the door is on the other side.

**Hawtrey's** (#579) shows what was there before the wheat: a house, a cowshed and a barn under one roof, with a hedge all round, the last of it. Nothing of it was made for the Hall, and it has the yellow of the good houses on the side that one sees from the road, and not on the other two.

**The Headland** has [the race track](plots.md#the-race-track) (#506), on the land that was kept `free` for it, over the brook below the Hall. Two bridges go there, one for the town and one for the Hall. Two households live at it (#570): the Palings inside the wide bend, in a small white house, which is turned so that it hides as little as it can of the course from the Hall's box; and Threlfall behind the stand, where one can't see the finish. Each has the land that was kept for it, and the rest of the Headland is free.

### Grazing land

New with [the June](../towns/reedby.md#the-june) (#548), about 65 by 60 m in the middle of Reedby, which the owner found empty. It is a plot without a house
([`reedby_june.json`](../../data/plots/reedby_june.json)), because all of it belongs together and a thing in it is easier to place from its own middle.

- **Open land says what it is for by what beasts do to it**: short grass with tufts that they leave (`rough` of [`land`](plots.md#when-there-is-a-fence)), paths
  that go where they go, earth round what they stand at, and plants with thorns or a bad taste that got higher than the rest.
- **And whose it is** by what people put at its edge, on the side where one comes by: here a board with a hole and a name for each house.
- **The wet comes first**: the ditch, the pollards on it and the hole at its end were drawn before the paths. The paths come together at the water, the shelter and the post.
- **No fence**, by the rule of #547. The road, the lanes and the neighbours' yards are its edge.
- **Room for beasts** (an issue of its own): the middle, about 20 by 25 m round `-4086,1780`, has nothing on it but grass and two paths. `stands` of the plot has the places where they drink, lick, scratch and stand out of the rain.

## The order

Human towns come first, on and round the Goldmead:

| | Town | What it lives from | Its big thing |
|---|---|---|---|
| 1 | **Honeywell**, small | bees and mead | a museum of beehives |
| 2 | **Reedby** | fishing and cutting reed | a walking boat that gnome tinkerers never finished |
| 3 | **Goldthorpe** | rich wheat land and the horse fair | a race track (#506), and a mansion |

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
| `builds_with` | What the land gives: `footing`, `frame`, `walls`, `roof`. The first sentence of each is about all houses, and what comes after it about some: those say so themselves with `built_of`. |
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
| `people` | `id`, `name`, `age`, `race`, `pronouns` (`he`, `she` or `they`), `about`, and where it applies `half`, `partner` and `parents` (ids, in any household). |
| `gone` | Who died or left (`how`), and `years_ago`. Their `age` is what it was then. They have the same fields as `people`. Who moved to a town with a file of its own is only in that one, since an id is used once. |
| `house` | `called`, `kind` (`hovel`, `cottage`, `house`, `farmhouse`, `mansion`, `other`), `door`, `chimneys`, `looks`, `history`. |
| `plot` | Where it `lies`, `near` and `far_from` (households and landmarks), its `edge`, `garden`, `yard` (what it is `for`, what it `has`) and the `state` it is in. |

- **`half`** is the second people of somebody of two peoples, beside `race`, and another one than that. Who has it
  has something of each of their `parents`, and is nothing that neither parent is. It may be a people that doesn't live in this
  town. A child without `half` isn't compared with their parents, since they may be adopted.
- **Partners are at least 18, and parents at least 18 years older than their child.** The check has the same number for every
  people so far.

[`tools/town_families.py`](../../tools/town_families.py) (#601) counts the couples of each town and of all together, living and
with somebody who is gone: how many are of two women, of two men or with somebody who is `they`, how many are of two
peoples, the age gaps, and who is the older. It lists those with more than 10 years between them. Who is gone is counted as
old as they would be now. It compares with [Who lives together](#who-lives-together) what one can count, and **never fails on
the mix**: a quota for each town would make them alike.

```sh
tools/town_families.py              # every town, and all together
tools/town_families.py honeywell    # one town
```

### The history of a house

A list of steps, the oldest first. The first is the first room, with its hearth. Each has `kind`,
`years_ago`, `why`, its `rooms`, and as needed:

- `against`: the older room it was added to. `side`: at which side of it, `left`, `right`, `front` or `back`, seen by
  who stands before the front door. Only one addition with rooms goes at each side of a room,
  and two at the back of a long one, side by side, as the kitchen and the stables behind the inn of Goldthorpe.
- `for`: the people it was made for, who were alive and there, or on their way.
- `stair`: `{kind, from}`, where one goes up or down: `inside`, `outside` or `ladder`, a steep stair that one walks up, or that the house's own file can have one [climb](houses.md#a-ladder-that-one-climbs). It goes to every floor of the step.
  `stair_to`: or only to this room of it, for a wing with stables below and rooms over them.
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
laid out on the continent. What it holds is in [How a town is laid out](#how-a-town-is-laid-out), and which tools to run after a change to it in [The towns](world-building.md#the-towns).

## Still open

- **How large a fairy is.** [Honeywell's two](../towns/honeywell.md#quillwort-and-nib) live above a room for people
  of ordinary size, in a former dovecote, so they are reckoned to be small.

- **The houses of the other peoples**: what shape elves, dwarves and gnomes give
  theirs.
- **Locks**: which doors are locked once people live there, and when.
- **Furniture**: when it comes, and how it is made.
- **After Goldthorpe**: which towns follow, and how the cities are built.
