# Dryads

What a dryad is made of, how it must look, and how one is put in the game. Who they are and where they
live is in [Peoples and settlements](peoples-and-settlements.md#the-peoples). Built as NPCs in #385 (2026-12-27); playing one
comes later ([below](#playing-one-not-built)).

A dryad is a **living plant and a person at once**: a body of vines, wood, moss and leaves, about as tall as a human, that
walks, looks at you, talks and shows moods as everybody does.

## How a dryad looks

The owner chose the direction on 2026-12-27 from three first looks (#385). These rules are theirs:

- **Old wood is the base.** The slender willow may stay as the other end of the range. A third one, mostly leaves, was dropped.
- **Never imitate hair or clothing.** No leaves cut like a hairstyle, and none in the outline of a top, a skirt or shorts. This
  replaces the issue's own idea of leaves over chest and hips and in place of hair.
- **The body is plain and has no sex**, so it needs no cover. There is no slider from feminine to masculine.
- **Few human references.** The face grows out of the wood: it is no human face set into it. It must still show moods and speak.
- **Messy.** Leaves, moss and twigs grow unevenly, where a plant grows them. Nothing is the mirror image of its other side.
- **Branches on the head**: some have them and some don't. The owner gave no answer on this, so it was
  chosen while building.

The owner approved the look on the same day, from a film of an oak and a birch. After it only two things changed: the inside of
the mouth became dark from every side, and the moods a little stronger.

## What it is made of

[`tools/blender/build_dryad.py`](../../tools/blender/build_dryad.py) grows the bodies, all of it from code (CC BY-NC-SA 4.0), on the shared
[base body](player-character.md):

- **The ground they grow on** is the base body made plain: the torso, the ears, the nose and the lips are smoothed away, and lumps
  break the shape of the muscles. It stays as a dark core between the vines.
- **Vines** are traced over it from the crown down to the feet. On the head they flow round the eyes and the mouth as water flows round stones:
  the face is what they leave open. An eye is a knothole, the mouth a split with a ragged edge, and two knotted roots over the eyes
  carry most of a mood.
- **What grows from them**: stems that leave the body and come back, torn stubs for a crown, twigs, roots for
  toes, moss where it is damp, brackets of fungus on the back, and leaves in patches. Leaves are kept thin on the chest and
  the hips.
- **It moves with everybody's animations.** Each stem and leaf is bound to the place on the skin where it grows. It takes that place's
  bones, sliders and [expressions](player-character.md#faces-that-move), so no vine tears at a joint. The wood of the face
  moves 1.7 times as far as skin does, because its lines are coarser.

There are two bodies: `oldwood`, of a few thick stems, and `withy`, of many thin shoots. Each is one file in
`assets/characters/dryad/`, with the leaves of every kind of tree and two barks beside them.

The leaves sway a little with the [wind](wind.md), and never hang quite still.

## Two dryads are two persons

- **`tree`**, in the sheet's `body`, is the kind of tree: `oak`, `beech`, `birch` or `willow`.
  [`data/characters/dryads.json`](../../data/characters/dryads.json) gives each its body, its bark and the colours of that, its leaf, and the
  leaf's colour in spring, summer and autumn. A new kind that uses the same bodies, barks and leaves is only an entry there.
- **Four sliders of their own**, in the group `growth`:

  | Slider | From | To |
  |---|---|---|
  | `dryad_gnarl` | slender, thin stems | gnarled, thick and knotty |
  | `dryad_leaves` | bare | leafy |
  | `dryad_season` | spring | autumn, with summer at 0.5 |
  | `dryad_branches` | none on the head | large ones |

- **Shared sliders**: height, weight, muscle, shoulders, the lengths of torso, legs and arms, head size, the distance between the eyes, jaw width and chin
  length. The others have nothing to work on.
- **`eye_color`**: the eyes glow a little in it, in dark whites.

## In the game

- **The race** `dryad` in [`races.json`](../../data/characters/races.json) has three fields that no other race has:
  `"grown": true` (a body of vines instead of skin), `"playable": false` (the character creator doesn't offer it) and
  `"sliders"` (the shared sliders it has).
- [`DryadBody`](../../scripts/characters/dryad_body.gd) puts the body in place of the skin whenever a `CharacterAppearance` of
  such a race is applied, so an NPC, its portrait and a talk need nothing more.
- **It wears nothing**: no gear and no underwear (`NpcBody`), the one exception to
  [everybody has underwear on](gear.md#underwear). A sheet that gives a dryad clothes, hair, a beard or a skin colour is reported when the
  game starts, as is one without a known `tree`.
- **A sheet's `body`** is short:

  ```json
  "body": {
    "race": "dryad", "tree": "oak", "eye_color": "#e0a030",
    "sliders": {"dryad_gnarl": 0.9, "dryad_leaves": 0.4, "dryad_season": 0.75, "dryad_branches": 0.9}
  }
  ```

- No dryad lives in the world yet. `tools/render_dryads.gd` makes pictures of four, and a film of two among oaks.

### What one costs

Measured on 2026-12-27 on the owner's laptop (RTX 5070), alone on the machine: eight characters at 3 to 7 m, less the same
scene without them, divided by eight; the median of three rounds. The human is Marta in her clothes and hair.

| Per character | Dressed human | `oldwood` | `withy` |
|---|---|---|---|
| Graphics card, Medium at 1920 x 1080 | 0.10 ms | 0.12 ms | 0.16 ms |
| Graphics card, the owner's effects at 2560 x 1440 | 0.20 ms | 0.25 ms | 0.30 ms |
| Whole frame, Medium | 0.23 ms | 0.19 ms | 0.21 ms |
| Whole frame, the owner's effects | 0.34 ms | 0.31 ms | 0.37 ms |
| Building one, once | about 200 ms | about 105 ms | about 125 ms |

From close by the two bodies have about 75,000 and 103,000 triangles, more than a dressed human, with levels of detail
further off.

## Playing one (not built)

Decided on 2026-12-26 (#381, #385). Dryads become playable later, in an issue of its own.

- **A dryad grows its gear**: bark for a breastplate, a crown of thorns or of blossoms for a helmet. It is grown from seeds, sap and
  resin instead of forged from iron and sewn from cloth.
- **By the same rules**: the same slots, the same crafting and the same strength as other gear, so that nobody is better or worse
  off for being one.
- Grown gear follows the rules of [the look](#how-a-dryad-looks) too: a breastplate of bark is a plate of bark, and
  not a shirt.
