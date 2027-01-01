# The nature of the continent

What grows and lies on [the continent](world-building.md#the-continent), and where: the trees, bushes, flowers and other plants, the
rocks, and what else one finds. How a tree is made is in [Trees and foliage](trees-and-foliage.md); the ground itself, its grass and what lies
on the beaches are in [World building](world-building.md#the-grounds-regions).

**Decided with the owner on 2026-12-27 (#405)**, the rules and the lists. Where another issue adds something, it is named.
Nearly all of it is still to be made.

## The rules

- **Autumn is the season of the game, and it is only a colour palette for the trees**, because it gives a logical variety of colours. Less
  natural colours are mixed in. It is not a theme: no NPC talks about it because of this, and fields, dryads and other plants don't follow it.
- **Colour doesn't mark magic.** Leaves of any colour are normal here, so the special trees stand out by glow, shape and size.
- **Within a forest colours change in drifts**: neighbours are often alike, with the odd tree out. About one tree in ten has an unnatural
  colour, in the Gloamwood many more. How it is done is in [Leaf colours](trees-and-foliage.md#leaf-colours) (#406).
- **Flowers and other plants are chosen for colour and variety**, real or invented, whatever the season. Most invented ones are not special.
- **Each region has its own handful** of flowers and plants, not all of them everywhere. Which ones is
  [below](#the-open-land) (#416).
- **A forest has parts, each with a character of its own** (#424). When the first plants followed one rule in the whole Elderwood, the owner found on
  2026-12-27 that "it looks totally random, making the entire forest look the same". What is missing in a part matters as much as what grows there.
  The parts of the Elderwood are [below](#the-parts-of-the-elderwood).
- **Every other forest and region gets parts too**, each with a character of its own (the owner, 2026-12-27, after a walk through those of the Elderwood). What is
  proposed for each is in the comments on its issue: [#410](https://github.com/yvanvds/rpg/issues/410#issuecomment-8131916311), [#411](https://github.com/yvanvds/rpg/issues/411#issuecomment-8131916608), [#412](https://github.com/yvanvds/rpg/issues/412#issuecomment-8131916973), [#413](https://github.com/yvanvds/rpg/issues/413#issuecomment-8131917291), [#414](https://github.com/yvanvds/rpg/issues/414#issuecomment-8131917661), [#415](https://github.com/yvanvds/rpg/issues/415#issuecomment-8131917971), [#416](https://github.com/yvanvds/rpg/issues/416#issuecomment-8131918292).
- **Each forest has its own density.** The Elderwood is among the dense ones, and is approved as it is; others are more open.
- **No two shores are alike either** (#418): a water has stretches of some 85 m, each with a character of its own. Here is a wall of reed, there islands of it, bulrushes in clumps, a bay with
  lilies, a bank of irises or starmallow, or open water. Reedwater and the Moss Fens are overgrown, Mirrormere is mostly open, and Frosttarn is nearly bare. Which water has which is in
  [The water plants](world-building.md#the-water-plants).
- **A forest has [glades](world-building.md#the-glades)** (#423): open places with grass and flowers, not very many, and different from each other, so that each is a
  place one remembers. Which kinds there are goes by the part.

## The state of a kind

Every kind in the lists has a state:

- **planned**, with the issue that makes it;
- **made**, with how: the tool and the data, or the source of the scan. The issue that makes a kind changes its state here, in the same change.
  "Made" says that the asset exists, not that it stands on the continent: the issue that places it adds that.

The issues, roughly in the order in which they are done:

| Issue | What it brings |
|---|---|
| #406 | leaf colours that vary, in drifts |
| #407 | the trees of the Elderwood |
| #408 | the placing of trees, first in one piece of the Elderwood |
| #409 | its living undergrowth |
| #400 | dead wood, stumps and boulders on the ground |
| #410 | the rare trees of the Elderwood, and the Brookwood |
| #411 | the Northfirs |
| #412 | the Gloamwood |
| #413 | the Southwood |
| #414 | trees outside the forests |
| #415 | the plants of the Ochre Waste |
| #416 | flowers and bushes of the open land |
| #417 | rocks |
| #418 | water plants |
| #419 | mushrooms, crystals and ice |
| #426 | hollow trees |

The issues #410 to #414 waited for the first piece of the Elderwood (#408, #409, #400), which the owner has approved.

## The forests

Which trees each has, and in which colours. The colours are data, in [`leaf_palettes.json`](../../data/world/leaf_palettes.json): each forest's are tuned by eye. The forests are those of [the layout](world-building.md#the-layout-spec).

| Forest | Mostly | Among them | Rare | Main colours | Less natural ones | State |
|---|---|---|---|---|---|---|
| Elderwood | oak, beech | birch, hazel, rowan | emberroot, palewood, striderwood, gatetree, dewlight | gold, copper, some green | crimson, plum | **made** (#408): oak, beech, birch and hazel, with young ones, bushes and flowers below them (#409), in [parts](#the-parts-of-the-elderwood) (#424); rowan, and [rarely](#how-common-the-special-trees-are) emberroot and palewood (#410) |
| Brookwood | beech, hazel | oak, birch | huge old trees with a name, twistwood, cogwood | lemon yellow, fresh green, straw (#439) | pale rose | **made** (#410), in [parts](#the-parts-of-the-brookwood); its colours are tuned by eye too |
| Gloamwood | giants, alder | duskleaf, willow | bellwillow | deep green, teal | blue, violet | **made** (#412), in [parts](#the-parts-of-the-gloamwood); its colours are tuned by eye too |
| Northfirs | fir, larch | pine, birch, rowan | wintermother | dark fir green, golden larches | ice-blue firs | **made** (#411), in [parts](#the-parts-of-the-northfirs); its colours are tuned by eye too |
| Southwood | oak | pine, beech | lantern oak | russet, olive | wine red, magenta | **made** (#413), in [parts](#the-parts-of-the-southwood); its colours are tuned by eye too |

### The parts of the Elderwood

**Decided with the owner on 2026-12-27, and made in #424.** One walks through several of them in ten minutes. How they work, and the map, is in
[The parts of a forest](world-building.md#the-parts-of-a-forest); their settings are in [`forests.json`](../../data/world/forests.json).

| Part | Trees | Below them | Where | Share |
|---|---|---|---|---|
| Beech halls | tall beeches, wide apart, dark | almost bare: fallen leaves, some duskbell | north slopes | 23 % |
| Fern oakwood | old oaks with ivy | ferns up to the waist, hardly any flowers | gentle, somewhat damp ground | 21 % |
| Bluebell wood | lighter: oak and birch | one blue carpet, little else | level, drier ground | 14 % |
| Hazel thicket | hazel, few large trees | dense and narrow, with primroses | towards the edges, and round Hazelwick | 13 % |
| Birch heights | birches | grass and foxgloves, very light | ridges and knolls | 12 % |
| Wet hollows | sparse: broad oaks and birches | nettles, large ferns, elder, moss | along brooks, in damp hollows | 8 % |
| Bramble wilderness | young trees | bramble with nettles between it: one has to find a way through | here and there, away from the roads | 5 % |
| The ancient heart | huge old broad oaks | moss and ferns, quiet | by hand: round Hollowheart and the Old Grove | 3 % |

**Its glades** (#423) follow the parts. The beech halls have small gaps where an old tree fell; the oakwood and the bluebell wood lawns, some with one broad old oak in the
middle; the birch heights dry, grassy knolls with foxgloves; the wet hollows damp glades and those along a brook; and the ancient heart a few still ones, each with a hollow
oak. Here and there lies a meadow of some 100 m. How they work is in [The glades](world-building.md#the-glades).

**Its dead wood and boulders** (#400) follow the parts too: many fallen trunks in the bramble wilderness, mossy boulders in the wet hollows and the ancient heart, a few of them as large as a small house, white birch snags on the heights, stumps in the hazel thicket, roots over the
ground and hardly anything else in the beech halls, and a fallen tree in each gap that one left. How they work is in [Dead wood and boulders](world-building.md#dead-wood-and-boulders).

**Its hollow trees** (#426) stand in every part, the closest together in the ancient heart: hollow beeches in the beech halls, oaks with a high or a low opening, trunks that are split in two, and broken, dead ones that are open to the sky, those most
of all on the birch heights. Something small lies in a few of them. How they work is in [Hollow trees](world-building.md#hollow-trees).

### The parts of the Brookwood

**Made in #410**, as a proposal that the owner still has to walk through. It is a wood that people use: light, with much grass below, and long views between the trees, so clearly less dense than the
Elderwood. Who comes out of the one into the other sees lemon yellow and fresh green instead of gold and copper.

**One look should tell which of the two woods one stands in** (#439). In the first version the owner found their trees too much alike: the same beeches, and the same range from yellow to orange. Now:

- **The Elderwood is old, dark and heavy**: crooked, forked and leaning oaks, some dead at the top, and thick beeches, with moss up their trunks. Its colours, its density and its parts are as they were approved.
- **The Brookwood is light and slender**: beeches with smooth, pale trunks without moss, bare up to their high crowns, single or two on one foot. Its colours stay clear of the Elderwood's: no gold, no orange and no red but a pale rose.
- **Neighbours differ in shape** in both: the common trees have [two to four shapes each](trees-and-foliage.md#shapes-of-the-same-kind), and a tree has seldom the shape of the one beside it.

![The parts of the Brookwood](../images/brookwood_parts.jpg)

| Part | Trees | Below them | Where | Share |
|---|---|---|---|---|
| Coppice | hazel cut in turns, in rows, a patch of each age together, with a few tall oaks left standing | grass, primroses and bluebells, stacks of cordwood | level ground by the road | 22 % |
| Felled ground | stumps, a tree here and there that was spared, young birches that come back | grass, foxgloves, brambles | here and there | 13 % |
| Beech slopes | grey trunks, wide apart | fallen leaves, hardly anything else but a mossy boulder here and there | the steep north side, and the valleys | 26 % |
| Oak pasture | broad oaks, very far apart, and hawthorns | short, grazed grass with lady's lanterns | the level top, and the south | 21 % |
| Heather edge | birches | heather and gorse, stones | the edge towards the open Brook Hills | 17 % |
| Thimble Dell | birches round one glade | foxgloves as high as a man | by hand | 1 % |

**Its glades**: Thimble Dell; the hearths where charcoal burners and cordwood cutters work, bare and with stacks; hay glades; and lawns along the brooks. Sawn stumps, logs and stacks of cordwood tell that it is used.

**Round Hazelwick** stands a coppice of its own, some 25 ha in the open, with a few oaks. It is a small wood that is not in the layout ([`area`](world-building.md#rare-trees)).

### The parts of the Northfirs

**Made in #411**, as a proposal that the owner still has to walk through. It is darker, colder and quieter than the Elderwood: hardly a flower, the light far away between bare trunks, and then
suddenly a golden slope. Larchwick and the foot of the Frostspine lie at its edge.

![The parts of the Northfirs](../images/northfirs_parts.jpg)

| Part | Trees | Below them | Where | Share |
|---|---|---|---|---|
| Dark firs | tall firs, their trunks close together and bare up to the crowns, almost no light | needles and moss, mossy boulders, hardly a plant | north slopes, deep in the wood | 27 % |
| Larch slopes | golden larches, wide apart, a fir here and there | grass, ferns, primroses | south slopes | 17 % |
| High firs | firs in small groups, larches | juniper, heather, boulders, bare rock; it thins out up to the tree line | the foot of the mountains | 13 % |
| Pine heath | pines with red trunks, far apart | heather and juniper | level, dry ground at the edges | 12 % |
| Windfall | few that still stand, and many that fell, lean or broke | young firs, foxgloves, ferns; hard to cross | here and there, away from the roads | 10 % |
| Birch bog | small birches and dead pines | wet moss, dark pools | level, wet ground | 10 % |
| Felled ground | stumps, a tree here and there that was spared, young firs that come back | grass and foxgloves, stacks of trunks | round Larchwick, by hand | 9 % |
| The Winter Mothers | nine huge, blue-white firs, with room round them | grass, lady's lanterns, duskbells | the grove, by hand | 1 % |

**Its glades**: the grove; gaps that a storm made; still floors of moss among the dark firs; lawns under the larches; dark pools in the bog; and the yards of the woodcutters, with their stacks.

**The Winter Mothers** each have a name (`--at winter_mother_eldest`): the Eldest in the middle, and round her Hush, Rime, Twain, Lantern, Skirts, Lean, Barrow and the Youngest. Two other trees have one: the King's Mast, a larch that
was marked for a ship three times, and Old Crookback, a pine by a dark pool in the bog.

**Firs in the mountains**: on the slopes of the Frostspine and the Ironback single firs and small groups stand from some 170 m up to the tree line, at some 420 m, a few larches, pines and junipers with them (17,000 in all). None in the open
hills elsewhere. **The other forests keep the ground of leaves** where the map would have fir wood in them (#406 to #410), so no firs stand there.

### The parts of the Gloamwood

**Made in #412**, as a proposal that the owner still has to walk through. It is wet and still, and the most fantastic of the forests: trees of 40 to 60 m, whose roots are walls that one walks between, and blue and violet leaves below them.
Few trunks, but a closed roof high up. Fellgate, Gloammouth and Evenbough lie in it, each in [land that its people cleared](world-building.md#the-land-round-a-settlement) in their own way (#442).

![The parts of the Gloamwood](../images/gloamwood_parts.jpg)

| Part | Trees | Below them | Where | Share |
|---|---|---|---|---|
| Giants' halls | giants, 30 to 50 m apart, some hollow, some with vines; one sees far between them | moss and grass, a few ferns, duskbells, mossy boulders, the boughs that they dropped | level ground, deep in the wood | 35 % |
| Duskleaf wood | blue and violet duskleaves, close together under a broken roof, a giant here and there | bluebells and young ferns | slopes to the south, ridges | 25 % |
| Fern sea | giants, somewhat farther apart | giant ferns, over one's head | slopes to the north, damp hollows | 20 % |
| Alder swamp | alders and willows with hanging moss | pools of black water, dark wet moss with tussocks, fallen alders | level, wet ground, along the Gloam and the brooks | 19 % |
| The Rainmother | the oldest giants, with much room round them | grass, duskbells, lady's lanterns | the grove, by hand | 2 % |
| Fallen giants | a giant that fell, on which one can walk | light, foxgloves, young giants and duskleaves that come up | six places, by hand; they are [glades](world-building.md#the-glades) | under 1 % |

**Its other glades**: wells of light in the halls, blue lawns among the duskleaves, and black pools in the swamp, 17 of the 20 with [real water](world-building.md#the-small-lakes) (#436).

**Its trees with a name**: the Rainmother herself (`--at rainmother_eldest`), and round her the Rain's Daughter, the Grey Widow and the Listener; the Chime Mother, the widest bellwillow, by a pool near Evenbough; and the Old Blue Man, a duskleaf.

**On the crags in the west the wood stays low** (#472): from about 125 to 185 m up its giants give way to young ones and duskleaves of 8 to 14 m, a few together. Giants of 55 to 78 m stood up there before, and from the Moss vale they made that mountain look small and near.

**Evenbough has great trees between its houses** (#442), which are still to come; there the wood is light, with grass below it.

**The large and the glowing mushrooms** (#419) stand at the foot of the giants, on the fallen giants, by the black pools and round the Rainmother's glade. Nowhere else does one meet so much that glows ([where and how many](world-building.md#mushrooms-crystals-and-ice)).

### The parts of the Ochre Waste

**Made in #415**, as a proposal that the owner still has to walk through. A desert is no forest, but it has [parts](world-building.md#the-ochre-waste) in the same way, and most of them are nearly empty: what is absent tells them apart. One sees far, so
what stands there is a shape against the sky long before one can say what it is.

![The parts of the Ochre Waste](../images/ochre_waste_parts.jpg)

| Part | What stands there | Below it | Where | Share |
|---|---|---|---|---|
| Open dunes | nothing: hardly a bush or a skull | sand | the rises, and between all the others | 34 % |
| Cactus gardens | tall columns, clusters of organ cactus, paddles and barrels | dry bushes and grass | level sand | 15 % |
| Stony flats | nothing above the knee, but for a coil cactus now and then | barrels, cushions in flower, sunthread, stones | level, stony ground | 14 % |
| Green banks | date palms | grass and orange flowers | round the Glasswater and along the Wadi, by hand | 11 % |
| Bone plain | termite mounds, now and then as high as a house, ribs, skulls, and dead trees | cracked ground, and hardly anything that lives | the levellest ground, in hollows | 10 % |
| Thorn scrub | thorn trees with flat crowns, far apart | thorn bushes and much dry grass, on brown earth | the east, and pieces elsewhere | 9 % |
| Glassthorn groves | glassthorns in groups, dark with amber edges, and bright when the sun is behind them | dry grass, sunthread | level sand | 7 % |

**Its glades** are small oases: the Wadi Garden, full of flowers all year, with palms among its tents, and four seeps, a ring of palms and grass in the middle of nothing.

**Its water** (#443): each town and camp of the desert lies by an [oasis](world-building.md#the-small-lakes), which is why it is there: a pool with reeds, date palms and flowers, and green ground that ends within 25 m. Five more lie wild between the dunes. At the edge of each pool of a settlement is [a small garden](world-building.md#the-gardens-by-the-water) (#450, approved).
One sees the palms of some from afar; others lie in a dip, and one has to find them.

### The parts of the Southwood

**Made in #413**, as a proposal that the owner still has to walk through. It is warm and sunny, the most open of the forests, almost a park: one sees far, and walks from tree to tree over grass. Autumn is only in the colours of its trees.
Acornby lies at its east edge.

![The parts of the Southwood](../images/southwood_parts.jpg)

| Part | Trees | Below them | Where | Share |
|---|---|---|---|---|
| Oak park | broad oaks, far apart, with hawthorns | short grass, which the pigs of Acornby keep so, and daisies | level land, round Acornby | 33 % |
| Flower meadows | a few oaks and young trees | grass, bluewick, daisies and yarrow | level land and slopes to the south, away from the deep wood | 24 % |
| Beech hollow | beeches, close together | shade, leaves, ferns and primroses | along the brooks, slopes to the north | 19 % |
| Wine wood | oaks and beeches in wine red, plum and magenta, close together | dark, reddish ground, a few foxgloves | deep in the wood | 14 % |
| Pine shore | pines, some like umbrellas, some bent by the wind; gorse and juniper | sand, dry grass and lavender | by the sea | 9 % |
| The Lantern Oaks | the oldest oaks, with moss that glows, and much room round them | grass, duskbells, a few ferns | the grove, by hand | 2 % |

**Its [glades](world-building.md#the-glades)**: fields of flowers, hollows of sand by the sea, lawns by the brooks and in the wine wood, and rings of oaks that grew from the acorns of one; and the lawn in the middle of the grove.

**The Lantern Oaks** glow at night, most where the moss is thick: their boughs hang full of it, their crowns are lit from within, and the grass at their feet is green in that light. One sees it from some 300 m, so one finds the grove by it. By day it is only green moss.

**Mushrooms and crystals** are few, but for the beech hollow, and each part has [its own](world-building.md#mushrooms-crystals-and-ice): sun crystal by the sea, violet caps in the wine wood, glowcaps at the feet of the lantern oaks. The lawn in the middle of the grove stays empty.

**Its trees with a name**: the First Lamp (`--at first_lamp`), hollow, in the middle of the grove, and by it the Lamplighter and the Kneeling Oak; the Swineherd, the widest oak near Acornby; the Vintner, in the wine wood; and the Old Pilot, a pine on the shore.

### How common the special trees are

The owner found on 2026-12-28 that special trees should be more common than one in a forest. This table holds for every forest (#411 to #414 too):

| How common | Which | How often one meets one |
|---|---|---|
| Uncommon | hollow trees, a huge old oak or fir, a rowan full of berries, a duskleaf as wide as an oak | one every few minutes |
| Rare | emberroot, palewood, striderwood, gatetree, dewlight, twistwood, cogwood, bellwillow, lantern oak | in small groups, a few in half an hour of walking, near where they belong. Palewoods are fewer, each group in [a dead clearing of its own](world-building.md#the-forsaken-places) that one sees from afar (#454) |
| Unique | a tree with a name or a story | a handful in a whole forest, put there by hand |

Each kind has two or three shapes, so that one doesn't meet the same tree again. How they get their places is in [Rare trees](world-building.md#rare-trees).

## The open land

Each region of the open land has flowers and bushes of its own, and is laid out in [parts](world-building.md#the-meadows) of some hundreds of metres, as the forests are (#416): the owner asked on 2026-12-27 for variety
within a region too, "a meadow blue with one flower, a slope of gorse, a stretch of plain grass". In each part one or two kinds dominate, most kinds are missing from most parts, and the largest part of each region is grass with next to nothing in it. The land decides where a part lies. What each has is data, in
[`meadows.json`](../../data/world/meadows.json); all of it is **made** and **placed** (approved by the owner on 2026-12-28).

| Region | Mostly plain | Its flowers | Its bushes | Rare, or by hand |
|---|---|---|---|---|
| The Goldmead | grass, single poppies | poppy fields with cornflowers; clover with daisies; buttercups where it is damp | lanes with hedges of hawthorn, wild rose and bramble | **Poppy Ring**: a ring of poppies round a lawn of daisies |
| The Brook Hills | low grass | heather (ling) on the ridges; scabious | slopes of gorse to the south; bramble and elder in the hollows, with foxgloves | |
| The Moss vale | grass, some daisies | bluewick meadows; lawns of daisies; starmallow and buttercups in wet meadows | banks of wild roses | a dell of moonberries |
| The Long Acres | grass, single cornflowers | cornflowers with some poppies; yarrow with thistles; sunthread where it is dry | lanes with hedges | |
| The north vale | grass, single lupins | lupins; thistles; blue flags in the marsh | juniper on the slopes | |
| The Eastern Downs | turf that sheep keep short | scabious; low clover with sunthread to the south; thistles | juniper and hawthorn in the combes | |
| The Frostspine | bare slopes | crocuses; heather | low juniper | **Snow Cup**: snowbells through the snow |
| The north coast | windy grass | asters; heather; blue flags where it is wet | low juniper | |
| The western crags | poor grass | heather high up; starmallow and buttercups in the wet meadows; foxgloves with bramble | gorse at the foot | |
| The Gear Hills | grass, some yarrow | yarrow with scabious; thistles; heather on the tops | thickets of wild rose and bramble | dells of moonberries |
| The sedge land | grass, some clover | bluewick with daisies; tansy with clover; blue flags by the brooks | brambles and hawthorn; some lanes with hedges | |
| The dry south | dry grass, some sunthread | lavender; sunthread with thistles | juniper | |
| The east coast | grass, some tansy | tansy; lupins; asters | banks of wild roses | dells of moonberries; **Tansyfield**: tansy all round the village |
| The Ironback | bare slopes | asters on the ledges; heather | gorse | |
| The Moss Fens | plain fen | buttercups; starmallow | | islands of moonberries |
| The cold shore, in the north | bare | thrift; asters with foamcups | low gorse on the cliffs | |
| The warm shore, in the south | bare | foamcups; lavender with thrift | low roses on the dunes | **the Foam Garden**: thrift and foamcups |

**Pennybright** grows beside the roads of most regions, whatever the part. **The small flowers of the grass** have the colours of their part too.

### The trees of the open land

The owner said on 2026-12-28 that the land outside the woods has "a few trees, but rarely groups of them. A row of trees next to a road, just a small mini forest, ... it would add more variation." So each region has trees of its own too (#414), in
[parts](world-building.md#the-trees-of-the-open-land) that lie in other places than those of its flowers. The plains stay open: the first part of each region, about half of it, is nearly bare, and all others are far more open than a forest.
Most kinds are missing from most parts. What each has is data, in [`groves.json`](../../data/world/groves.json); all of it is **made** and **placed** (approved).

| Region | Nearly bare | Its other parts |
|---|---|---|
| The Goldmead | open fields | **poplar fields**: rows of poplars along the roads and the edges of fields; **spinneys** of oak and hazel, with single oaks; **brooks** with pollard willows |
| The Brook Hills | bare hills | clumps of **beeches on the tops**; **copses** of hazel, oak, birch and cherry; **brooks** lined with alders |
| The Moss vale | lawns | **copses**; **cherry lanes**: cherries along the roads; a **willow mead** by the water; **birches** on the rises |
| The Long Acres | most of it, and all round Tinkle Copse | single, wide **oaks**; **wind belts** of poplars; a few **spinneys** in the hollows |
| The north vale | pasture | **birch land**; **outliers of the Northfirs**, fir and larch; **alders** along the sikes |
| The Eastern Downs | open down | **thorns on the knolls**; **rings of beeches** high up; **woods in the combes** |
| The Frostspine | bare slopes | **islands of firs**; **rowans on the ledges** |
| The north coast | windy grass | **bent birches**; **pines**; **alders** along the sikes |
| The western crags | poor grass | **rowans on the crags**; **oaks in the dens**; **pines on the tops** |
| The Gear Hills | open hills | **orchards** on the slopes to the south; **hazel woods**; **beeches on the tops**; **lanes with poplars**; now and then a [cogwood](#invented-trees), alone by a road |
| The sedge land | open sedge | **orchards** of apples and cherries; **rows of willows** along water and fields, with beds of osiers; **spinneys** |
| The dry south | dry grass | **umbrella pines**; **pastures** with wide oaks |
| The east coast | open coast | **copses**; **bent pines** by the sea; **brooks** with alders and willows; **the banks of the Verdigris**, with its copper-green trees |
| The Ironback | bare slopes | **pines** and **rowans** on the ledges; **parasol trees** on the southern slopes, where the Ochre Waste begins |
| The Moss Fens | open fen | **bellwillows**; **alders** |
| The cold shore | bare | **pines and birches bent by the wind** |
| The warm shore | bare | **umbrella pines**; **bent pines** |

- **Near a forest** the small woods are of its kinds: firs and larches round the Northfirs, oaks and beeches round the Elderwood, duskleaves round the Gloamwood.
- **By hand** are Tinkle Copse, slender beeches and birches that are the only trees in the middle of the Long Acres, and the bent birches of Skerry Lights.
- **On the ways up into the mountains** stand [windharps](world-building.md#the-windharps-on-the-passes) (#457), the only trees there are in the snow.
- **Along the main roads near the cities and towns** stand [lamp trees](#trees-that-mages-made) (#458), between the trees that were there.
- **Round the towns** are orchards, most at Withyend, and beds of osiers at Withybridge.

## Trees

### Ordinary trees

| Tree | Where | State |
|---|---|---|
| Oak: a sapling, young, broad, old and hollow | Elderwood, Southwood, Brookwood | **made** (#92, #407) and **placed** in the Elderwood (#408, below), with `tools/generate_trees.gd` from `oak_young`, `oak`, `oak_tall`, `oak_broad` and `oak_hollow` in `data/trees/`; leaves from the scan LeafSet016. All approved, the hollow one last (2026-12-27). Seven [more shapes](trees-and-foliage.md#shapes-of-the-same-kind) (#439, approved). In the open land in spinneys, along roads, in groups and alone on the downs (#414). `oak_hollow_low`, `oak_hollow_split` and `oak_hollow_broken` are more [hollow ones](world-building.md#hollow-trees) (#426, approved). `oak_sapling`, to walk through, is **made** and **placed** too (#409, approved). `oak_spreading`, wide and low, for the open land of the Southwood (#413, approved) |
| Beech | Elderwood, Brookwood, Southwood | **made** (#407, approved) and **placed** there too, in the same way: `beech_young`, `beech_tall`, `beech_old`; leaves and bark from scans. `beech_hollow` is a hollow one (#426, approved). `beech_sapling` as the oak's (#409, approved). In the Southwood since #413. Nine [more shapes](trees-and-foliage.md#shapes-of-the-same-kind), four dark ones for the Elderwood and five pale ones for the Brookwood (#439, approved). In the open land in clumps and rings on the tops (#414) |
| Birch | wood edges, the north coast (Skerry Lights), high ground; among the trees of the Elderwood, the Brookwood and the Northfirs | **made** (#407, approved) and **placed** in the three forests, in the Northfirs small ones in the bog, mostly on the heights and in the light parts, in the same way: `birch_young`, `birch`, `birch_old`; leaves and bark from scans. `birch_sapling` as the oak's (#409, approved). `birch_twin` and `birch_leaning` are [more shapes](trees-and-foliage.md#shapes-of-the-same-kind) (#439, approved). In the open land in groves and rows, and at Skerry Lights and on the north coast `birch_windbent`, bent by the wind (#414, approved) |
| Hazel | Hazelwick; under other trees in the Elderwood and the Brookwood | **made** (#407, approved) and **placed** there too, in groups, in the same way: `hazel_young`, `hazel`, `hazel_old`; leaves and bark from scans. **Cut as coppice**, in rows round Hazelwick and in the Brookwood (#410, approved): `stool_cut`, `stool_young` and `stool_grown`, one, three and seven years after the axe |
| Alder | the Gloamwood; along brooks and rivers, and in the Moss Fens | **made** and **placed** in the swamp of the Gloamwood (#412, approved), with `tools/generate_trees.gd` from `alder_young`, `alder` and `alder_stems`, with several trunks; leaves from the scan LeafSet014, in the willow's bark, darker. In the open land since #414 |
| Willow | the same; beds of osiers at Withybridge | the same (#412, approved): `willow` and `willow_old`, whose twigs hang down; leaves from LeafSet013, bark from bark_willow_02. For the open land, in the same way, `willow_pollard`, cut at a man's height each few years, in rows along brooks and fields, and `osier`, a bush of long, straight rods (#414, approved) |
| Fir | Northfirs, mountains | **made** and **placed** there (#411, approved), with `tools/generate_trees.gd` from `fir_sapling`, `fir_young`, `fir` (branches down to the ground), `fir_tall` (a bare trunk, for the closed wood), `fir_old` and `fir_leaning`, which the wind half pushed over; `fir_hollow` and `fir_hollow_broken` are [hollow ones](trees-and-foliage.md#hollow-trees). [Sprays of needles](trees-and-foliage.md#needles) from the twigs of the scan fir_tree_01, bark from Bark014 |
| Larch, golden | Northfirs, on slopes to the south; a few in the mountains | the same: `larch_young`, `larch`, `larch_old`; the tufts of needles are drawn in code |
| Pine | Northfirs, on dry ground; in the mountains a few; on the coast of the Southwood, and on other coasts and hills | the same: `pine_young`, `pine`, `pine_old`, and `pine_dead` and `pine_dead_low`, bare and grey, for the bog; needles from the twigs of the scan pine_tree_01, bark from pine_bark. For the coast `pine_umbrella` and `pine_windbent`, of the same (#413, approved), which stand on the other coasts and in the dry south too (#414) |
| Rowan, with red berries | hills, crags, Elderwood, Brookwood, Northfirs | **made** and **placed** in the three forests (#410, #411, approved), at their edges, by glades and boulders and on the heights, with `tools/generate_trees.gd` from `rowan` (one trunk), `rowan_stems` (several) and `rowan_old`; compound leaves and berries from the scan LeafSet013. In the open land on crags and ledges, in groups and rows (#414) |
| Poplar | rows along roads and fields | **made** and **placed** in the Goldmead, the Long Acres, the Gear Hills and the sedge land (#414, approved), with `tools/generate_trees.gd` from `poplar`, `poplar_tall` and `poplar_young`: a column whose branches go up along the trunk; leaves from the scan LeafSet004, in the willow's bark, paler |
| Apple, cherry | the orchards of Withyend and of other villages; cherry lanes in the Moss vale | **made** and **placed** (#414, approved), in the same way: `apple` and `apple_old`, full of apples, in the oak's bark, and `cherry` and `cherry_low`, in gold and red, with the last cherries; leaves from LeafSet015, the cherry's bark from the scan Sakura Bark |
| Pear | one, alone in the wheat of [Goldthorpe](world-building.md#open-wheat) | **made** and **placed** there (#564, draft), in the same way: `pear_old`; leaves from LeafSet004, bark from Bark001. By [`farmland.json`](../../data/world/farmland.json), not with the trees |
| Thorn tree, date palm | Ochre Waste, the Glasswater | **made** and **placed** there (#415, approved), with `tools/generate_wonders.gd` from the shapes of `tools/desert_shapes.gd`: `thorn_tree_a`, `thorn_tree_b` and `thorn_bush_a`, with leaflets of the scan LeafSet013; `date_palm_a`, `date_palm_b` (leaning) and `date_palm_c` (a young clump), with drawn fronds and the bark of the scan Palm Tree Bark. They are placed by [`wonders.json`](../../data/world/wonders.json), not with the trees |

**Placed** means that [`tools/worldgen/build_trees.py`](../../tools/worldgen/build_trees.py) puts them on the continent, by
[`data/world/forests.json`](../../data/world/forests.json); how, is in [The trees](world-building.md#the-trees).

### Invented trees

| Tree | What it is | Where | State |
|---|---|---|---|
| Gloamwood giant | 40 to 60 m, buttress roots one can walk between, deep blue-green leaves, silver below | Gloamwood; in Evenbough planned | **made** and **placed** (#412, approved), with `tools/generate_trees.gd` from `giant_sapling`, `giant_young`, `giant` (52 m), `giant_broad` (44 m) and `giant_old` (62 m), and `giant_vines` with vines; `giant_hollow` and `giant_hollow_broken` are [hollow ones](trees-and-foliage.md#hollow-trees). [How](trees-and-foliage.md#the-trees-of-the-gloamwood) |
| Duskleaf | smaller, below the giants; blue leaves that turn violet | Gloamwood | **made** and **placed** (#412, approved), in the same way: `duskleaf_sapling`, `duskleaf_young`, `duskleaf`, `duskleaf_forked` and `duskleaf_old`; leaves from the scan LeafSet004, bark from Bark005 |
| Lantern oak | an old oak with glowing moss in its bark | Lantern Oaks; in the rest of the Southwood rare | **made** and **placed** (#413, approved), 63 in the grove and in nine small groups elsewhere, with `tools/generate_trees.gd` from `lantern_oak`, `lantern_oak_low` and `lantern_oak_hollow`, a [hollow one](world-building.md#hollow-trees): leaves of the oak, bark from the scan jolcham_oak_bark_01, in whose furrows [the moss](trees-and-foliage.md#the-trees-of-the-southwood) glows |
| Emberroot | black, cracked bark with a dull orange glow deep in it, copper-red leaves; grows above ember-crystal | Elderwood, rare | **made** and **placed** along the veins below the wood (#410, approved), with `tools/generate_trees.gd` from `emberroot`, `emberroot_twin` and `emberroot_low`: bark from the scan Bark001, whose cracks [glow](trees-and-foliage.md#the-rare-trees), and leaves from LeafSet030 |
| Palewood | bone-white, broken and leafless: what remains where the spirits have left | Elderwood, rare | **made** and **placed** near the diggings (#410, approved): `palewood`, `palewood_split`, `palewood_low` and `palewood_tall`; bare wood from the scan Rough Wood. Since #454 each group has [a dead clearing of its own](world-building.md#the-forsaken-places), away from the birches |
| Striderwood | an old, heavy tree, 13 to 17 m, that stands high on four to six arching, mossy roots, as if it is about to walk off; one walks under it upright, among ferns | Elderwood, rare: the oldest and dampest parts, on nearly level ground, alone or two that go the same way | **made** and **placed** (#455, approved), with `tools/generate_trees.gd` from `striderwood`, `striderwood_long` and `striderwood_low`, with `strider_fern` below it: leaves of the oak, bark of the lantern oak without its light, and [legs](trees-and-foliage.md#the-trees-that-arent-of-this-earth) |
| Gatetree | two trunks, some 4 m apart, that grew together into one arch and one crown; at night a faint shimmer along the inside, which one sees only from near by | Elderwood, rare: over the ways into the glades, with rows of old stones before and behind it | **made** and **placed** (#455, approved), in the same way, from `gatetree`, `gatetree_high` and `gatetree_low`: bark and leaves of the beech |
| Dewlight | a small, fine tree, 4 to 6 m, full of drops that catch the light by day and glow after dark, pale and cool; they light the ground a little | Elderwood, rare: by brooks and in wet hollows, two to five together | **made** and **placed** (#455, approved), in the same way, from `dewlight`, `dewlight_twin` and `dewlight_low`: bark of the hazel, leaves of the birch, and [drops](trees-and-foliage.md#the-trees-that-arent-of-this-earth) |
| Twistwood | a trunk wound like a corkscrew, 8 to 12 m, with a small crown; all turn the same way, but one | Brookwood, rare: in groups of three to seven, where there is light | **made** and **placed** (#456, approved), with `tools/generate_trees.gd` from `twistwood`, `twistwood_tall`, `twistwood_low` and, for the one that turns the other way, `twistwood_contrary`: a [coil](trees-and-foliage.md#the-trees-that-arent-of-this-earth), bark of the hazel, leaves of the hazel |
| Cogwood | a broad tree that grew round an old machine: brass wheels, a shaft and pipes stick out of the bark, which closed round them in thick lips, and verdigris runs down from them. The machines are the first ones of the tinkerers of Gearhaven, from long before there was ember-crystal, driven by water and coal; they left them where they broke down. They do nothing any more | Gear Hills, rare: alone in the open, beside a road, most of them by the gorge of the Moss; a few in the Brookwood | **made** and **placed** (#456, approved), in the same way, from `cogwood`, with a large wheel high up, `cogwood_boiler`, with a boiler between its roots, and `cogwood_frame`, which took a whole frame off the ground: [a machine](trees-and-foliage.md#the-trees-that-arent-of-this-earth), leaves of the oak |
| Windharp | a bare, flat tree of 4 to 7 m, spread like a fan across the wind; pale grey, smooth wood with rows of holes and slits that the wind wore into it, through which one sees the sky | the passes, the level places and the two summits of the Frostspine and the Ironback | **made** and **placed** (#457, approved), alone or by two, with `tools/generate_trees.gd` from `windharp`, `windharp_low` and `windharp_twin`: [a shape of their own](trees-and-foliage.md#the-windharp), and the bare wood of the palewood. [Where they stand](world-building.md#the-windharps-on-the-passes); Old Wintersong, on the Frosthorn, has a name (`--at old_wintersong`). They make no sound yet: it is planned that the wind plays on them, as with the bellwillow |
| Wintermother | a huge, blue-white fir with branches down to the ground | the Winter Mothers, Northfirs | **made** and **placed** in the grove (#411, approved), nine of them, with `tools/generate_trees.gd` from `wintermother` (47 m), `wintermother_broad` and `wintermother_twin`, with two tops: the needles and the bark of the fir, larger and in colours of their own |
| Bellwillow | hanging seed pods that chime in the wind | Moss Fens, Gloamwood (rare); fairy groves planned | **made** and **placed** in the Gloamwood (#412, approved), some 40 groups of two to four, by pools and damp ground: `bellwillow`, `bellwillow_broad` and `bellwillow_low`; the willow's twigs in silver, with pale blue pods that glow a little. They make no sound yet. In the Moss Fens in small woods and along the water (#414) |
| Glassthorn | a desert tree with translucent, amber thorns that light up against the sun | Ochre Waste | **made** and **placed** in groves of its own (#415, approved), in code, in the same way: `glassthorn_a`, `glassthorn_b` and `glassthorn_c`; bark of the fir |
| Verdigris tree | copper-green bark and leaves | along the Verdigris | **made** and **placed** on its banks (#414, approved), with `tools/generate_trees.gd` from `verdigris`, `verdigris_leaning` and `verdigris_young`: [bark like old copper](trees-and-foliage.md#the-trees-of-the-open-land) from the scan Bark003, leaves from LeafSet014 |
| Parasol tree | flat, stacked layers of rose-coloured leaves | the lee side of the Ironback | **made** and **placed** on its southern slopes (#414, approved), in the same way, from `parasol`, `parasol_low` and `parasol_young`: a crown in [storeys](trees-and-foliage.md#the-trees-of-the-open-land); leaves from LeafSet030 |

### Trees that mages made

The invented trees above grew by themselves, however strange they are. These did not: mages bred them for a use, and people plant them where they are of use. So one finds them near people, in rows and at even distances, and not in the wild, but for the ones that keep people away; and each looks like
what it is for. How they are made is in [Trees and foliage](trees-and-foliage.md#the-trees-that-mages-made).

| Tree | What it is, and what it is for | Where | State |
|---|---|---|---|
| Lamp tree | slim and straight, 5 to 6 m, with hardly a leaf; its few branches close round one glowing knot at the top. A warm, steady light on the road from dusk to dawn; by day a pale, smooth knot with a trace of light. Not all came out well: here and there one is dead and dark, one leans, and one has grown wild | along the main roads near the cities and towns, before their gates, where roads meet, and at bridges and fords; farther out they stand wider apart, and then there are none. Not along tracks and paths | **made** and **placed** (#458, approved), with `tools/generate_trees.gd` from `lamptree`, `lamptree_tall`, `lamptree_leaning`, `lamptree_wild` and `lamptree_dead`: bark and leaves of the beech. [Where they stand](world-building.md#the-lamp-trees) |
| Water tree | it brings up water from deep below: a tight, smooth trunk like a barrel, with a small crown of thick leaves, 4 to 6 m high in all. Tinkerers of the Guild put a **brass tap** in it: bands round the trunk, a pipe, a wheel, a gauge, and below it a bucket or a trough, with a wet spot and a little green. Some have been mended for as long as anyone knows, and one that somebody found has no tap yet | by the roads and tracks through the Ochre Waste, where the next water is far, and in the gardens of three settlements there; the one without a tap stands alone | made and placed by hand (#459, approved). One can't drink there yet |
| The burning bush | a low thorn bush in flames, with green leaves among them, that never burns up. A mage only wanted a campfire that never goes out | one, `burning_bush`, The Fire That Was Left On: on a rise in the Ochre Waste, away from the roads, but one sees it from them at night | made and placed (#459, approved). [It talks](npcs.md#the-burning-bush) (#462) |
| Guard tree | thick and knotted, 7 to 9 m, with hardly a leaf; three or four long, heavy limbs end in clubs of wood, like fists. A mage who wanted to be left alone bred it to keep people away from something, and it no longer knows from what, or from whom. The ground is beaten bare as far as it reaches, with torn turf, broken limbs and now and then a skull or a dented shield. Who comes near wakes it: it turns to them, lifts a limb, and brings it down on or beside them, never without that warning. It goes back to sleep when they leave | thirteen, only where something is worth guarding: a glade, an old grove, a named tree, the Giant's Door, which has two. Never on a road or in the only way | **made** and **placed** by hand (#460, approved), [three shapes that move](trees-and-foliage.md#the-guard-trees). [Where they stand](world-building.md#the-guard-trees). A blow does nothing yet to who is under it (#461), and they make no sound |
| Bridge willow | two old willows on opposite banks, whose roots a mage wove into a footbridge: a floor of thick flattened roots, worn smooth and pale where people walk and mossy beside that, thinner roots as a rail on both sides, and twigs that hang down round it. In the cold north and high up, where no willow would grow, they are birches | nine, on paths and tracks, where a ford was deep, steep or awkward: over the Icicle Beck below Tarnhold and elsewhere ([where](world-building.md#the-bridge-willows)). Each has its own shape; at one, by Lid Rock, the two trees did not agree where to come out, and it has a kink in the middle | **made** and **placed** (#464, approved): the bridges, each for its place, with `tools/generate_root_bridges.gd`; their trees with `tools/generate_trees.gd` from `bridge_willow`, `bridge_willow_split`, `bridge_birch` and `bridge_birch_low`, with the bark and leaves of the willows and birches |
| Signpost tree | small and sturdy, some 5 m high, with a few leaves at the top; its few bare branches point along the roads, and each carries a name, grown dark into a flat, smooth piece of its wood. It tells one the way to the nearest city, town or camp along each road. One of them, old and stubborn, still points to a village that is gone | sixty, one at each fork where three roads meet or more | **made** and **placed** (#463, approved), [three shapes and the stubborn one](trees-and-foliage.md#the-trees-by-the-roads). [Where they stand and what they say](world-building.md#the-trees-by-the-roads) |
| Umbrella tree | a slim, smooth trunk of 5 to 6 m with a brass collar, round which broad leaves hang folded like a closed umbrella. When it rains it opens them, one after another, to a wide roof below which it is dry; a while after the rain it folds them again. Bred by a mage for who has to wait by a road | ten places by the roads, twelve trees, some way from the next house | **made** and **placed** by hand (#463, approved), [three shapes that move](trees-and-foliage.md#the-trees-by-the-roads). [Where they stand](world-building.md#the-trees-by-the-roads). At seven of the places there is a [resting place](#plants-of-the-resting-places) beside them |

### Plants of the resting places

By the roads, far from the next inn, are **resting places**: a ring of trodden ground, a log, a few stumps or a flat stone to sit on, the ash of an old fire, and one or two of these plants, which mages bred and tinkerers added brass to. Each solves something that travellers put up with for too long.
There are sixteen, no two alike, seven of them beside an umbrella tree ([where](world-building.md#the-resting-places)).

| Plant | What it is, and what it is for | State |
|---|---|---|
| Bed bush | a large, round, silvery bush of about 4 m, with a hollow in the middle that fits a person, lined with moss and pale down. It breathes, slowly. Who steps in is closed in a little; who steps out is let go, now and then a moment late, as if it was not quite done. It never holds anybody: one walks out on every side | **made** and **placed** by hand (#465, approved), [three shapes](trees-and-foliage.md#the-resting-places). Sleeping in it comes later |
| Kettle gourd | a gourd as large as a barrel, still on its vine, that hangs in a frame of brass over a bowl of ember crystals. It has a spout, a tap and a dented cup on a chain, and it always boils: it steams, and now and then its lid rattles. At night its embers glow. One can also be made to boil over, as one in [the Nearly Garden](#the-nearly-garden) has for years | the same, three shapes, one of them mended. Drinking tea from it comes later |
| Weathervane thistle | a thistle as high as a person, with a brass bell on an arm. Its head turns with the wind and bows for a gale. Before it rains or snows it closes, and then the bell rings: about half a minute before the first drops, so one can still look for a roof | the same, three shapes. It goes by the real [weather](sky-and-weather.md) and [wind](wind.md). The bell swings, but makes no sound yet: that is planned |

### The Nearly Garden

Not all that mages bred came out as they meant it. **The Nearly Garden** (#466), by the Brook Hills, off the roads, is where one of them and a tinkerer tried things out for eleven years ([their story](../WORLD.md#the-nearly-garden)): beds in rows, low walls, a gate that hangs open, half a glasshouse, and brass labels
on which both had the last word. It is overgrown now, and all of it still works, the wrong way. Who knows the plants above sees what is wrong with each; who can read, reads it too. There is one such garden, and one finds it by oneself: no road leads there, and no sign tells of it. **Made** and **placed** by hand (#466, approved):
[how](trees-and-foliage.md#the-nearly-garden) and [where](world-building.md#the-nearly-garden).

| What stands there | What it does |
|---|---|
| A lamp tree | it shines at noon and is dark at night. Somebody hung a lantern on it |
| An umbrella tree | it opens when it is dry, and folds as soon as it rains |
| A signpost tree | of its five branches, three point at the gate, a few steps away, and two bend round and point at the tree |
| A water tree | its tap blows bubbles |
| A kettle gourd | it boiled over years ago and has not stopped; what ran down has grown into a crust of lime |
| The hedge that trims itself | three pieces, gone wild. It has cut itself into animals that nobody has ever seen, a swan with a snail's house, a hare with antlers, a hound with two heads; at two of them clockwork shears still swing round, look, and snip |
| A bed that weeds itself | nothing: it is the one that came out well. Between the wild beds it lies with tidy rows and not a weed, and its label says that it does nothing and was given up |

## Bushes

| Bush | State |
|---|---|
| Bramble | **made** (#409, approved) and **placed** in the Elderwood, nearly all in the bramble wilderness, with `tools/generate_trees.gd` from `bramble` and `bramble_large`; blackberries among leaves from the scan LeafSet001. In the open land too, in hollows and hedges (#416, approved) |
| Hawthorn | the same: `hawthorn`, with red haws; leaves from LeafSet016. In the open land single ones, and in **hedges** along the roads of the Goldmead, the Long Acres and the sedge land (#416, approved) |
| Elder | the same: `elder`, with black umbels, mostly where it is damp; leaves from LeafSet001. In damp places of the open land too (#416, approved) |
| Berry bushes | **made** (#333, draft) with `tools/generate_trees.gd` from `berry_bush`: red berries in strings, as redcurrants, among leaves from the scan LeafSet014. It stands in two gardens of Honeywell; one cannot gather from it yet. The bramble, the elder and the hawthorn have berries to look at (#409) |
| Gorse, heather | **made** and **placed** on the heather edge of the Brookwood (#410, approved), the heather on the pine heath of the Northfirs too (#411), with `tools/generate_trees.gd` from `gorse`, `gorse_low` and `heather`; leaves from the scans LeafSet019 and LeafSet002, with yellow and purple flowers. In the open land on slopes and ridges (#416, approved), the heather among `ling`, a low one of `tools/generate_plants.gd` that makes a whole moor purple |
| Wild roses | **made** and **placed** on banks, in thickets, hedges and dunes (#416, approved), with `tools/generate_trees.gd` from `wild_rose` and `wild_rose_low`; leaves from the scan LeafSet001, with open pink flowers |
| Juniper | **made** and **placed** in the Northfirs, most on the pine heath and high up, and in the mountains (#411, approved), with `tools/generate_trees.gd` from `juniper`, upright, and `juniper_low`; needles from the scan fir_tree_01, with blue berries. In the open land too, most on slopes and in the dry south (#416, approved) |
| Desert scrub | **made** and **placed** in the Ochre Waste (#415, approved): `scrub_a` and `scrub_b`, from the scan Wild Rooibos Bush, and tufts of dry grass, `dry_grass_a`, drawn |
| **Moonberry**, invented: pale berries that glow at night | **made** and **placed** in a few dells of the Moss vale, the Gear Hills, the east coast and the Moss Fens (#416, approved), with `tools/generate_trees.gd` from `moonberry`; leaves from the scan LeafSet015. It is the only plant of the open land that glows |

## Cacti

All in the Ochre Waste.

| Cactus | State |
|---|---|
| Tall columns with arms | **made** and **placed** (#415, approved), in code, as [all of them](trees-and-foliage.md#cacti-and-other-plants-of-the-desert): `column_a`, `column_b` and `column_c`, most in the cactus gardens |
| Barrels | the same: `barrel_a` and `barrel_b`, most on the stony flats |
| Paddle cacti with red fruit | the same: `paddle_a` and `paddle_b`, in the cactus gardens |
| Low cushions covered in flowers | the same: `cushion_a` and `cushion_b`, on the stony flats |
| **Coil cactus**, invented: grows in a spiral | the same: `coil_a` winds up round nothing, `coil_b` rolls itself up as a young fern; on the stony flats, not often |
| **Organ cactus**, invented: blue-grey clusters of pipes | the same: `organ_a` and `organ_b`, in the cactus gardens |

## Flowers

[The grass](world-building.md#the-grass) has small flowers of its own, in six colours; how many and which goes by [the part of the open land](#the-open-land) (#416). They are none of the kinds below.

Those of the open land are built and drawn in code by `tools/generate_plants.gd`, each with a shape of its own, and are placed by [the meadows](world-building.md#the-meadows).

### Real flowers

| Flower | Places already decided | State |
|---|---|---|
| Poppies | Poppy Ring | **made** and **placed** there, and in fields of the Goldmead and the Long Acres (#416, approved): `poppy` |
| Bluebells | | **made** (#409, approved) and **placed** in the Elderwood, as the carpet of the bluebell wood: `bluebell` of `tools/generate_plants.gd` |
| Primroses | | the same, in glades: `primrose`; leaves from the scan LeafSet020 |
| Foxgloves | as high as a man in Thimble Dell | the same, where it is light: `foxglove`, up to 1.6 m; leaves from LeafSet003. In the open land in a few banks and hollows (#416). In Thimble Dell they are half as large again, so that many are as high as a man (#410) |
| Irises | banks | **made** (#418, approved) and **placed** by slow water and in the Moss Fens: `yellow_iris` and `blue_iris` of `tools/generate_water_plants.gd`. On damp meadows `blue_flag`, a lower one (#416, approved) |
| Gazanias | the Wadi Garden, the Glasswater | **made** and **placed** there (#415, approved): `gazania_a` of `tools/generate_wonders.gd`, from the scan Flower Gazania |
| Tansy | Tansyfield | **made** and **placed** round it, along the east coast and in the sedge land (#416, approved): `tansy` |
| Thrift | the Foam Garden | **made** and **placed** there, along the cold shore and high up (#416, approved): `thrift`. That it glows after a storm, as the layout says, is not made |
| Daisies, yarrow, lavender | the Southwood: daisies on short grass, yarrow in the meadows, lavender on the shore | **made** and **placed** there (#413, approved): `daisy`, `yarrow` and `lavender` of `tools/generate_plants.gd`, drawn in code. In the open land daisies and yarrow in many regions, lavender in the dry south and on the warm shore (#416, approved) |
| Cornflowers, buttercups, lupins, thistles, asters, crocuses, scabious | | **made** and **placed**, each in [some regions](#the-open-land) (#416, approved): `cornflower`, `buttercup`, `lupin`, `thistle`, `aster`, `crocus`, `scabious` |
| Clover | the Goldmead, by Honeywell | the same, in the north vale, on the Downs and in the sedge land too (#416, approved): `clover` |

### Invented flowers

None of them is special.

| Flower | What it is | Where | State |
|---|---|---|---|
| Bluewick | upright blue spikes | meadows | **made** and **placed** in the flower meadows of the Southwood (#413, approved): `bluewick` of `tools/generate_plants.gd`. In the open land in the Moss vale, the Gear Hills and the sedge land (#416, approved) |
| Pennybright | small copper discs | along roads | **made** and **placed** beside the roads of eight regions (#416, approved): `pennybright` of `tools/generate_plants.gd` |
| Lady's lantern | hanging orange bells | wood edges | **made** (#409, approved) and **placed** in the Elderwood: `ladys_lantern` of `tools/generate_plants.gd` |
| Starmallow | large, pale pink stars | damp ground | **made** (#418, approved) and **placed** by slow water and in the Moss Fens: `starmallow` of `tools/generate_water_plants.gd`; leaves from the scan LeafSet017. On damp land away from water `starmallow_damp` of `tools/generate_plants.gd` (#416, approved) |
| Duskbell | dark purple | deep shade | **made** (#409, approved) and **placed** in the Elderwood: `duskbell` of `tools/generate_plants.gd` |
| Foamcup | white and turquoise | coast | **made** and **placed** along the warm shore, and in the Foam Garden (#416, approved): `foamcup` of `tools/generate_plants.gd` |
| Sunthread | thin yellow tufts | dry plains, desert | **made** and **placed** in the Ochre Waste (#415, approved): `sunthread_a` of `tools/generate_wonders.gd`, drawn. On the dry plains `sunthread` of `tools/generate_plants.gd` (#416, approved) |

## Other plants

| Plant | Where | State |
|---|---|---|
| Ferns | woods, more where it is damp | **made** (#409, approved) and **placed** in the Elderwood: `fern` and `fern_young` of `tools/generate_plants.gd`, from the scan fern_02 |
| Nettles | woods, where it is light and damp | the same: `nettle`, from the scan nettle_plant |
| Ivy | on trunks in the woods, in patches | **made** (#409, approved) and **placed** in the Elderwood: `oak_tall_ivy`, `oak_broad_ivy`, `beech_tall_ivy` and `beech_old_ivy` in `data/trees/`; leaves from LeafSet017 |
| Reeds, bulrushes | the shallows of Reedwater, the Moss Fens and other slow water | **made** (#418, approved) and **placed**: `reed`, up to some 3 m, and `bulrush` of `tools/generate_water_plants.gd` |
| Water lilies | still water | **made** (#418, approved) and **placed**: `water_lily`, white to pink, and `yellow_water_lily` of `tools/generate_water_plants.gd` |
| **Giant fern**, invented | Gloamwood | **made** and **placed** (#412, approved), as a tree without branches, with `tools/generate_trees.gd` from `giant_fern_young`, `giant_fern` (to over one's head) and `giant_fern_tall`, on a trunk; fronds from the scan fern_02 |
| **Snowbell**, invented: flowers through the snow | Frostspine, Snow Cup | **made** and **placed** at Snow Cup (#416, approved): `snowbell` of `tools/generate_plants.gd` |
| **Emberwort**, invented: a low, dark tuft with buds that glow | at the foot of [emberroots](#invented-trees), so near ember-crystal | **made** and **placed** (#410, approved), with `tools/generate_trees.gd` from `emberwort`; leaves from LeafSet013 |

## Rocks

In families by region, each from a stone of a hand to the size of a house (#417). How they are made is in [Trees and foliage](trees-and-foliage.md#rocks), and how they are placed in
[The rocks](world-building.md#the-rocks). "Scan" is a CC0 scan of Poly Haven; "code" is a shape of [`tools/generate_rock_shapes.py`](../../tools/generate_rock_shapes.py), which wears the skin of its family's scan. All of #417 is approved and **placed**
by `build_rocks.py`.

| Family | Where | State |
|---|---|---|
| Grey granite | Frostspine; also the Western Crags | **made** (#417): five boulders (scans); tors, a split block, a block as large as a house, spires, a balancing rock and an arch (code) |
| Dark slate, in plates | Tarnhold, the Slate River | **made** (#417, code): lying plates, a flat stone, standing plates, ribs that come out of the ground, a needle |
| Rusty ironstone, in beds | Ironback | **made** (#417): four boulders (scans); blocks, ledges, buttes and an arch (code) |
| Mossy boulders | woods | one rock **made** (approved), `rock_mossy` of the asset pipeline's batch `test3d_02`; eight **made** for the Elderwood (#400), from small stones to over head height, and three as large as a small house; those of #400 also lie below the beech slopes of the Brookwood and in the dark firs of the Northfirs, and in the Gloamwood (#412) and the Southwood (#413) |
| Wind-carved sandstone | Ochre Waste | **made** (#417): a boulder (scan); plates, two hoodoos, a mushroom rock, yardangs, domes, a balancing rock and an arch (code) |
| Sea stacks and coast rocks | the rocky coasts, which are mostly in the north-west | **made** (#417): a boulder (scan); round boulders, tilted ledges, two stacks and an arch (code) |

The Slate River comes out of the Ironback, so two families meet there: slate along the river, ironstone round it.

## Other things of nature

| Thing | Where | State |
|---|---|---|
| Fallen trunks and branches, stumps | woods; dead wood also in the desert | **made** for the Elderwood (#400): oak, beech and birch, and for the Northfirs (#411, approved): fir trunks, uprooted or still hanging on their stump, snags, sawn stumps, poles and stacks of trunks, by `tools/generate_fallen.gd`; for the Gloamwood (#412, approved) a giant to walk on, logs and boughs of giants, and fallen duskleaves and alders; for the desert (#415, approved) a bare grey tree, in code, and a trunk from the scan Dead Quiver Trunk |
| Exposed roots | woods | **made** for old oaks and beeches (#400) |
| Mushrooms, from small to the size of a tree | woods, the Moss Fens | **made** (#419), in code: eight troops of small ones (redcap, bolete, chanterelle, bonnet, violet cap, and the glowcap, which glows), some in rings in the glades; three brackets on trunks, of which one glows; and three as large as a tree, of 7 to 10 m, with young ones: a russet, a bell that glows, and one in tiers. In the Elderwood, the Brookwood, the Gloamwood, the Northfirs and the Fens, and in the Southwood (#413). The cluster `mushroom_cluster` of the batch `test3d_02` (approved) is another |
| Hanging moss and vines | Gloamwood | **made** (#412, approved): they hang from the giants, the old duskleaves, the alders and the old willows, as a part of the tree ([how](trees-and-foliage.md#the-trees-of-the-gloamwood)) |
| Crystals | caves, mountains, under old woods | **made** (#419), in code, growing out of boulders (scans): ember-crystal in the old woods, the Ironback and the Trial Cave, sun crystal in the Ironback and a little on the shore of the Southwood (#413), amethyst in the Western Crags and frost crystal in the Frostspine and now and then in the Northfirs; mere crystal in the Gloamwood. Only to look at: ember shards do not come from them |
| Termite mounds and bones | desert | **made** and **placed** (#415, approved), in code (`tools/generate_rock_shapes.py`): three mounds, up to 6 m, a skull with horns, and the back and the ribs of something long |
| Ice formations | the high Frostspine | **made** (#419), in code, with the cracks of a scan: frozen falls on a rock of their own, ledges with hanging ice under which one can walk, spires and blue blocks |
| Landmarks: stone arches, balancing rocks, a needle, a tor, sea stacks | eleven [places chosen by hand](world-building.md#the-landmarks) | **made** and **placed** (#417, approved) |
| Hollow trees, to hide in | woods | **made** for the Elderwood (#426), in five shapes, and **placed** there by `build_trees.py` (all approved) |

## The places on the map

Every place named above was looked up in [`data/world/layout.json`](../../data/world/layout.json) on 2026-12-27, and all of them exist. What the
one who places things should know:

- **Hazelwick lies by the Elderwood**, some 220 m outside its south-west edge, and not by the Brookwood, which is over a kilometre away. Its hazel
  coppice stands round the springs of the Hazel, in the open.
- **The Winter Mothers stand at the eastern edge of the Northfirs** and Larchwick at its northern one. The wood reaches round the grove (#411), and gets thinner towards Larchwick (#442).
- **The lee side of the Ironback is the south**, where the Ochre Waste begins: the layout says that the range keeps the rain from it. The parasol
  tree belongs on those slopes.
- **The layout promises some things of its own**, in the `why` of a place. Those that touch the lists:
  - the thrift of the Foam Garden glows after a storm;
  - the Lantern Oaks glow where the moss is thick;
  - the Winter Mothers are nine;
  - the Wadi Garden flowers all year;
  - the birches of Skerry Lights are bent by the wind;
  - Tinkle Copse has the only trees in the middle of the Long Acres;
  - there is heather on the Brook Hills and thorn scrub at Spoon Bend;
  - there is clover in the Goldmead, by Honeywell.

## Sources

New trees, plants and rocks start from CC0 or CC-BY scans where a library has them, and are made by a script where none has
([Trees and foliage](trees-and-foliage.md), [Art direction](art-direction.md)). What [Poly Haven](https://polyhaven.com/models) (CC0) had on
2026-12-27:

| For | Models |
|---|---|
| Trees | `fir_tree_01`, `pine_tree_01`, fir and pine saplings, `jacaranda_tree`, `island_tree_01` to `03`, `quiver_tree_01` and `02` |
| Plants | `fern_02`, `shrub_01` to `04`, `nettle_plant`, `periwinkle_plant`, `celandine_01`, `dandelion_01`, several succulents and desert flowers of the Namaqualand collection |
| Dead wood | `dead_tree_trunk` (two), `tree_stump_01` and `02`, `root_cluster_01` and `02` |
| Rocks | `rock_moss_set_01` and `02`, `boulder_01`, the series `namaqualand_boulder`, `coast_rocks` and `coastal_cliff` |
| Bark | some 25 textures |

It had no oak, beech, birch, hazel, willow or cactus of the usual kinds. The leaves of the first four are scans of [ambientCG](https://ambientcg.com) (CC0)
([Leaves and bark from scans](trees-and-foliage.md#leaves-and-bark-from-scans)).
