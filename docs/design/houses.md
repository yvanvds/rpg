# Houses

How a house that one can walk through is described and made: its plan, its sizes, how it was built bit by
bit, its walls and roof, the light in its rooms, and its doors. What was decided about towns and their houses is in
[Towns and houses](towns.md).

Built in #492, with one house: **the Hobdays'** of [Honeywell](../towns/honeywell.md). It stands
there since #493 ([In the world](#in-the-world)). Whether it is approved is in the [asset manifest](../../tools/asset_manifest.json), as for each asset. What the generator can't build yet is
for #494.

## To walk through one

```sh
godot scenes/debug/house_look.tscn                              # before the front door, in the afternoon
godot scenes/debug/house_look.tscn -- --at landing --hour 22    # in a room, by its id, at night
godot scenes/debug/house_look.tscn -- --body tallest_elf        # or gnome, dwarf, human
```

It needs no built world. `--at` also takes `front`, `back`, `left` and `right`, and `--house` another
house. **H** goes on to the next hour, **B** to the next body, **V** to the next wind, and **F** shows
where the furniture has its place. What a porch looks out on stands there in plain, so far only hives: the yard round a house is for #495. Saving is off there: nothing that one does reaches a saved game.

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

The same file gives the same house. Its front door and its shutters are painted by the first word in `door` that
the generator knows as a colour (`PAINTS`).

```sh
godot --headless -s tools/generate_houses.gd -- --only hobday     # about 20 s; assets/houses/hobday.scn
godot --headless --import
```

It prints the rooms with their sizes, their doors and windows and what furniture found a place, and it
refuses what it can't build, with the reason.

### What it can build so far

| Kind | What becomes of it |
|---|---|
| `first_room` | A room as long as what stands along its back needs: the hearth, the way to what is behind, the stair. |
| `upper_floor` | Over the first room, with a stair inside: a landing along the back, a room at the end where the hearth is, and the others side by side at the front. |
| `bay` | The same roof goes on over one more room, at the left or the right, of a house on one floor. |
| `wing` | On one floor at any side, on two at the left or the right of a house with an upper floor. As high as the old house, their roofs meet; lower, its roof ends at the old wall. |
| `lean_to` | Under a single slope, against a wall of the old house, at any side. A room for work, goods or animals also gets a door to the garden. |
| `porch` | Before the front door. |

At the front of a house without an upper floor there is no room for a wing or a lean-to beside the front door.

