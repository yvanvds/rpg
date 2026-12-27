# Sky and weather

What the sky of the open world does over the days: its clouds, the days on which the sun has another colour, the clouds that
remember a forest, the low cloud in the valleys, and the smog over Gearhaven; and [the ordinary weather](#the-weather): rain, mist, wind, storms
and snow, and [the magical weather](#magical-weather). The sun, the stars and the moons are in [Day and night](day-and-night.md), and the wind has [its own file](wind.md).

**Built on 2026-12-27**: the sky in #386, the weather in #387 and the magical weather in #388, whose look the owner approved the same day, after ember rain and quiet snow were
made to differ more from dust in rain and from ordinary snow. The owner called the clouds "mostly good" the same day, but for two things,
which were then corrected: their undersides were cut off at one height, and the clouds of a forest stood on a rectangular platform. Of the film with that corrected
the owner said that it "looks good": the look is approved. Of an early film of the weather the owner said the
same day that it "looks good".

[`SkyWeather`](../../scripts/world/sky_weather.gd) is a node of [the game on the continent](world-building.md#the-game-on-the-continent) and says what the sky does.
[`SunCycle`](../../scripts/world/sun_cycle.gd) paints it and lights the land, and [`LowClouds`](../../scripts/world/low_clouds.gd) draws what lies low. The village, the character
creator and the walk have no such node, and there the sky is as it was, without clouds.

## What comes when

It is all data, in [`data/world/sky.json`](../../data/world/sky.json):

| | How often | When |
|---|---|---|
| Clear, up to a cover of 0.12 | 22 % of all time | |
| A few clouds, to 0.35 | 28 % | |
| Half clouded, to 0.62 | 26 % | |
| Much cloud, to 0.85 | 14 % | |
| Overcast, to 1 | 10 % | |
| [A copper sun](#a-sun-of-another-colour) | 1 day in 20 | from 6:00 on, whole from 9:30 to 18:00, gone at 21:00 |
| [A pale green sun](#a-sun-of-another-colour) | half of the mornings after a fall of magic dust | from 4:00 on, whole from 6:30 to 9:00, gone at 13:00 |
| [Clouds that remember](#clouds-that-remember) | 1 evening in 5, if it isn't much clouded | from 16:30 on, whole from 18:30 to 20:30, gone at 22:00 |
| [Low cloud in the valleys](#low-cloud-in-the-valleys) | 3 mornings in 5, when there is hardly any wind | from 2:30 on, whole from 5:00 to 8:00, gone at 10:30 |

- **It follows from the save and the clock**, as [the wind](wind.md#how-strong-it-is) does and from the same moment in the save. So
  nothing of it is saved, and a loaded game has the same sky, with the clouds where they were.
- **The cover changes as the wind does**, by the same two waves of chance: in about 20 hours on the clock, and by a quarter in about 4. An hour
  on the clock is a minute of play.
- **Nothing jumps**, also not when the clock does: a change goes on by 1.5 in an hour on the clock at most, and one colour of the sun goes before another comes.
- **A coloured sun comes on at most about one day in ten**, both colours together. Copper takes half of that. So [magic dust](#magical-weather) may fall on
  one day in ten.
- **The clouds drift with the wind**: 15 m/s in a fair one, and with its pace in others. How far they have gone is
  added up from the wind of every hour since the game began, so it too follows from the save and the clock. A wind that is set by hand is not
  in that: after loading, the clouds are where the clock's wind has them.

## The clouds

They are a layer of the world and no picture on a dome: from 1,300 m above the sea to 2,250 m, in place over the land, so that one sees them
from another side after a walk. [`sky.gdshader`](../../scenes/env/sky.gdshader) looks along each line of sight through that layer, and
from each place towards the sun, or the moon that gives the light. So they are white where the sun comes, dark beneath, bright at the edge before the sun, pink after sunset, and pale
round the moon at night. Whoever flies high has them above all the same (at least 350 m).

- **Where they are** says a map of 12 × 12 km that repeats, evenly spread, so that the cover is about the share of the sky with clouds. What gives them their billows is a noise
  in three dimensions ([`cloud_billows.tres`](../../scenes/env/cloud_billows.tres)).
- **Below they end at no even height**: up to some 280 m apart from cloud to cloud and within one, higher towards a cloud's edge, and in rags. A closed sky hangs in broad, soft
  lumps without holes.
- **Their shade crosses the land.** Godot has no picture that a sun shines through, so the light of the sun is what the clouds over the
  camera leave of it (24 % under a thick one), and [the ground and the grass](../../scenes/shaders/cloud_cover.gdshaderinc) work out for each place how much more or less comes there.
  Near the camera it is the same for a character, a stone and the ground they stand on. Far away only the ground and the grass have the shade of where they are;
  what else stands there has that of the camera.
- **The water mirrors them**, because the sky that things mirror has them, drawn with fewer steps. With SDFGI [its probe](world-building.md#the-water-and-sdfgi)
  is drawn anew every 0.02 hours, as before.
- **Under a closed sky** the sky and the haze are grey, and dusk has no colour below it.
- **`CloudCover`** ([`cloud_cover.gd`](../../scripts/world/cloud_cover.gd)) works out in GDScript what the shaders do, for the light at the camera. The two must stay
  alike; a test compares their numbers.
- **How finely they are drawn** is a [setting](settings.md#clouds), which also has what they cost.

## The weather

[`Weather`](../../scripts/world/weather.gd) is a node of the game on the continent, and says what the weather is where the player is. Everything else asks this one node.

- **It differs by region.** There are eight climates, in [`data/world/weather.json`](../../data/world/weather.json): six by the features of
  [the layout](world-building.md#the-layout-spec), and two by the height of the ground. Over 300 m on both sides of an edge one goes over into the next.
  The shares of all time:

  | Climate | Where | Mist | Clear | Wind | Rain | Snow | Storm |
  |---|---|---|---|---|---|---|---|
  | meadows | wherever no other is | 6 % | 70.5 % | 10 % | 11.5 % | | 2 % |
  | fields | the flat farmland | 5 % | 72.5 % | 12 % | 9 % | | 1.5 % |
  | heath | the hills | 7 % | 51 % | 18 % | 20 % | | 4 % |
  | woods | the forests | 10 % | 55 % | 5 % | 26.5 % | | 3.5 % |
  | fens | the marshes | 22 % | 63 % | 6 % | 8 % | | 1 % |
  | waste | the desert | | 83.8 % | 15 % | 1.2 % | | |
  | slopes | from 330 to 450 m on | 8 % | 42 % | 20 % | 25 % | | 5 % |
  | peaks | from 540 to 640 m on | 6 % | 40 % | 24 % | | 25 % | 5 %, with snow |

- **Where more falls there are more brooks**: rain, snow and storm together take about 0.3 times what [`streams.json`](../../data/world/streams.json) has as the rain of that land. A test compares them.
- **It follows from the save, the clock and the place**, as the wind and the clouds do. Nothing of it is saved, and a loaded game has the same weather, on ground that is as wet.
- **It goes from fair to foul in one order**: mist, clear, wind, rain, storm. So a storm grows out of rain, and rain out of wind. Three quarters of what decides it is
  the same all over the continent, and is also what the cover of the clouds goes by; the rest is each climate's own.
- **One sees and feels it coming**: the clouds close and the wind rises before the first drop falls, and nothing falls from an open sky. It ends the other way round. A change takes from
  half a minute to some minutes, also for who walks into another climate.
- **Mist is there mostly at dawn**: it begins at 21:00, is thickest from 4:00 to 7:00 and is gone at 11:00. It lies low, so that who flies up comes out of it, and it keeps the wind away.

What it does:

| | |
|---|---|
| The clouds | at least so many as it needs |
| The one [wind](wind.md) | harder in wind and storms, and hardly any in mist |
| The light | less sun, and a darker sky in a storm |
| The haze | nearer in rain and snow, and near in mist |
| The ground, the grass, stones and what is strewn | wet: darker and smoother, with puddles on level ground where nothing grows. Hard rain wets it in 0.6 hours on the clock, and it dries in 2.5. Snow and dry sand don't blow about when they are wet |
| Lakes, rivers, the sea and puddles | rings where the drops fall |
| The player | gets [wet](player-character.md#wet-and-dry) in the rain, and dries afterwards |
| NPCs | their [prompt](runtime-ai.md) says what the weather is where they are, in a few words. Under a roof or below the ground they can't tell, and it says nothing |

**NPCs live only in the village so far, which has no weather**, so none of them speaks of it yet. The rule is there and tested, and works as soon as a `Weather` is where they are.

**Not there yet**: the sound of it, lightning, snow that stays lying, NPCs who look for shelter, and weather that harms. Snow doesn't wet the ground or the player. Ground under a roof gets as wet as that outside; there are
no roofs on the continent yet.

### What falls

[`FallingWeather`](../../scripts/world/falling_weather.gd) draws it. Within some 9 m of the camera there is each drop and flake, and up to 50 m away there are sheets of them. The
shaders move them, with the wind, and rain splashes where it lands.

- **Nothing falls under a roof, in a cave or below water.** [`OpenSky`](../../scripts/world/open_sky.gd) looks down on 64 × 64 m round the camera, with rays, for the highest solid thing or water at each metre,
  and the shaders leave out what is lower.
- **How many there are** is a [setting](settings.md#rain-and-snow), which also has what they cost.

### Another kind

A new kind of weather takes:

1. a part in `Weather.FAIR`, and an entry in `Weather.KINDS` with how it looks when it is set by hand;
2. when it falls, a name in `Weather.FALLS`, and in `FROM_CLOUDS` if it needs them, and a look in `FallingWeather.LOOKS`: how fast it falls and drifts,
   its size, and how thick it is or, for what gives light of its own, its colours;
3. when it comes: a share in the data, which `Weather.in_climate()` turns into its part, or for a magical kind an entry in `Weather.MAGIC` and one in `magic` of the data;
4. words for NPCs, in `Weather.words_for()`.

## Magical weather

The old wild magic is slipping away, and this is that magic coming loose. On some days it falls somewhere, over the ordinary weather, for some hours (#388):

| | Days | Where | How long | What it is |
|---|---|---|---|---|
| **Dust fall** (`dust`) | 2 in 20 | all the forests | an hour, half an hour to come and to go; the dust lies an hour longer | slow motes, gold and pale green, that hang, turn and sink, and settle on the ground, the grass, stones, and people's heads and shoulders. It is calm, and at night they light things a little |
| **Ember rain** (`embers`) | 1 in 20 | the Elderwood, the Elder Hills and the Gloamwood, where the veins of ember-crystal are | 3 hours | a fine, slow drizzle in a warm light, with sparks: they flash up yellow, cool to red and go out within a second or two, and a third of them is carried up by warm air. The clouds glow a little. It harms nobody |
| **Quiet snow** (`quiet`) | 1 in 20 | the Frostspine, from 450 to 540 m on | 5 hours | large flakes, evenly spread, that nearly hang in the air and sink all together. There is no wind at all, nothing else moves, and beyond some hundred metres all is closed off in a pale light |

- **It is all data**, in `magic` of [`weather.json`](../../data/world/weather.json). The hours are those of the clock, of which one is a minute of play.
- **Of each 20 days 16 have only ordinary weather everywhere**, and which those are is chance. So each year has 80 % of them, and no kind stays away for more than
  40 days. As all else in the sky it follows from the save and the clock.
- **It takes the place of the ordinary weather** where it falls: a dust fall ends the rain. The clouds stay as they are, or close for ember rain and snow.
- **It falls in all its places at once**, over the same 300 m at an edge as [a climate](#the-weather).
- **After a dust fall the next morning's sun may be [pale green](#a-sun-of-another-colour)**.
- **Dust can be gathered** while it lies thick enough. [`SettledDust`](../../scripts/world/settled_dust.gd) lays small heaps of it round the player, about one on each 25 × 25 m, each in a fallen leaf:
  **glimmerdust**, a [material](items.md) of tier 3, arcane, luminous and light. What was gathered of a fall is in the save; when the dust is gone, so are the heaps.
- **People argue about it.** NPCs' [prompts](runtime-ai.md) name it when they are out in it, and [a lore entry](../../data/lore/entries/strange_weather.json) that all of them know has what is believed: dryads and
  elves say that it is the old magic, coming loose because the Pact is forgotten; the Guild of Tinkerers that it is vapour of ember-crystal, and no magic; and the Ironvein Company that it shows where to dig.
- **Each has a look of its own.** The sparks and the motes share a shader, but motes are round, float and glow softly, and sparks are quick and drawn out (`FallingWeather.LOOKS`). `DRIZZLE` is what
  ember rain makes of the rain. Quiet snow is told from snow by its speed (0.17 m/s, against 1.25 to 2.6) and by its haze.
- **How much of it is drawn** goes by the same [setting](settings.md#rain-and-snow) as rain and snow, with what it costs.

**Not there yet**: the sound that quiet snow swallows, as the game has little sound; fairies who come out for a dust fall (there are none yet); and trees for the dust to lie on. NPCs live only in the
village, which has no weather.

## A sun of another colour

- **Copper**, when Gearhaven's boilers run hot: the light on the land, the clouds, the haze and the water turn copper for a day, and the smog over the city is at its thickest.
- **Pale green**, on a morning after [magic dust](#magical-weather) fell. `SkyWeather.dust_fell`, which the game sets to `Weather.dust_fell()`, says whether it fell on a day.

## Clouds that remember

On some evenings the clouds over land that was cleared take the shape of what stood there: the tops of firs and oaks, some 900 to 1,500 m up, which fade out below into thin mist, each
at another height. It is meant to be a
suggestion, seen after a moment. Beneath it one sees only clouds; the trees show from the side, from some kilometres away, such as from Mossbrook.

Which land was cleared is an outline in the data (`remembers.cleared`): for now The Long Acres, the fields of the middle.

## Low cloud in the valleys

On a calm morning the valleys are full of cloud. From above it is a lake with the hills as its islands, and in it there is mist. `LowClouds` finds the valleys itself when the world
loads: low land, some way from the sea, with hills of 75 to 150 m round it that isn't steep. The cloud stands 42 m above the valley's bottom.

## The smog over Gearhaven

A brass-coloured haze, always there: thinner on most days (0.55), and whole under a copper sun. It reaches 1.5 km round the middle of the settlement
that the data name, and stands 750 m high. One sees it from afar before one sees the city, which isn't built yet.

## What another weather can set

The [weather](#the-weather) changes the cover and the wind through `Weather.cover_in()` and `Weather.wind_in()`. By hand, or for something that isn't by the clock, there are:

| | |
|---|---|
| `fixed_cover` | the cover, 0 to 1; `NAN` for that of the clock |
| `fixed_sun` | `copper`, `green` or `plain`; `""` for that of the clock |
| `fixed_event` | `forest`, `valleys` or `nothing`; `""` for the clock's |
| `wind.fixed` | the one [wind](wind.md), 0 to 1, or `NAN` |
| `Weather.fixed` | the weather, a key of `Weather.KINDS`; `""` for that of the clock |
| `dust_fell` | whether magic dust fell on a day; `Weather` answers it |

They go to a new value within seconds, the weather in half a minute. The clouds drift by the wind of the clock alone, whatever the weather makes of it, so that they are where they were after loading.

## To look at it

```sh
godot -- --clouds=half --sun=copper --sky=forest --wind=fair --hour=19
godot -- --weather=storm
godot -- --weather=dust --hour=22
```

`--weather` is `clear`, `wind`, `mist`, `rain`, `storm`, `snow`, `dust`, `embers` or `quiet`, anywhere and at any hour, and **U** goes through them in the game, and after the last back to the clock.

`--clouds` is `clear`, `few`, `half`, `much`, `overcast` or 0 to 1, `--sun` is `copper`, `green` or `plain`, and `--sky` is `forest`, `valleys` or `nothing`. In the game **K** goes through the clouds, **L** through
the suns and **O** through the rest, and after the last back to the clock; **V** does so for the wind. (`--hour` is for a new game.)

[`render_sky_look.gd`](../../tools/render_sky_look.gd) takes pictures and films of it, and measures the time that a frame takes:

```sh
XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 -s tools/render_sky_look.gd -- --out DIR \
    --shot name=dusk,at=mossbrook,look=110,hour=19,clouds=few,sky=forest --shot name=film,hour=8,seconds=6,hours=9 \
    --shot name=storm,clouds=clock,wind=clock,weather=clear,then=storm,after=clear,seconds=90
```

The rules are tested in [`test_sky_weather.gd`](../../tests/test_sky_weather.gd) and [`test_weather.gd`](../../tests/test_weather.gd), with a simulated year of each climate and of the magical weather, what falls
in [`test_falling_weather.gd`](../../tests/test_falling_weather.gd), what NPCs know in [`test_weather_village.gd`](../../tests/test_weather_village.gd), the light in
[`test_sun_cycle.gd`](../../tests/test_sun_cycle.gd) and the game in [`test_continent.gd`](../../tests/test_continent.gd), without rendering.
