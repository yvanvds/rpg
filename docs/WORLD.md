# The world: Aerendel and the village of Mossbrook

A readable overview of the authored world, for the owner. The data under
[`data/`](../data/) is the source of truth: this page summarises it and must be
kept consistent with it (a GUT test checks that every name and id below exists
in the data). The format is described in
[World building](design/world-building.md#world-data).

## Aerendel

An old realm of deep forests, river valleys and dwarf-delved mountains, where
elves, dwarves, humans and gnomes have long lived side by side. High fantasy
first, steampunk second: steam engines and brass gadgets are new, rare and much
talked about.

Long ago the **Elder Pact** bound the forest spirits, the dryads, to guard the land in
return for respect. Forty years ago the gnome tinkerers of **Gearhaven**
learned to fire their boilers with **ember-crystal**, a glowing stone found
deep under old forests. Digging it out drives the spirits away. That is the
quiet conflict at the heart of the first village: steam against the old magic,
told with both whimsy and sadness.

## The continent

![The continent, with its cities, towns, camps and groves](images/world_overview.jpg)

The whole realm (#245), with the rivers of #303: about 16 × 16 km, with ocean all
round it. The owner approved this map on 2026-12-26. Of its names, people in the game
know the cities and what lies beside them, and those round Mossbrook
([What people know](#what-people-know)). It is laid out in
[`data/world/layout.json`](../data/world/layout.json); how that works is in
[World building](design/world-building.md#the-continent). A second map has
[the name and id of every feature](images/world_features.jpg).

- **The north** is closed off by the **Frostspine**, the high range the dwarves
  delve in, with the cold lake **Frosttarn** at its foot. Two forests lie at its
  ends: the wet **Gloamwood** on the west coast, before the low **Western
  Crags**, and the **Northfirs** in the north-east.
- **The middle** is Mossbrook's country. The **River Moss** comes out of the
  Frostspine, runs south through the **Elderwood** on the **Elder Hills**, and
  passes Mossbrook on its east side. The **Brook Hills** close the valley to the
  south, and the village's road crosses them by the **South Pass**. East of it
  lies **Mirrormere**, the great lake, whose river joins the Moss.
- **Downstream**, the Moss falls through a gorge in the **Gear Hills**,
  where Gearhaven lies. From there on it is a great river that ships can
  sail. It reaches the sea past the **Southwood**, in a delta of four arms
  between the low islands of the **Moss Fens**.
- **The flatlands** are the **Goldmead** in the west, round the shallow lake
  **Reedwater**, and the **Long Acres** in the east.
- **The east** has a second range, the **Ironback**, with the **Eastern Downs**
  before it. In its lee, in the south-east, lies the desert, the **Ochre
  Waste**, with one lake, the **Glasswater**. Round it runs the **Verdigris**,
  the other river for ships, from the Ironback to the south coast.
- **Smaller rivers** run to every coast: the **Rime**, the **Skerry Water** and
  the **Hoarwash** to the north, the **Slate River** to the east, the **Hazel**
  to the west and the **Sedge** to the south-west.
- **Gull Isle** lies off the south coast.

### Cities, towns, camps and groves

They are planned on the map (#381), which the owner approved on 2026-12-26; only
Mossbrook is built, as [a map of its own](#the-map). Each has its people, its land and the
reason why it is there in the layout. How the peoples live is in
[Peoples and settlements](design/peoples-and-settlements.md), and how a town is made in
[Towns and houses](design/towns.md).

| City | People | Why there |
|---|---|---|
| **Gearhaven** | gnomes; some humans, dwarves and goblins | The gorge of the Gear Hills: the fall of the Moss drives its wheels, and ships can come up to its lower end. |
| **Underfrost** | dwarves; some humans and gnomes | Old halls under the Frostspine, along the ore, at the spring of the Frostwater. |
| **Evenbough** | elves; some humans and fairies | The heart of the Gloamwood, with the tallest trees of the continent. |
| **Barleymoot** | humans; some elves, dwarves and gnomes | Where the Barley Water brings the corn of the Long Acres to the Moss. |
| **Copperquay** | humans, dwarves and gnomes; some elves and goblins | The deep harbour at the mouth of the Verdigris, for copper and glass. |
| **Stillmere** | humans and elves; some dwarves, gnomes and fairies | On the shore of Mirrormere and on piles over it, where the roads of the middle meet. |

The towns:

- **The middle**: Mossbrook; Passfoot at the other end of the South Pass; Hazelwick,
  Brookholt and Twowaters; Kilncote and Mossgill north of the Elderwood.
- **Round Mirrormere and the Long Acres**: Coldford, the market below Underfrost;
  Wethercote on the Downs; Stonybridge and Barleyhead under the Ironback; Millbarley
  and Sheafham in the corn.
- **The south**: Cogwater, Withybridge and Withyend round the Gear Hills; Acornby by
  the Southwood; Eelstow in the Fens; Cocklestrand, Baywick and, on Gull Isle, Gullwick.
- **The west**: Fellgate and Gloammouth, the ways into the Gloamwood; Heronby,
  Linnetford and Cragfoot; Honeywell, Reedby, Goldthorpe and Lapwing Green on and
  round the Goldmead; Sedgeford; and on the coast Kelpwick, Samphire, Hazelmouth and
  Sedgemouth.
- **The north**: Tarnhold on Frosttarn; Fellstrand, Hoarhaven, Saltgarth, Skerrymouth
  and Rimemouth on the coast; Larchwick and Burnmouth by the Northfirs.
- **The east**: Tansyfield, Anvilstead, Slatemouth, Washford and Rustwell, beyond the
  Ironback.
- **The south-east**: Copperhithe, where ships must stop on the Verdigris; Gannetby;
  Dustgate, the last wells before the desert, and Sandglass, in it.

Five **goblin tribes** have two or three camps each, and live in one of them: the
Rattlepots and the Crowstones at the Western Crags, the Downjacks on the Eastern
Downs, the Dusthares and the Greenspoons at the edge of the Ochre Waste. **Dryads**
have five groves: the Old Grove above Mossbrook, Hollowheart in the middle of the
Elderwood, Rainmother in the Gloamwood, the Lantern Oaks in the Southwood and the
Winter Mothers in the Northfirs. **Fairies** have nine small ones, from Heron Ring in
the Moss Fens to Snow Cup, high in the Frostspine.

### The people of the towns

A town starts from who lives there, so its people are made up first. They are nowhere in the
game yet; of their towns Honeywell, Reedby and the middle of Goldthorpe are built, and stand empty. Each town has a page of its own:

- [Honeywell](towns/honeywell.md) (#491): two makers of mead, brother and sister, who speak only to
  their bees; the best beekeeper, who is the poorest; a cooper with two doors; a house that is not
  an inn; and a museum of every beehive that was ever a bad idea. **It is built** (#497): the road comes in
  between poplars and hedges, bends round a green with a well and a tally house full of pigeonholes, and goes down
  to a ford. All 13 houses can be entered, with their gardens and yards. The museum (#498) lies in a field behind the Thrupps'.
- [Reedby](towns/reedby.md) (#499): fishers and reed cutters, who need each other's half of the lake;
  a thatcher who hears everything; a pike that grew after it was caught; and the *Punctual*, a boat
  that was to walk three years ago, with the gnomes who are still building it.
  **It is built** (#500): grey clay, black tar and thick reed on the shore, and from the landing the Planks
  go out over the shallows to five houses on piles and one on a brass leg. All 20 houses can be entered, though a tall
  one only looks in at the gnomes'. The *Punctual* (#501) stands on the shore in the east,
  a hull on legs as high as a roof. One can climb to her deck and into her cabin, and now and then she lets off steam, and one leg stamps.
- [Goldthorpe](towns/goldthorpe.md) (#502): nearly all the wheat belongs to one family, whose mansion has a small old
  farmhouse in the middle that they would rather nobody noticed; the saddler, the smith, the baker and the two horse
  doctors do well by it; and in the Row live the people who mow. There is a race track, where everybody cheats but the
  bookmaker. Most of the small farms are gone, and nobody tells how that went. **Its wheat is there** (#503): past the
  river, on the road from Reedby, the hedges stop, and it goes on to the sea. Here and there stands a bit of old hedge
  in it, and a gate that is shut with nothing on either side. **Of the town the middle is built** (#505): the north road comes
  in past the windmill and the good yellow houses, and opens on the Pound, where the horse fair is held, with the inn, the smithy, the
  bakery, the saddler and the grain dealer round it. Along the east road and the lane behind it are the trades (#569): a wheelwright with more wheels than walls, a horse doctor whose yard is a path that goes
  round, a mason in the only straight house of the town, the school, and gnomes with three clocks that don't agree. Over the brook lies the Headland with its race track, where anybody can run a lap against the clock (#506), and the
  Hall looks down on it. The Hall and 28 houses can be entered. In the west, downwind of a threshing floor, begins the Row (#571), where the reapers live: low houses of what there was, with a chimney of barrels on the alehouse, a porch in the
  colours of the Hall, a roof of four layers of straw, and a key by a door that it doesn't fit. At its far end (#579) is the
  stable of the plough horses, each stall with a name over it; then a house of clay by the hole that it was dug from, and a very small one that leans on an elder. By the brook the rat-catcher lives in the bank, and over it, in the only
  hedge for a kilometre, is the last farm.

### The Complete Museum of the Beehive

In a field at the edge of Honeywell stand sixteen hives, and one place that is kept for the seventeenth. Euphemia Thrupp worked at the
patent office in Gearhaven, where she refused inventors. She was right each time, and it began to weigh on her. So when she went home she took
the refused hives along, and built them, for somebody should at least have tried. They stand in the order of how sure the inventor
was. The first four are real, and older than any patent. Then come one with stairs, one with a stove, one with a door for each bee,
one that flew, and one that nobody has seen. Visitors pay an egg or an opinion. Number 14 is for bees three times as large, which don't exist; something lives in it. All of the labels are in
[Honeywell](towns/honeywell.md#the-museum) (#498).

## Factions

| Faction | In short | Wants |
|---|---|---|
| The Honourable Guild of Tinkerers | Gnome-founded inventors' guild from Gearhaven; patents and steam. | A steam pump in every village, a patent on every pump, one day a rail line to Gearhaven. |
| The Ironvein Mining Company | Dwarf-run company mining ember-crystal, now pushed by city investors. | A crystal mine at the edge of the Elderwood, with the council's permission if possible. |
| The Wardens of the Green | A dwindling order of hedge-wardens who keep the Elder Pact. | Keep the Elderwood whole and stop the last spirits from leaving. |

## Mossbrook

A small farming village on a slow river at the edge of the Elderwood. The
village council meets in the tavern and must soon **vote on whether to allow a
crystal mine** at the forest edge. Everyone has a stake in that vote.

| Place id | Name | What is there |
|---|---|---|
| `square` | the village square | Cobbled heart of the village, notice board. |
| `well` | the old well | Mossy well once blessed by a water spirit. |
| `tavern` | The Tipsy Kettle | Marta's tavern and inn; the council meets in the back room. |
| `smithy` | Brannoc's smithy | Stone smithy with a new chimney and a steam bellows. |
| `workshop` | Fizzwick's workshop | Cluttered workshop with a steam-powered weather vane. |
| `crafting_bench` | the crafting bench | Shared workbench beside the workshop, open to anyone. |
| `herb_garden` | Elowen's herb garden | Walled garden and cottage; the wind chimes have gone silent. |
| `forest_edge` | the forest edge | Standing stones, glowcap mushrooms, survey stakes; the path to the old grove. |

## What people know

Each NPC knows only the lore in its own scopes
([Knowledge and events](design/knowledge.md#knowledge-scopes)). The scopes are in
[`data/lore/scopes.json`](../data/lore/scopes.json), the entries in
[`data/lore/entries/`](../data/lore/entries/).

| Scope | Kind | Entries | Held by |
|---|---|---|---|
| `mossbrook` | place | the village and its places above, the Elderwood (`elderwood`) | all four: common |
| `aerendel` | place | the six cities, with their peoples and places (`cities`); how the peoples live, goblins, dryads and fairies among them (`peoples`); dust falls, ember rain and quiet snow, and why people think they come (`strange_weather`) | all four: common |
| `elderwood` | place | `elderwood`, the Elder Pact (`elder_pact`), the forest spirits, who are the dryads (`forest_spirits`), the old grove (`old_grove`) | Elowen: common |
| `gearhaven` | place | Gearhaven (`gearhaven`), the gnome city of steam, two days' walk down the river | Fizzwick: common; the others: rumour |
| `smithing` | trade | `tempering`, `iron_and_steel` | Brannoc: deep |
| `mining` | trade | ember-crystal (`ember_crystal`) | Brannoc: common |
| `herbalism` | trade | herbal remedies (`remedies`), `glowcaps` | Elowen: deep |
| `tinkering` | trade | `steam_boilers`, `clockwork`, `ember_crystal` | Fizzwick: deep |
| `council` | rank | the village council (`council`) and how it decides | Marta, Fizzwick: common |

## The map

The map ([`scenes/world/village.tscn`](../scenes/world/village.tscn)) lays the
village out along one road running north. You arrive from the south, at the
village **entrance** between two fences; behind you a rockslide has closed the
road through the hills. The road runs north past fields and a windmill to the
cobbled **square** (`square`) with the old **well** (`well`) and a market. The
Tipsy Kettle (`tavern`) stands on the west side of the square and Brannoc's
**smithy** (`smithy`), with its anvil outside, on the east side. South-east of
the square, a lane leads to Fizzwick's **workshop** (`workshop`), with the
shared **crafting bench** (`crafting_bench`) beside it. From the square the
forest path runs north through the meadows, past Elowen's cottage and fenced
**herb garden** (`herb_garden`), to the **forest edge** (`forest_edge`): a
clearing with a ring of standing stones, a warden's campfire and a line of
survey stakes, where the path enters the Elderwood and is blocked by a fallen
tree. The slow river runs along the east side; wooded hills close the valley
all round.

## People

**Fizzwick Brassbottom** (`fizzwick`): gnome, 63, tinkerer and council member, Guild of
Tinkerers.
The whimsical inventor. Quick-talking, proud, calls everyone "my dear
sprocket", feuds by letter over the self-winding spoon. Wants his weather vane
to stop pointing at the tavern, a guild medal, and a smokeless boiler that would
prove steam and spirits can get along. *Secrets:* the spoon was really his late
apprentice's invention; he buys ember-crystal from Brannoc off the books.
Morning in the workshop, afternoon at the crafting bench, evening in the tavern.

**Brannoc Ironvein** (`brannoc`): dwarf, 148, blacksmith, Ironvein Company.
Gruff, practical, believes the village dies without new trade. Wants the
council to approve the mine, and wants to know who keeps pulling up his survey
stakes. *Secrets:* the richest vein lies under the old grove, the spirits'
heart, and he left it off the council's map; the Company may dig without the
vote anyway. Smithy in the morning, forest edge in the afternoon, tavern in the
evening.

**Elowen Thistlewood** (`elowen`): elf, 312, hedge-warden and herbalist,
Wardens of the Green. The grounded "industry versus old magic" story. Calm,
watchful, grieving the spirits who have left. Wants to stop the mine and find
someone she trusts to carry an offering to the old grove. *Secrets:* she is the
one pulling up the survey stakes; her life is bound to the grove, and she will
fade if it dies. Herb garden by day, forest edge in the afternoon and at night.

**Marta Hollyhock** (`marta`): human, 47, tavern keeper and council member, no
faction. Warm, shrewd, the village's gossip. **Quest giver**: she needs three
glowcap mushrooms from the forest edge for her harvest stew (reward: a meal, a
room, and gossip). *Secrets:* the tavern is deep in debt, she knows Brannoc is
buying the council's drinks, and she has half-promised the Company her vote
without telling Elowen. Tavern most of the day, the well in the afternoon.

### The burning bush

**The Burning Bush** (`burning_bush`,
[`data/voices/burning_bush.json`](../data/voices/burning_bush.json)): a thorn bush, 411, in
everlasting flames, on a rise in the Ochre Waste between Hare Wells and Long
Shadow. Travellers call the place The Fire That Was Left On, which it finds an
insult. It is no spirit, no god and no mage speaking from afar: the bush itself is
conscious, and proud of it. Mortals burn up so quickly.

*What it tells*: the Great Kindling. The greatest mages of the realm burned nine
nights of spells on that rise, to kindle one mind that would outlast every king,
and the forest that stood there drew back out of respect. The number of mages
differs each time.

*What happened*: a tired travelling mage, Wendel Tarbuck, hated getting up at night
to put wood on. He muttered a spell over the nearest thorn bush, slept, made his tea
on it in the morning, said "bit smoky", and walked on. He never knew that it had
woken up, and it has never heard another word from its maker. It tells this only to
someone it has come to trust.

It has stood by the caravan ways for four centuries: it has seen much, heard more,
since people talk freely when they think that only a fire is listening, and gets the
rest wrong with great certainty (the sea is a well that somebody forgot to cover).
Its sore spot is that it can't go anywhere. Whoever points that out, or walks off
while it speaks, has won, and it knows. Who stays or comes back matters more to it
than it will admit. How it behaves is in
[NPCs](design/npcs.md#the-burning-bush).

### The Nearly Garden

**Hesper Dillwater**, a human mage, and **Odo Wrenlock**, a gnome tinkerer of the
Honourable Guild, wanted to grow what every traveller needs: a light, a roof, a
sign, water, tea. For eleven years they tried it out behind low walls by the Brook
Hills, out of sight of the road, so that nobody would see it before it was finished. He built,
she grew, and both wrote on the labels. They never agreed on whose name
came first on the gate, so it has two plates, nor on anything else but that it was the other's
fault. One day each of them left, sure that the other would stay to clear up.

Others bred better ones since, and those stand by the roads. The garden
(`nearly_garden` in [`data/world/wonders.json`](../data/world/wonders.json)) is
still there, and still does everything the wrong way
([what stands in it](design/nature.md#the-nearly-garden)). One thing came out just
as they meant it: a bed that weeds itself. They looked at it, saw that nothing
happened, and wrote on its label that it does nothing. It was the only thing they ever both signed.
Nobody in the game tells of them yet.

## The law

The village council keeps the law in Mossbrook: **Marta** and **Fizzwick**, who
meet in the back room of The Tipsy Kettle. Killing, extortion, theft and threats
are crimes. The council would rather see a thing made good than a person ruined:
it may let a matter rest, have the player watched, summon them, or have them give
back what they took or pay a fine, in oak branches, for there is no coin in the
valley. Who is summoned is heard by both of them, at the Kettle. At worst it
forbids all trade with them, or banishes them. There is always a way back: either
of the two lifts a trade ban for a penance, some useful task, and the banished can
get theirs from **Elowen**, at the forest edge. How it works is in
[Crime and the law](design/law.md#the-law).

## Materials and goods

Fifteen materials ([`data/items/materials.json`](../data/items/materials.json)),
tiers 1 (common) to 3 (rare). Most can be gathered round the village; they grow
back every day.

| Material | Tier | Where |
|---|---|---|
| Oak branch, River reed, River clay, Flint | 1 | The meadows and woods' edges, the east riverbank, the rockslide in the south pass. |
| Glowcap, Glowmoss, Owl feather, Spider silk | 2 | The forest edge: glowcaps in the ring of standing stones, glowmoss by the fallen tree and the clearing, owl feathers by the warden's campfire, spider silk at the Elderwood's edge. |
| Ember shard | 3 | One splinter of ember-crystal, behind Brannoc's survey stakes. |
| Dried herbs, Copper pipe | 1 | Not gathered: Elowen and Fizzwick carry them. |
| Iron ingot, Brass cog | 2 | Not gathered: Brannoc's and Fizzwick's stock. |
| Glimmerdust | 3 | In the forests of the continent, for a while during and after a [dust fall](design/sky-and-weather.md#magical-weather). |
| Spirit amber | 3 | Not to be found yet: the wardens never sell it. |

The villagers' goods ([`data/items/items.json`](../data/items/items.json)):
Elowen's healing salves and spirit charm, Brannoc's horseshoes, and Marta's
glowcap stew, ale and bread. NPCs can give what they carry when asked
(`give_item`). Some of their goods lie out in the open and can be stolen: an iron
sword, horseshoes and ingots on the rack by Brannoc's smithy, and bread, ale and
stew on the shelf by the tavern.

## Tensions

- **The vote.** Brannoc counts on Marta's vote; Elowen trusts Marta to vote
  against the mine; Marta has half-promised it to the Company.
- **The stakes.** Brannoc suspects Elowen of pulling up his survey stakes; she
  is, and he is hiding what the survey found under the grove.
- **The crystal.** Fizzwick wants Elowen's blessing for a smokeless boiler,
  while secretly buying the crystal whose mining would destroy her grove.
- **Small debts.** Fizzwick owes Marta a bar tab and a fixed kettle.

Marta (human), Elowen (elf), Brannoc (dwarf) and Fizzwick (gnome) are on the player's base
body (`body` in each sheet: their race, slider values, colours and worn
gear, written together with their `appearance`): Marta is sturdy, in a
homespun tunic and her red headscarf; Elowen tall and slender, in a
moss-green warden's jerkin, with her leaf-carved staff held upright in her
hand (`weapon` slot, #70); Brannoc short and broad, in a scorched smith's
jerkin, with his smith's hammer in his hand. Marta carries no weapon. What
their `appearance` names that the base body cannot show yet stays in the
text only: hair (and Brannoc's braided grey beard), Brannoc's apron, and
Elowen's long hooded cloak. Fizzwick is small even for a gnome, and round, with wild
white hair, a smith's jerkin for his leather apron, and no goggles yet.