Not yet (#494): any other kind, a stair outside or a ladder, a part that is unfinished, more than one room on a floor
of an addition, and an upper floor over anything but the first room.

## The sizes

The sizes of a human house, decided in #492. They are the constants of
[`house_plan.gd`](../../tools/houses/house_plan.gd). They are larger than in a real cottage,
for two reasons: the tallest elf, 2.44 m, has to fit, and so has the camera, which hangs behind the player
and needs 0.3 m on each side.

| What | Metres |
|---|---|
| A door, inside and outside | at least 1.15 wide and 2.45 high; up to 0.1 more |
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
| Window sill downstairs; upstairs | about 0.90; 0.80 |

The owner found the rooms of the first version (5.6 m deep, floors 3.1 m apart) small for a human, so all of it grew.
The Hobdays' kitchen is now 10.1 x 6.6 m, and their smallest bedroom 5.8 x 3.5 m.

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

The owner, of the first version: "It rather looks like everything was planned instead of expanded when needed." So who walks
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
- **It sags at a corner**, by up to 0.36 m, when the history names one (`sags`). Without that it does so a little, at any corner.
- **A porch knows what it looks at** (`view`). The house passes that on (`House.views`), for who lays out the yard.

### Nothing is straight

The owner, of the same version: "handcrafted is never that straight", and of the plan, "everything is just perfectly aligned. That does not
happen with manually built houses."

Everything of a house goes through **one bend**: what is on the plan at one place is in the house at another. So nothing is where a ruler would put it, and what fits together on the plan still does.
No corner of the first part is square, and each of them is up to 0.24 m off. What was added stands at an angle of 2 to 4 degrees to it. Corners have sunk, and the walls lean, wave and
bulge. Nobody measured the plan either: posts and beams are not at equal distances, windows are not in the middle, and not all as high or as large.

### Every piece by itself

There is no picture of a wall on a flat box. What people laid, hewed and sawed is there piece by piece, and no two are the same:

- **Stones** ([`house_stones.gd`](../../tools/houses/house_stones.gd)) of a footing, a hearth, a chimney and a floor: each its own outline and
  height, with mortar between them.
- **Timbers** are nowhere quite as wide, their edges are where the round of the trunk left them, and they bend as they grew.
- **Boards** have their own width, end where the wood did, and lie a little hollow or round.
- **Each piece is lighter or darker** than the next, and dirty where it meets another. Damp rises from the ground, soot lies over the fire, and the plaster is dirty beside the wood
  and has come off in places. The colours of the mesh say where; [`house_surface.gdshaderinc`](../../scenes/world/house_surface.gdshaderinc) paints it.

### The roof

The thatch of parts that meet is **one sheet**: a height for each place on the ground, the highest of the parts
there ([`house_roof.gd`](../../tools/houses/house_roof.gd)). So where an addition meets the old house the roof closes by itself, with a round
valley. It is also never lower than the ceilings under it need, so no thatch comes into a room.

It sags in the middle, that of the oldest part most, and that part has also given way at an end. It is lifted over the windows under it, and has a cap of straw on the ridge, with points that
wear off. Where a newer roof meets an older one, the straw changes colour along the valley.

### What they are made of

Timber, limewash, fieldstone and thatch, as `builds_with` of Honeywell says, and boards. The textures are made from CC0 scans by
[`generate_house_textures.py`](../../tools/generate_house_textures.py), in the way of
[the ground's](world-building.md#the-grounds-regions); the stones have the granite of [the rocks](world-building.md#the-rocks). The materials in `assets/houses/` are written by hand: one for
the outside and one for the inside of each stuff, as they are lit in another way.

## The light in the rooms

A room is darker than outside, but not black: by day the light falls in by its windows, and in the evening its hearth
lights it. It works as in [a cave](world-building.md#a-cave), with SDFGI and without:

- **How much daylight comes to a place** is worked out when the house is made, by following rays from every corner of
  the inside to the windows, and four times on from wall to wall. It is in the colours of the mesh. The same for what the walls
  throw back of the light of the fires.
- **The sun itself** shines in through the windows as everywhere, with its shadows.
- **Who stands in a room** gets the light of that room, by a probe for each.
- **What no roof stops**, such as the lights that fill in the shadows outside, goes out while the player is inside, so far as the
  room is darker than outside.
- **A fire** ([`HearthFire`](../../scripts/world/hearth_fire.gd)) flickers and throws moving shadows, and its chimney smokes.
  It takes 24 minutes of the game's time to come up. The smoke goes with the wind.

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
| within 34, or 64 through an open door | also the rooms, the doors, the fires and their light | 111,000 more |

- **It is read long before one sees it**, by other threads: its outside from 120 m on, its rooms from 64 m. What is solid comes in blocks of 4 m, one a frame. Who is put down inside has it at once.
- **From afar** it is the same house with a sixth of the triangles: every surface goes as coarse as 0.46 m allows by Godot's own measure, and what faces nearly the same way at one place is one corner.
- **The panes hide that there are no rooms**: from 30 m on they are dark, and in the evening those of a room with a fire glow, as much as that fire lights it.
- **A door to outside is lit on its outer side as the outside is**, near by and from afar, and no light of the rooms falls there. With the material of the rooms, as `generate_houses.gd` makes it, it turned brighter at once where the real doors came, and the shutters beside it didn't.
- **It is dark behind the panes and the doors** while there are no rooms. The sky shone through the house in gaps narrower than a pixel, beside the bars and the leaves of the doors, and flickered as one walked.
- **A shader clamps what the corners of a mesh say.** With MSAA a pixel at the edge of a triangle can be reckoned just outside of it, and gets a value past any corner's. On thin timbers that gave black and bright specks that flickered in the same way.
- **On a slope** the stones of its walls go on into the ground, and there are more steps before its doors, 0.19 m high.

## The camera

In a narrow room the camera of the player, 3.5 m behind them, always has a wall, a post or a door frame in its way. It goes nearer at once, or it would be in the wall. Since
#492 it **goes back slowly** (2.5 in a second), because in a passage it jumped to and fro all the time; and when a wall beside a door hides the player for longer than 0.15 s, its
eye **comes from over the shoulder** to where it sees them. Both are in [`player.gd`](../../scripts/player/player.gd), so it does this everywhere.

## Doors

- **The usual key** opens and closes a door, from both sides. None is locked, as [decided](towns.md#inside).
- **It opens into the room**, or into the house, and lies against the nearest wall.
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

Levels of detail that Godot makes itself (`ImporterMesh.generate_lods`) gained nothing this near. From afar they do: see [In the world](#in-the-world), and
[what 35 such houses cost](world-building.md#what-the-towns-cost).

## What is tested

- **The game** ([`test_house.gd`](../../tests/test_house.gd), [`test_house_gnome.gd`](../../tests/test_house_gnome.gd)): the real player, as the tallest elf and as a gnome, goes in at the front door,
  through every room, up and down the stair and out again. They open every door with the key, and the camera stays out of the walls.
- **The generator** ([`test_generate_houses.gd`](../../tests/assets/test_generate_houses.gd)), on two small histories of its own: the same house
  twice, another one from another history, a way to every room, a closed roof from inside and outside, no thatch in a room, windows that
  agree on both sides, no part square with another, each as old as its year says, and the sag where the history has it.
- **The camera** ([`test_player_controller.gd`](../../tests/test_player_controller.gd)): in at once, and slowly back.
