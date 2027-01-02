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
godot scenes/debug/house_look.tscn -- --town reedby                  # those of one town
godot scenes/debug/house_look.tscn -- --house brindle --plot none    # the house alone
godot scenes/debug/house_look.tscn -- --house beehive_museum --at gate    # a plot without a house; or --at 9, before hive number 9
godot scenes/debug/house_look.tscn -- --house reedby_punctual --at gate   # the walking boat of Reedby; or --at stairs, list, crane, bench
godot scenes/debug/house_look.tscn -- --house lap_trial --at gate         # the gnome's clock, and a small track to run
godot scenes/debug/house_look.tscn -- --house goldthorpe_headland --at line   # the race track of Goldthorpe, without the town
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
- **What is larger than a person**, such as a shed or a mill, [is a building](buildings.md): it bends as a whole, has a history, and is kept by means.
- **The check says what is still too neat**: more than 6 m of a fence that is straight, a right angle in an
  outline, four or more of one thing in a line, on a circle or all as far apart.

## How a plot is described

`data/plots/<household>.json` is the plot of that house. A place is `[x, z]` in metres, seen from the
house: **x is to the right** of who stands before the front door and looks at it, and **z to the front**.
What faces a direction says so in degrees: 0 to the front, 90 to the right.

| Field | What it is |
|---|---|
| `household`, `town` | Whose it is. `house`: which house it is measured with, when that is another, or `none` for a place without one, such as [the museum](#the-museum). |
| `age`, `tidy` | How weathered everything is, and how orderly, 0 to 1. |
| `kept` | How well [what is large](buildings.md#how-a-large-structure-bends) on it is kept, 0 to 1 or one of the `means`; without it by those of the household. A thing can have its own. |
| `paint` | The colour of what is painted; without it that of the shutters. |
| `land` | What is theirs, `around` which its outline goes, for a plot that is not fenced all round: see [when there is a fence](#when-there-is-a-fence). |
| `edge` | What stands round it, in pieces: see [the edge](#the-edge). |
| `paths` | Each a `line`, `wide` metres, `of` `worn` earth, `flags`, `cobbles`, `gravel`, `mud` or `straw`. `ruts`: the track of a cart, so many metres wide. |
| `ground` | A piece of ground `of` one of those or of `sand`, `at` a place with a `size`, `around` a line, or along a `line` that is so `wide`. Sand has the prints of horses in it, and lies over all else. `soft`: how wide its edge is; `much`: how bare it is. `grass`: how high that is there, 1 as elsewhere, for a lawn. Its rim wavers; `wild`: how much. |
| `decks` | Floors of planks on piles: see [over the water](#over-the-water). |
| `beds` | Along a bent `line`, `wide` metres (or a list: how wide from its begin to its end); or `at`, `size`, `turn`. A `rim` of `boards`, `stones`, `wattle` or `none`, and its `rows`, each with a `plant`, the `gap` between two, `from` and `to` which part of the row, `sown` when it was scattered, `picked` for what is harvested already, and a `label`. `weeds`: how many, against what is usual. |
| `rows` | A `plant` along a `line`, or `by` an edge (its number), so many metres `aside`. |
| `patches` | A `plant` that grows as it likes, over an area or along a `line`, thicker here and thinner there; `strays`: how far some got. Or only its `grass`. |
| `trees` | Any of `assets/trees/`, by its name, with a `size` against its own. |
| `things` | What stands there: see [the things](#the-things). |
| `stands` | Places with a name, to begin at and to walk to: every plot has a `gate`, `door`, `yard`, `garden` and `back`. |

All but the trees has `dice`, which decide how chance makes it: see [each thing keeps its look](#each-thing-keeps-its-look). Nobody makes those up: leave them out of what
is new, and take them out of a line that you copy.

What it doesn't know it refuses, and says which names it does.

## The edge

A line with openings. Each kind is in `KINDS` in `tools/plots/plot_edges.gd`:

- **One can't get over or through**: `stone_wall` (field stones, to sit on), `dressed_wall`, `wattle`, `hedge`
  (with `leaves` of `beech`, and `holes` that a child or a dog made), `hawthorn` that flowers, `railings`, `pickets`,
  `rails`, `boards`.
- **It only says where the garden ends**: `hoops` of barrels, a `string` between sticks, and the `rope` with knots that
  a man who can't see goes along. One steps over the first two and ducks under the last; only its posts are solid.
- **In a town on a lake** (#500): `net` on poles, `reed` on end, `thatched` boards, low walls of `bricks`, and `parts` of
  something that isn't there yet, which lie on the ground in a line.
- **By who has a trade** (#569): `wheels` on end and half in the ground, each tied to the next; a `dry_wall`, without mortar and without a stone that moves, level along its top; and the `hands` of clocks on a rail.
  `rails` can be `chewed`, where horses have stood and waited, and of `pickets` one board can hang on a single nail, so many metres along (`aside`), for who doesn't use the gate.
- **Of what was there** (#571): `bales` of straw, which stand otherwise each week, and hurdles that are `leaning`, each on the last one.
- **By who works with what is heavy, or has nothing** (#579): `trunks`, as thick as a leg, on forks, which horses can rub against; and a `string` with `rags` on it.
- **By the brook and at the track** (#570): `ribs` of something large, a pair to a place along a pole, with `flowers` when roses grow in them; and `limed` stones along a path, which keep nothing in. `railings` can have a `paint` of their own.
- **Along a course** (#506): `race_rail`, a white rail on posts that was mended often, with whatever was there. `moved` says how many metres aside it stood before, as often as it was moved: there are the holes, filled.

It follows the ground, step by step, and goes into it.

### When there is a fence

Asked for by the owner on 2026-12-31 (#547): "there is a lot of fences here".

- **A fence keeps something in or out**, and one sees what: beasts, geese, carts, a neighbour. It stands on that side, and stops where the reason stops. It may end at the wall of the house, at a ditch or at the fence of a field.
- **Where there is no such reason**, the edge is a path, longer grass, a few low stones, a bush, some flowers that nobody mows, or nothing.
- **`land` says how far their land goes** when nothing stands round it: `grass`, 0.6 without a word, is how high that is up to there, and `wild` and `soft` how its rim wavers and fades. Beyond it the grass is as it likes, and that is the edge that one sees.
  On land where beasts graze (#548), `rough` is the share of it, 0 to 1, that they leave: it stands in tufts of all sizes, as high as elsewhere.
  The fields stay off that land, and the edge doesn't count for them then. So a rail can go on to the fence of a field.
- **A yard and a field have one fence between them.** Where the edges of a plot close it off all round, as the Brindles' hedge does, `build_fields.py` lets the fence of the field stop and go over to it. Elsewhere the fence of the field is the one at the back of the yard.
- **Closed off all round are only** the Brindles' yard (eleven cows), the museum, its number 14, the Mallorys' cabbages (two hundred ducks), and Hawtrey's (#579), whose hedge is the last one of Goldthorpe: that is what one should see.

| Whose | What stands there still, and why |
|---|---|
| Maddock | Rails on the side of the stable, for the horses. Boards between the onions and the cart that turns: Nesta is afraid of horses. The rest she burned in the oven. |
| Lightbourne | The wall, as far as one sees it from the road. Behind the house there is lavender, and the hedge of the field. |
| Merrydew | The low wall on the side of the road and the green, for the geese. At one end it is only a row of stones: they got no farther. |
| Fairweather | Pickets round the yard of the geese, from one corner of the house to the other, and along the road, for a guest needs a gate. |
| Hobday | The wattle along the lane, where the cows go by twice a day. |
| Thrupp | Her railings, and the hedge as far as Hal Skepper's plants went. She walks to the museum through the gap. |
| Pannell | Rails from the road to the ditch, and from the stable to the fence of the field: the donkeys stay on their side of the house. |
| Brack | His wall, which isn't finished: for two years nobody did anything that he could prove. |

### Gates

A gate is `at` a place on the line, `wide` at least 1.2 m, so that the camera comes through too. Its `kind` is
`wattle`, `pickets`, `boards`, `bars`, `iron`, or `gap` for an opening alone. It works as the doors of a
house do, and turns towards the house. `open`: people left it so. `closes_after`: it closes by itself after
so many seconds, when nobody stands in it. `lantern`: one that is lit at dusk.
`two`: two leaves, and `piers`: a pier of stone at each side ([Round a grand house](#round-a-grand-house)).

## The things

`tools/plots/plot_things.gd` has over a hundred, with those of its `plot_*.gd`: hives of boxes, logs and straw, what holds something, what one sits and
works at, what is made of fire, what each trade has lying about, and the tools of a garden. A plot says

```json
{"thing": "barrel", "at": [6.6, -14.2], "faces": 90, "how": {"open": true, "holds": "water"}}
```

and what may be said in `how` is written above the function of that thing.

- **More of them**: `groups`, each `at` a place, with a `count` and what it `faces`: they are put down one next to another, at least `apart`
  metres, as there was room. `row` (a `count`, a `step` apart) is for what stands on a shelf or was put side by side for a reason. `with` is a list of what differs from one to the next, `from` and `to` what changes from the first to the
  last.
- **Washing** is a list of what hangs there, `"hangs": ["sheet", "shirt:0.6", "stocking"]`, with the size after it: that of
  the people who live there. From 2.6 m `high` on it can hang over a lane, and then only its two posts take land. What hangs there has to end over the head of who goes under it, so no sheets (#570).
- **On each other**: `bears` is what stands on or in a thing, or under its roof; `grows` is a plant in a tub.
- **What leans has something behind it** (#545): a wheel, a ladder or a broom stands against a wall, and `check_plots.gd` says when there is nothing within 0.2 m. A `broom` or a `rake` can also lie in the grass (`"leans": false`).
- **Soot is a stain** (#545): `PlotStuff.stain()` colours the corners of what is there, so that it fades out. Nothing black is laid on top.
- **A pond's water ends under its mud** (#545), which goes round all of it; one that is much longer than wide bends, as the groove of the Wadlows' keel. One that is a bay of a brook (`brook`) lies in its bank, and only the half on this side is land of the plot (#570).
- **What is open has an inside** (#544): the staves or the weave down to its floor, or to what is in it, and what lies loose in it lies on more of the same. Between two staves or rods it is dark, by a skin (`plot/dark`) that stays within them.
  The shader of that skin is one for plants, which moves a place in the wind by its second UV: `PlotBuilder` sets that to 0 for whatever is dark.
- **Not twice the same**: each is made anew, with its own warp, wear and boards. So the same bench in two
  gardens is not the same bench.

### The sheds

A `shelter` is a roof on posts, and what people closed it with (`tools/plots/plot_sheds.gd`). Until #583 each was the same four posts under the same roof in another size. **Now a plot says what happened to it**, in the words that stand above `_shelter()`: how long ago it was built (`years`), what each of its `posts`
and each piece of its `walls` is, whether a bay was added (`longer`), what props it, what lies on its roof where that leaked (`patch`, `stones`), and how it stands by now (`bend`). It [bends as a whole](buildings.md#how-a-large-structure-bends).

- **Each has one reason for what is crooked**, which one can see, and it is in the `_comment` of its plot. The Cobbs' wood shed got a lower bay when one oven became two. Half of Thrupp's leans and the other half doesn't, for she measured hers. The Merrydews' slates are heavy: the ridge hangs through, one post has a
  stone for a foot, another is propped. Florian Lightbourne built his of crates and two boilers. The one on the June is nobody's, so everybody mended it once, with rods, with a boat, with a piece of a sail. The sty of the Gildersleeves is older than their chimneys.
- **A wall is of what there was**: one of `WALLS`, each piece with how wide it is and how long ago it came. A word that isn't there is a problem of the plot.
- **No two alike.** A new shed gets its own reason before it gets its size.
- **The toll hut of the museum** (`hut`) is a shed for one person: it leans on its counter, and what it costs hangs on the edge of an awning that came later.

**A new trade** is a new file with things that exist. When a trade needs something that nobody has, it is
one function in that file and one line in its `THINGS`; every plot can then have it.

## What is written

Nobody in these towns has a printer, so what is on a slate, a board or a crate was written by hand (#546): [`HandWords`](../../scripts/world/hand_words.gd). Each letter stands a little differently, a line sags
and climbs, and the next one follows it, more or less.

| `"hand"` | Who writes so | Font |
|---|---|---|
| `neat` | Who was taught to, and takes the time: Mr. Brack, Quillwort, the lady of the museum. | Architects Daughter |
| `quick` | Who has something else to do. What says nothing of its hand is in this one. | Mansalva |
| `child` | A child, or who never had much use for it. | Gloria Hallelujah |
| `brush` | Anybody, with a flat brush and a pot of paint: boards and crates. | Chelsea Market |

- **What it was written with** goes by what it is on. **Chalk** leaves the pits of the slate free, has dust round it, and under it is what a sleeve didn't wipe off. **Paint** has the streaks of the brush, and flaked here and there. **Ink**, on the
  paper of the opinions, is a little thicker in one place than in another.
- **What the letters say about who wrote them comes first**: a new slate says whose `"hand"` it is, and whether it is a `"list"`, which begins each line at the same place. A font of an unknown hand is a line in `HANDS`.
- **The words fit** ([the owner's note](playtest-notes.md) about the Bracks' slate). `PlotStuff.say()`, `say_from()` (words that begin at a place, such as a name beside its hole) and `cut()` are told how much room there is, and a word that runs over the edge, or was written nearer to it than a third of a capital, is a mistake in the
  description: `check_plots.gd` names it, with what it needs and what there is, and `build_towns.py` stops. Then the board gets larger (`"wide"`, `"high"`) or the letters smaller (`"letters"`), or the words go over more lines.
  A label of a bed and the years on the oak in the lake get a board as wide as their words.
- **What is written on is planed.** Words lie 3 to 4 mm before their board, and a piece longer than 0.6 m, and not too wide for that, comes out of `box()` and `board()` as a plank that bends, by up to a centimetre. Then its middle comes out through the letters and hides them (#575, the slate at Evens). So whoever makes a thing with words on it gives that board `planed`, and it is flat; or it is a `skin.box()`, which never bends.
- **Engraved, burned in or printed** is in the letters of a book ([`CutWords`](../../scripts/world/cut_words.gd)): the numbers of brass and the plate of the Mayor in the museum, and THIS WAY UP on the hive that came in the post.
- **One reads them from as far as the letters of the books**, by day and by the moon: the strokes are thicker than in the font, and get more of their colour the farther away one is.
- The fonts are drawn once for each hand, in 3 to 5 ms, by the thread that first asks how large words are or when the world is [warmed up](#in-the-world). The letters of one board are one mesh of two triangles each, in one draw.
  With 18 boards before one in the museum, no cost could be measured on Medium at 1920 x 1080; with the owner's effects at 2560 x 1440 it was 0.8 ms of 24, in times that themselves went up and down by 1.4 ms (2027-01-01).

## The museum

The Complete Museum of the Beehive (#498) is a plot without a house: `data/plots/beehive_museum.json`. Its middle is the middle of the field, so it can be put down and turned
as one. What it needs and nobody else has is in `tools/plots/plot_museum.gd`: 16 hives, each a function of its own, and the place that is kept for one more, the sign, the board with opinions and the labels.

- **One sees the joke before one reads it**: the hive on its head with THIS WAY UP on it, the chimney that is all that is left
  of the shed, a cushion with bees round nothing. The label only makes it worse. She never says that something is funny.
- **The words are in one place**: `big_thing.hives` in [Honeywell's file](../../data/towns/honeywell.json). A label says
  `"how": {"hive": 9}`, and is as large as its words need. It is dark green with pale letters of 5 cm, stands 1.2 m from the middle of the path
  and leans back, so that one reads it without a step aside.
- **How they stand has reasons**: in the order of how sure the inventor was, along one path that goes round the apple tree, what is left of the shed
  and a wall that was too heavy to carry any farther. So no two of them are in a line, a ring or as far apart
  ([`tests/test_museum.gd`](../../tests/test_museum.gd)). People don't keep to the path, and one sees where they went.
- **From outside** one looks in by the railings at the gate; elsewhere the hedge is so low that a chimney, a top hat and four table legs stick out above it. A child made a hole in it.
- **Number 12** (`SunHive`) turns after the sun, a little at each tick. **Number 14** (`HiveGuest`) has two feelers in its door, which
  go in when one comes near; at night two eyes look out. What it is isn't decided, and shouldn't be.
- **What moves** is said by a thing in `moves`: parts with a name, on each other, and the script that turns them.

### Bees

`Bees` ([`scripts/world/bees.gd`](../../scripts/world/bees.gd)) are at the holes of the eight hives of the museum that have a colony. They fly by day, and go home at dusk and when it rains or snows. All bees of a hive are one mesh
of two triangles each, which the shader moves, so they cost next to nothing; from 32 m on they are not drawn.

**One hears them**, up to 13 m off: the first sound of the game. The hum is made in code, two seconds that go on without a seam, a little higher or lower for each hive. How loud it is follows
[the volume](settings.md#sound) in the settings.
It takes 0.1 s to work out, so another thread does that while the world is opened (`Bees.prepare()`, #529), and nobody waits for it at the first hive.

**The hives in the yards have them too** (#531), in any town: every `hive`, `hive_log`, `hive_log_hung` and `hook_tree`, unless its `how` says `"bees": false`. A `skep` is empty unless it says `"bees": true`:
those of Honeywell were made to be sold (Hal Skepper's), or are for the next swarm (the Hobdays').
So is a `well`: only [Honeywell's](../towns/honeywell.md), on the green, has bees in its roof (#535). There are fewer than at a hive, 8 to 16 at a time, and they come and go under the end of the roof where nobody turns the crank,
so that one can draw water.

- **No two do the same.** Each has its own number of bees, its own side where the flowers are, and its own distance to them. It is busier at one time than at another, and not when its neighbour is;
  at dusk one is home sooner than the next. The museum's do what they always did.
- **Many hives are no roar.** Of all that are near, only the six that one hears best hum, together at most 5 dB louder than the loudest of them would alone. As one walks on, a hum comes and goes in 0.6 s.
- **A hive that is far off is nothing but a place**: no bees, no sound, and nothing that runs. Ten times in a second one function, `Bees.go_round()`, goes past the hives of all plots that are there, and wakes those within 33 m
  of the camera. With 30 hives awake a round takes 0.07 ms.
- **What they cost** is less than one can measure: on the green of Honeywell (68 hives in the world, 7 awake) and between the Hobdays' (30 awake), a frame takes the graphics card as long with them as without, within 0.2 ms, on Medium at
  1920 x 1080 and with the owner's effects at 2560 x 1440 (RTX 5070 laptop, 2026-12-31). On Medium the card was at work for only 70 % of the time, so that is a rough guide.

## Round a grand house

The Gildersleeves' mansion (#504) has a forecourt, a formal garden, stables, and behind it still a farmyard with a sty. What is new for that is in `tools/plots/plot_grand.gd`:

- **A gate for carriages**: `two` leaves that one opens one by one, `piers` of cut stone with a ball on each, and with `lantern` a lamp on an iron arm on each pier.
- **Railings on a wall**: `wall` says how high the bricks under them are. One sees the front through them from the road.
- **`"gravel": "white"`** for a whole plot: crushed pale stone, which somebody brought there. At dusk it still shows the way to the door.
- **A `stable`** for as many horses as it has `boxes`, under one roof of slate, with `names` on brass beside the doors and `shoes` over how many of them the iron of a winner hangs. Both halves of each door stand open, and one can go in. Where the
  land falls off along the row, a ramp goes up to each door, since a horse doesn't take steps.
- **`yew`**, clipped to a `shape` (`cone`, `egg`, `drum` or `tiers`), no two the same size, and what stands between them: a `dovecote`, a `horse_pump`, a `mounting_block`, a `chair`.

One sees the mansion over the wheat, so its stables, its dovecote and its gate are there from as far as the *Punctual* is (`"far": 480`).

**What is formal nearly holds**, as in the front of the house: the beds of the garden lie in pairs, and of each pair one is a little longer, or its yew is a third higher. Behind the house nothing is in pairs.

## A town of wheat and horses

Goldthorpe (#505) has trades that the other two towns don't. What is new for them is in `tools/plots/plot_town.gd`; the script says above each thing what it is and what one may ask for.

- **The `windmill`** is a thing and not a house: tarred boards on a round foot of field stones, and over 18 m to the tip of a sail. Its `Sails` go round as hard as [the wind](wind.md) blows, and stand in a calm
  ([`MillSails`](../../scripts/world/mill_sails.gd)). It is higher than anything else in the plain, so its plot is there from 520 m (`far`), and one knows the way to the town by it.
- **The mill has four ages** (#583; it was one drawing with rough boards on it before), and `years` says them: the foot and the tower; the cap, which came after a storm and sits a little aside; the small store against its foot; and the last repairs, which are the boards on the side of the rain, a stretch of the gallery and one
  sail, of paler wood. The ground gave way at one corner, so it leans, and a pier of stones holds it up there. One sail lost its tip when it hit something, and another has a tablecloth for a patch. A test turns the sails past all of it, and there has to be 0.1 m between them.
- **Each trade by what lies about**: at the smithy an `anvil`, a `horseshoe_tree`, `wheel_rims`, `ploughshares` past mending and `iron_daisies` by a child; at the saddler's a `wooden_horse` on a chain, a `standing`, `hides` and a `wax_frame`; at the
  corn merchant's the `weighing` scales and `sacks`; a `bread_rack` at the baker's, a `dummy` at the tailor's, `lasts`, `soles` and a `boot_sign` at the shoemaker's, and a `booth` that says what it isn't.
- **What a wall bears**: `wall_rings`, `knot_ropes`, a `fair_bell`, a `nosebag`, which is the sign of the inn.
- **Rich and poor by how it is kept**, and by nothing that says so: the foreman's yard is swept, and has his `sickles` in the order of their numbers. Lady Vavasour's has a `carriage` in which hens live and two
  `hare_pier`s without a gate.
- **A `notice`** is a board on two posts with a `title` and `lines`. What it says has to fit, as on a slate ([What is written](#what-is-written)).
- **Coats** hang on a line too (`"hangs": ["coat"]`), at the tailor's. At dusk they are somebody.

### The trades along a road

Along Goldthorpe's east road and the lane behind it (#569) five households work out of doors, and one knows each by its yard before one sees anybody. What is new for them is in `tools/plots/plot_trades.gd`.

- **The wheelwright**: each `wall_wheel` on his wall has a place of its own, as high as somebody could reach that day, and four are yellow. In the yard a `tyre_pit` where the iron goes round the wheel, which the smith next door uses too; `seasoning` wood
  with the year on it; a `bench_wagon` with three wheels; something `sheeted` that he doesn't talk about; and beans on old spokes (`bean_spokes`).
- **The horse doctor**: a loop of worn earth, round which a horse is led so that she can see how it walks, and in it grass that nobody treads on. By it a `sandbox` to roll in, a `leg_tub` with a ramp, a `horse_sling`, the bones of a pony (`pony_bones`), and a `bottle_sill`.
- **The mason**: a `lime_kiln`, a `lime_pit` that has to lie for a year, what was left over (`sill_stack`), a `doorstep` without a door, and the `garden_stone`s of his wife, who puts stones where others put flowers.
- **The school**: a `height_pole`, a `skull_board`, a `seesaw`, and a `tree_bench` round a pear that is too thin for it yet.
- **The clockmakers**: a `wall_clock` goes as the clock of the world does (`ahead`: how many hours later it is where it shows the time of), or stands still at an hour (`stopped`); [`ClockHands`](../../scripts/world/clock_hands.gd) turns its hands.
  A flower bed as a dial (`hour_bed`), a pump that strikes (`striking_pump`), and for customers a `tall_table`, twice as high as they need themselves.

### The Row

Where the reapers of Goldthorpe live (#571) nothing was bought to stand in a yard. What is new for them is in `tools/plots/plot_row.gd`.

- **The alehouse**: a `barn_table` is a barn door on two barrels; the `skittles` are nine other things; a `blank_sign` hangs on a post by the lane with nothing on it; on a `wall_board` somebody counts, and paints the last number over; and along a `hop_wall` grows what the beer is thin in.
- **Who leads the reapers**: `wall_sickles`, so many along a wall, each on a nail of its own; benches in a `bench_stack` for one evening a year; and a `pigsty`.
- **Who practises**: a `riding_barrel` on ropes, a `hen_course`, and `flails` that lean where somebody dropped them.
- **Who works in straw**: `hat_stack`s, `drying_hats`, `wall_collars`, a `rope_wheel`, and a wall where the lime has come off the bales (`bared_bales`).
- **Who had a farm**: an `oak_threshold` from a wider door, over which one steps to go in, a `plough`, and a `wall_key` beside the door.
- **The threshing floor** of all of them: what was threshed lies in `thresh_rows` that are no two as long, by a `winnow_sheet`. `chaff` lies thicker where the wind drops it, so each yard of the Row can have some, less the farther off it is.

**No yard has all that it could have.** What lies about says what somebody does; a third thing of the same kind says nothing more.

### The far end of the Row

Who lives there, at the brook and over it (#579) is as poor, each in another way. Their things are in `tools/plots/plot_bank.gd`.

- **Who ploughs**: in a `team_stable` each horse has a stall as wide as she is, with her name over it. The horses are out: no beast is placed yet. A `hoof_pond` is the print of one of them, full of water. `turnips` are `washed` for the horses and not for the people.
  `steam` rises from a dung heap: a lot before the sun is on it, a little by day (`scripts/world/warm_heap.gd`).
- **Who has nothing**: `field_stones` by the cart, a `cradle_cart` made of a cradle, a `duck_house` of a cask. A `lone_gate` is shut, with no fence on either side. A `crow_perch` has the crow's name on it, and what he brought.
- **Who gleans**: `ear_bundles`, a `hand_mill` and a `cat_stool`, each small, and each in its place.
- **Who catches rats**: a `tail_line` with tails in tens, `traps` that are mended and not set, and a `drainpipe` that goes into the ground here and comes out there.
- **Who has the last farm**: `named_cans` for who can't pay, a `numbered_cart` from when the farms had a number, and `pomace` by the press.

### By the brook and at the track

The last six households of Goldthorpe (#570). Their things are in `tools/plots/plot_brook.gd`.

- **Who makes a horse look better**: two bay trees at the door (`bay_tub`), of which one is a board. A `dye_trough` behind the house, a `ramp` of which one end is higher, so that a limp goes away on it, and a `tooth_board` with what a horse of each age should have in its mouth.
- **Who carts**: `nosebag_hooks`, `walnut_shells`, `stood_slates`, a `sent_crate` that went to two towns and came back from both, and one `sunflower`. Everything stands so that one can be gone in ten minutes.
- **Who washes**: eleven lines of `washing` that hang in the order in which Marjorie reads them, two of them over the lane. There are `wash_stones` at a bay in the brook, one for each of four, and baskets that hold `stockings`, no two of them alike.
- **Who keeps the course**: a `lime_tub`, a `course_roller`, `six_rails` of six kinds of wood, a `sacked_bell`, and `lost_shoes` in a row. All that stands still has been limed.
- **Who had a carriage**: a `folding_step`, `mended_boots` from a fairy, a `polished_bucket`, and a `slip_row` of slips that didn't win.
- **Who takes away what is dead**: `wall_rose`s and a `bath_pot`, a `hide_frame`, `named_shoes` with the name of each horse, a `cloth_cart` and `hollyhocks`. Their path is wider than it has to be, and nobody has said so to them.

What breathes isn't there yet: the hen and the geese come with the animals.

## Over the water

A town on a lake (#500, Reedby) has yards of planks. What is new for that is in `tools/plots/plot_lake.gd`:

- **A deck** goes along a bent `line` and is so `wide` (or a list: from its begin to its end), `up` metres high against
  where the house stands. Its planks are no two as long or as wide and lie as they were nailed; its piles stand as far
  apart as somebody could reach, go down into the bed, and some of them stand out over it, for a boat. `rail`: at which
  sides it has one (`left`, `right`), `from` and `to` along which part. `ramp`: at which end (`begin`, `end`) it comes
  down to the shore.
- **A deck is the ground** for all that stands on it.
- **What floats** (a `boat`, a `raft`, a `mooring_post`) lies at the height of the water. The world says how high that is;
  for the scene in which one looks at a plot, its `lake` does: `level`, `bed`, and for one at the shore `from` and `to`,
  the places between which the ground falls to that bed.
- **A `lantern_post` in the water** (#545) stands on the bed, and its `high` counts from the deck beside it.
- **A boat is closed and dry** (#543). Its planks end in a post before and behind, or in a transom (`stern`: `flat`). Its floor lies lower than the lake round it, whose surface would be drawn right through it, so from rail to
  rail there is a skin that nobody sees (`plot/dry`, `scenes/world/boat_dry.gdshader`): it only says how near it is, and then the water behind it is not drawn. That goes by the order in which materials are drawn
  (`render_priority`): what one sees through in the boat, such as a net, has 0, the skin 1, the lakes and rivers 2, the brooks 3 and flames 4. The sea has 0 too, so a boat on the sea needs another order.
  No boat has a puddle: it mirrors the same sky as the lake, and looked like a hole in the bottom.
- **A boat on land** lies on its keel and on its side (`lies`: `side`), as far over as its form lets it, and with the slope; or it stands on blocks and props (`keel`, `ribs`) or on trestles (`over`) that go on into the ground where
  that falls. `check_plots.gd` measures it as all else that stands. One that would stand over the water belongs in it.
- **Whoever falls in gets out** over `landing_steps`: they begin at the edge of a deck and go down so far that a swimmer's
  feet find them. Every deck has some, or a shore.
- **The yards**: `boat` (on the water, on its keel, on its side, upside down or as ribs), `slip`, `net_rack`,
  `net_heap`, `water_mark` (a trunk in which each spring somebody cut how high the lake stood), `eel_trap`, `fish_rack`, `reed_tent`, `reed_stack`, `rushes`, `mats`, `teaching_roof`, `hoist`, `scale`,
  `jars`, `pond`, `nest_boxes`, `fishing_rods`, `oars`, `fog_voice` (what each house makes a noise with in fog),
  `tray_rails`, `crane` and `covered`.

**A fish is known by its outline** (#533): its tail, its fins, a dark back and a pale belly. `FISH` in `plot_lake.gd` has the colours of a perch, a roach, and of what is dried or smoked. On a
`fish_rack` most were cut open and laid flat before they were hung (`split`: how many, 0 to 1), the rest hang two and two by their tails; `smoked` ones are golden brown, and `full` is how many hang there. In a `tub`, a `basket` or a
`boat` that `holds` `fish` they lie across each other on their flanks, some with their tails over the rim. One has at most 75 triangles, and its coarser meshes from afar are made with those of its plot.

A net is cord that one sees through (`scenes/world/net.gdshader`). From afar it is a veil, so that it doesn't flicker.

## The Punctual

[The walking boat of Reedby](../towns/reedby.md#the-walking-boat) (#501) is a plot without a house, `data/plots/reedby_punctual.json`, and what it needs is in
`tools/plots/plot_punctual.gd`: the boat, a crane, the leg that isn't on it yet, parts, a drawing and the boots that were tried under the pile. It tells its story without a text:

- **From afar it is a hull in the air.** Its keel is 3.3 m over the ground and its funnel ends over the roofs. It is there from 480 m on, where other plots come at 150 m.
- **From near one counts legs**: four are done, of iron with knees of brass; the fifth is tied up by its thigh, and the rest of it lies on trestles; and the sixth is a tree trunk. None of them stands as another does.
- **Two sides, two owners.** On the side of the strand the tinkerers have their stairs, crane and bench, and a path between those. On the side of the lake the fishers have hung nets on her legs, and have a bench in her shade,
  a rack with fish and a path that goes straight through under her. Her cabin has curtains, a bed somebody slept in and bread on the boiler: that part was ready first.
- **What is written is a bonus**: her name on one plank, and the name of who paid on a larger one; the list of what is still to be done, which went on under its board on two planks and then on paper; and
  [both sums](../../data/towns/reedby.json), one beside the other. All of it is in the town's file.
- **She stood outside unfinished while people went on with her** (#583). Her keel hangs through between the beams that bear her, and her deck with it, by 0.1 m. Her planks are of all widths, and some come out of older boats and still have their paint. There are boards, tar and old copper over what leaked, and a
  sail over what isn't closed yet. A forked trunk props her keel and a pole her stern, two poles of the scaffold were spliced, and the roof of the cabin was mended. What she is stayed: her legs, where everything stands, and the joke, for **she doesn't lean**.
- **Brass is dull, and copper and leather don't shine**: out of doors what shines is as blue as the sky.

**What is so large that the land falls under it `spans` that** (`THINGS` in `plot_things.gd`). It stands upright, `under` says how high the ground is at any place below it, and each leg, post and stair goes down to there. What is made so writes down its `feet`, and
`check_plots.gd` measures whether each is on the ground. Grass grows between them.

**One climbs to her deck** by two flights of stairs along her side, over her rail and down two steps, and from there into the cabin. The door of the cabin is 2.08 m high, which is low for the tallest elves. What one could fall from has a rail.

**The leg** ([`WalkingLeg`](../../scripts/world/walking_leg.gd)) is the one at the back, on the side of the strand:

- **It is rare.** The boiler lets off steam every 55 to 130 seconds. One to three times that is all, and then the leg comes up after it: about 13 times in an hour, and never when one expects it.
- **It is heavy.** It takes 2.4 s to come up, stretches, shakes its foot as somebody does whose leg was asleep, hangs there, and then falls in 0.3 s, with a thud, mud to all sides and steam out of its knee. Then it does that once more, less. All of it takes 14 s.
  The knee is worked out from where the foot is, so the foot never slides.
- **Nobody is hurt.** It doesn't begin while somebody is within about 1.5 m of where its foot is or goes, and when somebody comes, it stops where it is, in the air as well, until they have gone. So nobody is pushed through the ground, or held. Each part has a body of
  its own: one can stand on the foot, and it stays down. Who is on the deck isn't in its way.
- **Its sounds** (a hiss, a creak, a thud) are made in code, as the hum of [the bees](#bees), by another thread, and are heard up to 90 m off. The steam is a few puffs in one mesh (`scenes/world/steam_burst.gdshader`), which is hidden when it has gone.

[`tests/test_punctual.gd`](../../tests/test_punctual.gd) sends the real player up, into the cabin and down, and stands them under the leg.

## What grows

Besides the wild flowers and the crops there are fourteen plants for gardens, by
`tools/generate_garden_plants.gd`: onion, leek, borage, marrow, thyme, marjoram, mint, sage, strawberry, chives,
sweet pea, caraway, garden rose and turnip. Each has a light form for farther away than 13 m, and is gone at 75 m.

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

## The gnome's clock

A clock that times a lap by itself (#580), for any place where one runs in a circle. A gnome made it out of a barrel, a dial, some flap plates and whatever else there was, and gave it a hat. It is a thing of a plot, `lap_clock`, in
`tools/plots/plot_clock.gd`; [`LapClock`](../../scripts/world/lap_clock.gd) makes it go, and [`LapRun`](../../scripts/world/lap_run.gd) has the rules.

- **It starts when one comes over the start, and stops at the finish.** Nobody presses anything, and the time counts from the moment on the line, not from the next tick.
- **A lap counts when one passed every gate**, in their order. Who missed one can go back for it. Who comes in without all of them hears a horn, and the plates say NOPE: nothing is written down. Going over the line the wrong way does nothing, and who steps back over it and comes again starts again.
- **One sees how it stands**: the large hand goes round in a minute and the small one in ten; LAP has the time that runs, and after it that of the last lap; BEST the best one. For each gate (up to 8) a red arm goes up, so one sees how many
  it heard. At a best time the bells play a tune and the hat flies up.
- **On a round the next lap begins where one ends**, but the plates keep the time until its first gate: most who come in stop there to look.
- **It gives up** after ten minutes, when one is 80 m outside the track, or is suddenly somewhere else.
- **The times are the player's** ([`LapTimes`](../../scripts/player/lap_times.gd)), by the name of the track, and are [saved](saves.md). Two clocks with the same `track` show the same times.
- It has two lanterns, so one can read it by night, and ticks only while it runs.

### To place it

With data alone, in `things` of a plot. All places are `[x, z]` of the plot, as everywhere in its file:

```json
{"thing": "lap_clock", "at": [6.3, 4.9], "faces": -49, "how": {
	"track": "goldthorpe", "called": "THE RACES",
	"start": [[1.9, 5.0], [2.3, 10.4]],
	"gates": [[[12.5, -1.3], [18.1, -1.9]], [[3.7, -2.9], [3.1, -8.2]], [[-11.9, -3.8], [-17.3, -5.9]]]}},
{"thing": "lap_line", "at": [2.1, 7.6], "faces": 86, "how": {"long": 3.3}},
{"thing": "lap_post", "at": [17.5, -1.8], "faces": -84}
```

| In `how` | What it is |
|---|---|
| `track` | The id under which the times are saved. Never change it afterwards: the best times would be gone. |
| `start` | A line over the track, from one side to the other. One runs towards the first gate. |
| `finish` | The same, for a track that ends somewhere else. Without it one runs rounds, and the start is the finish. |
| `gates` | The lines that one has to cross on the way, in their order. A round needs two or more. |
| `called` | What the plate under it says, in capitals. About 25 letters fit. |

- **Let each line go a metre or so over both edges of the track**, so that nobody who runs on it can miss one, and not so far that it catches who cuts the corner.
- **Put a gate wherever one could cut across**, and the last one well past the middle, or it is shorter to turn round there and come back to the start than to run on.
- **Show where they are**: a `lap_post` (a stick with an ear of brass, that listens to its front; `high`) at each gate, and a `lap_line` of white boards at the start, whose `faces` goes along the track, so that it lies across.
- **The clock stands 3 to 6 m past the line, at the side**, and `faces` who comes in. It is 5 m high and 2.5 m wide, so that one reads it over one's own head.
- **`"far"` of the plot has to be larger than the track**: when the plot goes, so does the lap that runs. The times stay.

The plot tool refuses a track that can't be run, and says why. The small track where it is tried is `data/plots/lap_trial.json`, 78 m round:

```sh
godot scenes/debug/house_look.tscn -- --house lap_trial --at gate      # or --at line, clock, post, across, far; H for the next hour
```

[`tests/test_lap_clock.gd`](../../tests/test_lap_clock.gd) sends the real player round it, and then across.

## The race track

The Headland of Goldthorpe (#506), `data/plots/goldthorpe_headland.json`: a plot without a house, 203 by 126 m, on a day without a race. What stands there is in `tools/plots/plot_track.gd`, and what one jumps over in `tools/plots/plot_jumps.gd`.

- **Nothing is dug for it.** The course lies on the land as it is, which goes up and down by a few metres, and its shape is that of a field whose corners were never square. After the wide bend round the Palings comes the back stretch, then the dip to the left, down into the middle of the field, a hairpin to the right round Yelm's bales, and up and to the left again. Then follow the kink where somebody wouldn't sell, the tight far bend, and two soft bends home. No two bends are alike, and no stretch is straight.
- **One can run it.** The gnome's clock has its line across the course before the stand, and nine ears along it, so that a way straight on over the field, past the dip, is no lap. A lap is about 515 m, some 80 seconds for who runs.
- **The course** is a strip of `sand` in the grass, which is ragged where they cut the bends, with a white rail on the inside and, where people stand, on the outside. In the far bend the rail has been `moved` twice. Where one can't see what comes, a board with a hand says it (`course_board`): LEFT, NOW RIGHT, LEFT, and NEARLY.
- **Eight things lie in the way**, each with its number on a board. Nobody planned them: each was there, or fell there, and the clerk counted it. They are at no even distance from each other, and no two are alike:

  | | What | `tools/plots/plot_jumps.gd` |
  |---|---|---|
  | 1 | The hedge, which is cut lower where Sovereign goes over it | `jump_brush` |
  | 2 | Three painted shafts that came out bent | `jump_shafts` |
  | 3 | An oak that fell on a Thursday | `jump_oak` |
  | 4 | The wash, with a rail before it: behind that one wades | `jump_wash` |
  | 5 | Three of Yelm's bales in the hairpin, to run between | the bales of a field |
  | 6 | The wall, with its gate open | a stone wall and its gate |
  | 7 | Patience, a mound of turf with sand on its top | `jump_mound` |
  | 8 | The empties of fair week | `jump_barrels` |

- **A runner gets over or round each of them without stopping.** Over the shafts one only lifts one's feet, Patience one runs up and down, and the others are lower than a jump. The oak, the bales, the wall and the empties leave room to go by on the course. What is as long as the course is wide stands on the slope in pieces, each on its own ground (`"spans"`), so none of it floats or sinks. Who goes round one outside the rail misses an ear, and has run nothing.
- **The stand** (`race_stand`) is three pieces that don't stand in one line: six benches, the box of the Hall with its own stair, carpet and seven chairs, and five benches that somebody else built. One can go up into all of it. Under the lowest bench is the place of the children of the Row.
  The pillar of the box's roof stands before the seats of everybody else. From the box one sees all of the course, but for what the clock hides, and for that one takes another chair, and some 15 m of the far side behind the Palings' house (#570), where a horse is gone for about a second.
- **The rest of a race day**: a bell with a wire (`finish_bell`), a post (`finish_post`), the board with the odds (`odds_board`, which has the last race in the wet on its front and the dry one on its back), ten stalls (`race_stalls`), the ring, and the crate where the bookmaker's booth stands on the day.
- **What one can find**: brown hands on the wall of a stall, walnut shells, a pipe to the inside of the last bend, the greener grass on the inside, and the holes of the rail.
- **A plot as large as this is drawn in squares** of 48 m, and its rails in lengths of at most 24, so what is behind one or far away isn't drawn. Its skin of ground has coarser cells than that of a garden. The plot tool does both by itself.

[`tests/test_race_track.gd`](../../tests/test_race_track.gd) sends the real player a lap round it, with all its jumps. [`tests/test_race_jumps.gd`](../../tests/test_race_jumps.gd) sends the player over each thing in three places, round it, and on again after running into it, and checks that no short cut round it counts. [`tests/test_race_stand.gd`](../../tests/test_race_stand.gd) goes up into the box and the seats, where it checks that one sees all of the course.

## What it costs

11,000 to 345,000 triangles for a whole plot, and 530,000 for the one of the mansion, with its 902 plants. Most of them are in walls and rows of barrels, with coarser meshes for farther away. All that
is of one kind is one mesh, so a plot takes 10 to 30 draws, and one for each kind of plant in each square of 7 m.
Low things are gone from 62 m on, and what is thinner than a pixel from 34 m: from there it would only flicker.

Merrydew's, the heaviest but for the mansion's, takes 0.7 to 1.1 ms of the graphics card on Medium at 1920 x 1080, and 0.4 to 1.8 ms with the owner's effects at
2560 x 1440 (RTX 5070 laptop, 2026-12-31, with and without the plot, from the gate, the yard and 48 m off).

What lies round the mansion takes 0.4 to 1.7 ms on Medium at 1920 x 1080, and 0.5 to 3.0 ms with the owner's effects at 2560 x 1440 (2027-01-01, from the gate, the front door, the hall and the great kitchen, by day and by night). By night it was
5.9 and 6.7 ms from the gate, because each of the eight fires in the house had all of the plot drawn for its shadows. Since #504 a fire in a house leaves it out ([why](world-building.md#the-shadows-of-lamps-and-fires)), on all plots.
From 190 m off it takes 0.2 ms on Medium and 0.3 ms with the owner's effects, and from 320 m off at most 0.1 ms, which is no more than the turns lay apart.

The museum has 218,000 triangles. It takes 0.2 to 0.5 ms on Medium at 1920 x 1080, from the gate, the middle and 45 m off, and up to 0.9 ms with
the owner's effects at 2560 x 1440, from the gate and the middle (the same laptop and day, on its own field without the town).
In Honeywell it makes 0.1 to 0.35 ms on Medium, where the GPU was not at work all of the time, so that is a rough guide, and from nothing to 0.5 ms with the owner's effects, from the gate, the middle and the path
to it 50 m off, with 140 to 340 more draw calls.

The mill and the walking boat as they are since #583 cost what they did before it. The plot of the mill has 85,000 triangles and takes 170 draw calls, and that of the *Punctual* 105,000 triangles and 90. From 20 to 25 m before each, with and without its plot, the graphics card needs at most 0.1 ms more on Medium at
1920 x 1080 (7 ms for a frame), and as little with the owner's effects at 2560 x 1440 (18.5 ms); the processor 0.05 to 0.1 ms (the laptop with the 8 GB card, 2027-01-02, one turn after another).

Before #583 the *Punctual* had 87,000 triangles and took 50 to 115 draw calls. From the strand, the side of the fishers and the June she takes at most 0.15 ms on Medium at 1920 x 1080, and at most 0.8 ms with the owner's effects at
2560 x 1440, where the turns lay 1 ms apart. Who is on her deck gains 1.2 to 2.6 ms, as she hides what is behind her (the same laptop, 2027-01-01, in Reedby, with and without her).

The gnome's clock and its small track (62,000 triangles) take 0.3 to 0.6 ms on Medium at 1920 x 1080 by day, and 0.7 to 0.8 ms by night, with its two lanterns; with the owner's effects at 2560 x 1440 0.6 to 1.5 ms, and 1.2 to 1.9 ms
by night (the same laptop, 2027-01-01, from the line, the clock and the far side, with and without the plot, on its own field). That is with 210 to 230 more draws, as each of its moving parts is one or more by itself; what lies close before it, such as the plates, casts no shadow for that reason.

The six plots by the brook and at the track (#570) have 8,000 to 202,000 triangles. They were measured with [the whole of Goldthorpe](world-building.md#what-the-towns-cost), not one by one.

The race track has about 320,000 triangles, most of them in the rail, the stand and the ground with its sand (234,000 before its jumps). With it and the town behind it, a frame from before its line takes 7.3 ms on Medium at 1920 x 1080 and 21.1 ms with the owner's effects at 2560 x 1440 (the same laptop, 2027-01-02, #505): less than on the Pound.

## To check one

```sh
godot --headless -s tools/plots/check_plots.gd                        # all; or --only brindle, or --slope 8
RPG_WALK_PLOTS=all godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_plot_walk.gd -gexit
```

The first says what floats, sinks in, stands before a door, in the house, in a fence or in something else, what is too neat, and what each plot
costs, and which place that a plot names lies in the house or its wall (#562): nobody can be sent there. It also says which tree stands in the house or its wall,
and of which one a bough comes into a room (#573); one may grow against a wall. And it says which sign hangs so low before a door that one walks into it (#574). The second sends the real player through every plot, on level land and on a slope, by the gate to every
place that it names, and back, and fails when one gets stuck or the camera is in something. It takes about 16 minutes.

Over a lake the walk keeps to the planks (#561), and where water is on every other way it goes through the house, in by one
outside door and out by another. So each place that such a plot names lies on a deck, and a deck behind the house begins
before its back door: who comes out there straight on would otherwise walk into the lake.

The first knows [decks](#over-the-water) (#560):

- **What stands on a deck is measured against the deck.** A corner of its foot may stick out over the edge, its middle
  may not: that would hang over the water. What is farther off stands in the lake: on a plot without a shore only a
  `lantern_post` may.
- **A deck may lie before a door**, at most a step (0.3 m) higher than its sill. Its rail may not stand there, and a door that
  opens outwards has to go over the planks.
- **A plot with a `lake` is measured over that lake**, as in the scene in which one looks at it, and not on the slope.
- **Two things are in each other** by what they really cover, not by the box round that: a barrel is round.

## Each thing keeps its look

**What stands round a house is approved from the start** (the owner, 2027-01-02, #581). Nobody asks for approval of each thing, and it stays as it is until the owner comments on it, in the chat or with
[F2](playtest-notes.md). So work on one thing leaves all others as they are:

- **Each has its own `dice`** in the plot's file: how it is warped, how large it is, how far it leans and what colour it has come from those, and not from what is built before it. So one can add, move or remove a thing, and
  nothing else changes. One that is moved keeps its look too, but for what bends to where it lies: a path, an edge, a deck, a bed.
- **What is new gets its `dice` when it is done**, and doesn't change by that:

  ```sh
  godot --headless -s tools/plots/check_plots.gd -- --number --only brindle
  ```

  Until then they follow from what it is and where, so it looks otherwise each time it is moved. The check says what has none, and what has those of another.
- **Another look for one thing**: give it another number, from 1,000 to 999,999, or take its `dice` out and have it numbered where it stands now.
- **What stood there before #581** has a list, such as `[12, 7921]`: how far chance had got when it was built in the old way. It can stay. In a patch or a row with a list, a thing that is put among the plants
  changes where the rest of them grow; with a number it only takes the place of some.
- **The common land of a town** works the same (#607): each thing, edge, path, piece of ground, patch and deck in `data/world/towns/<town>.json` has its own `dice`, and what is new gets them when it is done:

  ```sh
  tools/worldgen/town_dice.py --number --only goldthorpe
  ```

  `build_towns.py` says how many have none. The land is built in squares of 44 m, each named by where it is (`goldthorpe_common_-118_61`), so a thing in a square that had nothing renames no other, and one that is
  moved to another square keeps its look. What stood there before #607 has a list with the name that its piece had then: `["goldthorpe_common_3", 12, 7921]`.
- **The streets, the greens and the paths to the gates** are in that land too, made from the layout. They go by their `id`, and nobody writes `dice` for them; those of before #607 have a list, a street one for each piece of it.

**Who changes `tools/plots/`, or a piece in `tools/houses/` that the plots use too, runs the check**, and so does who changes a file of a plot:

```sh
tools/plots/compare_plots.py                  # against where the branch left main; about 2 minutes
tools/plots/compare_plots.py --base HEAD --only brindle
```

It builds all plots and the common land as they were in that commit and as they are now, and names by plot and by kind what has another shape, size, colour, material or stance, what is new and what is gone.
Only moved is no change. **What it lists and the issue didn't ask for is put back, or named in the PR with the reason.** It ends with 1 when it lists something.

- It builds the old plots in a copy of the repo in `~/.cache/rpg-plots/`, which it removes, so no list of looks is kept in the repo.
- It compares on flat land. What the materials and textures themselves look like, the trees and the models of plants are not in it: those are [assets](assets.md), approved as such.
- `plot_looks.gd` writes the looks down. Who changes how it does that raises its `FORMAT`.

## In the world

`PlotBuilder.build(description, house, ground)` in `tools/plots/plot_builder.gd` gives a `Plot`
([`scripts/world/plot.gd`](../../scripts/world/plot.gd)), which stands where its house does and is turned as that is. It
can be kept in a scene of its own.

In a town that is [laid out](towns.md#how-a-town-is-laid-out) (#497), `build_towns.py` has it build each plot on the ground that is there, so it follows
the real slope, and keeps it as `world_build/towns/<id>_plot.scn`. Only what changed is built again. The common land, with its paths, the well
and the trees, is made in the same way in pieces of 44 m: a plot without a house.

- **The museum stands there too** (#498), as one of the `plots` of [Honeywell's file](../../data/world/towns/honeywell.json): `--at honeywell_museum` in the walk.
- **It comes and goes with the player**: [`TownPlot`](../../scripts/world/town_plot.gd) reads it in other threads, from 150 m on, one plot in a frame. What one sees from farther off says so: `far` of the plot, in metres (the *Punctual* and the mansion, 480).
- **No other thread makes what is written there** (#526). A plot keeps its `words` as data, and writes them when it comes into the world, in the main thread: as [`HandWords`](#what-is-written), or as a `Label3D` for what is engraved or printed. Godot's `Label3D` has the main thread draw it as
  soon as anything of it is set, also while it is outside the tree and another thread is still making it. Both then wrote in the same lists, and that gave an error now and then (`p_element->data != this`), or
  a crash. So no scene that another thread makes, a plot or the rooms of a house, may have a `Label3D` in it: `finish_towns.gd` stops when one has.
- **The grass goes by one map of the whole town**, a place every 25 cm ([`TownGrass`](../../scripts/world/town_grass.gd)), because on the map of the ground, with one every
  2 m, a path would be a blur. [`grass_tufts.glsl`](../../scenes/world/grass_tufts.glsl) reads it, for the grass, the flowers and the litter. Two towns that are both within 260 m of the player would need a second one.
