# Sky and weather

What the sky of the open world does over the days: its clouds, the days on which the sun has another colour, the clouds that
remember a forest, the low cloud in the valleys, and the smog over Gearhaven. The sun, the stars and the moons are in
[Day and night](day-and-night.md), and the wind has [its own file](wind.md). Rain, storms and snow (#387) and the magical weather (#388) are to
be built on this; **neither is built yet**.

**Built on 2026-12-27 (#386).** The look has yet to be approved by the owner.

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
- **A coloured sun comes on at most about one day in ten**, both colours together. Copper takes half of that. So the magical weather may let dust fall
  one night in ten.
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

## A sun of another colour

- **Copper**, when Gearhaven's boilers run hot: the light on the land, the clouds, the haze and the water turn copper for a day, and the smog over the city is at its thickest.
- **Pale green**, on a morning after magic dust fell. Dust comes with #388. That sets `SkyWeather.dust_fell`, which says whether it fell on a day; until then a green sun comes
  only when it is set by hand.

## Clouds that remember

On some evenings the clouds over land that was cleared take the shape of what stood there: a bank with the tops of firs and oaks rising from it, 900 m up. It is meant to be a
suggestion, seen after a moment. Beneath it one sees only clouds; the trees show from the side, from some kilometres away, such as from Mossbrook.

Which land was cleared is an outline in the data (`remembers.cleared`): for now The Long Acres, the fields of the middle.

## Low cloud in the valleys

On a calm morning the valleys are full of cloud. From above it is a lake with the hills as its islands, and in it there is mist. `LowClouds` finds the valleys itself when the world
loads: low land, some way from the sea, with hills of 75 to 150 m round it that isn't steep. The cloud stands 42 m above the valley's bottom.

## The smog over Gearhaven

A brass-coloured haze, always there: thinner on most days (0.55), and whole under a copper sun. It reaches 1.5 km round the middle of the settlement
that the data name, and stands 750 m high. One sees it from afar before one sees the city, which isn't built yet.

## For the weather to come

`SkyWeather` is what a weather sets, and nothing else needs to know of it:

| | |
|---|---|
| `fixed_cover` | the cover, 0 to 1; `NAN` for that of the clock |
| `fixed_sun` | `copper`, `green` or `plain`; `""` for that of the clock |
| `fixed_event` | `forest`, `valleys` or `nothing`; `""` for the clock's |
| `wind.fixed` | the one [wind](wind.md), 0 to 1, or `NAN` |
| `dust_fell` | whether magic dust fell on a day |

They go to a new value within seconds. A weather that follows from the save and the clock should rather change what `cover_at()` and `Wind.strength_at()` give, so that the clouds are where they were
after loading.

## To look at it

```sh
godot -- --clouds=half --sun=copper --sky=forest --wind=fair --hour=19
```

`--clouds` is `clear`, `few`, `half`, `much`, `overcast` or 0 to 1, `--sun` is `copper`, `green` or `plain`, and `--sky` is `forest`, `valleys` or `nothing`. In the game **K** goes through the clouds, **L** through
the suns and **O** through the rest, and after the last back to the clock; **V** does so for the wind. (`--hour` is for a new game.)

[`render_sky_look.gd`](../../tools/render_sky_look.gd) takes pictures and films of it, and measures the time that a frame takes:

```sh
XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 -s tools/render_sky_look.gd -- --out DIR \
    --shot name=dusk,at=mossbrook,look=110,hour=19,clouds=few,sky=forest --shot name=film,hour=8,seconds=6,hours=9
```

The rules are tested in [`test_sky_weather.gd`](../../tests/test_sky_weather.gd), the light in
[`test_sun_cycle.gd`](../../tests/test_sun_cycle.gd) and the game in [`test_continent.gd`](../../tests/test_continent.gd), without rendering.
