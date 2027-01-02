# Houses

How a house that one can walk through is described and made: its plan, its sizes, how it was built bit by
bit, its walls and roof, the light in its rooms, and its doors. What was decided about towns and their houses is in
[Towns and houses](towns.md).

Built in #492, with one house: **the Hobdays'** of [Honeywell](../towns/honeywell.md). It stands there since #493 ([In the world](#in-the-world)). Since #494
**each of the 13 households there has its own**, from a hovel to a farmhouse, and since #497 all of them stand in the town. Which ones are approved is in the
[asset manifest](../../tools/asset_manifest.json), as for each asset. What stands round them is their [plot](plots.md) (#495). A house, and all in it, is
[made by hand, not with a ruler](art-direction.md#made-by-hand-not-with-a-ruler).

## To walk through one

```sh
godot scenes/debug/house_look.tscn                              # the Hobdays', before the front door, in the afternoon
godot scenes/debug/house_look.tscn -- --house brindle           # another one, by its household
godot scenes/debug/house_look.tscn -- --house brindle --at -4,9   # from a place before it: metres to the right of its middle, and to the front
godot scenes/debug/house_look.tscn -- --house all               # all of them side by side along a lane, and one can go into each
godot scenes/debug/house_look.tscn -- --house all --at quillwort   # the same, from before one of them
godot scenes/debug/house_look.tscn -- --town reedby             # only the houses of one town, along the same lane; --at goes with it
godot scenes/debug/house_look.tscn -- --at landing --hour 22    # in a room, by its id, at night
godot scenes/debug/house_look.tscn -- --body tallest_elf        # or gnome, dwarf, human
```

It needs no built world. `--at` also takes `front`, `back`, `left` and `right`. **H** goes on to the next hour, **B** to the next body, **V** to the next wind, and **F** shows
where the furniture has its place. **Esc** opens [the settings](settings.md), as in the game, and **F2** asks what is wrong there, for a [playtest note](playtest-notes.md). Round the house lies its [plot](plots.md#to-see-one). Saving is off there: nothing that one does reaches a saved game.

## How a house is described

A house is **its history**, as the file of its town has it
([The history of a house](towns.md#the-history-of-a-house)): a first room with a hearth, and then what was
added, each step with its side and its rooms. That says which rooms there are and what each is for, and
no more: the generator finds where everything goes, and how large it is.

`data/houses/<id>.json` says which house is built:

| Field | What it is |
|---|---|
| `town`, `household` | Whose house it is, in `data/towns/<town>.json`. Or instead a `history` of its own, with `called` and `door`. |
| `seed` | Another number gives another house of the same history: other proportions, crooked in another way, other washes on its walls. |
| `hearths` | When its hearths burn: `evening` (17:00 to 7:30), `always` or `never`. They do so although nobody is home. |
| `built` | How the builder read the history: for a room, by its id, how large it is and what is special about it. See [What makes a house its own](#what-makes-a-house-its-own). |
| `scale` | Only for [gnomes](#for-gnomes): how much smaller all of the house is made once it is laid out. |

The same file gives the same house. Its front door and its shutters are painted by the first word in `door` that
the generator knows as a colour (`PAINTS`); `bare` is a door that nobody painted.

```sh
godot --headless -s tools/generate_houses.gd -- --only hobday     # 4 to 40 s; assets/houses/hobday.scn
godot --headless --import
```

It prints the rooms with their sizes, their doors and windows and what furniture found a place, and it
refuses what it can't build, with the reason: a kind it doesn't know, something against a room that isn't there, a room that one can't get to.

### What an addition can be

Each step of a history has a `kind`. Most stand `against` a room, at a `side` of it, and can lead `through` another.

| Kind | What becomes of it |
|---|---|
| `first_room` | A room as long as what stands along its back needs: the hearth, the way to what is behind, the stair. |
| `upper_floor` | Over a room, with a stair inside: a landing along the back, a room at the end where the hearth is, and the others side by side at the front. Or with a `stair` of the kind `outside`: up along the wall to a door of its own. |
| `roof_room` | A room under the slopes of the roof, which stays as low as it was. A steep stair goes up to it, or a `ladder`. |
| `bay` | The same roof goes on over one or more rooms, at the left or the right. |
| `wing` | At any side, on one floor or more, with its rooms one behind the other or side by side. As high as the old house, their roofs meet; lower, its roof runs into the old one or ends at the old wall. |
| `lean_to` | Under a single slope, against a wall of the old house, or under the old roof, which then comes down over it. A room for work, goods or animals also gets a door to the garden. |
| `shed` | Of boards, behind or beside the house, with a door of its own to the outside. It can lean on another shed. |
| `gate_room` | A room one floor up beside the house, on posts, so that a cart can drive under it. One comes into it from upstairs. |
| `turret` | A small part on the roof with a roof of its own, by a ladder or a stair: a lookout, a lantern, a tower of more floors. |
| `cellar` | Under a room, with a stair down and walls of stone. With two rooms the second lies beside the first, behind a wall with a door in it: `long` metres, at the `left` or the `right` (`side`) (#569). |
| `porch` | Before the front door, or another. |
| `gallery` | A balcony on posts along a wall upstairs, with a door to it. |
| `change` | No new room: something of the old part was built anew after a fire or a storm, or of something else (`built_of`), or got a door or a window. |

- **`unfinished`** on a step leaves its posts, beams and rafters standing in the open. Nobody lives there yet, so it is no room to go into.
- **A stair of the kind `ladder`** has steps that one walks up, steep as it is. Only where the house's own file says so it is [a ladder that one climbs](#a-ladder-that-one-climbs) (#585).
- **A house on a cellar needs a hole in the ground.** `House.cellars()` says where: whoever puts it down leaves the ground out there. In the world [that happens by itself](world-building.md#the-towns).
- **The floor over a cellar** ends at the beams round the well of the stair: its stones are cut off there.
- **Where a stair on the outside goes** is in `House.outside_stairs`, for who lays out the yard.

### What makes a house its own

The history says what was added, and `built` what the history leaves open. All of these can be left out. Lengths are in metres; `left` and `right` are as seen from before the front door.

| For | Field | What it is |
|---|---|---|
| `house` | `hearth_side` | At which end of the first room the hearth is: `left` or `right`. |
| | `shoes`, `shoes_hang`, `small_door` | How many horseshoes hang over the front door, and `down` for who hangs them with the opening below; a small door in the lower half of it, for who comes to half the height, and its colour (#505). |
| | `crooked`, `sits` | How crooked the first part is, from 0 to 1. Without a word it is 1, and 0 is for [who works with a level](#nothing-is-straight). And how far its sides come out under the roof, as somebody sits on a box that is too small (#569). |
| | `door_patch`, `porch_paint` | One board of the front door that is of another door, and its colour (`red`); `hall` for a porch in its grey and gold, of paint that was left over (#571). |
| | `halves`, `door_leaf` | A front door that is cut across, to lean on the lower half of; both open as one. Or `hurdle`: sticks with straw between them, by who has no door (#579). |
| | `roof_tree` | `false` for who doesn't let one see the big timber under the roof on the gables: there was none. |
| | `banked` | The sides, such as `["back", "left"]`, on which the earth comes up to the roof, with grass on it, so that one walks from the hill on to the house. It comes down steeply where a wall is free. The town's file says how deep the house itself is [dug in](towns.md#how-a-town-is-laid-out), with `sunk` (#579). |
| | `false_front` | A front that is a storey higher than the house behind it, of boards with painted windows, and held up by struts at the back (#570). |
| `house`, or a room that differs | `kept`, `kept_inside` | [How well the limewash is kept](#how-well-the-walls-are-kept) outside and inside, from 0 to 1. |
| | `ochre`, `lime` | How much [ochre](#the-yellow-of-goldthorpe) is in the wash, from 0 to 1, in a town that has it; `limewash` for who wants none. |
| | `pale` | The sides for which too little of the ochre was left: the same hand, and much paler (#579). |
| | `hearth`, `stair_side`, `stair_rail`, `stair_steps` | [Which hearth, and which stair](#stairs-and-hearths). |
| A room | `deep`, `long`, `part` | How large its part of the house is, and which share a room has of a part with more than one. Of a landing upstairs, `deep` is how deep that is, for where a second stair goes up from it (#505). |
| | `from`, `corner`, `side_by_side` | Where along the old wall it begins; at which corner of the roof a turret stands; how its rooms lie. |
| | `walls`, `pitch`, `eaves`, `leans` | How high the walls are under the roof, how steep that is, and how far it comes down over them; and, of what was added, how far it leans away from the old house (#569). |
| | `layers`, `straw_horse` | How many roofs of straw lie on each other, where somebody thatched over the old one each time: it gets thicker, and inside nothing changes. And a horse of straw on the ridge (#571). |
| | `hills` | How deep the dips are in a roof that is very long and very old, in metres: its ridge goes up and down, as a hill does (#579). |
| | `ends` | For each end of the roof: `hip`, `half_hip` or `round`, with the walls under it round too. `{"all": "round"}` is a round house. |
| | `hearth_at`, `chimney` | Where its hearth is, and its chimney: `fat`, `wide`, `tall`, `narrow`, `leaning`, `round`, `clay`, `teacup`, `stork`, with a cartwheel on four irons over it for a nest (#569), `cowl`, with a brass hood that turns with the wind, or for who had no stone `barrel` (barrels, one on the other, over a bit of wall) and `turf` (sods, with a pot of clay on top) (#571), or `pot`, which is a pot without a bottom (#579). And `short`, `very_tall` or `white`, limed as far as somebody could reach; `shared`, of a hearth that draws into the one on its back; and `pipe`, that of a stove, which goes out through the wall (#570). |
| | `stair_at`, `stair_up`, `stair_was`, `door_at`, `second_door`, `out` | Along which wall the stair is that goes up to this room (or down to it), and to which side it rises: `left`, `right`, `back` or `front`, for a flight outside too; `stair_at` can also be [`middle`](#where-a-stair-goes); where it was before it was moved, as for `stair_at`; where the front door is; a second front door, and its colour; at which other sides there is a door to the outside. |
| | `climbs` | `true` for a [ladder that one climbs](#a-ladder-that-one-climbs) to this room (or down to it), instead of a stair (#585). |
| | `hinge` | On which side the door to this room turns, as who goes in sees it: where its leaf would shut off the foot of a stair (#505). |
| | `door`, `porch`, `porch_name` | `wide` for a door of two leaves, as a stable, a barn and a workshop have; `closed` for a porch with a door at both ends, which is a room then. |
| | `windows`, `windows_at`, `window`, `sill`, `dormers` | How many windows, at which sides, how large against the usual and how high; and how many in the slope of the roof. |
| | `hatch`, `counter`, `boarded` | A telling hatch to the bees; an open front to sell from, with its flap up; a door that was nailed shut. Each at a side. |
| | `gallery` | `all` when the gallery that one comes to from this room goes along all of the house. Where a flight outside comes up on that side, it begins at its landing, and is the way to the other rooms up there, as over the stable of an inn (#505). |
| | `ridge`, `over`, `over_all`, `landing`, `at_end` | Which way the ridge of the first part goes (`x` or `z`); which room downstairs one upstairs also lies over, or that a room under the roof lies over all of the house; that one comes up in this room instead of on a landing; at which end of the house it is. |
| | `clad`, `base`, `inner`, `limed` | The side that somebody tarred, such as `{"back": "tar"}`; how high the wet comes up a wall, from 0 to 1; `limewash` or `clay` on the inside; and lime over the clay, as in other towns. |
| | `hutches` | How many small doors there are along the outside of this room, for what lives in there and doesn't ask: each of what was left (#579). |
| | `sign`, `candle`, `skeps`, `barrels`, `holes`, `patched`, `overgrown`, `on_door`, `gold_door` | What only one house has: a board with [words painted on it](plots.md#what-is-written), that have to fit, a candle in a window, skeps under the eaves, barrels under the stair, the holes of a dovecote, a roof mended in four colours or with flowers and a birch on it, a sign of brass on the door, or the `crest` of a family, a door for a fairy. And `combs` of horn in the window, and the `numbers` of the boards of an old stand, each with its wall, the first and the last (#570). |

What a house should look like is written in `looks` in the town's file. From before its front door one should be able to tell something about who lives there.

**A bit of brass** is only where somebody bought it from a gnome: a cowl, a sign on a door.

### What of, and in what shape

The two are apart, since [the land decides the material and the people decide the shape](towns.md#a-town). `builds_with` of the town, or `built_of` of one step, says in words what the `walls` and the
`roof` are of, and [`house_stuff.gd`](../../tools/houses/house_stuff.gd) finds the stuff in them:

- **Walls**: `daub` (with limewash, between timbers), `stone`, `boards`. And [on the lake](#on-the-lake): `clay`, `brick`, `half_brick` (up to the windows, clay above that) and `bundles`. And `limed_brick`, for [who is rich](#plaster-and-white-paint).
- **Of a carriage** (#570): walls of `coach`, which is ash and leather with glass in it, and a roof of `leather` over hoops.
- **Roofs**: `thatch`, `slate` (with stones along the ridge to hold it down), `turf`. And on the lake: `reed` and `hull`.

Nothing in the plan looks at it: the same history gives the same rooms in stone and slate. A roof can be partly of the one and partly of the other. Honeywell only has slate and turf where its records say so; for a town that is all of slate, look at it first: it was only tried on small parts.

**Slates lie in rows along the eaves**, and go up and down with a wave in the roof. The generator says where in its row each place of the roof is (`_lay()` in [`house_roof.gd`](../../tools/houses/house_roof.gd)); a shader that finds that from how steep the roof is there breaks them at every wave. Reed hides a step in the roof and slates don't, so a low wing under slates doesn't come forward with [the floor above](#nothing-is-straight) of the house beside it.

**A part that stands out past the older one** (deeper than that, or farther to the front) has a corner of its own there, with a wall round it and the roof a little over that. The generator refuses a house whose walls are open anywhere (`gap_in()` in [`house_shape.gd`](../../tools/houses/house_shape.gd)).

**No timber crosses a door or a window** (#539), inside or outside: it ends at the posts of the opening, and goes on behind them (`cut_timber()`). In a low wall the plate under the roof is lower than the head of the door, and in Reedby it hung there at the height of a hip.
The generator refuses a house where one does, and says at which opening and how high (`across_openings()`); it leaves out what is thinner than 6 cm, such as the sticks that hold a shutter up. A timber in the walls has nothing solid, so a walk through every door doesn't find such a fault.

### On the lake

Reedby (#500) builds with what the lake gives, and from far away one should see that it isn't Honeywell: grey clay without timbers in it, roofs of reed as thick as an arm is long, black tar on what
looks at the water, and half of it on piles. What only this has is in [`house_shore.gd`](../../tools/houses/house_shore.gd):

- **`clay`** goes over the whole wall, timbers and all; only the posts at the corners show. Nobody puts a floor there that comes out over the front. Who can afford it limes the inside; the others have the clay there too, and where a hearth smokes it is brown (`smoked`).
- **`reed`** is a thatch twice as thick, with no points; along its ridge crossed sticks hold down the last bundle. From inside one sees the reed.
- **`bundles`** are walls of reed, bound to rails: a shed. **`brick`** came by boat, so it is whole houses of who is rich and the lower half of who is less so.
- **A house on piles** has a `footing` that begins with "piles", in the records. The piles go 4.4 m down, so that they stand in the bed wherever the house is put, and no two are as thick, as straight or as far from the next. The underside of its floor is tarred. `lid` is a hatch in the floor over the water, `[x, z]` from the middle of the room; it is shut.
- **`stage`** as the `porch` of a room is only the door to a landing stage: that itself belongs to the plot. A porch `along` goes along the whole front, with a roof of its own on posts.

Some of it only one house has: `leans` (the Blandishes', by half a metre), `pillars` of brick before a door, a `hood` over a door, `straw_birds` on the ridge, how many. Four houses are more than that:

| | |
|---|---|
| **The Strakes'** | By people who only knew how to build a boat: `bulge` makes the walls go out and in again as the sides of one, `keel` puts it on a keel with a stem at its end, on blocks, and `sail` hangs a sail where the wall of the shed was never built. |
| **The Wadlows'** | A roof of `hull`: the barge that they lived on, upside down on walls as high as a table. Its cross-section is round, its planks lie over each other, and the keel is the ridge. |
| **Bodkin Plum's** | A crate with `words` on it that would be right if it lay on its other side, on one `leg` of brass that goes down so far, with a floor before the door and a `ladder` down from it. |
| **The Tumblewicks'** | A fisher's house in which gnomes put floors of their own: see below. |

### For gnomes

A gnome is about half as tall as a human, and so is what they build ([how large](peoples-and-settlements.md)). A house of theirs is laid out in the sizes of a human one, because everything in it goes with everything else, and then made
smaller as a whole by `scale`: its doors are 1.2 m high and its ceilings 1.4 to 1.6 m. What was built for tall people is twice as large on that plan, so that it is as it should be afterwards: `door_size` for a door, `doors` for how much wider its own doors and stairs are against how high (whoever walks is 60 cm wide, also a gnome), `timbers` for how thick
they are, `walls` for a shed of human height. `cupboard` is the front door of such a house: its upper half opens as that of a cupboard does, onto the floor that gnomes put in, so who is too tall for the small door below it can still look in.

### A house that was drawn

The mansion of the Gildersleeves (#504) has 36 rooms, and no rule finds that many a place. So its plan was drawn by hand, and the generator does the rest. Its history still says which rooms there are, what each is for, who built it and when; `drawn` in its file says
**where** they are ([`house_drawn.gd`](../../tools/houses/house_drawn.gd)). Lengths are in metres, with the front at +z.

| Field | What it says |
|---|---|
| `parts` | Each with a roof of its own: its `rooms`, `x` and `z` from wall to wall, how `thick` its walls are, the `levels` of its floors, and its roof (`ridge`, `plate`, `pitch`, `eaves`, `collar`, `hips`). `goes_on`: how far a roof runs on into another at each end. |
| `rooms` | For a room that is not as large as its part: its own `x` and `z`, how `high` it is, and where its `furniture` has its place. |
| `hearths`, `stairs`, `doors`, `windows` | At which side of a room and where along it. A stair has a `well`, which may be wider than the stair is, so that one looks up from below. |
| `porch`, `turns` | The porch; and for what lies behind a line: how many degrees it was built askew. |

- **The drawing and the history have to agree.** A room that only one of the two has is refused, and so are a door between walls that are too far apart, a stair that is too short, and a room without a way to it.
- **Where two roofs meet**, the lower one is cut away in the higher. Its eaves keep above the ceilings and the doors of the rooms beside it: an old wall or an old roof may not come through a newer room.
- **Between two parts stand two walls**, an old one and a newer one, and a doorway goes through both. So one sees how old a place is by how deep the doorway is.
- **All other houses are as they were**: what is new is only for a house with `drawn`.

**Words that are cut in a beam** (`cut`, for a room with an inglenook) are engraved, not painted, and have to fit. They are in the letters of [`CutWords`](../../scripts/world/cut_words.gd), but part of the
model of the rooms, and not a `Label3D`: a room lights its own walls and timbers ([why](#the-light-in-the-rooms)), and a `Label3D` in it was white by day and black by the fire (#504).

#### To find one's way in it

Every part is lower or higher, older or younger than the one beside it, so a room is known by its floor, its walls and its light. The front is pale and high, with a hall that one comes back to from everywhere; the back is limed timber. The middle is **the old farmhouse**:
from the hall a dark passage, a step down, a doorway almost a metre deep, and then a floor of clay, crooked beams at the height of a raised hand, smoke on the walls and the largest fire of the house.

### By the brook and at the track

The last six of Goldthorpe (#570) each were something else before, or look like something else. What only they have is in [`house_brook.gd`](../../tools/houses/house_brook.gd).

- **The Pickersgills'** has a `false_front`: boards painted as brick, a storey higher than what is behind them, with windows of which some are only paint, and a third chimney on a board. From the road it is the best house of the street, and from the side one sees a cowshed with struts.
- **The Suddabys'** was put round a copper. The kitchen has its hearth on the back of it, and the two have one chimney (`shared`).
- **The Whipples'** is smaller than the shelter for the carts, which has the same roof.
- **The Palings'** was a hut for rakes, and everything of it that can be limed is, the chimney too.
- **Threlfall** lives in a carriage without wheels: panels, glass that was made to slide, a crest on the door and a step that folds. It is higher than a carriage was, because the tallest have to stand in it. Behind it is a room of boards that still have their numbers, with a stove.
- **The Hindmarshes'** is a good house in every way, with a chimney over the boiling house that stands 2.6 m over its roof, for the smell.

### Plaster and white paint

The parts of a drawn house whose walls are of `limed_brick` (the history says "with lime on it") are **fine** ([`house_fine.gd`](../../tools/houses/house_fine.gd)): a flat ceiling with a cornice, panels up to the waist, white frames, doors with six panels, a stair with white balusters. Outside, the lime on
the brick has lines in it as if it were stone, with a plinth and corners that are of cut stone. `"fine": false` keeps a room plain, as the passage behind the hall.

- **`wash`** is the colour of the plaster over the panels: `rose`, `blue` or `green`, and otherwise white. **`floor`**: `chequers` (two kinds of stone), `clay` (trodden) or what its part has.
- **Fine isn't straight.** The plaster has a little hollow, no two panels are as wide, and the two wings of the front are not as high and not as long as each other. The symmetry nearly holds, and only there.
- **Not all behind it is straw**: `cut reed`, as on the wing of the great kitchen, is the reed of [the lake](#on-the-lake).

### How well the walls are kept

Limewash wears off, and who can afford it and cares chalks the walls every spring (the owner's wish, 2026-12-30). So how white a wall is says who lives there, not only how old it is:

| `kept` | What one sees |
|---|---|
| 0 | As worn as the part is old: stains, and places where the plaster came off. |
| 0.5 | Clean and whole, but not white any more. |
| 1 | Chalked this spring: nearly white, also where the wash was cream or yellow. |

Other buildings are [kept by means](buildings.md#how-a-large-structure-bends) too. When a file doesn't say it, it follows from the `means` of the household (`KEPT` in [`house_hand.gd`](../../tools/houses/house_hand.gd)): 0 for the `poor`, 0.2 for who is `getting_by`, 0.6 for the `comfortable`, 0.9 for the
`well_off` and 1 for the `rich`. `kept_inside` is as `kept` when it is left out. A room can have its own, such as a stable that nobody chalks. A new part is white by itself, as nothing has worn off yet. The timbers stay as old as they are.

### The yellow of Goldthorpe

[In the wheat](../towns/goldthorpe.md) they put ochre in the lime (#505). A town does when `walls` in its `builds_with` says ochre, and then `ochre` says how much: 0.12 for the `poor`, 0.3 for who is `getting_by`, 0.55, 0.8, and 1 for the
`rich` (`OCHRE` in [`house_hand.gd`](../../tools/houses/house_hand.gd)). So a wall is cream at one end of the town and the colour of a crust at the other, and nobody has to say which end is which.

- **Each part of a house has a little more or less than the one before**, as it was done from the next bucket.
- **It fades and is kept as limewash is**: who chalks the walls every spring has an even yellow, and a poor one has stains and clay.
- **Indoors it is plain lime**, for the light.
- **White are only** the Hall, because nobody else is, and the miller's, which is flour.

The material is `assets/houses/outside_ochre.tres`: the limewash with other colours.

### Stairs and hearths

No two houses have the same ones (the owner's wish, 2026-12-30). They follow from who lives there and what they can afford. What one walks on and round is the same for all of a kind, so each is
as easy to walk and as good for the camera as those of the Hobdays, which are the first in each list.

**A hearth** (`hearth`; [`house_hearths.gd`](../../tools/houses/house_hearths.gd)):

| | |
|---|---|
| `beam` | Fieldstone up to the ceiling, with a bent oak beam over the fire. |
| `plastered` | The same beam in a breast with limewash, and a pot over the fire. |
| `hood` | Fieldstone to over the beam, and from there a hood of plaster between timbers, with a pot. |
| `clay` | A low mouth in a plain hood of clay: what costs nothing. |
| `inglenook` | As wide and high as it gets, with a straight beam on two posts, and a pot. |
| `arch` | An arch of bricks, for who works with fire. |
| `dressed` | Two flat pillars of cut stone and a cornice: for show. |
| `blocks` | Cut stone, course by course, with a shelf of stone. Nothing in it can burn. |
| `slabs` | Two standing stones with a third on them, from before there was a mason. |
| `skep` | A round hood with ridges, as a skep has. |
| `cobbles` | Small round stones, with an arch of longer ones. |
| `stove` | Of iron, on a flagstone, with a kettle: for who has no chimney, so its `chimney` is a `pipe` (#570). |
| `copper` | A copper to boil linen in, in a ring of stones with the fire under it (#570). |

**Its chimney goes up through every room over it as a breast** (#541), of what the hearth is built of and against the same wall: also in a loft whose low wall stands right before that of the room below, on a second floor, and in the
upper room of a wing, where the window goes beside it. The plan keeps its place free (`_take_flues()` in [`house_plan.gd`](../../tools/houses/house_plan.gd)), and the generator refuses a house where a chimney still hangs through a
ceiling (`loose_flues()` in [`house_shape.gd`](../../tools/houses/house_shape.gd)). Only the breast is seen in a room: the stones of the chimney itself begin over the ceiling of the highest room that it goes through, because where a house
leans or a chimney does, they would come through the plaster or the thatch (#557). A **sham** hearth (`"sham": true` in a house that was drawn) is only a
chimney on the roof, for who looks from the town: no room has a breast for it (#576).

**A stair** ([`house_stairs.gd`](../../tools/houses/house_stairs.gd)) is put together of three things, each apart from the others:

| | |
|---|---|
| `stair_side`: what is under it | `boards`, `plaster`, `panels` (in a frame, with a cupboard), `stones` |
| `stair_rail`: the rail, and that round the hole upstairs | `sticks`, `turned`, `sawn` (boards with a waist), `bars`, `rope` |
| `stair_steps` | `boards`, `solid` (baulks of oak), `stone`, `painted` (in the colour of the front door, but where one walks) |

A stair to a room in the roof, to a turret and to a cellar can each have their own: they are named by the room that they lead to. The stairs on the outside are all of oak.

In a house of which the walls bow, the boards under the stair are bent with them, so that they meet its high end (#540).

#### Where a stair goes

The owner, after playing Reedby (#532): "A lot of staircases are in the middle of the main room. That's very odd and it really gets in the way. Normally you'd place them on the side, or in a hallway." So
**a stair goes along a wall**, and the generator refuses a house where it doesn't:

- **The stair to an upper floor** is along the back wall of the first room, and rises away from the hearth: its foot is across from the front door.
- **The one to a room in the roof** is along whatever wall has a place for it, that at the end of the house as well, beside the door to what stands there. It can only end where the roof is high, so under a low
  roof it goes up from the front or the back and ends right under the ridge, where one turns (`TURN` in [`house_plan.gd`](../../tools/houses/house_plan.gd)). Its high end stands in the room then: that is a cupboard of upright boards, with a post at its corner.
- **A narrow house** (#505), with its gable on the street and one room on each floor, has the stair to the upper floor along the wall at its `left` or `right` too, when `stair_at` says so.
- **Every step is as high as the next**, also where the floor that it goes to has sunk or was lifted: what the house does along a flight is shared out over its steps (`HouseSkin.shared()`, #505).
- **Beside it at least 1.20 m** of the room is free, and it isn't in the first 1.6 m behind the front door. The generator prints for each stair how far it is from the nearest wall and how wide the way beside it is.
- **`"stair_at": "middle"`** is for who wants it there all the same, with nothing checked. One house of Honeywell has it, which was approved like that: the steep stair to
  the lookout on Euphemia Thrupp's roof (0.95 m), which stands under a turret in the middle of the roof.
- **A stair of an approved house that is moved** (#549): `"stair_was"` says where it was (the Pellows' stood in the `middle` of their kitchen). Then every stone, timber and tuft of thatch that has nothing to do with it
  stays the same, because chance falls for each part of the house as it fell with the stair in its old place (`HouseSkin.begin()`). The Pellows' goes along the wall to the two bedrooms now, between their doors, which moved
  apart for it; its foot is at the back. Along the other end it would have covered a window.
- **When there is no place along a wall**, a roof that is a little steeper (`pitch`) makes one, or a gable instead of a `hip` at that end: under a hip the floor of the roof room ends before the wall.

#### A ladder that one climbs

A stair is the usual way up in a house, also the steep one that the records call a `ladder`: one walks up it, and nobody needs their hands. In a small house one floor over the other, such as the
Tally House of the Quillworts, that stair took a large part of each room. There `"climbs": true`, in the house's own file at the room one goes up to, makes it a real [ladder](player-character.md#ladders), which
one climbs (#585). **So it is for a small room that one goes up from or into, where somebody would rather have the floor.** It is a choice for each house; in the town's records `ladder` stays what it was.

| | Metres |
|---|---|
| The hole in the floor above | 0.90 wide, 1.00 long; 1.15 long in a round house, where the wall comes nearer |
| The floor it stands over, from its foot to under the far edge of the hole | 0.90 x 0.56 |
| Free before its foot; where one gets off | 0.80; 0.90 |
| How high it has to be there | 2.00; 2.20 |
| Its rungs; between its poles | about 0.26 apart; 0.50 |

- **In a house for [gnomes](#for-gnomes)** the hole and the free floor are as large, for whoever visits is as wide as anybody, and the ladder has the sizes of a small one.
- **Where it goes** is found by the rules for a stair, with the same `stair_at`, `stair_up` and `stair_was`: along a wall of the room below or of the one above, out of the way of doors, windows and hearth. Where there is room, the plan
  leaves 1.0 m more behind who climbs, and 1.6 m in a round room, because the camera needs it. Without a place, the generator refuses the house: "there is no place along a wall for a ladder between ...".
- **Two poles that aren't quite straight and rungs that aren't equal**, pale and smooth where hands and feet go, and tied with rope to the beam at the edge of the floor.
- **A rail goes round the hole**, but where one gets off. It stops who walks there and no camera, as the ladder itself (physics layer 2): with a rail that held it, the camera was in the climber's eyes for two seconds. Where the rail is
  between, the camera looks from right behind them, and not past the post at its corner.
- **In the scene** it is a `Ladder` under the node `Ladders`, that shows nothing itself: what one sees is in the mesh of the rooms, in their light. Its entry in `House.stairs` has `climbs`.

In the Tally House the one to the fairies' floor stands along the wall at the left, and the one to Nib's loft along that at the right, clear of the hearth and the windows.

In the six low houses of Reedby it goes by the hearth and the doors (seen from before the front door, Reek's, Stoop's and Pannell's is at the right and the others at the left):

| House | Along | Its foot |
|---|---|---|
| Lovell | the wall to the chamber, away from the hearth | at the back, by the door to the net room |
| Pannell | the wall to the stable | at the back, by the window |
| Reddaway | the wall to the chamber, beside the chimney | at the front, by the window |
| Reek | the wall to the smokehouse | at the front, by the window |
| Sallow | the wall to the chamber, beside the chimney | at the front, by the window |
| Stoop | the wall to the girls' room | at the front, by the window |

## The sizes

The sizes of a human house, decided in #492. They are the constants of
[`house_plan.gd`](../../tools/houses/house_plan.gd). They are larger than in a real cottage,
for two reasons: the tallest elf, 2.44 m, has to fit, and so has the camera, which hangs behind the player
and needs 0.3 m on each side.

| What | Metres |
|---|---|
| A door, inside and outside | at least 1.15 wide and 2.45 high; up to 0.1 more, and 0.16 higher into a part of another age, where one steps up or down |
| From one floor to the next | 3.30 |
| Ceiling downstairs, under the boards; under the beams | 3.15; 2.93 |
| Ceiling upstairs: at the low walls; in the middle | 2.25; 3.15 |
| The same in a house without an upper floor | 2.70; 3.60 |
| Ceiling of a lean-to, at its low wall; it rises 0.55 in a metre | 2.20 |
| Stair | 1.30 wide, 16 steps of 0.21 high and 0.25 deep |
| Passage, and the free way beside a stair and at its ends | 1.60 |
| Free floor before a door, a stair and a hearth | 1.00 |
| Outer wall; wall between two rooms | 0.30; 0.16 |
| Floor above the ground | 0.36 |
| The first room, inside: from front to back; how long at least | 6.60; 7.40 |
| A bay, a wing, a lean-to: how deep, inside | 4.40; 5.20; 3.70 |
| Porch | 3.20 wide, 2.00 deep |
| Chimney breast | 2.10 wide, 0.90 deep |
| The smallest house of Honeywell: the Sallows' only room | 5.8 x 4.9 |
| Its lowest walls, outside: Enoch Dunnock's; the door is lifted out of the thatch there | 1.85 |
| Stair to a room under the roof; ladder | 13 steps of 0.225 deep, 1.20 wide; 10 of 0.20, 1.12 wide |
| [A ladder that one climbs](#a-ladder-that-one-climbs): its hole | 0.90 x 1.00 |
| Under the slope of a roof: at the low walls; where a stair comes up | 1.00; 2.62 |
| A door of two leaves | 2.30 wide, 2.60 high |
| A stair on the outside; gallery | 1.30 wide; 1.50 deep |
| Shed, room over a gate, turret | 4.40 deep; 4.00 deep; 3.00 x 3.00 |
| Window sill downstairs; upstairs | about 0.90; 0.80 |

The owner found the rooms of the first version (5.6 m deep, floors 3.1 m apart) small for a human, so all of it grew.
The Hobdays' kitchen is now 10.1 x 6.6 m, and their smallest bedroom 5.8 x 3.5 m.

A hovel is small because it has one room with a low roof, not because its door or its passages are: those are the same everywhere.

Who can go in where is in
[Sizes, and who can go in](peoples-and-settlements.md#sizes-and-who-can-go-in): everybody fits in a human house.

## How it is made

[`generate_houses.gd`](../../tools/generate_houses.gd) goes from the plan to the walls, and never back:

1. **The plan** ([`house_plan.gd`](../../tools/houses/house_plan.gd)): the rooms, the ways between them, the
   windows, and a place for the furniture. A door comes where one already walks, never behind a stair or a chimney. What has to
   stay free is kept free, and furniture (a bed for who sleeps there, a table where one lives) gets its place along the walls that are left.
   That place is only written down: [there is no furniture yet](towns.md#inside).
2. **The hands** ([`house_hand.gd`](../../tools/houses/house_hand.gd)): who built each part, and when. See
   [Built bit by bit](#built-bit-by-bit).
3. **The shape** ([`house_shape.gd`](../../tools/houses/house_shape.gd)): walls, floors, beams, stair, hearths, openings,
   the oak frame and the roof. A wall has an inside and an outside, 0.3 m apart, and an opening is cut through both, so a window is at
   the same place on both sides.
4. **The bend** ([`house_bend.gd`](../../tools/houses/house_bend.gd)): see [Nothing is straight](#nothing-is-straight).
5. **The pieces** ([`house_skin.gd`](../../tools/houses/house_skin.gd)): see
   [Every piece by itself](#every-piece-by-itself).
6. **The light** ([`house_light.gd`](../../tools/houses/house_light.gd)), see [below](#the-light-in-the-rooms).

The scene has one mesh for the outside, one for the inside, two for the bars of the windows, one for the panes, a mesh for each door, and one collision shape. The steps of
the stair are real steps, for the feet and for the eye. What is solid is simpler than what one sees: a wall of stones is flat to walk along.

### Built bit by bit

What this section and the next two say of a house [holds for every building](buildings.md#the-rules); here is how a house does it. The owner, of the first version: "It rather looks like everything was planned instead of expanded when needed." So who walks
round a house sees **in how many steps it was built, and in what order**. Each step of its history has its own hand, and all of that follows from its
`kind` and its `years_ago`:

- **Its age.** Old wood is dark and grey, thick, bent and round at its edges, and new wood pale and thin. Limewash comes off more and gets dirtier with the years, stones get
  mossy, and straw goes from yellow to grey. After 80 years nothing looks older.
- **The fashion of its time.** 45 years ago and more: large panels between heavy posts, with bent braces. From 15 to 45: uprights close to each other. Since then: small squares of thinner wood. What
  only leans on a house is clad in boards, whenever it came. So parts that were built soon after each other look alike, and what came a generation later doesn't.
- **Its own wash** (white, cream, or a yellow that was meant to be cream), stones, windows and straw.
- **Its own height.** The floor of a wing is 0.10 to 0.16 m higher than the old one, and that of a lean-to 0.05 to 0.12 lower: one goes up or down in the doorway.
- **An upper floor was put on the old walls.** It came down askew: over the front it comes out 0.3 to 0.4 m, more at one end than at the other, on the ends of its beams, and it is
  0.1 m aside of the walls. Under it still lies the beam that carried the roof. The gable over it is as old as the ground floor, for the roof was only lifted. The chimney
  is newer from there up, and bends.
  What stands beside that floor and has walls of one piece, such as a wing with a room in its roof, goes aside with it. Where such a wall comes out, the beam goes on along it, and each post outside
  follows the wall over the step, or it would be cut off in the plaster there (#517).
- **A newer room is plastered over the old outer wall.** What stood out there (a corner post, boards, the stones at its foot, the end of its thatch) ends behind that plaster, and the frame of the door between
  the two stands before the plaster on both sides (#551; `_keep_out_of_rooms()` in [`house_shape.gd`](../../tools/houses/house_shape.gd)).
- **It sags at a corner**, by up to 0.36 m, when the history names one (`sags`). Without that it does so a little, at any corner.
- **A porch knows what it looks at** (`view`). The house passes that on (`House.views`), for who lays out the yard.

### Nothing is straight

The owner, of the same version: "handcrafted is never that straight", and of the plan, "everything is just perfectly aligned. That does not
happen with manually built houses." ([For all buildings](buildings.md#the-rules).)

Everything of a house goes through **one bend**: what is on the plan at one place is in the house at another. So nothing is where a ruler would put it, and what fits together on the plan still does.
No corner of the first part is square, and each of them is up to 0.24 m off. What was added stands at an angle of 2 to 4 degrees to it. Corners have sunk, and the walls lean, wave and
bulge. Nobody measured the plan either: posts and beams are not at equal distances, windows are not in the middle, and not all as high or as large.

**One house is straight** (#569): the Deepmortars', dwarves who build for everybody else. It has `"crooked": 0`, so its walls are plumb, its eaves level and its ridge a line, and that is only seen because nothing beside it is. What its apprentice added leans (`leans`), and it stands askew to the road as all others do. No other house gets this.

### Every piece by itself

There is no picture of a wall on a flat box. What people laid, hewed and sawed is there piece by piece, and no two are the same:

- **Stones** ([`house_stones.gd`](../../tools/houses/house_stones.gd)) of a footing, a hearth, a chimney and a floor: each its own outline and
  height, with mortar between them.
- **Timbers** are nowhere quite as wide, their edges are where the round of the trunk left them, and they bend as they grew.
- **Boards** have their own width, end where the wood did, and lie a little hollow or round. On a wall they lie over each other, and those of two walls end behind the post in their corner, which stands 7 cm out of the wall when it is
  of thin wood (#541). Every other board lay over such a post before, so that it looked like loose blocks.
- **Each piece is lighter or darker** than the next, and dirty where it meets another. Damp rises from the ground, soot lies over the fire, and the plaster is dirty beside the wood
  and has come off in places. The colours of the mesh say where; [`house_surface.gdshaderinc`](../../scenes/world/house_surface.gdshaderinc) paints it.

### The roof

The thatch of parts that meet is **one sheet**: a height for each place on the ground, the highest of the parts
there ([`house_roof.gd`](../../tools/houses/house_roof.gd)). So where an addition meets the old house the roof closes by itself, with a round
valley. It is also never lower than the ceilings under it need, so no thatch comes into a room.

It sags in the middle, that of the oldest part most, and that part has also given way at an end. It is lifted over the windows under it, and has a cap of straw on the ridge, with points that
wear off. Where a newer roof meets an older one, the straw changes colour along the valley.

A part with a roof of its own that is higher than the older one it stands against, as the Reeks' smokehouse and the Rushworths' reed barn, has a wall over the roof of that, of what its other walls are clad with (#541). Without
it one saw the sky through its roof (`_close_over_older()` in [`house_shape.gd`](../../tools/houses/house_shape.gd)).

### What they are made of

Timber, limewash, fieldstone and thatch, as `builds_with` of Honeywell says, and boards. The textures are made from CC0 scans by
[`generate_house_textures.py`](../../tools/generate_house_textures.py), in the way of
[the ground's](world-building.md#the-grounds-regions); the stones have the granite of [the rocks](world-building.md#the-rocks). The materials in `assets/houses/` are written by hand: one for
the outside and one for the inside of each stuff, as they are lit in another way. Bricks have the granite of the rocks in red, and rope is the timber in the colour of straw.

Slate and stone have the granite of the rocks too, and turf is that of the ground (`assets/ground/`).

## The light in the rooms

A room is darker than outside, but not black: by day the light falls in by its windows, and in the evening its hearth
lights it. It works as in [a cave](world-building.md#a-cave), with SDFGI and without:

- **How much daylight comes to a place** is worked out when the house is made, by following rays from every corner of
  the inside to the windows, and four times on from wall to wall. It is in the colours of the mesh. The same for what the walls
  throw back of the light of the fires.
- **Round a cellar is earth**, which no mesh shows. So daylight only comes into it by the well of its stair.
- **The sun itself** shines in through the windows as everywhere, with its shadows.
- **Who stands in a room** gets the light of that room, by a probe for each.
- **Godot has room for 64 of those probes**, counting every one that was drawn and is still in the world, and crashes when more are needed. Hiding one doesn't give its place back, only taking it out of the world does.
  Thirteen houses have 84. So where many houses stand together, only the one that somebody is in or at has the probes of its rooms (`House.lights_who_is_in`); of the others only the 20 nearest (`Towns.MOST_SHOWN`) keep the one that lights their rooms as seen through the windows.
  `house_look` does the same with all houses along its lane, so it never has more than 40, however many towns there are (#523).
  Of a house with more than 16 rooms (`House.MOST_LIT`), only the mansion so far, the 16 nearest to the player have theirs: with all 36, the 19 other houses, the caves and the water there would be 72 (#504).
- **What no roof stops**, such as the lights that fill in the shadows outside, goes out while the player is inside, so far as the
  room is darker than outside.
- **A fire** ([`HearthFire`](../../scripts/world/hearth_fire.gd)) flickers and throws moving shadows, and its chimney smokes.
  It takes 24 minutes of the game's time to come up. The smoke goes with the wind. Its shadows are of what is in the house, not of
  [the trees and the plants](world-building.md#the-shadows-of-lamps-and-fires).

A window's bars throw no shadow: the map of the sun's shadows reaches 400 m, and is so coarse near by that bars of 5 cm would
shut the whole window.

[`House`](../../scripts/world/house.gd) sees to it in the game. Whoever puts a house in a scene calls its `light_by()`.

## In the world

Which house stands where, and how it gets onto the ground, is in [The towns](world-building.md#the-towns) (#493). `build_towns.py` cuts the scene of a house into parts there
([`house_parts.gd`](../../tools/houses/house_parts.gd)), and [`TownHouse`](../../scripts/world/town_house.gd) has only what one can see from where one is. This goes by the scene alone, so any house can be cut, and
the generator knows nothing of it.

| Metres from its walls | What there is | Triangles |
|---|---|---|
| everywhere | the walls and roof from afar, the panes, the dark behind them, and the smoke | 19,000 |
| within 85 | instead, all of its outside, with levels of detail | 120,000 |
| within 34, or 64 through an open door or over the counter of a shop | also the rooms, the doors, the fires and their light | 111,000 more |

- **It is read long before one sees it**, by other threads: its outside from 120 m on, its rooms from 64 m. What is solid of it is in blocks of 4 m. The physics builds the shape of a block when it is in the world for the first time, which takes up to 1 ms, and the Hall of Goldthorpe has 260: so they are built before the rooms come, for 1.5 ms of each frame (`TownHouse.BUILDS`). Before that, one stood still for 0.1 s at 64 m from the Hall (#505). Who is put down inside has it all at once.
- **From afar** it is the same house with a sixth of the triangles: every surface goes as coarse as 0.46 m allows by Godot's own measure, and what faces nearly the same way at one place is one corner.
- **The panes hide that there are no rooms**: from 30 m on they are dark, and in the evening those of a room with a fire glow, as much as that fire lights it.
- **A door to outside is lit on its outer side as the outside is**, near by and from afar, and no light of the rooms falls there. With the material of the rooms, as `generate_houses.gd` makes it, it turned brighter at once where the real doors came, and the shutters beside it didn't.
- **It is dark behind the panes and the doors** while there are no rooms. The sky shone through the house in gaps narrower than a pixel, beside the bars and the leaves of the doors, and flickered as one walked. That dark stays under the ceilings, so it never comes out through a roof, and behind an open counter it is as light as the day.
- **A shader clamps what the corners of a mesh say.** With MSAA a pixel at the edge of a triangle can be reckoned just outside of it, and gets a value past any corner's. On thin timbers that gave black and bright specks that flickered in the same way.
- **On a slope** the stones of its walls go on into the ground, and there are more steps before its doors, 0.19 m high. A ramp before a wide door gets stones at its sides.

## The camera

In a narrow room the camera of the player, 3.5 m behind them, always has a wall, a post or a door frame in its way. It goes nearer at once, or it would be in the wall. Since
#492 it **goes back slowly** (2.5 in a second), because in a passage it jumped to and fro all the time; and its
eye **comes from over the shoulder** to where it sees the player. Since #514 it does so **before the edge of a wall hides them**: it stays 15 cm clear of that edge, so it moves aside evenly while they walk past a
corner or through a door. Only for something narrow, such as a post or a tree, does it wait until that has hidden them for 0.15 s, or it would sway all the way through a wood. All of it is in [`player.gd`](../../scripts/player/player.gd), so it does this everywhere.

## Doors

- **The usual key** opens and closes a door, from both sides. None is locked, as [decided](towns.md#inside).
- **It opens into the room**, or into the house, and lies against the nearest wall.
- **Or to the other side, when a hearth or a stair stands right before it in the room** (#542): nearer than its leaf is wide. Hung at its other end it would still leave too little room to pass between the two.
  So the back doors of the Hobdays, the Pellows and the Gudgeons open outwards, and that of the Tunstalls' kitchen onto the landing of its stair, away from the steps. [`house_plan.gd`](../../tools/houses/house_plan.gd) sees to that itself (`_turn_doors()`).
- **An open door goes through nothing** (#542): not through a hearth, a stair or a wall. The generator tries each leaf in the finished house, turns it back a few degrees where a wall leans over or bulges, as at the Strakes', and refuses a
  house where a door can't open at least 70 degrees (`free_doors()` in [`house_shape.gd`](../../tools/houses/house_shape.gd)). It doesn't look over 2 m: under a low thatch the corner of a leaf may touch the slope. The places for the
  furniture are kept clear of the doors by the plan.
- **In a wall that bows it is bent as the wall is** (#540): the Strakes built theirs as they did the hull. So it closes its opening at every height, and what is solid of it is bent too. It turns round the middle of how far it bows,
  so that open it stands no farther into the doorway than it goes behind the post. Only a house with a `bulge` has such doors (`parts()` in [`house_bend.gd`](../../tools/houses/house_bend.gd)); in all others the boards are straight.
- **It pushes nobody.** While it turns one can walk through it, and it is only solid again when nobody stands in its way.
- **Only what is on one's own floor is offered**: since houses have two, the player isn't offered what is more than 2.2 m higher or
  lower ([`Interactable`](../../scripts/interaction/interactable.gd)).

## What it costs

The Hobdays' house has about 226,000 triangles, a quarter of them in the stones outside, and 27,000 for the collision. What the GPU takes more for a frame with the
house than without it, on an RTX 5070 Laptop, on 2026-12-30 (#492):

| Where, and when | Medium, 1920 x 1080 | The owner's effects, 2560 x 1440 |
|---|---|---|
| Before the house, 15:00 | 0.8 ms | 2.1 ms |
| Before the house, 22:00, with both fires | 1.2 ms | 3.0 ms |
| In the kitchen, 15:00 | 1.1 ms | 3.2 ms |
| In the kitchen, 22:00, with both fires | 2.4 ms | 5.4 ms |

The others have from 53,000 triangles (Dunnock) and 79,000 (the Sallows) to 299,000 (the Lightbournes) and 352,000 (the Merrydews). They cost about the same as that of the Hobdays, a small one less and the largest a little more, measured in the same way on 2026-12-30 (#494):

| Where, and when | Medium, 1920 x 1080 | The owner's effects, 2560 x 1440 |
|---|---|---|
| Before the Sallows', 15:00 | 0.3 ms | 0.8 ms |
| Before the Merrydews', 15:00; 22:00 | 1.0 ms; 1.7 ms | 2.5 ms; 4.0 ms |
| Before the Lightbournes', 15:00 | 1.0 ms | 2.5 ms |
| In Ottoline Fairweather's kitchen, 22:00, with three fires in the house | 2.4 ms | 5.3 ms |
| In the Merrydews' old kitchen, 22:00, with four | 3.2 ms | 6.1 ms |

The mansion of Goldthorpe has 770,000, twice as many as the Merrydews', with 39 doors and eight fires. By day it takes up to one and a half times as much as theirs, by night before the door up to three times, for its fires. What lies round it, the forecourt,
the garden and the stables, comes on top of that ([plots](plots.md#what-it-costs)). Measured on 2027-01-01 (#504); the whole frame is that of the house, its plot and the empty land round it.

| Where, and when | Medium, 1920 x 1080: the house; the whole frame | The owner's effects, 2560 x 1440: the house; the whole frame |
|---|---|---|
| Before the gate, 15:00 | 1.0 ms; 5.4 ms | 1.7 ms; 13.7 ms |
| Before the gate, 22:00 | 1.9 ms; 6.4 ms | 2.6 ms; 15.6 ms |
| Before the front door, 15:00 | 1.5 ms; 5.2 ms | 3.2 ms; 13.2 ms |
| Before the front door, 22:00 | 5.1 ms; 8.3 ms | 7.3 ms; 17.9 ms |
| In the hall, 15:00 | 0.8 ms; 3.5 ms | 2.0 ms; 11.0 ms |
| In the hall, 22:00 | 3.9 ms; 6.7 ms | 5.3 ms; 15.3 ms |
| In the great kitchen, 22:00 | 4.4 ms; 6.9 ms | 6.3 ms; 13.5 ms |

Levels of detail that Godot makes itself (`ImporterMesh.generate_lods`) gained nothing this near. From afar they do: see [In the world](#in-the-world), and
[what 35 such houses cost](world-building.md#what-the-towns-cost).

## What is tested

- **The game** ([`test_house.gd`](../../tests/test_house.gd), [`test_house_gnome.gd`](../../tests/test_house_gnome.gd)): the real player, as the tallest elf and as a gnome, goes in at the front door,
  through every room, up and down the stair and out again. They open every door with the key, and the camera stays out of the walls. They also go up the
  stair looking 15 and 45 degrees aside, along its walls (#554).
- **A ladder in a house** ([`test_house_ladder.gd`](../../tests/test_house_ladder.gd)): the tallest elf goes through all of the Tally House and up both its ladders with the keys, the camera stays out of the walls and the
  rail doesn't hold it, and who walks up to the hole from any side doesn't fall in (#585). The [generator's tests](../../tests/assets/test_generate_houses.gd) have a small house with a ladder, for humans and for gnomes: it takes less
  of both floors than the steep stair, and it is refused where there is no place.
- **The family** ([`test_house_walk.gd`](../../tests/test_house_walk.gd)): the same walk through the Tunstalls', with a stair outside, a gallery and a door of two leaves. **After a change to the
  houses, walk through all of them by hand**, which takes some minutes: `RPG_WALK_HOUSES=all godot --headless -s addons/gut/gut_cmdln.gd -gconfig= -gtest=res://tests/test_house_walk.gd -gexit`. A house on a leg (#552) is walked to over its plot, up its ladder and down again.
- **The generator** ([`test_generate_houses.gd`](../../tests/assets/test_generate_houses.gd)), on small histories of its own: the same house
  twice, another one from another history, a way to every room, a closed roof from inside and outside, no thatch in a room, windows that
  agree on both sides, no part square with another, each as old as its year says, the sag where the history has it, each kind of addition in its place, the same plan whatever it is built of, and slates in their rows.
- **A house that was drawn** ([`test_houses_drawn.gd`](../../tests/assets/test_houses_drawn.gd)), on a small one of its own: what the drawing and the history don't agree on is refused; the walls and the roof of one part are in no room and no doorway of another; the lantern doesn't come through the attic's
  ceiling; a fine room is flat and white, and the old one is neither.
- **The plan of every house in `data/houses/`**, in `test_generate_houses.gd`: every room can be reached, every door is large enough, opens and has nothing behind it, one can stand up straight before it, and each room has its
  place for what it is for, with a bed for who sleeps there, and there are walls all round it. It makes only the plans, in well under a second.
- **The camera** ([`test_player_controller.gd`](../../tests/test_player_controller.gd)): in at once, and slowly back.
