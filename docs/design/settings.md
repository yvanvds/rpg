# Settings

The player's settings, and the graphics techniques they switch.

The player's settings (#214): one window, opened with **Settings** in the
main menu and with **Esc** in the game (until there is a pause menu). It has
four tabs, Graphics, Sound, Controls and Interface. Changing the keys and gameplay
settings come later.

![The settings window in the village, with the ultra preset](../images/ui_settings.jpg)

- **The window** (`SettingsScreen`, `scenes/ui/settings_screen.tscn`) is a
  `BvWindow` with a `BvField` per setting, one column, under section
  headings. A change is applied and saved at once; there is no Apply. In the
  game it stands at the right with no scrim, so the player sees what a
  setting does while changing it, and the game clock is paused, so the light
  stays the same meanwhile. Over the main menu it is modal. "Restore
  defaults" is in the footer.
- **The catalogue** (`SettingsCatalog`, `scripts/settings/`) lists every
  setting: its id, tab, section, label, hint, what it can be and its
  default. The window, the file and the checks follow from it, so a new
  setting is one entry there (with its value in each preset, when presets
  should set it) and the line that applies it.
- **The `GameSettings` autoload** holds the values and saves them in
  `user://settings.json`, never in the repo: only what differs from the
  defaults. A value that is unknown or wrong falls back to its default, and
  a damaged file to all of them. A script run with `godot -s` (the build
  tools and the tests) neither reads nor writes the file: it gets the
  defaults, so a committed render never depends on who made it.
