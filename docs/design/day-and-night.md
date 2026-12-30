# Day and night

What the sky does over a day: the sun, dusk and dawn, the stars and the two
moons, and how the land is lit by them. The clock itself, and the times of day
that NPCs live by, are in [NPCs](npcs.md#npcs-in-the-village).

## The moons

**Decided by the owner on 2026-12-26 (#379): there are two moons, in different
colours, and the small one is green**, not amber, chosen from pictures of
both. The world has no names for them yet.

| | The large moon | The small moon |
|---|---|---|
| Colour | pale silver | green |
| From full to full | 12 days | 5 days |
| Full for the first time | the night of day 2 to 3 | the night of day 3 to 4 |
| Highest | 48° | 34° |

- **Everything follows from the day and the hour** of the `GameClock`
  ([`Moons`](../../scripts/world/moons.gd)), and nothing about the moons is
  saved: after loading they stand where they stood.
- **A moon's phase is how far it is behind the sun**, as with the real one. So a
  full moon rises at dusk and sets at dawn, a waxing half moon is up in the
  evening, and a new moon is up by day, with the sun, and gives no light.
- **A moon is full for one night in its cycle**, from 13:00 to 13:00, so it does
  not change halfway through a night. **Both are full in the same night once in
  60 days**, for the first time in the night of day 38 to 39.
- **Other code asks** `Moons.is_full(Moons.LARGE, clock.day, clock.hour)`,
  `Moons.both_full(...)`, `Moons.phase(...)` or `Moons.lit(...)`; no sky or
  scene is needed. Magic and vows are meant to use it
  ([Character progression](progression.md)).
- **The small moon's colour is one setting**: `Moons.small_color`, one of
  `Moons.SMALL_COLORS`, which keeps the amber too. The sky, the disc and the
  moonlight take it from there.

## The light

[`SunCycle`](../../scripts/world/sun_cycle.gd) lights the village, the
continent and the character creator by the clock. The sun rises in the east at
06:00, stands highest in the south at 13:00 and sets in the west at 20:00. The
sky goes on getting darker until about 21:25, and gets light again from 04:35.

- **One light with shadows.** At night it comes from the moon that gives the
  most light, which depends on how full it is and how high it stands. Its colour
  is that of all the light there is, so the small moon alone makes a greener
  night. With no moon up there is a little light of the stars from above.
- **It changes places in the dark.** The less one of them leads (the sun, a moon,
  the stars), the weaker the light, so it is out at the moment when another
  takes over. Nobody sees the shadows turn.
- **The land does not get its light from the dark sky.** The ambient light has a
  cool colour of its own at night, more with a moon up. This is what keeps
  the ground and one's own character readable; the sky can then be
  dark. It dims in its colour and not in its energy, because Godot dims
  what mirrors the sky by that energy too: the water was nearly black for that
  reason.
- **The fog has the colour of the sky at the horizon**, so far mountains are no
  longer lighter than the meadow one stands in.
- **There is a little less colour at night** (`night_saturation`), as for the eye.
- **With SDFGI** the fill lights of [Settings](settings.md) stand in for that
  ambient light, three times as strong at night (`night_fill`), and
  the painterly shaders' own fill gets the night's colour. In between, while the
  sky still gives light and the sun hardly any, that fill is stronger
  (the global uniform `twilight`). The water has the
  ambient light from its [probe](world-building.md#the-water-and-sdfgi). A person,
  the ground and the water come out about as light as without SDFGI.

## The lantern

The player's [lantern](gear.md#the-lantern) is there so that one can go out at night (#507). The night itself is as dark
as it was: outside the lantern's light nothing changes.

- **It reaches about 10 m.** That is enough to follow a path under the trees without a moon, and to see a trunk
  or a rock before one is at it. What is further away stays night.
- **The light is warm**, from the flame itself, with shadows that move along as one walks.
- **It casts no shadow of the player**, nor of what they wear or hold. The flame is so near to them that this shadow
  covered a whole wall of a cave, and the arm's all of its roof.
- **A weak light comes back to the player** from behind and above, for them alone, as it would from everything round
  them. One looks at their back, where the flame doesn't shine, and it was black against a lit cave.
- **By day it gives 30% of its light** (`Lantern.BY_DAY`), so it hardly shows. In a cave it gives all of it at any hour.
- **With SDFGI** it isn't part of the global illumination, which follows a light only after a while and would leave a
  trail of light behind it.
- **When the camera is so near that the player is hidden**, the light stays.

**What it costs**: about 1.4 ms of the GPU a frame at 1920 × 1080 on Medium and 1.0 ms at 2560 × 1440 with the owner's
effects, and 1.6 to 2.3 ms of the CPU, which draws its shadows again as it moves. That is at night in the Elderwood, among
as many trees and ferns as anywhere (RTX 5070 Laptop, 2026-12-30, a test of another project on the CPU). In the first of
the two the GPU had to wait for the CPU most of the time, so its clock may have been low, and the 1.4 ms too high.

## The sky

[`sky.gdshader`](../../scenes/env/sky.gdshader) draws it. By day it is Godot's
own procedural sky, to the number, with a pale moon in it when one is up. At dusk
and dawn the horizon glows red on the side of the sun. At night there are stars,
which turn round a pole in the north, twinkle a little and are fewer near the
horizon and under a bright moon, and a faint band of them across the sky.

The moons are balls, lit from where the sun is, with darker plains on them. The
sky that things mirror has the moons, but no stars: they are smaller
than its pixels.

On the continent there are [clouds](sky-and-weather.md) before all this, which also dim the light of the sun and the moons, and on some days the sun has another colour.

**What it costs**: 0.2 to 0.4 ms a frame at 1920 × 1080 with the default
settings and about 0.15 ms with SDFGI, measured with the clock standing still
(RTX 5070 Laptop, 2026-12-26). It was not compared on Low.

## Looking at it

[`render_night_look.gd`](../../tools/render_night_look.gd) takes pictures in the
game itself, at any place, night, hour and setting, with either colour of the
small moon:

```sh
XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
    -s tools/render_night_look.gd -- --out DIR --night both_full --hour 23 --moon amber --moon green
```

To see a night while playing: `godot -- --hour=22` before a new game. The rules
are tested in [`test_moons.gd`](../../tests/test_moons.gd) and
[`test_sun_cycle.gd`](../../tests/test_sun_cycle.gd), without rendering.
