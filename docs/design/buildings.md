# Buildings

What holds for everything that people build and that is larger than they are: a house, a mill, a shed, a stand, a boat that walks (#582). What only a house has (a plan, rooms, stairs, hearths, a roof of thatch) is in
[Houses](houses.md), and what stands round one in [Plots](plots.md).

**A direction that the owner gives for houses holds for every building** (the owner, 2027-01-02). "Nothing is straight", "expanded when needed" and "messy, but whole" were all said of a house or a shed, and the mill, the stand and the Punctual
were made as if they were not meant. So who gets such a direction writes it here, and asks of each [large structure](#what-counts-as-large) whether it is so there too.

## The rules

They come on top of [Made by hand, not with a ruler](art-direction.md#made-by-hand-not-with-a-ruler), which is about everything that people make.

1. **Nothing is straight.** No wall is quite upright, no corner is square, no row of posts is at equal distances, no eaves are level, and what was meant to be round nearly is. It is **one bend for the whole**, and not
   each piece by itself: so what fits together still does, and one sees that it was built by eye and has stood for long. One corner has sunk, and the rest leans after it.
2. **Built bit by bit.** One sees in how many steps it came to be, in what order, and what was repaired. Each step has its own age, its own wood and the way in which one built then, and stands a little askew to what was there.
   Ask what was there first, what was added, and why; then what broke, and who mended it with what.
3. **Every piece by itself.** What people laid, hewed and sawed is there piece by piece, and no two are the same. There is no picture of a wall on a flat box, and no large part that is one slab.
4. **Messy, but whole.** The parts hold together: a roof lies on its walls and closes at its ridge, walls reach the ground, and nothing floats. A slit between old boards is fine, one that looks like a missing piece is not.
5. **Kept by means.** Who can afford it and cares has what broke replaced and what was painted painted again; who can't has it patched, or open. It follows the household, and one sees it from the road.
6. **Of what there is there.** Towns differ by what they build of ([what they are made of](houses.md#what-they-are-made-of)), and not by a colour. There is no palette for all of them, and none per town.

**Straight by exception** is only who is known for it, and then it has to be seen against the others: the [Deepmortars' house](houses.md#nothing-is-straight), and no other building so far.

### What moves or floats

The same rules hold, with this difference:

- **What turns, rolls or swings stays true in itself**, or it wouldn't: sails, a wheel, a door. What it hangs on is as crooked as the rest, so it turns a little askew. It has its own wear and its own repairs, which one sees as it goes round.
- **What walks** (the Punctual) was built by somebody who measured, and has been in use since. So it is bent by its own weight and by what it carried: it hangs through between its legs, and lists. It hasn't sunk into the ground at a corner,
  and each part that broke on the way was replaced with what there was where it broke.
- **What floats lies level on the whole**, as water does that: it lists to where the weight is. Its planks and its deck are bent and mended as any other.
- **What one stands on stays easy to walk**: a deck, a stair and a gangway lean as the rest does, and no step gets higher than a player can take. Walk it after bending.

## What counts as large

**What one can walk into or under, or what is larger than a person**: a mill, a shed, a hut, a stable, a stand, a dovecote, a boat on trestles. It asks for the bend and has a history.

Small things stay as they are: a bench, a barrel, a cart, a beehive. They have their own warp already, as of everything that [`plot_hand.gd`](../../tools/plots/plot_hand.gd) and `PlotStuff` make, and a history would be lost on them. So does what was heaped up
and not built: a haystack, a stack of reed.

## How a large structure bends

A house does it in its generator ([Houses](houses.md#nothing-is-straight)). Everything else is a thing on a plot, and has the same means from [`plot_stuff.gd`](../../tools/plots/plot_stuff.gd) and [`plot_bend.gd`](../../tools/plots/plot_bend.gd). **A structure asks for
it**, so what doesn't is as it was:

```gdscript
func _barn(how: Dictionary) -> void:
	structure(Rect2(-3, -2, 6, 4), 4.1, {"years": 70, "ridge": "x"}.merged(how.get("bend", {}), true), func() -> void:
		_frame()                                                        # as it was meant: straight, square and level
		for x in _places():
			mended(0.12, func() -> void: board(BOARDS, ...))            # one in eight was replaced since, or is gone
		part(8, {"side": "right", "from": 3.0}, _lean_to)               # added eight years ago, on the right
		part(20, {"side": "top", "from": 2.4, "built": "scrap"}, _loft))  # and something on top
```

- **`structure(foot, high, how, makes)`** is the bend of the whole. `makes` builds it as it was meant, and all of that then goes through one bend: what one sees, what is solid, the words on it, its lamps, its feet, and where its moving parts hang.
  `foot` is where it stands, seen from above. `how` can be empty, and can say:

  | | |
  |---|---|
  | `crooked` | How much, 1 is as a house. Without it from 0.75 to 1.25, by how tidy its people are and how well they keep things. |
  | `sinks`, `by` | Which corner has sunk (`back_left`, `back_right`, `front_right`, `front_left`), and how many metres. |
  | `leans` | How many metres, `[x, z]`, its top is from over its foot. |
  | `sags`, `ridge` | How far its ridge hangs through in the middle, and whether that goes along `x` or `z`. |
  | `years`, `built` | As of a part, for what was there first. Without `years` it is as old as its plot looks. |

- **`part(years, how, makes)`** is a step of its history: wood of that age, as thick and as bent as one built then. `built`: `hewn` (45 years ago and more, without a word), `sawn`, or `scrap`, which is boards of all ages and widths.
  `of` gives it another material: `{TIMBER: BOARDS}`. With a `side` (`left`, `right`, `back`, `front`) and `from` where on, it was **added** there: it is turned 2 to 4.5 degrees from the rest, has sunk, and leans by
  itself. On the side `top`, from a height on, it sits `aside` and not quite level, as a new cap on an old mill. It needs no gap or overlap for that: the bend has no seam.
- **`mended(among, makes)`** is for a piece of which one in so many broke. It is newer wood then, or it is missing, by how well the place is kept.
- **Words stay readable and flat boards flat**: a board that `say()` writes on is moved as a whole, when it is `planed`.
- **What stands on it goes along**: what it `bears`, and the plants in it. In code, `carries(place)` says how a place has moved.
- **The ground stays where it is**, also under a structure that `spans` a slope.
- **It is the outermost thing.** A structure can't lie within another, or within something that is turned or moved as a whole (`_at_place()`); those can lie within it.
- **Check after bending** what had little room: sails past a gallery, a door in its frame, the head of who walks under a beam.

**Kept by means**: `kept` is 0 to 1, or one of the words of `means`, as for [the walls of a house](houses.md#how-well-the-walls-are-kept). It follows the household, and a plot says otherwise with `kept`, and a thing on it with its own. It
decides what is mended and what is gone, how crooked it got, and how long ago what is painted or tarred had its last coat. Only a structure goes by it.

[`test_plot_structures.gd`](../../tests/assets/test_plot_structures.gd) checks all this on a small barn that stands nowhere.

**The first that were made so** (#583) are good to look at before a new one: [the windmill](plots.md#a-town-of-wheat-and-horses), which has four ages, [the sheds](plots.md#the-sheds), which say in their plots what happened to them, and [the walking boat](plots.md#the-punctual), which hangs through and doesn't lean.

## What doesn't follow them yet

All of these were built before these rules were written down for them. They bend by piece and not as a whole, and have one age. They are [approved](plots.md#each-thing-keeps-its-look) as they are, until an issue or the owner asks for one.

| What | Where it is made | |
|---|---|---|
| The stand of the race track | `plot_track.gd` | see below |
| The stalls behind it | `plot_track.gd` | each has its own roof, and each is straight |
| The stables of the Gildersleeves, and the Coulters' | `plot_grand.gd`, `plot_bank.gd` | |
| The dovecote | `plot_grand.gd` | |
| The pigsty, the lime kiln, the sling for horses | `plot_row.gd`, `plot_trades.gd` | |
| The cranes and hoists, and the teaching roof | `plot_lake.gd`, `plot_punctual.gd` | |
| Boats on trestles | `plot_lake.gd` | |
| The chimney and the boot of the museum, and its hives that are taller than a person | `plot_museum.gd` | |

**The stand of the race track**, looked at in the running game on 2027-01-02. What is right: its two halves stand at an angle to the box, its boards end where the wood did, its rails bend, and nothing floats. What a player notices:

- **It is level and plumb as a whole.** From the back and from the end every floor and bench is one level line from end to end, and every post stands upright, though it is the tallest and lightest thing there, on bare ground that two hundred people trample.
- **It was built in one day.** The right half was made later and by somebody else, and one doesn't see that: the same wood, as grey, as thick, with the same rail, and posts as far apart.
- **Nothing was ever mended.** No board is newer than the next, no post has another beside it, and no bench is missing or propped up.
- **The box is not of who pays for it.** The Hall is rich, and the paint comes off its box as it does from the rail of the track.
- **Its roof is one flat plane**, that hangs through nowhere between its posts.
