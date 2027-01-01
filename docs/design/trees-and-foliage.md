# Trees and foliage

The procedural trees and bushes: the tool, the data and the look.
Which kinds the continent has, and where, is in [The nature of the continent](nature.md).

Decided on 2026-12-15 (#92): **trees and bushes are procedural.** The AI
pipeline can't reconstruct them (#88): a scanned oak came out in 797
pieces with about 39,000 non-manifold edges, and its leaves broke into
fragments however it was remeshed. So a tree is built from data instead: a
trunk and branch mesh, with **leaf cards** (quads textured with a clump of
leaves) along the last branches.

Since 2026-12-23 (#280), **new** trees, bushes and ground plants start from good CC0 or
CC-BY scans and models where a library has them, restyled to fit the rest
([Art direction](art-direction.md)). The method below is for what no library has. The
trees of the Elderwood (#407) are such ones, with [leaves and bark from scans](#leaves-and-bark-from-scans).

- **The tool**: [Cosmo Tree Gen](https://github.com/FrogCosmonaut/cosmo_tree_gen)
  (MIT), vendored in `addons/cosmo_tree_gen/` at **v1.1.1** (commit
  `33d6dc8`). [`tools/generate_trees.gd`](../../tools/generate_trees.gd)
  builds one **species** per data file, `data/trees/<id>.json`, into
  `assets/trees/<id>.scn`: the generator's trunk, branch-level and foliage
  parameters by name (its `CosmoTrunkParams`, `CosmoBranchLevel` and
  `CosmoFoliageParams`), a seed, the two materials, and optionally a
  trunk collider. Each tree gets three LODs (`_LOD0` to `_LOD2`) that swap
  at 50 and 100 m. Each species is an asset in the manifest, built and
  approved like any other (see [Asset lifecycle](assets.md)).
  Variations of a species are more files (or seeds), a parametric family.
- **Bark brightness varies from tree to tree** (#201, decided on
  2026-12-20): a species' optional `bark_brightness`, `[darkest,
  brightest]`, is the range of a factor on its bark texture's colour; the
  oak has `[0.45, 1.0]`, so its trees go from the texture's own pale bark
  to clearly darker. Without it, all trees of the species are alike. Each
  placed tree's value follows from its x and z in the world
  (`ProceduralTree.brightness_at()`, `scripts/world/procedural_tree.gd`),
  so it is the same after every load and in every LOD. All trees still
  share one bark material: the prop shader takes the value per instance,
  from the MultiMesh custom data that `Scatter` sets for each copy, or,
  for a tree placed by itself, from the instance uniform `brightness` that
  the tree's root (a `ProceduralTree`) sets on its LOD meshes. The tool
  stores the range in the tree's scene, so rebuild the species after
  changing it. The leaves don't vary.
- **The AI pipeline can make the textures** for trees, but no longer makes new ones: since #407 leaves and bark
  come [from scans](#leaves-and-bark-from-scans), and only the oak's bark is still the pipeline's. It makes a tiling bark and
  RGBA leaf-cluster images (the stem at the bottom centre), which image
  models do well (#99). Two asset kinds make a texture instead of a model:
  `bark` (made seamless by blending the image with itself turned half a
  tile round) and `leaf_cluster` (its background removed with BiRefNet,
  then trimmed with the stem on the bottom edge). They go into
  `assets/generated/<batch>/` like the pipeline's models; see
  [`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md#tree-textures).
- **The look**: the bark is in the [prop shader](art-direction.md)
  (`scenes/world/painterly_prop.gdshader`); the leaf cards are in
  `scenes/world/painterly_foliage.gdshader`, the same [light](art-direction.md#the-painterly-light) as
  characters and props, with alpha cut-out (`alpha_cutoff`), the
  generator's **canopy normals** (each card's normal bent towards a
  rounded shape round the whole crown, `leaf_canopy_normals`, so the
  light runs across the crown, not card by card), its inner-crown darkening
  (`leaf_inner_ao`, painted in by `inner_shade`), the light that comes through them from behind (`backlight_*`), and
  Cosmo Tree Gen's **wind sway** (the card's tip sways more than its stem,
  in a phase from its world position), as strongly as [the wind](wind.md) blows. The materials are hand-made,
  in `assets/trees/`: `<kind>_bark.tres` and `<kind>_leaves.tres` for each kind,
  `oak_hollow.tres`, `beech_hollow.tres` and `oak_hollow_broken.tres` for the inside of [hollow trees](#hollow-trees) (the last for the whole dead trunk).
- **Bushes** are the same tool: a species with many thin "trunks" out of one
  foot, which lean apart, and one level of crooked branches full of cards. Their
  berries are in the picture of the leaves ([The undergrowth](#the-undergrowth)).
- **Hero trees**: a special tree that must look unique (a village's great
  oak, a dead tree in a story) can still be a **separate, hand-directed
  asset** outside the procedural tool. The tool is for the many trees of
  the world, not for every tree.

## Leaf colours

Since 2026-12-27 (#406) the trees of a forest have the colours of its **palette**, from one leaf texture for each species. Which colours, and
the rules behind them, are in [The nature of the continent](nature.md#the-forests).

- **The palettes** are in [`data/world/leaf_palettes.json`](../../data/world/leaf_palettes.json), one for each forest, by its id in the layout, a few for the regions of the open land (#414), and
  `northfirs.larch` for a kind with colours of its own in that forest: a palette `<forest>.<family>` is for the kinds of that family (#411), so there larches are golden, birches pale
  yellow, pines lighter than firs, and the Winter Mothers blue-white. A palette has its main colours with their weights, its less natural ones and
  the share of trees that have those, and how wide its drifts are. All five are tuned by eye. A [part](world-building.md#the-parts-of-a-forest) can have a palette of its
  own too (#413), such as `southwood.wine_wood`.
- **A tree's colour follows from its place** (x and z) and the palette's `seed`, worked out by `LeafPalette`
  ([`scripts/world/leaf_palette.gd`](../../scripts/world/leaf_palette.gd)), so it is the same after every load and in every LOD:
  - the forest is divided into **drifts** of uneven outline, in the Elderwood about 30 m across, and each has one of the main colours. They mix a little
    where they meet;
  - an **odd** tree, there 12 in 100, takes any of the main colours instead;
  - the **less natural** colours come in small groups, of one to three trees, over the drifts: 10 in 100 trees;
  - trees of one colour still differ a little in hue and brightness (`differs`).
- **No two leaves of a tree are quite alike** (asked for by the owner on 2026-12-27): each is less ripe or riper than the tree's own colour. A less ripe leaf
  is a little further towards yellow and green, a riper one goes towards red and is darker, but warm colours never go past red, and plum, blue and violet
  turn only half as far, or their leaves would not go together. So a gold tree has yellow
  and copper leaves, and a copper one gold and red ones. How ripe a leaf is adds up from:
  - its **branch**, in clouds of about 2 m (`ripe_by_branch`);
  - its **card**, by a chance of its own that the tool puts in the green of the card's vertex colour, the same in every LOD (`ripe_by_card`);
  - the **leaf** itself (`ripe_by_leaf`), by a **leaf map**: a small grey picture with another grey for each leaf in the leaf texture.
    `tools/generate_tree_scans.py` makes it together with that texture;
  - how light or dark its place on the leaf is painted (`ripe_by_shade`).

  These, and how far round the colour circle the ripest and the least ripe leaves are, are set per species, in its leaf material. Without a leaf map the leaves of one card are alike.
- **The shader** (`painterly_foliage.gdshader`) takes from the texture only how light or dark a place on a leaf is, compared with the mean of the
  whole texture (`leaf_light`), and gives it the tree's colour. So green leaves can become gold, crimson or blue, and keep their painted light and dark. The light that
  comes through them from behind has their own colour too.
- **Who takes a palette**: a species whose data has `"takes_leaf_palette": true`, as every tree of the Elderwood. Its leaf material must then have the right `leaf_light`; the tool
  refuses to build it otherwise, and says the number. It should have a leaf map too. The tree or the `Scatter` is told which forest it is in with `leaf_palette`. Without either, the leaves are
  as the texture has them: that is so for the bushes, and for the oaks beside the dryads in their review pictures.
- **What a leaf texture needs** for this, whatever its leaves look like:
  - a **leaf map** beside it, of the same shape (it may be smaller): one flat grey for each leaf, over all of the leaf that shows, up to where another leaf covers it.
    The greys are spread evenly from black to white, `(n + 0.5) / leaves`, and leaves that touch have greys far apart. What is outside the leaves doesn't matter. A script that
    draws or renders the cluster writes each leaf's grey itself, as `tools/generate_tree_scans.py` does. The map is imported with mipmaps, without compression;
  - the **light and dark** of the leaves: veins, folds, spots, holes and worn edges, and one leaf lighter than the next, all stay visible in the tree's colour. Its **hues do not**: a brown
    spot shows only as a darker one. So a blemish has to be painted darker or lighter, or cut out of the alpha;
  - not too much of that light and dark: what is painted black or white stays so in every colour. The oak's goes from about 0.2 to 2.5 times its mean;
  - the material's **`leaf_light`**, that mean.
- **How it gets there**: `Scatter` puts it in the green, blue and alpha of the MultiMesh custom data, whose red is the bark's brightness, and a tree
  placed by itself sets the instance uniform `leaf_color` on its LODs. It is linear, and black means none.

A group of the middle oak in the Elderwood's palette; below, the same group with the oak's own leaves
(`tools/render_tree_review.gd --group --palette elderwood`):

![Oaks in the colours of the Elderwood](../images/trees_oak_elderwood.jpg)

The owner saw films on 2026-12-27. The strength of the colours was mostly good, the green a bit intense (it is olive since), and the leaves of one tree
had to differ from each other. Then they approved **the size of the drifts and the share of crimson and plum (one in ten)**, and asked for still more variation
within one tree. That was raised, most of all between branches, so that it shows from where one walks, and approved in the film of #407.

On the continent, with the player in view, by day and at dusk (it needs [a built world](world-building.md#a-walk-on-the-continent)):

```sh
XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
    -s tools/render_leaf_colours.gd -- --out DIR --palette elderwood
```

## Hollow trees

With `"hollow"` in its data the tool replaces the lower trunk with a wall that has an opening, and an inside in a material of its own. The first was the hollow oak (#407); #426 made four more shapes, so that one doesn't
meet the same tree again. Where they stand and what is in them is in [Hollow trees](world-building.md#hollow-trees) of the world.

| Species | Opening | |
|---|---|---|
| `oak_hollow` | 3 m high, 1.45 m wide | a thick old oak |
| `beech_hollow` | 2.85 m, 1.35 m | an old beech with a smooth, grey trunk |
| `oak_hollow_low` | 0.95 m, 1.05 m | a broad oak with a hole at its foot, for something small |
| `oak_hollow_split` | 3.7 m, 1.5 m, and one behind of 3.1 m, 1.4 m | one walks right through it |
| `oak_hollow_broken` | 2.7 m, 1.5 m | dead, without bark or leaves; broken off at some 6 m in splinters, and open to the sky |
| `fir_hollow`, `fir_hollow_broken` | 2.7 m, 1.3 m | a very old fir, and what is left of one (#411) |
| `giant_hollow`, `giant_hollow_broken` | 3.6 m, 1.7 m; 3.4 m, 1.7 m, and one behind of 2.7 m, 1.3 m | a giant between two of whose roots one goes in; and the stump of one, 13 m high, open to the sky (#412) |
| `lantern_oak_hollow` | 3.1 m, 1.7 m | a lantern oak whose hollow is lined with moss that glows (#413) |

The keys of `"hollow"`, in metres and degrees: `height` and `width` of the opening, the `wall`, which way it is `facing`, and the `material` of the inside. Beside those can be given: `through`, a second opening with its `height`,
`width` and how far it is turned from the first (`turn`); `arch`, how pointed the opening is; and `broken`, from 0 to 1, how deep the splinters go of a trunk that is open at its top.

**What is solid leaves a door**: where one can walk in, the wall that stops the player is open 0.62 m to both sides up to 2.4 m, whatever the arch looks like there, so nobody gets stuck by their head.

## The rare trees

Made in #410; how common they are is in [The nature of the continent](nature.md#how-common-the-special-trees-are). Each has three shapes or four.

- **Emberroot** (`emberroot`, `emberroot_twin` with two trunks, `emberroot_low`, wide and leaning; 13 to 15 m): black, cracked bark, and deep in the cracks a dull orange glow that comes and goes slowly, a piece of
  the trunk at a time. [`glowing_bark.gdshader`](../../scenes/world/glowing_bark.gdshader) draws it: the alpha of the bark's albedo says where it glows, most near the ground and hardly in the twigs. The branches begin high, so that the leaves
  don't hide the trunk. [Its pictures from afar](#from-afar) glow too, and [`EmberLights`](../../scripts/world/ember_lights.gd) gives the six nearest a light at their foot, which one sees at dusk and at night.
- **Palewood** (`palewood` 8 m, `palewood_split` 7 m, `palewood_low` 5 m, and `palewood_tall` 14 m, #454, which shows over the undergrowth from afar; they are placed up to 1.5 times as large): bare, bone-white wood without bark, twigs or leaves, broken off in splinters. That sets it apart from a tree that lost its leaves for the
  winter. `"snapped"` in the data of a species does the splinters: everything that is thicker than a twig ends in them, that many times its radius long. At night it keeps a trace of cold light, less than moonlight; since #454 half as much again as it was, and still
  too little to light anything round it. They stand in [dead places of their own](world-building.md#the-forsaken-places), where what fell from them lies about ([dead wood](#dead-wood-and-boulders)).
- **Withered trees** (`oak_withered` 13 m, `beech_withered` 16 m; #454), which stand round those places: the top bare and broken, and leaves on the lowest boughs only.
- **Rowan** (`rowan`, `rowan_stems`, `rowan_old`; 7 to 10 m): compound leaves with bunches of red berries.
- **Emberwort**: knee high, dark, with buds that glow. A leaf map with `glow` in its green says where; the foliage shader has `glow_strength` for it.

## The trees that aren't of this earth

The magical trees of the Elderwood (#455), and those of the Brookwood and the Gear Hills (#456). Their shape, their size and what glows on them mark the magic, never the colour of their leaves, which is that of the wood. What an ordinary species can't have is made by
[`tree_wonders.gd`](../../tools/tree_wonders.gd), a helper of `generate_trees.gd`, from settings of their own in [`data/trees/`](../../data/trees):

- **`legs`**, for a tree that stands high on its roots. The generator's tree is raised to `lift`, and each leg is a tube along a curve: out of the trunk, over a knee, down, and into the ground, with thinner roots grown along it
  and toes that spread from its foot. One is set by hand, by which way it goes, how far, how thick and how it bends, because the pose is what makes the tree look as if it walks: one foot far ahead, one far behind. The feet go some 1.3 m deep,
  so that none floats on a slope. The legs are solid as they are drawn; the toes are not, or one would trip over them.
  - The **striderwood** (`striderwood` 15 m, `striderwood_long` 17 m, `striderwood_low` 13 m on six legs) has four to six, and at least 2.4 m of room below. **`strider_fern`**, knee high, grows in a ring between them.
  - The **gatetree** (`gatetree` 14 m, `gatetree_high` 17 m, a pointed arch, `gatetree_low` 12 m) has two, which are its two trunks. It is made to face along z, so that it can be turned across a way.
- **`shimmer`**: a sheet in the arch between two legs, on which [`gate_shimmer.gdshader`](../../scenes/world/gate_shimmer.gdshader) draws broken threads of light along the wood and sparks that drift up between them, never so much that one sees the sheet. Only at night, all of it from 9 m, nothing of it from 20 m, and
  gone before one's eyes while one walks through.
- **`drops`**: points of light that hang from the thinnest twigs, on the **dewlight** (`dewlight` 5 m, `dewlight_twin` 6 m, `dewlight_low` 4 m). [`drops.gdshader`](../../scenes/world/drops.gdshader) turns each to the camera and never lets it become smaller than a pixel. By
  day they are clear, and flash now and then as one moves past; after dark they glow. [`EmberLights`](../../scripts/world/ember_lights.gd) gives the nearest trees a weak light, at night only.

- **`coil`**: a trunk that winds up like a corkscrew to `lift`, where the generator's crown sits on it. `depth` is how far it swings out, `each` the height of one turn, `way` 1 or -1 which way it goes, and `cords` how many strands it is twisted of. That is the **twistwood** (`twistwood` 9 m,
  `twistwood_tall` 11 m, `twistwood_low` 8 m, and `twistwood_contrary`, which goes the other way). It is solid as it is drawn.
- **`machine`**: metal in a trunk, made by [`tree_machines.gd`](../../tools/tree_machines.gd). Its `parts` are a `wheel`, a `shaft`, a `pipe`, a `boiler` or a `frame`, each set by hand: which way it is, how high and how far out. Its `lips` are the rings of bark that closed round the metal, from which verdigris `runs`
  down the bark, as [`mossy_bark.gdshader`](../../scenes/world/mossy_bark.gdshader) draws it. The metal is one material, `old_metal.tres`, whose texture (brass, copper gone green, rusty iron) `tools/generate_machine_textures.py` draws from noise. Its brass is mostly bare and not very metallic:
  with more verdigris on it, or as dark as real metal is under a crown, one could not tell it from the hills behind it at 20 m. That is the **cogwood** (`cogwood`, `cogwood_boiler`, `cogwood_frame`). What one can walk into is solid; what is higher than 3.4 m isn't. The broad side of its machine lies along x, so it is turned with its z to
  who should see it.

[`tests/test_wound_and_machine_trees.gd`](../../tests/test_wound_and_machine_trees.gd) has the player run at each of these from six sides, and away again.

[The pictures from afar](#from-afar) have the drops too, larger, or they would be lost, and they glow there after dark; the shimmer isn't in them.
[`tests/test_magical_trees.gd`](../../tests/test_magical_trees.gd) walks under each striderwood between any two of its roots, and through each gatetree from both sides, with the camera behaving.

## The trees that mages made

They were [bred for a use](nature.md#trees-that-mages-made), so each has to show at a glance what that is. Their parts too are made by [`tree_wonders.gd`](../../tools/tree_wonders.gd), from settings in [`data/trees/`](../../data/trees).

**`lamp`**, for the **lamp tree** (#458): on the tip of the generator's trunk a smooth knot of `size` metres (the radius), and `arms` of wood that go `wide` metres out from under it and close again over it, `high` metres up, turned by `twist` degrees on their way. `gapes` is how far they stay open, and `broken` which
share of them broke off. There are five:

| Kind | High | What it is |
| - | - | - |
| `lamptree` | 5.0 m | the usual one |
| `lamptree_tall` | 5.7 m | the other usual one: slimmer, with fewer leaves |
| `lamptree_leaning` | 5.1 m | pushed over by wind or a cart, and still lit |
| `lamptree_wild` | 5.7 m | too many twigs and leaves, round a lamp that never closed |
| `lamptree_dead` | 4.9 m | grey wood, some arms gone, and the knot dark |

**The light** has to stay the same while one walks up to it, though the tree goes over from a picture into meshes on the way. So it has four parts, which all go by one rule for when a lamp is lit ([`lamp_light.gdshaderinc`](../../scenes/world/lamp_light.gdshaderinc), and `LampGlow.lit()` for the lights; change them together). Each
lamp comes on at dusk at a moment of its own.

- **The knot** glows itself ([`lamp_knot.gdshader`](../../scenes/world/lamp_knot.gdshader)), by day only a trace.
- **[The pictures from afar](#from-afar)** have that glow too, on the knot only.
- **A shine round the knot**, [`LampGlow`](../../scripts/world/lamp_glow.gd): one sheet for each lamp tree on the continent, near and far, all drawn in one go. It never becomes smaller than a few pixels, so a row is a row of small lights a kilometre off.
- **A real light** at the knot for the nearest few, by [`EmberLights`](../../scripts/world/ember_lights.gd), together with all else that glows: at most six, and two on Low. It is there from 95 m on and grows to its full strength over 40 m, so none jumps on.

Its trunk is solid as any other. [`tests/test_tree_field.gd`](../../tests/test_tree_field.gd) has the player run into each of the five and past it, and checks the lights by day and at night.

### The water trees and the burning bush

Made in #459 (approved). They stand in the desert, so they are wonders, [as all that grows there](world-building.md#the-ochre-waste), and not kinds of tree: [`tools/mage_shapes.gd`](../../tools/mage_shapes.gd) has their shapes, in code, and `generate_wonders.gd` makes them of it.

| Id | High | What it is |
| - | - | - |
| `water_tree_a` | 4.8 m | the usual one: a pipe from high up the trunk, a valve with a wheel, a gauge, and a bucket on a flat stone |
| `water_tree_b` | 4.3 m | the thickest, for caravans: two pipes and two spouts, a large wheel, and a trough of stone |
| `water_tree_c` | 5.4 m | the slim one, mended many times: bands of brass, copper and iron, patches, sleeves on a crooked pipe, a spoke gone, a pole that holds it up, and an older tap that is shut |
| `water_tree_wild` | 6.0 m | no tap; a peg before it, with a spoon on a string |
| `burning_bush` | 1.8 m, and the flames 2.8 m | the only one |

- **The tap is on the side of z**, and the bands follow the bark. The metal is the brass, copper and iron of [the cogwoods](#the-trees-that-arent-of-this-earth), but rubbed brighter (`water_brass.tres`), since it is in use. From afar the bands, the gauge and the bucket say what it is.
- **The wet spot** is a box in which [`wet_ground.gdshader`](../../scenes/world/wet_ground.gdshader) darkens what lies there, so it follows any ground. It fades between 35 and 60 m.
- **To let one drink there**, later: `WonderField.taps_near(place, reach)` has the water trees whose tap is that near, and `TAP` is where the water comes out. Nothing of the trees has to change.
- **The flames** are cards along the stems that turn to the camera ([`bush_fire.gdshader`](../../scenes/world/bush_fire.gdshader)). Noise goes up through each and eats a tongue out of it, from three clouds at speeds that never come together again, so it has no loop. A few sparks go up, and there is no smoke. They are drawn after the water, or the sea on the horizon would cut a strip out of them (#462). The leaves among them are real leaves, and stay green.
- **Its light** is its own, a [`FireLight`](../../scripts/world/fire_light.gd): it flickers by noise, moves a little with the flames, and throws the shadows of who and [what stands there](world-building.md#the-shadows-of-lamps-and-fires). Those go between 70 and 110 m from the eye (#522), by the script itself: Godot has a light's shadows go over as many metres as the light, here 250. The small scene to look at one asset has it too.
- **From afar**, at night, it is a small light with a shine over it that never becomes smaller than some pixels (`afar` and `least` in `halo.gdshader`): one sees it from 1.6 km off.
- **It answers** [when one talks to it](npcs.md#the-burning-bush) (#462): `WonderField.fire.burns` has the flames and the light rise and sink together, 1 being as it is by itself. `WonderField.of_kind("burning_bush", place, reach)` says whether it is near.
- **It is solid as one steep cap** and not as its twigs, between which one would get caught.

[`tests/test_water_trees.gd`](../../tests/test_water_trees.gd) has the player walk up to each tap and into the bush from all sides, and looks at the fire; [`tests/test_wonders_solid.gd`](../../tests/test_wonders_solid.gd) has them stand on the trees and walk against them.

### The guard trees

Made in #460 (approved). They [keep people away from something](nature.md#trees-that-mages-made), and move by themselves, so each has a skeleton. They are wonders too, put down by hand: [`tools/guard_shapes.gd`](../../tools/guard_shapes.gd) has their shapes, in code, and `generate_wonders.gd` makes them of it.

| Id | High | Strikes | What it is |
| - | - | - | - |
| `guard_tree_a` | 8.2 m | 7.6 m | the usual one, with four limbs |
| `guard_tree_b` | 7.5 m | 7.0 m | the thickest, with three limbs and the largest clubs |
| `guard_tree_c` | 9.4 m | 8.3 m | tall and bent forward, with four limbs and the stumps of two more |

`guard_limb`, `guard_shield` and `guard_clod` lie in the ring. How far a tree strikes is in `sizes.json`, as `strikes`, for one of size 1.

- **A limb is nine bones in a row**, which [`GuardTree`](../../scripts/world/guard_tree.gd) lays in one bow from the shoulder to where the club has to be: `pose()`. The bow is always as long as the limb, and most of it is in the elbow. So all that moves in the code is where the clubs are, and no animation is stored. The tool lays the limbs with the same function.
- **No crack at the trunk**: a limb begins in a burl round the point where it turns, two thirds of the way out in the trunk, whose bark swells round it.
- **Asleep** it sways, by the wind. It **wakes** when the player is within 5.5 m of its ring: crumbs of bark fall, the trunk leans over, all limbs turn that way and one goes up. They go by jerks, as wood that creaks.
- **It strikes** who is within its reach, and only with a limb that has been up for 1.1 s. That draws back (0.65 to 0.95 s) and falls (0.7 to 0.8 s), slowly at first and fastest just before it hits the ground, with its club trailing behind. Up to when it falls, it aims at who it is for, but for up to 0.9 m beside them; so who keeps walking gets out from under it. Who is out of reach by then is let go. The club bounces, lies for half a second to a second, and is lifted slowly.
- **Never twice alike**: straight down, across from the left or the right, or with two limbs at once, one on each side. It never does the same one twice in a row, and rather takes another limb.
- **It settles** 2.5 s after they are 9 m outside its ring.
- **Dust, crumbs and leaves** fly from where a club comes down ([`GuardDust`](../../scripts/world/guard_dust.gd)), and within 16 m the camera shakes a little.
- **Limbs go through whoever is there**, and only the trunk and its roots are solid. What a blow does is for #461: `GuardTree.struck(tree, place)`, and `WonderField.struck` for all of them, say where a club hit the ground. `woke` and `settled` are there for a sound, later: the game has none yet.
- **What it costs elsewhere**: one that is more than 70 m from the player doesn't move, and is drawn as any mesh, with less detail from 26 m and from 65 m on.

[The small scene](#to-look-at-one-by-day-and-at-night) shows it awake too: `--show guard_tree_a`, and walk up to it. [`tests/test_guard_trees.gd`](../../tests/test_guard_trees.gd) has the player do that with each of the three, stay under the blows, stay just outside, leave, and run into the trunk from all sides.

### The bridges of roots

A [bridge willow](nature.md#trees-that-mages-made) (#464) is three things: two trees and the bridge between them.

**The trees** are of the generator, as all others, and placed as those are: `bridge_willow` (13.9 m) and `bridge_willow_split` (13.5 m, older and wider), and `bridge_birch` (13.2 m) and `bridge_birch_low` (11 m, crooked). Their trunks lean, and they are turned so that they lean over the water (`leans` in
[`root_bridges.json`](../../data/world/root_bridges.json) says which way each leans by itself: measure it again when the shape of one changes; a test fails when it is off). Their lowest twigs end above the head of who walks there, and above most of what the camera needs.

**The bridge** is made for its place by [`tools/generate_root_bridges.gd`](../../tools/generate_root_bridges.gd), with the shape in [`root_bridge_shape.gd`](../../tools/root_bridge_shape.gd), and is a scene of its own in `assets/bridges/`, so no two are the same. The tool needs the built ground, which it reads to let the floor begin and end in the path.

- **The floor** is of flattened roots side by side, some 1.7 m wide and arched over the water; some cross over. **The rails** are thinner roots with stays between them, 0.95 m high. Thick roots of the trees come round the ends of the bridge and go down the bank.
- **Worn and mossy**: [`living_roots.gdshader`](../../scenes/world/living_roots.gdshader) lays pale smooth wood where people walk and hold on, moss where they don't, and bark on the rest. The model says where, in the colours of its corners.
- **Its twigs** are the leaves of its kind of tree, with the wind of all foliage and the colours of the trees at that place (`palette`).
- **What is solid** is simpler than what one sees: convex blocks for the floor, and one straight block for each rail. One mesh of faces, or a rail of several blocks, holds up a player who walks pressed against it wherever two pieces meet. Only the bridge with the kink has rails of several blocks.
- **A kink** (`kink`, metres) brings the two halves out beside each other, with a bend and a dip in the middle.
- It has three levels of detail, at most 45 000 triangles near by, and is drawn up to 320 m.

After a change to the shape: `godot --headless -s tools/generate_root_bridges.gd -- --only tarnhold_roots`, look at it with `scenes/debug/asset_look.tscn` and in the world, and walk over all of them with
[`tools/worldgen/walk_bridges.gd`](../../tools/worldgen/walk_bridges.gd).

### The trees by the roads

Made in #463 (approved): [signpost trees and umbrella trees](nature.md#trees-that-mages-made). They are wonders too: [`tools/roadside_shapes.gd`](../../tools/roadside_shapes.gd) has their shapes, in code, and `generate_wonders.gd` makes them of it.

**A signpost tree** is put together in the game by [`SignTree`](../../scripts/world/sign_tree.gd), of a trunk and one branch for each name:

- **The trunks** are `signpost_a`, `signpost_b` and `signpost_c`, some 5.3 m high with their twigs, and `signpost_old`, twice as thick and crooked, for the stubborn one. Each has room for five branches, the lowest above the heads of who passes.
- **The branches** are `signpost_arm_a`, `_b` and `_c`, with 0.8, 1.1 and 1.45 m of flat wood; a name gets the shortest on which it fits, and is made a little smaller when it fits on none. `signpost_arm_old` is large and crooked.
- **The names** are letters on both sides of the wood (`Label3D`, in EB Garamond, 15.5 cm for a capital), thickened a little: or the thin strokes are gone from a few metres. One reads them from more than 5 m by day and at dusk, and hardly at night. They are lit as the wood is, so no name glows.
- **Only the trunk is solid.** So nobody is stopped by a branch, in flight either.

**An umbrella tree**, `umbrella_tree_a` (5.1 m), `_b` (6.1 m, the widest, with a roof of 3.75 m to each side) and `_c` (4.7 m, bent), is one mesh with leaves that a shader folds ([`umbrella_leaf.gdshader`](../../scenes/world/umbrella_leaf.gdshader)), and [`UmbrellaTree`](../../scripts/world/umbrella_tree.gd) says how far:

- **It goes by the weather of the game.** When it begins to rain it waits 1 to 7.5 s and opens in 6 to 9 s, each tree its own, so two beside each other never do it together. 35 to 90 s after the rain it folds, in 9 to 13 s. Who comes while it rains finds it open.
- **Under an open one it is dry.** Its roof is solid to what looks up for rain and to nothing else, so no drop falls below it and the player doesn't get wet there; one bumps into no leaf. The four nearest tell the shaders of the ground, the grass and what lies on it (`dry_spots`, in [`rain.gdshaderinc`](../../scenes/shaders/rain.gdshaderinc)) where it stays dry. The ground turns dry there within some 12 s; the player's own wet skin dries as anywhere.
- **`"opens": "dry"`** makes one that does it the other way round, for [who puts it down](world-building.md#the-trees-by-the-roads).
- `UmbrellaTree.turned` says that one begins to open or to fold, for a sound later.

[The small scene](#to-look-at-one-by-day-and-at-night) shows both: `--show signpost_a` has some names, and **R** (or `--rain 1`) opens an umbrella tree. [`tests/test_roadside_trees.gd`](../../tests/test_roadside_trees.gd) has the player walk against them, stand under a roof in the rain, and wait for it to fold.

### The resting places

Made in #465 (approved): the [plants of the resting places](nature.md#plants-of-the-resting-places) and what travellers left there. They are wonders too: [`tools/rest_shapes.gd`](../../tools/rest_shapes.gd) has their shapes, in code, and `generate_wonders.gd` makes them of it. The three plants move, so each is a node of its own in the game, a [`RestPlant`](../../scripts/world/rest_plant.gd); a part that
moves by itself, such as a lid or a bell, is a node in its scene.

**A bed bush**, `bed_bush_a`, `_b` (with a high back) and `_c` (long, low, with a few flowers), is a soft hull of moss and down under some 2,300 cards of leaves. [`bed_bush.gdshaderinc`](../../scenes/world/bed_bush.gdshaderinc) moves both, and [`BedBush`](../../scripts/world/bed_bush.gd) says how far:

- **It closes** in 1.7 s round who steps into the hollow, and opens in 1.3 s when they leave. In three of ten times it lets go 0.45 to 0.85 s late.
- **It holds nobody.** Only the low cushion in the hollow is solid. In its rim the player goes at 0.62 of their speed, and at 0.3 as long as it is late: so to leave it takes less than a second longer than on open ground, on every side. Leaves right before the camera are not drawn, and nothing stops the camera.
- **Who saved in it** wakes up in it, closed in as they were.
- **For sleeping**: `guest` is who is in it, `entered` and `left` are signals, and `bed()` says where one lies.

**A kettle gourd**, `kettle_gourd_a` (on three legs), `_b` (a bottle gourd on a crook) and `_c` (wide, between two posts, with a copper patch), is a skin with its colours in the mesh and [metal](#the-trees-that-mages-made) as the taps of the water trees have. [`KettleGourd`](../../scripts/world/kettle_gourd.gd) has its lid rattle; the
steam is a few cards that a shader sends up ([`steam.gdshader`](../../scenes/world/steam.gdshader)). `"boils": "over"` gives it a hopping lid, more steam, and froth down its sides. For tea, `tap()` is where that comes out.

**A weathervane thistle**, `wind_thistle_a`, `_b` (tall, with three heads that never opened) and `_c` (low and crooked), has a head with a blend shape `closed`. [`WindThistle`](../../scripts/world/wind_thistle.gd) turns it with the one [wind](wind.md), and asks the weather what comes in 0.65 hours of the game, 39 s (`Weather.ahead`). It
closes in 4.2 s and the bell rings for 9 s; 12 to 40 s after the rain it opens. When one sets the weather by hand it closes at once, before the clouds are there. `WindThistle.rang` is for the sound, later.

**What travellers left**: `rest_log`, `rest_stumps`, `rest_stone`, `old_fire_a` and `old_fire_b` (with a stick for a pot), put together from the dead wood and the rocks that there were. They don't move.

[The small scene](#to-look-at-one-by-day-and-at-night) shows them all; there **R** closes a thistle, and one can step into a bush. [`tests/test_resting_places.gd`](../../tests/test_resting_places.gd) has the player walk into the bushes and out on every side, save in one, and look round, and waits for rain with the thistles.

### The Nearly Garden

Made in #466 (approved): what stands in [the garden of a mage and a tinkerer](nature.md#the-nearly-garden) that nearly worked. Wonders too: [`tools/failed_shapes.gd`](../../tools/failed_shapes.gd) has their shapes, and `generate_wonders.gd` makes them. No tree kind and no texture came with them: bark, leaves, stone and metal are those that
there were, some in a colour of their own.

- **What already could do it** is only told to: the umbrella tree `"opens": "dry"`, the kettle gourd `"boils": "over"`, with a crust of lime (`failed_crust`) below it. The signpost is `signpost_a`, with a branch of its own, `signpost_arm_self`, which turns round over its name and points at its own trunk.
- **The lamp tree**, `failed_lamp`, is a [`DayLamp`](../../scripts/world/day_lamp.gd): the knot of the [lamp trees](#the-trees-that-mages-made) with `by_day` set in its shaders, and a light of its own, because the lights of the others come on at dusk.
- **The water tree**, `failed_water_tree`, is one of the desert's with its tap bent upwards. The bubbles are a few cards that a shader sends up ([`bubbles.gdshader`](../../scenes/world/bubbles.gdshader)).
- **The hedge**, `failed_hedge_a` (swan and snail), `_b` (hare with antlers) and `_c` (hound with two heads), is a dense hull with cards of leaves. At `a` and `c` stand shears, which [`WildHedge`](../../scripts/world/wild_hedge.gd) moves: every 3 to 9 s they swing round, wait, and snip one to four times, and clippings fall. They hurt nobody and
  stop nobody. `WildHedge.snips` counts them, for a sound later.
- **The labels**, `failed_label`, and the two plates of the gate, `failed_gate`, are [`BrassLabel`](../../scripts/world/brass_label.gd)s: what is on each comes from the place's `"says"`, as large as fits.
- **The rest** is `failed_wall_a` to `_c`, `failed_glasshouse`, `failed_bed_a` to `_c`, `failed_path`, `failed_seats`, and `unnoticed_bed`. The game keeps the grass off that one bed and the stones of the path, and off none of the others (`WonderField.TIDY`, `OVERGROWN`, `PATH`).
- **Each is solid as a simple body**, not as every leaf of it: one walks into the glasshouse by its door, and round the hedge. [`tests/test_nearly_garden.gd`](../../tests/test_nearly_garden.gd) has the player do that, and try to get away from sixty points between the walls.

[The small scene](#to-look-at-one-by-day-and-at-night) shows them all: `--show failed_lamp`, and so on.

## The trees of the Elderwood

Made in #407: 14 species, from young to old. The heights are of the tree as it is built; the one who places them scales each a little.

| Kind | Species (`data/trees/`) | What tells it from the others |
|---|---|---|
| Oak | `oak_young` 5 m, `oak` 11 m, `oak_tall` 23 m, `oak_broad` 17 m high and 19 m wide, `oak_hollow` 14 m | dark, furrowed bark, a crooked trunk and thick, winding branches |
| Beech | `beech_young` 7 m, `beech_tall` 26 m, `beech_old` 22 m | a smooth, pale grey trunk; branches in layers, with the leaves spread flat |
| Birch | `birch_young` 6 m, `birch` 15 m, `birch_old` 19 m | slender, white bark with dark marks; thin twigs that hang, and a light crown |
| Hazel | `hazel_young` 4 m, `hazel` 5 m, `hazel_old` 7 m | many thin stems from the ground, and no trunk |

- **The trunk stops the player**, up to 2 m above the ground (`collision_max_height`). [Hollow trees](#hollow-trees) are open at their foot.
- **Small leaves on few triangles**: a card shows a whole cluster of dozens of leaves. In LOD1 and LOD2 the generator has fewer and larger cards, whose leaves would
  be giants. So the large cards show all four clusters of the texture at once, and the leaves stay about as small.
- **The bark of the further LODs** is LOD0's with fewer sides, without the thinnest branches. The generator's own way to make it lighter ate holes in slender trunks.
- **Cards seen from their edge** no longer show as streaks: the shader leaves their leaves out, one after another (`edge_on` in the leaf material).
- Several kinds at once, beside a person: `tools/render_tree_review.gd --row`.

An old oak, a tall beech, an old birch and a hazel, in the Elderwood's colours
(`tools/render_tree_review.gd --row --palette elderwood --only oak_broad --only beech_tall --only birch_old --only hazel`):

![The four kinds of the Elderwood beside a person](../images/trees_kinds.jpg)

### Shapes of the same kind

Made in #439 (approved by the owner on 2026-12-28), because the Elderwood and the Brookwood looked too much alike, and the same tree stood beside itself: 18 more species, and four of them with ivy. The approved ones stay as they are and stand among them.
[Where each stands](world-building.md#shapes-of-the-same-kind) follows from the place.

| For | Species | What tells it from the others |
|---|---|---|
| Elderwood: tall oaks | `oak_crooked`, `oak_forked`, `oak_stag` (19 to 21 m) | a trunk that winds; one that parts in two above one's head; a stag-headed one, whose top is dead and bare |
| Elderwood: broad oaks | `oak_leaning`, `oak_burly` (15 to 17 m) | one that leans over; one with a short, very thick trunk |
| Elderwood: beeches | `beech_mossy`, `beech_forked`, `beech_gnarled` (17 to 23 m) | thick, winding, forked or low, with moss up to some 4 m |
| Brookwood: beeches | `beech_slender`, `beech_slender_tall`, `beech_slender_twin`, `beech_slender_bent`, `beech_airy` (25 to 32 m) | pale, clean trunks, bare for 10 to 17 m, below a small, light crown: straight, very tall, two on one foot, bent; and an old one that is open |
| Several forests | `oak_bent`, `oak_young_bent`, `beech_young_bent`, `birch_twin`, `birch_leaning` | lopsided, leaning, or two on one foot |

- **`winds`** in a species' data: a trunk that goes from side to side in soft curves, `by` so many metres and from curve to curve `each` so many metres up, with its branches, its leaves and what is solid of it. The generator's `wobble` gives corners when it is large.
- **`bare_above`**: from about that height on the branches have no leaves.
- **The moss** on their bark is that of the willows and the alders of [the Gloamwood](#the-trees-of-the-gloamwood) (`oak_mossy_bark.tres`, `beech_mossy_bark.tres`).
- **They are solid as they are drawn** (`solid_as_drawn`): round a trunk that leans or forks, a plain hull would stop one where nothing is. [`tests/test_tree_shapes.gd`](../../tests/test_tree_shapes.gd) walks against them.
- **They have about as many triangles** as the kinds that they stand for, 10,000 to 24,000 near by, the forked and the broad ones up to a fifth more than those.

## The trees of the Northfirs

Made in #411: conifers, and the first with a tall, straight trunk and branches in whorls down it.

| Kind | Species (`data/trees/`) | What tells it from the others |
|---|---|---|
| Fir | `fir_sapling` 1.5 m, `fir_young` 6 m, `fir` 17 m, `fir_tall` 27 m, `fir_old` 31 m, `fir_leaning` 17 m | dark, pointed, its boughs hanging in layers; in the closed wood a bare trunk with dead twigs |
| Larch | `larch_young` 6 m, `larch` 21 m, `larch_old` 26 m | airy and golden, one sees the sky through it |
| Pine | `pine_young` 5 m, `pine` 20 m, `pine_old` 18 m; `pine_dead` 9 m, `pine_dead_low` 5 m | a red trunk, and a flat crown of a few thick branches high up |
| Juniper | `juniper` 2.8 m, `juniper_low` 1.6 m | a dark, blue-green bush with blue berries |
| Wintermother | `wintermother` 47 m, `wintermother_broad` 39 m high and 30 m wide, `wintermother_twin` 42 m | blue-white, twice as high as the wood round it, with branches down to the ground |

**The generator or the scans?** Poly Haven has whole firs and pines (`fir_tree_01`, `pine_tree_01`), of 0.4 to 17 million triangles, needle by needle. Taking that down to some thousands leaves neither
the needles nor the shape. The generator makes good conifers with its `length_curve` (long branches low, short ones at the top) and many short ones along a thin trunk, so only
the *twigs* of those scans are used, as the pictures on its cards. A full-grown fir has 5,000 triangles, a Winter Mother 36,000 to 55,000, of which there are nine.

### Needles

`tools/generate_tree_scans.py` cuts whole sprays of needles out of the scans' twig textures (`SPRAYS`), makes the thin needles a little thicker, or they vanish at some distance, and
puts four different clusters of them on a card, as with leaves. The larch's tufts are drawn in code, for there is no scan of one. The leaf map has a grey for each spray.

## The trees of the Gloamwood

Made in #412: the tallest trees of the continent, and the first between whose roots one can walk.

| Kind | Species (`data/trees/`) | What tells it from the others |
|---|---|---|
| Gloamwood giant | `giant_sapling` 3 m, `giant_young` 19 m, `giant` 52 m, `giant_broad` 44 m, `giant_old` 62 m; `giant_vines` | buttress roots of 5 to 8 m, higher than a person; the first branches at 15 to 20 m; blue-green leaves, silver from below |
| Duskleaf | `duskleaf_sapling` 2 m, `duskleaf_young` 7 m, `duskleaf` 14 m, `duskleaf_forked` 13 m, `duskleaf_old` 17 m | blue, and violet where it turns; a smooth, dark trunk |
| Alder | `alder_young` 6 m, `alder` 15 m, `alder_stems` 12 m | teal, upright, on a few roots over the wet ground |
| Willow | `willow` 11 m, `willow_old` 10 m | its twigs hang down to the ground |
| Bellwillow | `bellwillow` 10 m, `bellwillow_broad` 9 m, `bellwillow_low` 6 m | silver, full of pale pods that glow a little |
| Giant fern | `giant_fern_young` 1.3 m, `giant_fern` 2.4 m, `giant_fern_tall` 4.9 m | fronds of 4 m that arch over one's head |

What the generator had not yet, and a species can now have. Each is described above [`tools/generate_trees.gd`](../../tools/generate_trees.gd):

- **`buttresses`**: roots like walls round the foot of the trunk: how many, how far they reach (`reach`), how high and thick they are where they leave the trunk, how deep in the ground (`depth`), and how many of them fork (`forks`). They are part of the bark in every
  LOD, and **solid as they are drawn**: `TreeField` takes the faces of such a tree, as of a hollow one, and not a round trunk. Between two there is room for a person up to the trunk.
- **`hangs`**: what hangs from the branches, moss or vines, on cards of their own: how many, how long, from which height to which, and how far above the ground they end (`clear`).
- **`fronds`**: the leaves of a fern, each a strip that rises and arches over. The trunk can be nothing but a foot in the ground.
- **Moss on the bark** ([`mossy_bark.gdshader`](../../scenes/world/mossy_bark.gdshader)): the moss of the ground climbs the foot of the giants and lies on what faces up.
- **Silver below**: `under_color` and `under_strength` of a leaf material colour a leaf that is seen from behind.

**So high a tree is a tree for longer**: one stands right below it while its crown is 40 m up. From a height of 36 m on, a tree has its levels of detail and its picture farther away, in proportion (`TALL` in `trees.glsl`, #412).

## The trees of the Southwood

Made in #413. Oaks, beeches and pines are those of the Elderwood and the Northfirs; new are the oaks that glow, and shapes for open land and for the coast.

| Kind | Species (`data/trees/`) | What tells it from the others |
|---|---|---|
| Lantern oak | `lantern_oak` 17 m, `lantern_oak_low` 14 m and wider than high, `lantern_oak_hollow` 14 m, with room for a person | a very old oak, with moss in the furrows of its bark and on its boughs that glows at night |
| Spreading oak | `oak_spreading` 14 m, 23 m wide | a short trunk, and limbs that go out level: an oak that never had a neighbour |
| Umbrella pine | `pine_umbrella` 18 m | a bare, reddish trunk under a crown like an umbrella |
| Bent pine | `pine_windbent` 13 m | grew up leaning, in the wind from the sea |

- **The moss** ([`lantern_bark.gdshader`](../../scenes/world/lantern_bark.gdshader)): the alpha of the bark's albedo says how deep a furrow is. There the moss begins; at the foot of the trunk and on what faces up it swells over the
  ridges. It glows, most where it is thickest, slowly brighter and dimmer, a piece of the trunk at a time; by day only a trace of that is left (`glow_by_day`), and one sees green moss. More of it hangs from the boughs (`hangs`).
- **At night the crown is lit from within**: `lamp_strength` of the leaf material, by the distance from the trunk. [The pictures from afar](#from-afar) have the moss and that light too, brighter the farther they are, so one finds the grove by it.
- **The ground round the foot** has its light from [`EmberLights`](../../scripts/world/ember_lights.gd), as round the emberroots: the six nearest trees that glow (two on the lowest setting), beside [those of the mushrooms and crystals](world-building.md#mushrooms-crystals-and-ice), each in the colour of its kind; that of moss hangs higher and reaches farther.
- **`solid_as_drawn`** in the data of a species: it is solid as it is drawn, as the hollow ones and those with buttresses are, and not as a round trunk that also closes the room between its roots.
- [`tests/test_lantern_oaks.gd`](../../tests/test_lantern_oaks.gd) looks at the light, walks up to each of these trees from all sides with the player, and into the hollow one.
- **A part of a forest can have its own leaf colours**, as the wine wood does ([Leaf colours](#leaf-colours)).

## The trees of the open land

Made in #414, for rows, orchards, water, the coast and the hills; the pear tree in #564, for one place in the farmland. All the others that stand there are those of the forests.

| Kind | Species (`data/trees/`) | What tells it from the others |
|---|---|---|
| Poplar | `poplar` 21 m, `poplar_tall` 27 m, `poplar_young` 11 m | a column: its branches go up along the trunk. Butter gold in a row |
| Apple | `apple` 6.5 m, `apple_old` 7 m high and 9 m wide | low, crooked and green, full of apples that are red on the side of the sun |
| Pear (draft) | `pear_old` 14 m high and 8 to 10 m wide | higher and narrower than an apple tree: its boughs go steeply up, and their ends hang over. Dark green, with small brown-green pears, and a bark in dark blocks |
| Cherry | `cherry` 9 m, `cherry_low` 8 m | round, in gold and red, with a dark red bark |
| Osier, pollard willow | `osier` 4 m, `willow_pollard` 8 m | a sheaf of straight rods; a thick stump with a head of twigs |
| Bent birch | `birch_windbent` 7 m | grew up in the wind, all to one side |
| Verdigris tree | `verdigris` 15 m, `verdigris_leaning` 13 m, `verdigris_young` 6 m | bark like old copper, brown in its cracks and green on what the weather reaches, and leaves of the same green |
| Parasol tree | `parasol` 17 m, `parasol_low` 14 m, `parasol_young` 7 m | flat layers of rose-coloured leaves above each other, with sky between them |

- **`storeys`** in a species' data makes such layers: the lowest at `from` metres, one each `each` metres above it, and how `flat` they are. Branches, leaves and what is solid all move up or down towards the nearest one. A leaf card is
  not made quite as flat as its layer, or nobody would see it from the side.
- **Apples and cherries** are drawn by `tools/generate_tree_scans.py` as the berries are: `smooth`, some way `before` the twig so that leaves don't hide them, and an apple has a `blush` on one side. A `pear` has a neck, and specks of rust instead of a blush.
- **Steeply up, and hanging over at the ends** (the pear) needs nothing of its own: the boughs have a positive `up_force` in `branch_levels`, and the branches on them a strongly negative one.
- **They have a colour of their own**, but for the poplars, the pollards and the bent birches, which take the palette of [their region](world-building.md#the-trees-of-the-open-land).

### The windharp

Made in #457, for the passes and the summits: `windharp` (5.4 m high), `windharp_low` (4.2 m high and 6 m wide) and `windharp_twin` (6.4 m, on two trunks). The generator makes round branches, and this is a flat fan with holes in it,
so `"fan"` in the data of a species has [`tools/windharp_shape.gd`](../../tools/windharp_shape.gd) make it instead:

- **It is drawn flat first**: broad boughs that end in tines, as an antler does, and run into each other where they meet; out of those come the holes, in rows along each bough, and slits. That becomes a skin on both sides, round towards every edge.
  The keys (`trunks`, `boughs`, `spread`, `long`, `wide`, `thick`, `lean`, `cup`) are explained in the tool.
- **It leans and curves downwind**, along its own z, so who places it turns it across the wind. Six roots hold it.
- **The wood** is that of the palewood in grey (`windharp_bark.tres`), without its light at night, and its grain runs along each bough.
- **It is solid as it is drawn** (`solid_as_drawn`), up to 2.6 m; no hole is wide enough to get stuck in.
- 9,000 to 14,000 triangles near by, 2,300 to 3,400 in the last level of detail. The holes are large enough to show in [its pictures from afar](#from-afar) too.

## The undergrowth

Made in #409; the owner approved how it all looks on 2026-12-27 ("the plants look real enough"). Where it stands is in [The undergrowth](world-building.md#the-undergrowth).

**Bushes and saplings** are species like the trees (`data/trees/`), and stand among them:

| Species | What it is |
|---|---|
| `bramble`, `bramble_large` | arching canes to the hip, 2.5 m wide, and to the shoulders, 4.5 m wide; with blackberries. Solid in the middle |
| `elder` | 4.5 m, a few crooked stems, black umbels |
| `hawthorn` | 4.5 m, a short trunk and a dense crown with red haws |
| `wild_rose`, `wild_rose_low` | 1.8 m and lower, canes that arch over, full of open pink flowers, for the open land (#416, approved) |
| `moonberry` | a round bush with pale berries, which glow by themselves (`glow_color` and `glow_strength` of its leaf material): by day one hardly sees it, at night from afar (#416, approved) |
| `berry_bush` | to the waist, 1.6 m wide: nine thin stems, broad toothed leaves from the scan LeafSet014, and red berries that hang in strings, as redcurrants do (#333, draft). It is for gardens and for where one picks berries; it replaced the sample bush of #92 |
| `oak_sapling`, `beech_sapling`, `birch_sapling` | 1.6 to 2.5 m, in the forest's colours. Without `collision_max_height`, so one walks through |

**Ivy** is on a trunk that is otherwise the same tree: `oak_tall_ivy` has `"like": "oak_tall"`, which gives it all settings that it has not itself, and `"ivy"`, how high it climbs and in how many
strands. The tool lays clumps of leaves along those strands, in every LOD. Its material has `keeps_own_colour`, so it stays green on a red tree. From afar it has the pictures of the tree without
ivy: beyond 115 m on Medium the ivy is gone.

**The small plants** are meshes of their own, near by and lighter for farther away, that [`tools/generate_plants.gd`](../../tools/generate_plants.gd) builds in code into
`assets/plants/`: `fern`, `fern_young`, `nettle`, `bluebell`, `primrose`, `foxglove`, `ladys_lantern` and `duskbell`, and for the Southwood (#413) `daisy`, `yarrow`,
`bluewick`, upright blue spikes, and `lavender`. For [the open land](world-building.md#the-meadows) (#416, approved) there are 18 more, each with a shape of its own: `poppy`, `cornflower`, `buttercup`, `clover`,
`lupin`, `thistle`, `aster`, `crocus`, `tansy`, `scabious`, `thrift`, `pennybright`, `foamcup`, `sunthread`, `starmallow_damp`, `blue_flag`, `snowbell` and `ling`, a low heather.

- **One texture for all** (`plants.webp`), so one material: the leaves of the fern, the nettle, the foxglove and the primrose come from scans, and the bells, petals, stalks and long leaves are
  drawn, by [`tools/generate_plant_textures.py`](../../tools/generate_plant_textures.py). The colour of a flower is in its vertices.
- **No two are alike**: each has its own size, turn, lean and tint, and only some of its fronds or stalks.
- **They move** ([`plant.gdshader`](../../scenes/world/plant.gdshader)): each frond sways in its own time, as strongly as [the wind](wind.md) blows, and the player's feet push it aside.
- They have the light and the shade [under the trees](#under-the-trees), as everything has.

```sh
tools/generate_plant_textures.py --only plants && godot --headless --import
godot --headless -s tools/generate_plants.gd -- --only fern
```

A new plant needs a function there. The shader has lists for 16 (`PLANTS` in `grass_tufts.glsl`), of which 12 are taken. One that `undergrowth.json` gives a `cover` of 0 grows only in the parts that name it.

## Dead wood and boulders

Made in #400, for the Northfirs in #411, for the Gloamwood in #412 and for the palewoods in #454. Where they lie is in [Dead wood and boulders](world-building.md#dead-wood-and-boulders). [`tools/generate_fallen.gd`](../../tools/generate_fallen.gd) builds the 53 kinds into `assets/fallen/`, each a scene with three levels of detail
and its solid shapes:

- **Made in code, in the barks of our own trees**: the uprooted oak, beech and birch, with a root plate that has earth and roots on it, their logs, snags and branches, and the roots of oak and beech. So a fallen beech is a beech.
- **From CC0 scans of Poly Haven**: eight mossy boulders (`rock_moss_set_01` and `02`), two old stumps, an old log and an old limb. [`tools/generate_fallen_scans.py`](../../tools/generate_fallen_scans.py) downloads them and makes their
  textures softer and calmer, as [the leaves and the barks](#leaves-and-bark-from-scans) were. They are imported with mipmaps and compressed for the GPU, as those of the rocks: without mipmaps they shimmer from afar (#432). The red `boulder_01` and the root clusters, which stand in red earth, were left out.
- **What people sawed** (#410, for the Brookwood): `oak_sawn` and `beech_sawn`, stumps with a flat, light cut; `sawn_log`; and `cordwood`, short pieces stacked between two stakes. Made in code too, in the same barks.
- **Of firs** (#411): `fir_trunk`, long and straight; `fir_hung`, which broke at the height of a man and still hangs on its stump; logs, snags and branches; and for the woodcutters `fir_sawn`, `fir_pole` and
  `log_stack`, a pile of trunks 6.6 m long.
- **Of the Gloamwood** (#412): `giant_trunk`, 34 m of a fallen giant: its roots stand up higher than a house's door, and its far end has sunk into the ground, so that one steps onto it there and walks up along its back; `giant_log` and
  `giant_bough`; and trunks, logs and branches of duskleaf and alder.
- **Of palewoods** (#454): `pale_trunk`, `pale_limb` and `pale_splinters`, long white splinters in a heap. Bare wood all through, on which no moss grows.
- **Three huge boulders** (`crag_a` to `crag_c`), as large as a small house, which the owner asked for: other proportions of three of the scans, with four times the triangles, and a coarser structure of rock over the texture (`crags.tres`), which would be
  blurred at that size.
- **What is solid** of a scan is its nearest mesh itself, so that one stands on what one sees, and so are the trunk and the logs of a giant (`as_drawn`); of what else is made here, convex shapes along the trunk and the thicker branches.
- **One shader** ([`fallen.gdshader`](../../scenes/world/fallen.gdshader)) makes each belong to its place: the ground's own moss grows on what faces up and hangs down its sides, how much is up to the piece, earth lies at its foot, and rain wets it.

```sh
tools/generate_fallen_scans.py && godot --headless --import   # the textures; it downloads the scans once, and checks them
godot --headless -s tools/generate_fallen.gd -- --only oak_trunk
```

A new kind needs an entry in `KINDS` there, and its extent in `fallen.json`.

## Rocks

Made in #417. Where they lie is in [The rocks](world-building.md#the-rocks), and what there is of each family in [Nature](nature.md#rocks). There are 42 kinds in `assets/rocks/`, each a scene with three levels of detail; the mossy ones are those
[of the woods](#dead-wood-and-boulders).

- **The small and middle ones are CC0 scans of Poly Haven**, eight boulders and rocks, in the colour of their family: [`tools/generate_rock_scans.py`](../../tools/generate_rock_scans.py) downloads them, makes their textures softer and calmer, as those
  [of the leaves](#leaves-and-bark-from-scans), and moves their colours most of the way to that of the family (`FAMILIES`).
- **The large ones are shapes made by code**: a scan that is made as large as a house has no detail of that size. [`tools/generate_rock_shapes.py`](../../tools/generate_rock_shapes.py) builds each as a solid out of blocks, beds, joints and hollows, worn
  by noise, and takes its surface with how much sky each place sees and where its edges are. They wear a tile of a scan of their family, from three sides, so that it is as fine as on the small ones.
- **What is solid** is the nearest mesh itself, so that one stands on what one sees.
- **One look for both** ([`rock.gdshaderinc`](../../scenes/world/rock.gdshaderinc)): moss on what faces up, snow or sand that lies on it and is blown against its foot, earth at its foot as the ground slopes there, on the coast the dark of the water with weed
  below it, and rain.
- **The ground's own rock has their colour** (#417): each region gives a tone (`"tone"` in `rocks.json`), by which [`ground.gdshader`](../../scenes/world/ground.gdshader) multiplies the colour of the ground's rock, scree and blocks, as much as `"by_region"`
  in [`ground_mix.json`](../../data/world/ground_mix.json) says. The ground's textures are the same everywhere.

```sh
tools/generate_rock_scans.py --only granite && godot --headless --import     # textures; it downloads the scans once, and checks them
tools/generate_rock_shapes.py --only granite_tor                             # a shape, in ~/.cache/rpg-worldgen/shapes/; about 1 minute for a large one
godot --headless -s tools/generate_rocks.gd -- --only granite_tor            # the scene, and its size in assets/rocks/sizes.json
```

A new kind needs an entry in `KINDS` of `generate_rocks.gd`, and one in `"kinds"` and a set of `rocks.json`.

## Mushrooms, crystals and ice

Made in code (#419), by [`tools/generate_wonders.gd`](../../tools/generate_wonders.gd), in `assets/wonders/`; where they stand is in [World building](world-building.md#mushrooms-crystals-and-ice). No library that we may use had scans of them, but for the cracks in the
ice. Glow, shape and size mark what is magic about them, and not their colour.

- **Mushrooms**: a stem that bends, a cap that is turned round it, uneven, with gills below, and for some a ring or tiers; each level of detail is made anew with fewer sides. The gills of a large one are really there near by. `mushroom.gdshader` gives them their
  fibres (of the bark of a beech), warts and moss, and lets the sun through the cap.
- **Crystals**: prisms of six sides that grow out of a boulder of `assets/fallen/` or `assets/rocks/`, close together in the middle and small round it. `crystal.gdshader` looks up the cracks some way behind each face, so that one sees into them.
- **Ice**: shapes of [`tools/generate_rock_shapes.py`](../../tools/generate_rock_shapes.py), as the towers of [the rocks](#rocks), with their rock apart, so that each has its own look. `ice.gdshader`: blue where it is thick, white where it is thin, and snow on top.
- **What glows** has a last surface with `halo.gdshader`, a shine that turns to the camera and is there only at night.

## Cacti and other plants of the desert

What grows and stands in the Ochre Waste (#415), approved. The same tool builds it into `assets/wonders/`, with the shapes of [`tools/desert_shapes.gd`](../../tools/desert_shapes.gd); where it stands is in
[World building](world-building.md#the-ochre-waste). Each is made anew for each level of detail, from the same trunk and arms with fewer sides and fewer leaves, and there are two or three of most, so that one does not meet the same one again.

| Kinds | What they are |
|---|---|
| `column_a`, `_b`, `_c` | columns of 3.4 to 8.3 m with up to five arms, ribs that are really there, spines near by, and white flowers on their ends |
| `organ_a`, `_b` | invented: 8 to 15 blue-grey pipes close together, up to 4.7 m |
| `barrel_a`, `_b`, `paddle_a`, `_b`, `cushion_a`, `_b` | barrels with a ring of orange flowers, pads with red fruit, and low domes of small globes under pink flowers |
| `coil_a`, `_b` | invented: one that winds up round nothing, 2.6 m high, and one that rolls itself up at its end as a young fern |
| `date_palm_a`, `_b`, `_c` | 11 m, one of 8.5 m that leans, and a young clump: fronds of two halves that stand up as a V, the old ones dry, and bunches of dates |
| `thorn_tree_a`, `_b`, `thorn_bush_a` | a trunk that forks until its branches lie level, under a flat, thin crown |
| `glassthorn_a`, `_b`, `_c` | invented: black, crooked branches with bunches of amber thorns |
| `dead_tree_a`, `dead_trunk_a` | bare grey wood |
| `scrub_a`, `_b`, `dry_grass_a`, `sunthread_a`, `gazania_a` | a dry bush, tufts of grass and of golden threads, and orange flowers. One walks through them, and through the thorn bush |
| `mound_a`, `_b`, `_c` | termite mounds of 1.4 to 6.3 m |
| `bone_skull`, `bone_ribs` | a skull with horns, and the back and the ribs of something long; large ones are of the same shapes |

- **The cacti are made in code**, with [`cactus.gdshader`](../../scenes/world/cactus.gdshader): a waxy skin, darker between the ribs and corky at the foot, with a cushion of spines at each step along a rib. From afar the cushions go over into their mean colour, so that nothing flickers.
- **Leaves** are cut out of `desert_leaves.webp`, which [`tools/generate_desert_textures.py`](../../tools/generate_desert_textures.py) makes: half a frond, grass and sunthread are drawn, and the twigs of the thorn tree have the scanned leaflets of
  LeafSet013 with pale thorns between them. [`desert_leaf.gdshader`](../../scenes/world/desert_leaf.gdshader) moves them in the wind and lets the sun through.
- **The glassthorn lights up against the sun** ([`glassthorn.gdshader`](../../scenes/world/glassthorn.gdshader)): the light comes through its thorns, most when one looks towards the sun. It does not glow, and at night it is dark.
- **From scans** (Poly Haven, CC0): the dry bush (Wild Rooibos Bush), the leaves and the flower of the gazania (Flower Gazania), the fallen trunk and the wood of the dead tree (Dead Quiver Trunk) and the bark of the palm (Palm Tree Bark). Scans of cacti, palms
  or thorn trees were not found there on 2026-12-28.
- **Mounds and bones** are shapes of [`tools/generate_rock_shapes.py`](../../tools/generate_rock_shapes.py), as the towers of [the rocks](#rocks).
- **Solid** is the wood, the body of a cactus, a mound or a bone, exactly as it is drawn; not the leaves, the thorns, the spines and the flowers.

```sh
tools/generate_desert_textures.py && godot --headless --import
godot --headless -s tools/generate_wonders.gd -- --only coil_a
```

## The gardens of the desert

What people keep by the water of the desert's settlements (#450), approved by the owner on 2026-12-30; which settlement has what is in [World building](world-building.md#the-gardens-by-the-water). All of it is made and drawn in code, by the same tool with the shapes of
[`tools/garden_shapes.gd`](../../tools/garden_shapes.gd):

| Kinds | What they are |
|---|---|
| `garden_greens`, `garden_onions`, `garden_beans`, `garden_glass`, `garden_fallow` | beds of 3 by 1.4 m with a low wall of mud, uneven as hands make it: chard and lettuce in rows, onions, beans on tents of poles, seedlings under bells of blown glass, and one that lies fallow, with dry stubble |
| `garden_melons`, `garden_herbs` | round beds with a rim of stones: melons among their leaves, and lavender, sage and dill |
| `garden_ditch`, `garden_ditch_head`, `garden_ditch_end` | a ditch with mud banks and water in it, 2 m at a time, the basin into which the water is poured, and its end. They go into each other |
| `garden_sweep` | a well sweep: a beam on two pillars of mud, with a weight behind and a scoop in front |
| `garden_jar`, `garden_jars` | water jars of clay, one with a scoop on its lid |
| `garden_spoons` | copper spoons that hang from a pole and turn birds away |
| `garden_fig`, `garden_pomegranate` | small trees with their fruit, 3 and 2.4 m high |

- **The leaves** are of `garden_leaves.webp`, drawn by [`tools/generate_desert_textures.py`](../../tools/generate_desert_textures.py), under the shader of the desert's other leaves.
- **One walks over a bed and a ditch**: a rim is 20 cm high, which is a step. The plants are walked through; a jar, a pillar and a trunk are solid.
- **No grass grows round them**, within 0.9 m (`TRODDEN` in [`WonderField`](../../scripts/world/wonder_field.gd)): people walk there, and in the high grass of an oasis nobody would see a bed. Under the trees it does grow.

## The water plants

Made in #418 (approved). Where they stand is in [The water plants](world-building.md#the-water-plants). [`tools/generate_water_plants.gd`](../../tools/generate_water_plants.gd) builds them into `assets/plants/`, in
the same way as the small plants of [the undergrowth](#the-undergrowth), each near by and lighter for farther away:

| Plant | What it is |
|---|---|
| `reed` | 30 stalks with long leaves and brown plumes, up to 2.6 m, and higher in deeper water |
| `bulrush` | narrow leaves from the foot, and brown heads up to 2.2 m |
| `water_lily`, `yellow_water_lily` | nine leaves that lie on the water, with two flowers, on stalks that the shader makes as long as the water is deep |
| `yellow_iris`, `blue_iris` | a fan of sword-shaped leaves, and flowers up to 0.95 m |
| `starmallow` | invented: a branched mallow with large, pale pink stars |

- **Reeds and bulrushes also have a whole stand of 4 m**, `reed_afar` and `bulrush_afar`: a few cards with a picture of a belt, for the other side of a lake.
- **Their texture is drawn** (`water_plants.webp`, by [`tools/generate_water_plant_textures.py`](../../tools/generate_water_plant_textures.py)), because there are no free scans of these plants (looked for at Poly Haven and ambientCG on
  2026-12-28). Only the leaf of the starmallow comes from one.
- **They move** ([`water_plant.gdshader`](../../scenes/world/water_plant.gdshader)): gusts run over a whole belt, and lilies ride on the small waves. Each vertex knows where the foot of its stalk is (`CUSTOM0`), so that a stalk or a leaf goes aside as a whole.

```sh
tools/generate_water_plant_textures.py && godot --headless --import
godot --headless -s tools/generate_water_plants.gd -- --only reed
```

## To look at one by day and at night

A new tree, rock, mushroom, plant or piece of dead wood is designed and judged in a small scene of its own (#483): the real player beside it on a bare piece of ground, with the game's light, sky and wind. It works on a fresh checkout, without `world_build/`; only `godot --headless --import` has to have run.

```sh
godot scenes/debug/asset_look.tscn -- --show striderwood                                     # an id of assets/trees, rocks, wonders, fallen or plants
godot scenes/debug/asset_look.tscn -- --show dewlight --show glowcap_a --hour 23             # some beside each other, at night
godot scenes/debug/asset_look.tscn -- --show oak_broad --palette elderwood --ground leaves_large --wind strong
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . scenes/debug/asset_look.tscn -- --show dewlight --hour 14 --hour 23 --out DIR   # pictures: DIR/14.jpg and DIR/23.jpg, in some 20 s
```

- **Walk round it** as in the game. **H** goes on to the next hour (14, 19.5 and 23, or those given), **V** to the next wind.
- **`--palette`** gives the leaves the colours of [a forest](#leaf-colours); **`--ground`** is a texture of `assets/ground/`, such as `moss`, `leaves_large`, `desert_gravel` or `snow_soft` (`soil_turf` if not given).
- **`--rain 1`** or **R** lets an umbrella tree and a weathervane thistle feel rain; none is seen to fall.
- **What glows does so as in the game**, with the light that it throws on the ground and on the player.
- **What it does not show**: other trees round it and the shade of a forest, a slope, how it looks from far away, and how often one meets it. For that, [try it on a few tiles of the world](world-building.md#a-few-tiles-at-a-time).

It is for one's own eyes while designing. The sheets that compare levels of detail, a group or a row are those of `tools/render_tree_review.gd`, [below](#the-spike).

## From afar

Decided and made in #408, for the [trees on the continent](world-building.md#the-trees), where thousands are in view.

- **A level of detail goes over into the next one a little at a time**: over 7% of the distance both are there, while the leaf cards of the one come and
  those of the other go, one after another. So nothing jumps while one walks. `Scatter`, in the village, still swaps them at 50 and 100 m.
- **Farther away a tree is a picture** of itself ([`tree_far.gdshader`](../../scenes/world/tree_far.gdshader)), two triangles that turn to the camera.
  [`tools/render_tree_pictures.gd`](../../tools/render_tree_pictures.gd) takes 32 of each kind, from eight sides and four heights, into `assets/trees/far/`.
- **The pictures have no light and no leaf colour**: only how light a place is, how ripe the leaf there, whether it is bark, and which way it faces. So each tree keeps its own
  colour of the palette, and the sun, dusk and the shade light it as they do the near ones.
- **A trunk is drawn from however far away** (#472): what fills less than half a pixel is left out, and without their trunks the crowns hung in the air. So in the one column of pixels where the trunk stands, a trace of bark is enough (`thinnest`). It is
  only that column, or a bare crown would become a blob.
- Pictures throw shadows too, from where the meshes no longer do.

**Take the pictures anew when a tree changes**, or when a new kind is in `data/world/forests.json`:

```sh
xvfb-run -a godot --path . -s tools/render_tree_pictures.gd -- --only beech_old
godot --headless --import
```

They are 10 MB for the kinds of the Elderwood (without the rare ones).

## Under the trees

The owner saw a first film on 2026-12-27 and approved how dense the forest is, its mix, its groups and how it looks from a hill; it had to be darker under the crowns, by light and shade and not by more trees.

The engine's light from the sky is as strong under a roof of leaves as in the open. So the floor, the trunks and the undersides of the crowns were too light, and at dusk they stayed
bright against the dark ground. Since #408 **the crowns take the light of the sky** from what is below them ([`canopy.gdshaderinc`](../../scenes/shaders/canopy.gdshaderinc)):

- `build_trees.py` makes a **map of the roof**: for each 4 m how much of the sky the crowns cover, and how high they reach;
- the ground, the grass, trees, props and characters read it. Right under the top of the crowns nothing is taken, and 13 m further down up to 60% of the light of the sky (`CANOPY_TAKES`);
- **the sun is still the shadows' own**, with its light patches on the floor. Only beyond the distance to which it throws shadows the same map takes the sun too, or the leaves at the far end of the wood glow when it is low.

Anything new that stands in a forest needs this in its shader: `painterly_light.gdshaderinc` says how.

## Leaves and bark from scans

The owner found the oak's first leaves, a generated picture of six large leaves, too perfect and too big (2026-12-27). So leaves are now **scanned ones**, with
their holes, tears and brown edges, and [`tools/generate_tree_scans.py`](../../tools/generate_tree_scans.py) makes the textures from CC0 scans (#407):

- **Four different clusters for each kind**, two by two in `<kind>_leaves.webp`. The tool puts the single leaves of a scan on a twig with side shoots, and bends, folds,
  turns and lights each of them in its own way, so some show their edge or their back, and some hide behind others. A card shows one of the four or its mirror image (`clumps = 2` in the
  leaf material).
- **The leaves are as long as real ones** on a card of the size that the tool has for the kind (`metres`): an oak's 8.5 to 14.5 cm with the stalk, a birch's 5.5 to 9.5 cm. A
  species' `leaf_size` makes them larger or smaller.
- **The leaf map** comes out of the same drawing.
- **Compound leaves and berries** (#409): the bramble's and the elder's leaves are put together from single ones, and berries lie over them.
- **[Needles](#needles)** (#411): sprays of the scanned twigs of a fir and a pine.
- **Fronds** (#412): a frond of the giant fern is put together from whole fronds of the scan fern_02. **Hanging moss** is drawn in code, in threads, and so are the bellwillow's pods.
- **Barks**, as an albedo and a normal map: giant, willow, duskleaf, fir, pine, beech, birch (from a cherry's bark, which has the same bands) and hazel. The tool changes their colours to those of the kind. The emberroot's has in its alpha
  where it glows, and the palewood's is bare wood (#410).
- **Only how light a leaf is comes from the scan.** Its colour is that of the kind (`color`), which shows when a tree has no palette.

Its scans are in `SCANS` and in [`CREDITS.md`](../../CREDITS.md). After a change to a leaf texture, put the new `leaf_light`, which the tool prints, in the leaf material, and build the species again.

## The spike

What the spike found, on Godot 4.8 (the addon was made on 4.6.2):

1. **Scripted and headless: yes, for building.** `CosmoTreeGen.new()`,
   `apply_preset()` and `generate()` run under `godot --headless -s`, a
   tree in about 30 ms (the oak: 6,338 / 2,530 / 954 triangles). The
   addon imports and parses cleanly on 4.8. Its own export,
   `export_gltf()`, runs only in the editor (it returns
   `ERR_UNAVAILABLE` outside, because it waits for the editor's import to
   write the LOD ranges and the external materials into the `.import`
   file), and a `.glb` can't keep shader materials anyway. So the tool
   saves a **Godot scene** (`.scn`) with the meshes in it and the
   materials linked; it needs no import step. Its bytes differ from build
   to build (Godot gives a saved scene's nodes random ids), but the same
   species always makes the same meshes. The addon's **impostor** (a
   billboard as the last LOD) needs a renderer to bake and is not used:
   LOD2 stays in view at any distance. The editor plugin is not enabled;
   the tool doesn't need it.
2. **Our own textures: yes.** The generator reads `albedo_texture` from
   whatever material it is given, a `ShaderMaterial` included: the bark's
   width and the species' `texel_density` set the bark's UV scale, and
   the leaf texture's aspect sets the cards' shape. The generator maps the
   bark by the distance round the trunk, so the grain slanted where the
   trunk widens and met in a V on the far side (#197). The tool therefore
   gives each trunk, branch and root a whole number of repeats round it,
   the same at every height, and leaves the addon unchanged: the grain
   follows the trunk, and the bark stretches a little at the flare and
   narrows towards the tips. The tool also **tapers the joins**: the
   generator starts a branch as a blunt tube inside its parent, so a thick
   one left the trunk like a sawn-off beam (#198). The underside of every
   branch that leans along its parent now starts two of its radii further
   down, in a point just under the parent's bark, in every LOD and for any
   species. Both our shaders name
   their albedo `albedo_texture`. The leaf textures are imported with
   mipmaps that keep their alpha-test coverage, so distant cards don't
   thin out.
3. **The painterly look: acceptable.** The crown reads as one soft mass,
   lighter on the sun's side, with the inner crown
   darker. Seen edge-on, some cards showed as thin streaks, most in the
   bush (the trees not since #407, the bush not since #333). **Wind works when scattered**: `Scatter` draws trees as
   `MultiMeshInstance3D`s, and a MultiMesh instance's transform is part of
   `MODEL_MATRIX`, so each copy sways in its own phase
   (`tests/test_painterly_foliage.gd` renders scattered oaks twice, 0.3 s apart: the
   frames differ with wind and are the same without). Scattered, a tree
   keeps its LODs: each LOD's `MultiMeshInstance3D` gets the LOD's
   visibility range, so only the LOD for the distance is drawn (#98; see
   "Dressing").

The sample oak, side-lit from the left and back-lit from behind, beside the
base body; below, its LOD1 and LOD2
(`tools/render_tree_review.gd --lods`, under `xvfb-run`):

![The sample oak](../images/trees_oak.jpg)

A group of oaks under the game's own sun, each with its own bark brightness;
below, the same group without (`tools/render_tree_review.gd --group`):

![Oaks with and without bark variation](../images/trees_oak_group.jpg)

The berry bush of #333, the same way as the single oak:

![The berry bush](../images/trees_berry_bush.jpg)

Build, import, and render for review (`--only` names the species):

```sh
tools/generate_tree_scans.py --only oak_leaves   # the leaves or the bark of a kind of tree
godot --headless --import
godot --headless -s tools/generate_trees.gd -- --only oak
xvfb-run -a godot --path . -s tools/render_tree_review.gd -- --only oak --lods
xvfb-run -a godot --path . -s tools/render_tree_review.gd -- --only oak --group
xvfb-run -a godot --path . -s tools/render_tree_review.gd -- --row --only oak --only beech_tall --palette elderwood
```

The village's trees and bushes (KayKit, Kenney and the Mossbrook bushes)
stay until species replace them, one asset at a time.