- **`GraphicsApplier` is the one place that applies graphics settings**: to
  the renderer, the window, every `WorldEnvironment`, `Camera3D` environment,
  `DirectionalLight3D` and `VoxelGI`, the main viewport and the `SubViewport`s
  in the group `game_viewport` (the character creator's preview). What enters
  the tree later gets the current settings as it enters. Other viewports
  (icons, portraits) keep their own quality.
- **A setting only turns a technique on or off and picks its quality.** How
  it looks, such as the fog's density or the glow's threshold, is in
  [`world_environment.tscn`](../../scenes/env/world_environment.tscn), whose
  techniques are all off. The open world changes the fogs in its own copy
  ([A walk on the continent](world-building.md#a-walk-on-the-continent)).

| Section | Settings |
|---|---|
| Lighting | global illumination (off, SDFGI, or VoxelGI, offered only where the scene has one) and its quality; ambient occlusion (SSAO); indirect light (SSIL); reflections (SSR); contact shadows of the sun; volumetric fog, which also says how finely the beams of light [under water](world-building.md#under-water) are drawn: each off, low, medium, high or ultra; glow, on or off; and light under the skin, off or up to high |
| Shadows | shadow quality: the sun's atlas (2048, 4096, 4096, 8192 px), the filter, and how far the sun's shadows reach (0.6, 1, 1.5 and 2 times what the scene says: 80 m, and 400 m on the continent). The near splits don't go farther away with it, so near shadows stay as sharp; on High [they end nearer by](#what-shadows-cost-in-a-forest) |
| Quality | render scale (50 to 100%) and what upscales it (bilinear, FSR 1, FSR 2); anti-aliasing (MSAA off, 2×, 4× or 8×) and edge smoothing (off, FXAA or SMAA), see [Anti-aliasing](#anti-aliasing); model detail (the mesh LOD threshold: 2, 1, 0.5 or 0.25 px, and how dense [the grass](world-building.md#the-grass) is and how far it reaches); footprints: off, or how fine [the tracks in snow and sand](world-building.md#tracks-in-snow-and-sand) are and how far they reach; [glints on snow and sand](world-building.md#glints-and-what-the-wind-blows), on or off, and how much of them the wind blows and how far away: off, low, medium, high or ultra; [how finely the clouds are drawn](#clouds): low, medium, high or ultra; [how much rain and snow is drawn](#rain-and-snow): low, medium, high or ultra; skin detail, on or off |
| Display | window mode (windowed, borderless, fullscreen), window size, V-Sync, frame rate cap |
| Sound tab | [volume](#sound), from off to 100% |
| Controls tab | look down to dive ([Swimming](player-character.md#swimming)), and which key dives |
| Interface tab | interface scale, reduce motion (also: no [snow or sand blows](world-building.md#glints-and-what-the-wind-blows)), [the close view in a talk](conversation.md#the-camera) |

- **Presets** set the Lighting, Shadows and Quality sections. **Medium is the
  default and the game's look as it was before there were settings**: every
  technique off, but for a little light under the skin. Low lowers shadows, model detail and render scale (75%), leaves out the glints and what the wind blows, the light under the skin and the skin's detail, and
  smooths edges with SMAA instead of MSAA. High adds ambient occlusion,
  indirect light, contact shadows, glow and SMAA. Ultra has every technique
  on, with 8× MSAA and SMAA. Settings that are no preset's read "Custom".
  Medium is also the preset that has to run on a modest gaming laptop; High and
  Ultra may ask for more
  ([Ambition and hardware](art-direction.md#ambition-and-hardware)).
- **Multi-bounce ambient occlusion** (Godot 4.8) is on in `project.godot`; it
  was off, as in every project made before 4.8. The renderer reads it only at
  start, so it is no setting. With SSAO off it changes nothing that shows.
- **Characters** are kept out of what SDFGI builds (`gi_mode` dynamic, for
  every skinned mesh and everything on a skeleton's bones, such as a held weapon
  or a helmet): they take bounced light, but leave no ghost behind when they
  walk on.
- **Light under the skin** (#317) spreads the light a little inside skin (`under_skin` in
  [the skin's shader](art-direction.md#the-painterly-light)): the shadow of a nose gets a soft, warm edge.
  It costs 0.3 to 0.4 ms a frame on the owner's laptop as soon as any skin is in view, however little,
  which is most of what the painterly light costs more than the one before it.
- **Skin detail** (#301): pores from near, and light through ears and fingers
  ([The skin](art-direction.md#the-skin)). Without it the skin keeps its colours, muscles and bones, and
  freckles, moles and scars are drawn to 10 m instead of 20 (#360). The shader reads it
  from the global parameter `skin_detail`.
- **Contact shadows are not blurred** (`shadow_contact_shadows_blur` 0): the
  blur is a noise pattern that only temporal anti-aliasing hides.

[`tools/review_graphics_settings.gd`](../../tools/review_graphics_settings.gd)
renders the village with each technique on alone and with the presets, and
times a frame of each. By day, over the square and by the entrance path:

![The square: each technique alone, and the high and ultra presets](../images/settings_techniques_square.jpg)

![A character, an oak and a berry bush: each technique alone, and the high and ultra presets](../images/settings_techniques_close.jpg)

A frame at 1920 × 1080 on an RTX 5070 Laptop GPU, in milliseconds (16.7 is
60 fps), each technique at high. High is from before #427, which made its shadows cheaper: in a later run by 0.3 ms over the square and 1.2 ms by the character.

| | Square | Character |
|---|---|---|
| Defaults (medium) | 1.0 | 1.5 |
| SDFGI | 3.1 | 3.8 |
| SSAO | 1.7 | 2.3 |
| SSIL | 1.7 | 2.4 |
| SSR | 1.6 | 2.1 |
| Contact shadows | 1.5 | 2.1 |
| Volumetric fog | 1.2 | 1.7 |
| Glow | 1.2 | 1.8 |
| Low | 0.7 | 1.0 |
| High | 2.7 | 4.0 |
| Ultra | 6.5 | 8.0 |

What the techniques do to the current art: the hair, the leaves and the
terrain hold up with each of them. Reflections and glow show little by day,
because hardly anything in the village is smooth or bright enough yet.

**Shade with global illumination** (#251, #252, #254). SDFGI takes the place of the
ambient light, the even blue-grey that keeps skin and bark their own colour in
shade. What it measures instead is much darker and has the ground's colour,
and light from the sky's ground half leaks up through the terrain, which is
one thin sheet. So shaded skin went orange, or brown at dusk, bark olive,
and props and the ground nearly black at dusk and at night.
Four things put it right, none of which does anything with SDFGI off:

- The painterly shaders add a soft, cool **fill light** while SDFGI is on
  (`painterly_gi_fill()` in
  [`painterly_light.gdshaderinc`](../../scenes/shaders/painterly_light.gdshaderinc)):
  part of the ambient light, as bright as the sun is by day. As
  the sun fades to moonlight it dims less than the sun does, because the ambient
  light does too; without that, characters and bark were darker at night than with
  SDFGI off (`gi_fill_night`, #254). At dusk and dawn the sky gives most of the
  light and the sun hardly any (`gi_fill_dusk`): `SunCycle` tells the shaders how
  far it is by the global uniform `twilight`, and at night the fill has the
  cooler colour of [the night's ambient light](day-and-night.md#the-light) (#379). A shader can neither
  read nor weaken SDFGI's own light. `GraphicsApplier` tells the shaders
  through the global uniform `gi_fill`. Taking this fill from the fill lights
  below was tried: scaled for the day, it was too bright at dusk and at night.
- Every other material (the starter sets' props, the terrain) has no shader of
  ours to do that in, so three **fill lights** do it: `GiFill1` to `GiFill3` in
  `world_environment.tscn`, in the group `gi_fill_light`, which
  `GraphicsApplier` shows only with SDFGI. They are directional lights
  without shadows, highlights or bounce, from three sides and low (10°), so
  they light upright sides evenly and the ground about half as much, which
  is what each lacks. They have the ambient light's colour, and `SunCycle`
  dims them at night, less than it dims the ambient light, since SDFGI finds
  almost no light in a dark sky (#379). The painterly shaders
  ignore them (`painterly_light()`), and know them by having no specular
  light: **a sun must have some**.
  They leave out the continent's water, which has
  [the sky's own light](world-building.md#the-water-and-sdfgi) (#297).
- The sun bounces less off the ground (the sun's `light_indirect_energy`,
  0.3 in `world_environment.tscn`).
- SDFGI's occlusion is on there, which stops most of the leak.

SDFGI's own energy (0.5 to 2) and bounce feedback (none) were tried first, and
did not bring the colour back. The painterly shaders' fill, by day and at dusk,
on dirt and on grass (before the fill lights):

![A character on dirt and on grass, by day and at dusk: the defaults, and SDFGI and ultra before and after #251](../images/settings_sdfgi_shade.jpg)

The fill lights, by day, at dusk and at night:

![The barrel, the bushes and the ground by day, at dusk and at night: the defaults, and SDFGI and ultra before and after #252](../images/settings_sdfgi_fill_lights.jpg)

The painterly shaders' fill at dusk, at sunset and at night:

![A character, bark and a barrel at 19:00, 20:00 and 23:00: the defaults, and SDFGI and ultra before and after #254](../images/settings_sdfgi_night_fill.jpg)

## Sound

**One volume for the whole game** (#520), from "Off" to 100% in steps of 5%, and 100% by default. One hears it change while
the slider moves, and it is there from the game's first moment. `GameSettings` sets it on Godot's Master bus, which all
sound goes through:

- **At 0 the bus is muted**, so nothing at all is heard.
- **The loudness is the slider squared**: 50% is 12 dB softer, which sounds about half as loud. With the plain number most of
  the slider would hardly change anything, and all of it would happen near 0.

**The buses** are in [`default_bus_layout.tres`](../../default_bus_layout.tres): **World**, for the sounds of the world
([the bees](plots.md#bees) are the first), goes to Master. A new sound of the world sets its player's `bus` to `World`;
voices can get a bus of their own beside it later, with a volume of their own.

The scenes that one tries things out in, [a house](houses.md#to-walk-through-one) and
[the walk](world-building.md#a-walk-on-the-continent), have the same settings window (Esc) and the same saved settings.

## What the presets cost on the continent

Low takes 41 to 51 % of what Medium does (#421). GPU time of a frame at 1920 × 1080 in [the walk](world-building.md#a-walk-on-the-continent), the presets by turns, on the owner's
laptop (RTX 5070 Laptop, 2026-12-28, no other render going on; the middle one of three turns, which mostly differed by less than 0.1 ms). High is as it is since #427, measured later that night:

| At, and looking to | Low | Medium | High |
|---|---|---|---|
| deep in the forest, the dearest of the three measured there (`-1200,-3000`, 90°) | 3.6 ms | 9.0 ms | 17.8 ms |
| deep in the forest, elsewhere (`-125,-1650`, 90°) | 2.9 ms | 6.6 ms | 14.7 ms |
| a brook in the wood (`-1863,-3730`, 90°) | 2.2 ms | 4.7 ms | 12.0 ms |
| the forest's edge (`-900,-470`, 323°) | 3.6 ms | 7.2 ms | 14.2 ms |
| the shore of Mirrormere (`mirrormere`, 0°) | 4.8 ms | 9.4 ms | 16.2 ms |

It adds up from everything that Low lowers. At the first place, of Medium's 9.0 ms, by itself: shadow quality saves 1.8 ms, a render scale of 75 % 1.9 ms, no MSAA 1.5 ms (1.2 with SMAA in its place)
and model detail 1.3 ms. There are no clouds in the walk; with them Low saves [more](#clouds).

### What shadows cost in a forest

The size of the sun's atlas, and little else (#427): in a forest each of its four splits is full of leaves, and 8192 px has four times as many pixels to fill with them as 4096. High had 8192, and at the first place above
a frame took 24.1 ms. One thing at a time as Medium has it, and otherwise High's (at 14:00, by turns, as below):

| High with | ms |
|---|---|
| an atlas of 4096 px | 15.7 |
| Medium's filter | 23.8 |
| Medium's reach | 23.9 |
| splits that don't blend | 24.5 |
| all of Medium's shadows | 15.1 |
| no shadows of the sun at all | 11.1 |

So **High has an atlas of 4096 px, and shorter splits**: the first ends at half as many metres as the scene says, the second at three quarters and the third at nine tenths. On the continent that is 20, 60 and 180 m, so shadows
within 20 m are as sharp as they were with 8192 px, and twice as sharp as on Medium; from there on they are up to half as sharp as they were. The first split never ends nearer than 8 m (`NEAREST_SPLIT`), or the player would be past it in the village.
There, High's shadows near by are as sharp as Medium's, with a softer filter. In stills and in motion, in the wood and in the open, at 14:00 and at 16:30, we saw no difference with 8192 px. In ms, by turns in one run at 14:00:

| At | High before | High now | High with Medium's shadows |
|---|---|---|---|
| `-1200,-3000` | 24.2 | 16.8 | 15.2 |
| `-125,-1650` | 16.3 | 13.1 | 12.6 |
| `-1863,-3730` | 14.7 | 12.7 | 11.9 |
| `-900,-470` | 12.2 | 11.6 | 11.1 |
| `mirrormere` | 13.3 | 13.1 | 12.6 |

Ultra keeps 8192 px, for who has a GPU to spare.

## Measuring what a frame costs

**Compare only times of a GPU that is at work all the time.** The clock of a GPU follows its load, so one that rests between frames takes now less and now far longer for the same frame. That is most likely how Low
once came out as dearer than Medium (#421): the tool showed its frames, and under Xvfb that takes 50 ms for each, of which the GPU had something to do for only 5 to 15 %. The same frame of Low then took anything from
2.4 to 10 ms, and the mean of a turn 3.0 to 5.6 ms in one night and 10.8 ms the day before. Drawn one right after another, it was 3.3 ms in every turn.

- **[`tools/gpu_time.gd`](../../tools/gpu_time.gd) does it right**: `GpuTime.of(viewport)` draws frames one right after another without showing them, and `GpuTime.doubt(spent)` says so when the GPU rested
  all the same. Use it in a new tool.
- **By turns, in one run**, and then the middle turn: a laptop's GPU also slows down as it gets warm or reaches its power limit. `GpuTime.told(times)` says it, and how far the turns
  lie apart.
- **With nothing else on the GPU**: a game that runs at the same time doubles the times. `heavy-run --status` shows only the renders that go through it; the list at the end of `nvidia-smi` shows any.
- **The clock that `nvidia-smi` gives doesn't settle it**: it is a snapshot, which jumps between 540 and 2220 MHz while the times stay the same.
- **In the game the same happens** and does no harm: at the cap of 60 fps the GPU rests between frames, most of all on Low, so a time that is read there says little about how much faster it could go.

To compare settings, each a preset, or `owner`, and after it others of the settings, at places of the walk:

```sh
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . -s tools/measure_world_walk.gd -- --out DIR \
    --at -1200,-3000 90 --settings low --settings medium --settings medium,msaa=off,render_scale=0.75
```

## Clouds

The [clouds](sky-and-weather.md#the-clouds) are looked at in steps along each line of sight, and from each step towards the light (#386). They are always there: they change the light, so a
setting that leaves them out would change the weather.

| | Steps | Towards the light | Resolution |
|---|---|---|---|
| Low, the cheap one, as in the Low preset | 36 | 2 | a quarter |
| Medium (default) | 32 | 3 | half |
| High | 48 | 4 | half |
| Ultra | 72 | 5 | half |

Low has flatter clouds with softer edges; High and Ultra have more shade in them. It also says how finely the smog over Gearhaven is drawn.

What they add to a frame on the GPU, in milliseconds, with the low clouds and their shade on the ground, on the continent
(RTX 5070 Laptop, 2026-12-27, one run, after their undersides were made uneven; another render ran for some seconds of the one for High, overcast, with the owner's effects):

| | Medium at 1920 × 1080: low, medium, high, ultra | The owner's effects at 2560 × 1440: low, medium, high, ultra |
|---|---|---|
| Half clouded | 0.7, 2.1, 3.5, 5.1 | 1.0, 3.3, 5.2, 8.0 |
| Overcast | 0.8, 2.2, 4.0, 6.1 | 1.0, 3.7, 6.1, 9.6 |
| Low cloud in the valleys, from above | 0.6, 1.1, 1.6, 2.3 | 1.0, 1.9, 2.9, 3.9 |
| The remembered forest | 0.8, 2.2, 3.4, 5.1 | 1.2, 3.3, 5.2, 8.0 |

A frame without them took 5.2 to 8.3 ms on Medium, and 16.4 to 22.7 with the owner's effects (Medium with SDFGI, SSAO, SSIL, SSR, contact shadows, fog and FXAA). So on a slower machine Low
is the first thing to try. Without them here means the same shader with no steps, so what its empty passes take is not in these numbers.

## Rain and snow

How many drops and flakes [fall round the camera](sky-and-weather.md#what-falls) (#387). As with the clouds, no setting leaves them out: it rains or it doesn't.

| | Drops or flakes near by | Sheets farther away | Splashes |
|---|---|---|---|
| Low | 3,000 | 160 | none |
| Medium (default) | 9,000 | 400 | 300 |
| High | 15,000 | 700 | 600 |
| Ultra | 24,000 | 1,100 | 1,000 |

What they add to a frame on the GPU, in milliseconds, over the same place in the dry under the same closed clouds, with the wet ground and the rings on the water (RTX 5070 Laptop, 2026-12-27,
one run, without another render; other work kept some of the processor busy):

| | Medium at 1920 × 1080: low, medium, high, ultra | The owner's effects at 2560 × 1440: low, medium, high, ultra |
|---|---|---|
| Rain on a meadow | 0.1, 0.3, 0.5, 0.9 | 0.7, 1.0, 1.6, 2.4 |
| Rain on a lake | 0.1, 0.4, 0.6, 1.2 | 0.8, 1.2, 1.6, 2.1 |
| A storm, on a meadow and on a lake | medium: 0.3 and 0.5 | medium: 1.4 and 1.2 |
| Snow in the mountains | 0.1, 0.4, 0.6, 0.9 | 0.3, 0.5, 1.3, 1.5 |
| Mist in the fens | nothing | nothing |

A frame in the dry took 6.0 to 10.3 ms on Medium, and 17.7 to 29.5 with the owner's effects. Of what rain adds there, about 0.4 ms is the wet ground, which has no setting. What the clouds cost that come
with the rain is [above](#clouds), and what blows in a hard wind is in [The wind](wind.md#what-goes-by-it).

The [magical weather](sky-and-weather.md#magical-weather) goes by the same setting (#388):

| | Motes of dust | Sparks in ember rain | Flakes of quiet snow near by | Lights that motes and sparks give |
|---|---|---|---|---|
| Low | 1,720 | 2,140 | 1,800 | none |
| Medium (default) | 4,600 | 5,860 | 5,400 | 4 |
| High | 7,900 | 10,000 | 9,000 | 6 |
| Ultra | 12,500 | 15,860 | 14,400 | 8 |

Ember rain has the drops of rain too, and quiet snow the sheets farther away. What it adds to a frame, measured in the same way on the same day, with the dust that lies on everything:

| | Medium at 1920 × 1080: low, medium, high, ultra | The owner's effects at 2560 × 1440: low, medium, high, ultra |
|---|---|---|
| A dust fall at night | 0.2, 0.5, 0.6, 0.9 | 0.7, 1.3, 1.6, 1.5 |
| Ember rain on a hillside at night | 0.2, 1.0, 1.3, 1.9 | 0.5, 1.8, 2.0, 3.2 |
| Quiet snow on a pass | 0.2, 0.4, 0.7, 1.2 | 0.4, 0.8, 1.5, 2.3 |

A frame without it took 7.2 to 10.5 ms on Medium, and 20.9 to 31.8 with the owner's effects.

## Anti-aliasing

Two settings (#212), because they smooth different edges:

- **MSAA** (off, 2×, 4×, 8×; 4× by default) smooths the outlines of models,
  and the hair's strands through alpha to coverage. Without it the hair falls
  back to a plain cut ([Hair and beards](hair.md)).
- **Edge smoothing** (off, FXAA, SMAA; off by default) is a filter over the
  finished image. It is what smooths the other cut-out materials: the leaf
  cards, eyebrows and eyelashes are cut with an alpha scissor, so their edges
  are equally hard at every MSAA level. SMAA keeps the painting sharp; FXAA
  softens it a little.
- **TAA is not offered.** It smeared faces while the camera moved, and leaves
  in the wind, whose sway gives the renderer no motion vectors.

![The hair, brows, lashes and an oak's leaves at each level of anti-aliasing](../images/settings_anti_aliasing.jpg)

In milliseconds a frame, as above:

| | Square | Character |
|---|---|---|
| MSAA off | 0.8 | 1.2 |
| MSAA off, SMAA | 0.9 | 1.2 |
| MSAA 2× | 0.9 | 1.3 |
| MSAA 4× (default) | 1.0 | 1.5 |
| MSAA 4×, SMAA | 1.1 | 1.6 |
| MSAA 8× | 1.1 | 1.7 |

FXAA costs no more than SMAA. The icons, portraits and review renders keep
4× MSAA, whatever the player chose.
