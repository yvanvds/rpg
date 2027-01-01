# The wind

The one wind of the open world: how strong it is and when, what goes by it, and how to look at it. The [clouds](sky-and-weather.md)
drift with it, and [the weather](sky-and-weather.md#the-weather) changes it. The sound of the wind comes later, and is to ask it.

**Decided by the owner on 2026-12-27 (#396)**: the wind changes at random, in minutes but also in hours. Only a strong wind drives
snow and sand along, and the stronger it is the more; "on a nice summer day you don't see it at all". **The owner approved** the look of
the levels and their shares of the time the same day, from films of each on grass, sand and snow: "strong enough, and the percentages are about right".

[`Wind`](../../scripts/world/wind.gd) is a node of the world, on the walk, in the game and in the village.

## How strong it is

Its strength is a number from 0 (nothing moves) to 1 (the worst storm), in five levels:

| Level | Up to | Of all time |
|---|---|---|
| calm | 0.12 | 30 % |
| breeze | 0.38 | 40 % |
| fair | 0.58 | 17 % |
| strong | 0.82 | 10 % |
| storm | 1 | 3 % |

- **These are data**: the levels with their shares, and how fast the wind changes, are in
  [`data/world/wind.json`](../../data/world/wind.json).
- **It changes at two speeds**: calm and windy times go over into each other in about 16 hours on the clock, and within them the wind rises
  and drops in about an hour and a half. An hour on the clock is a minute of play, so that is a quarter of an hour and a minute and a
  half for the player.
- **It follows from the save and the clock**, as [the moons](day-and-night.md#the-moons) do from the clock alone. Its chance comes from the moment at which the game was
  started, which every save keeps (`created` in [`meta.json`](saves.md)). So nothing of the wind is saved, a loaded game has the same one,
  and each game has its own.
- **It never jumps.** When the clock does, the wind goes to its new strength within half a minute.
- **How it is made**: two smooth waves of chance, added up so that their sum is normally distributed. The share of
  such a distribution that lies below the sum says in which level the wind is. So the shares are those of the data, whatever the speeds.
- **It always blows the same way yet**, to the east-south-east (`Wind.WAY`), everywhere.
- **On the continent the weather has the last word** (#387; `Weather.wind_of()`): a strong wind blows only in the weather for it, wind, rain or storm, so how
  often it does differs by region; in mist there is hardly any. The clouds go on with the wind of the clock.

## What goes by it

| | In a calm | In a fair wind | In a strong wind | In a storm |
|---|---|---|---|---|
| Its gusts cross the land at | 1.4 to 2.5 m/s | 5 to 5.5 m/s | 5.5 m/s | 6.6 to 8.3 m/s |
| [Grass](world-building.md#the-grass) and [leaves](trees-and-foliage.md) bend | hardly | as approved with the grass (#283) | a third more | up to 1.9 times as far |
| [Wheat](world-building.md#open-wheat) and the other crops (#503) | stand nearly still | lean and come up again, in waves | lie over, and come up less far | lie over, and hardly come up |
| [Snow and sand](world-building.md#glints-and-what-the-wind-blows) blow | not, nor in a breeze | a little, and seldom | as approved with them (#336) | half as much again, most of the time |

Between these it goes gradually (`PACE`, `BENDS`, `BLOWS_ON`, `DRIVES` and `DRIVES_FROM` in `wind.gd`). In a storm the wind hardly drops between
its gusts, so that the grass stays down.

- **What has blown past is added up** in every frame (`Wind.blown`), and not worked out from the time. Otherwise all gusts
  would jump over the land when the wind gets faster.
- **Leaves**: the shader of the foliage multiplies the sway of its material with `wind_bends`, which `Wind` sets for all trees at once. Only the village has
  trees yet.
- **Anything can ask it**: `Wind.GROUP` finds the node, `strength` and `Wind.WAY` say how hard and which way it blows, and
  `Wind.level_of(strength)` names it. `Wind.strength_at(...)` gives it for any hour without a world.

**What a storm costs**: of the GPU, at most 0.3 ms a frame more than a strong wind for the snow and sand that blow, on Medium at 1920 × 1080
(0.5 ms in all on a snowy ridge, 0.6 in the desert), and nothing that could be measured with the owner's settings at 2560 × 1440 (0.9 and 1.3 ms in all;
2026-12-27, the owner's laptop, one run without another render). Up to a breeze these cost nothing.

It doesn't push characters, and the water doesn't go by it yet.

## To look at it

```sh
godot --path . scenes/debug/world_walk.tscn -- --at ground_desert_grassland --wind storm   # calm, breeze, fair, strong, storm, or 0 to 1
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 -s tools/render_loose_ground.gd -- --out DIR --at snow --wind calm --wind rises
```

In the game `--wind=storm` sets it from the command line too ([Sky and weather](sky-and-weather.md#to-look-at-it)). On the walk and in the game **V** goes from the wind by the clock to a calm, a breeze and so on to a storm, and back. In flight, and always on the walk, the
panel says how strong it is. The second command films it. The tools that take pictures of the continent, or measure it, set a fair wind, so that
each run is the same.
