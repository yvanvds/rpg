# Player character

The player's body: the base body, its sliders, the races, the character creator
and the animations; how characters should move; and the camera and the controls.
What the body wears is in [Gear](gear.md), its hair in
[Hair and beards](hair.md).

- A **blank slate**, created by the player.
- **Races**: the playable races are **human, elf, dwarf, gnome and goblin**. Human is
  the base body as it is; an elf is taller and slimmer, with pointed ears; a
  dwarf is short and broad, with short legs, and is the stress test for
  everything that has to fit any body; a gnome is under a metre tall, plump, on stubby
  legs and with a large head; a goblin is small, green and wiry, with long arms and drooping ears (#384). Dryads
  are NPCs only for now, with [a body of their own](dryads.md) (#385), and
  become playable later (decided on 2026-12-26, #381, not built). A clockwork/automaton
  race as the steampunk entry point is an [open question](../DESIGN.md#open-questions).
- NPCs may react differently to the player's race. This emerges from the runtime
  prompts; it is not scripted. The NPC's system prompt (#55) has a short
  section, "The player, as you see them", built by
  `NpcPromptBuilder.player_text` from the player's appearance and name:
  - **Race**: "They are an elf." (the race's name from `races.json`).
  - **Build**, only when it is unusual for the race: a height or weight slider
    at least halfway from the race's preset to the end of the race's range
    (`VISIBLE_TRAITS`, `VISIBLE_TRAIT_SHARE`) reads "unusually tall",
    "short", "heavyset" or "slender" *for that race* ("They are a dwarf,
    unusually tall for a dwarf.", though shorter than most humans). The face
    sliders, colours and worn gear are not described yet.
  - **Name**: given only once the NPC has learnt it, that is, when its
    [memory](npcs.md#npc-memory) holds the name as a whole word (in any case) in a
    fact, the summary or a remembered line ("You have learnt their name:
    Tamsin."); until then the prompt says "You do not know their name, unless
    they tell you." A name told in the current conversation is in the user
    message at once and in the system prompt from the next turn. The name is
    cut at 32 characters, the creator's limit. A name that is also a common
    word ("Hope") counts as learnt once the word is remembered: a slip
    towards an NPC that knows the name, accepted for a simple rule.

  No look (the plain base body) and no name leave the section out.

Decided on 2026-12-12. The base body is built and is the player's model
(#35, a look test the owner judges), its body and face sliders and the
baked appearance are built (#36), and so are the races (#37), the eye
colour (#46), the character creator (#38) and gear fitting (#39).
The player is the base body baked to the look made in the creator, and so
are the NPCs of the playable races, each to the look its sheet gives (#41, #384);
an NPC of another race would still be a KayKit character (see
[Art direction](art-direction.md)).

- **One parametric base body** for every humanoid: an MPFB (MakeHuman's
  Blender add-on) human, whose core assets are CC0, on **one
  game rig** with one animation set. Built (#35) by
  [`tools/blender/build_base_body.py`](../../tools/blender/build_base_body.py)
  with the headless Blender and MPFB toolchain (#34; see
  [Tech choices](tech.md)) into `assets/characters/base_body/`, and
  used through `scenes/characters/base_body.tscn`:
  - **Neutral**: MPFB's default macros (gender, age, weight, muscle and race
    mix all in the middle), with height at 0.6, so it stands about 1.80 m.
  - **Lightly stylised proportions**, as MPFB targets baked into the mesh: a
    slightly larger head (the head-scale targets at 0.3–0.35) and hands
    (hand-scale at 0.35), slightly larger eyes and feet, and a smaller,
    simpler nose and mouth. The weights are in the script's `STYLE_TARGETS`.
  - **Parts**: the body, low-poly eyes, eyebrows (eyebrow001), eyelashes
    (eyelashes01) and the inside of the mouth (teeth_base and tongue01, as one part)
    from the CC0 MakeHuman system assets. Hair and beards are separate
    pieces ([Hair and beards](hair.md)). The look is in
    [Art direction](art-direction.md).
  - **Underwear** is clothing, not part of the body (#299): two pieces of
    [gear](gear.md#underwear). Every character starts with the drawers on, and with
    the top when the body has a bust or the player chose it (#373). Where they
    lie, the body's surface is smooth and without anatomical detail
    (`make_plain()`, and the same places of the skin's textures in
    `build_skin.py`), in every shape. It is not modelled further.
  - **Rig**: MPFB's game-engine rig (53 bones), exported at 1 unit = 1 m
    facing +Z, and a bone for each eye under the head, which only the eyes'
    own skin uses: what is worn keeps the 53. Every part carries the slider
    blend shapes below; all but the eyes also carry the
    expressions ([Faces that move](#faces-that-move)).
- **Body and face sliders** are blend shapes on that body (#36), defined as
  data in [`data/characters/sliders.json`](../../data/characters/sliders.json)
  (id, group, label, the blend shapes or bone it drives, min, max and
  default), which `CharacterSliders` loads and validates (`WorldData`
  reports its problems at startup):
  - **Body** (15, plus head size): height, weight, muscle, feminine to
    masculine, chest, shoulder width, waist, hips, torso length, leg length,
    arm length, hand size, foot size, neck thickness and neck length.
  - **Face** (30), in sub-groups: brows (height, angle, ridge), eyes (size,
    spacing, height, tilt), nose (length, width, bridge, tip angle, nostrils,
    depth), cheeks (cheekbones, fullness), jaw (width, angle), chin (length,
    width, cleft, projection), mouth (width, height, corners, upper lip,
    lower lip) and ears (size, angle, rotation, lobes). There is no eye-depth
    slider: no MPFB target moves the eyeball, and pushing the lids alone
    would push them through it.
  - **Two-sided**: every shape slider runs from −1 to 1 and has two blend
    shapes, `<id>_neg` and `<id>_pos`, the shapes at its two ends (MakeHuman's
    "decr" and "incr" targets, which are not mirror images of each other); a
    negative value drives the first, a positive value the second. Each end
    is MPFB macro values (height, weight, muscle and gender run to MPFB's 0
    and 1) or MPFB targets with weights, listed in the build script's
    `BODY_SLIDERS` and `FACE_SLIDERS`. The exceptions are the race extras
    (below): one-shape sliders, 0..1, whose one blend shape is named after
    the slider.
  - **The joints move with the shapes**: the build script refits the rig to
    each shape and writes how far it moves each joint to
    `assets/characters/base_body/blend_shapes.json`. `CharacterAppearance`
    moves the skeleton's rests (and redoes the bind poses) to match, so
    knees and elbows bend where the shaped body has them, and scales the
    skeleton's motion scale with the hips' height above the `Root` bone
    (the clips' hips track is in `Root`'s space, and some shapes, the
    dwarf's among them, move `Root` up; #156). Every shape keeps the
    soles where they were, so any body stands and walks on the ground.
    The feet keep about their size while the legs scale, though, so on
    legs shorter than the base body's the trailing ankle is lower at the
    walk's toe-off, and the clip's downward-pointing toes went into the
    ground (2.5 cm on the dwarf). A `ToeGround` modifier on the skeleton
    (`scripts/characters/toe_ground.gd`, #159; on every body since #155,
    as bigger feet's toes go in too) turns each foot's toes up at the
    ball, every frame, just
    enough to keep them out of the ground. Bigger feet also reach further
    from the ankle to the ball, and the clips roll the foot over the ball
    with the heel up at the same pitch on any foot, so the ball of a big
    foot (the foot size slider at 1) went 2.4 cm into the ground in the
    walk and 3.6 cm in the jog as the heel rose. Before the toes,
    `ToeGround` turns each foot up at the ankle just enough to keep the
    underside ahead of the ankle out of the ground (#164), short of
    putting the heel in. Smaller feet are the mirror case: their ball
    stayed off the ground as the heel rose, 1.4 cm above it in the jog
    (the foot size slider at -1). So where a foot's underside ahead of
    the ankle, toes included, reaches less far down than the base body's
    would from the same ankle in the same pose (less what the foot's
    ankle stands lower at rest), `ToeGround` turns it down at the ankle
    by the difference (#168): fully where the base body's foot would be
    within 1 cm of the ground, not at all from 4 cm up, so a swinging
    foot keeps the clip's pitch; never below the floor, and at most 12°
    (all of it would take 18° in the jog and more at the walk's toe-off,
    which looks too pointed). Small feet then touch the ground with the
    toes, about level with it, in the jog. The underside is the shaped
    body's: the points furthest out in directions from ahead to down,
    and the ball's underside, which bends with the toes as the skin
    bends it; the base body's comes from the unshaped mesh. It turns
    no bone but the feet and the toes, so the stride, the ground speed
    and the planted feet stay the clip's.
    Neither a build-time edit of the shared clip nor a scale could do it:
    the bodies are shaped at play time, and at toe-off the leading foot
    is already on the ground, so raising the hips would lift it off.
  - **Face sliders never change the cranium**: a face shape that moves the
    top of the head (within 3.5 cm of the crown) or the back of it (more
    than 5 cm behind the head joint) by more than 2 mm fails the build. So
    "face fullness" (MPFB's head-fat, which moves the back of the head) is
    left out, and the ear-size targets run at 0.7. **Head size is a bone
    scale** (the `Head` bone, 0.85–1.2). That is not the only thing that
    changes the cranium, though: the height macro grows the whole head by
    up to about 21% and shrinks it by up to 16%, and masculinity changes it
    by about 4%. So the build script also fits each shape's change to the
    cranium as a uniform scale about the head joint plus an offset, and
    writes it to `blend_shapes.json` as the shape's `head` entry. A helmet
    follows the bone scale and the sum of those fits (see [Gear](gear.md)).
  - **Body zones**: the build script tags every body vertex
    with a zone in its vertex colour's alpha, as `(index + 0.5) / 16`. The
    zones are head, face, ears, neck, torso, hips, shoulders, upper arms,
    forearms, hands, thighs, shins and feet. The eyes, brows and lashes have
    no zone (alpha 1). A vertex takes the zone of its strongest bone, with
    some exceptions:
    - The head's vertices split into ears (MPFB's ear group), face (in front
      of the ears and below the brows' top + 2 cm) and head. What lies under
      the jaw line, from the chin to the bottom of the ears, is neck: the head
      bone carries the throat almost down to the collar, and it must show
      under a helm that hides the head (#402).
    - The hips (root and pelvis) stay apart from the torso, so a chest piece
      that stops at the hip hides only the torso.
    - The upper arm's first 36% from the shoulder is "shoulders", so a short
      sleeve hides it.

    The zone names, in index order, are written to
    `assets/characters/base_body/zones.json`. The painterly shader cuts
    away the zones in its `hidden_zones` instance parameter (a bit mask).
  - **No guard rails**: any value within a slider's range is allowed, and
    nothing nudges it towards a "nice" one.
- **`CharacterAppearance`**
  ([`scripts/characters/character_appearance.gd`](../../scripts/characters/character_appearance.gd))
  holds one character's look: a race, the slider values (checked against
  the race's ranges), a skin colour (a multiplier on the skin texture, set per instance
  through the painterly shader's `instance_tint`), an eye colour (set per
  instance on the eyes, through the eye shader's `eye_color`, which colours
  only the irises: #46), a hairstyle and a beard (ids of
  [Hair and beards](hair.md), `""` for none; a save without them
  has none) and a hair colour, the hairstyle's and the beard's (#38, #43; a
  save without it gets the default). The
  colours are per-instance shader parameters, so they cost no material of
  their own and survive `bake`. `set_color` keeps a colour at the 8 bits a
  channel a save holds, so a saved look comes back exactly.
  `randomize_sliders(rng, group)` and `reset_sliders(group)` (to the race's
  preset) work on one slider group (a face group such as `face/nose`, or
  `face` for all of them) or on every slider; `randomize_colors` and
  `reset_colors` on the colours; `randomize_hair` (any hairstyle, and a
  beard half the time, for every race) and `reset_hair` (none) on the
  hairstyle and the beard.
  `to_dict`/`from_dict` refuse an unknown race or slider, an out-of-range
  value, a malformed colour or an unknown hairstyle or beard with a reason,
  as the game data does.
  `apply(model)` shapes a base-body instance live, and puts on its
  hairstyle and beard (`CharacterHair`); `bake(model)` bakes it.
  The debug scene `scenes/debug/character_sliders.tscn` has the model,
  plain generated sliders, a race picker (which shows only the race's
  sliders, within its ranges), Random and Reset (to the race's preset), and
  a walk toggle; it is a test bench, not the creator.
- **Races are a preset, slider ranges and race extras** on the same body
  (#37), not models of their own: every race shares the one mesh, the one
  rig, the one set of animations and the one set of gear.
  [`data/characters/races.json`](../../data/characters/races.json) gives each
  race an id, a name, a `preset` (slider values; a slider left out is at its
  default), `ranges` (`[min, max]` per slider, where the race's range is
  narrower than the slider's own) and `extras` (its race-only sliders). A race
  may also have a `size`, a `head` and `skins` ([below](#gnomes-and-goblins)),
  and `playable`, `grown` and `sliders` ([Dryads](dryads.md#in-the-game)).
  `CharacterRaces` loads and validates it against the sliders, and
  `WorldData` reports its problems at startup: every range must lie within
  the slider's own, every preset value within the race's range, and no race
  may set another race's extra.
  - **Human**: the base body as it is: an empty preset and the full ranges.
  - **Elf**: taller (about 1.96 m) and slimmer, with higher cheekbones and
    a narrower jaw, chin and nose; its ranges cut off the heavy end of
    weight, muscle, shoulders, neck, brow ridge, nose width, cheeks, jaw
    and chin width, and the short end of height and chin length, so an elf
    face runs longer and finer. Its extras are the **elf ears**: length,
    point and tip angle (`elf_ear_length`, `elf_ear_point`,
    `elf_ear_angle`).
  - **Dwarf**: short (the preset stands about 1.37 m; the height slider
    stops at −0.5 and leg length at 0, so the tallest dwarf is about
    1.52 m), broad-shouldered, heavy, with short legs and arms, big hands, a
    thick, short neck and a larger head. Its extras are a **dwarven build**
    (`dwarf_build`, 0.3–1 for a dwarf: a broad, deep trunk, thick arms and
    legs, broader hands and feet, a thicker neck and shorter legs, beyond
    the shared sliders) and a **heavy brow** (`dwarf_brow`).
    - **Arms as long for its legs as a human's** (#49): in the idle pose a
      dwarf's hand hangs over the upper thigh, its knuckles at the same
      share of its hip height as a human's (about 0.85 to 0.88 against
      0.88; since #155 left the pelvis as modelled, which stands every
      torso about 0.9 cm shorter over the hips, 0.81 to 0.86 against
      0.87), for the shortest and the tallest dwarf the ranges allow as
      well as the preset. (Measured at the fingertips until #109: the first
      idle's fists held them by the knuckles. The relaxed idle's hands hang
      open, and the dwarf's bigger hands carry its fingertips further down
      its shorter legs: the shortest dwarf's reach its knee.) MPFB's height macro already shortens the arms with the body
      (a little less than the legs), so arm length needs no extra link to
      height. What made the arms too long was the dwarven build: MPFB's
      arm `scale-horiz` targets scale along the arm, not across it, and
      lengthened it by about a quarter, so the build now thickens the
      arms with `scale-vert` and `scale-depth` instead.
    - **The knee bend is decided**: in the idle stance a dwarf's knees bend
      a few degrees more than a human's (#37): about 150° against 156° in
      the first idle; in the relaxed one (#109), the standing knee about
      165° against 171° and the free one 152° against 158°. The owner
      reviewed it and approved it (#49); it is part of the dwarf's look, not
      a fault to fix.
  - **Gnome** and **goblin**: [below](#gnomes-and-goblins).
  - **The extras' shapes** are built by `build_base_body.py` (`RACE_SHAPES`):
    the dwarven build from MPFB targets; the elf ears and the heavy brow are
    sculpted by the script, because MPFB's pointed-ear targets move the tip
    by 2 cm at most, its brow target makes a sharp shelf when pushed further
    and its forehead targets move the cranium. The ear sculpts move only
    the upper ear, fading out where it joins the head; the brow sculpt
    pushes the face around the eyebrows forward and down, fading with the
    distance from them. All of them keep to the cranium rule.
  - **Changing race** (`CharacterAppearance.set_race`) keeps as much of the
    look as the new race allows: each slider moves to the nearest value in
    the new race's range, and the race-only sliders the new race does not
    have go back to their defaults. The skin takes the new race's first colour
    when either race has `skins` of its own: a goblin's green isn't an elf's. `CharacterAppearance.preset(race)`
    starts from a race's preset; the creator (#38) offers it on Reset,
    and when a race is picked while the look is still the old race's preset.
    Within a race's range there are still no guard rails.
  - **The same clips for every race**, at the same movement speed. The walk
    and run play at the speed that matches the body's stride (#47; see
    Animation below), so a dwarf, with its shorter legs, walks and runs with
    quicker steps.

![The human, elf and dwarf presets side by side, and their faces](../images/races.jpg)
![The dwarf preset walking (top) and running (bottom)](../images/races_dwarf_moving.jpg)

- **A deep character creator** on New game (#38), with fine face sculpting.
  It has **no guard rails** against ugly results: making a good-looking
  character is part of the challenge. The look stays stylised through the
  materials, textures and base mesh, not by limiting the sliders.
  `scenes/ui/character_creator.tscn` (`CharacterCreator`), between the main
  menu and the world:
  - **Preview**: the live, blend-shaped base body on a turntable in a
    `SubViewport` of its own, with the shared world environment and a
    `SunCycle` on a clock of its own. It fills the screen behind the
    window, shifted so the character stands in the middle of the part the
    window leaves free. Drag turns it; the wheel zooms from the full body
    to a face close-up (framed from the posed head bone and the head size,
    from a little below, as the idle bows the head a little). The
    close-up follows the posed head bone on every frame with no lag, so the
    face stays still on screen while the idle moves the body; the
    full-body view eases to the idle's sway. Any change to the look snaps
    the framing to the new shape at once; only the zoom itself eases. The view
    bar under it picks the light (**Day**, the sun at 12:30, or
    **Evening**, at 18:36) and jumps to **Body** or **Face**.
  - **The window** ("Create Character", a `BvWindow`) has tabs: **Origin**
    (the name, at most 32 characters, and the race),
    **Body** and **Face** (one brass range slider per entry in
    `sliders.json`, under its group's heading, the face in its
    sub-groups; each group has Random and Reset), **Skin** (#360: sliders
    too, for [age, freckles, moles, scars and body hair](#freckles-scars-body-hair-and-age)),
    **Hair** (#43: a list of
    the hairstyles and one of the beards, side by side, each a `BvList`
    with **None** first; any race may wear any; Random and Reset) and
    **Colours** (skin,
    eyes, hair and body hair, which is as the hair until it gets a colour of its own, each a colour picker for any colour and a row of
    swatches: the skin shades, eye colours and hair colours
    `CharacterAppearance.random` picks from; Random and Reset). Under the
    tabs, Randomise all and Reset all (every slider, the colours, the
    hairstyle and the beard; Reset all leaves no hair).
    Only the sliders the race has show, each over the race's range, with
    its value beside it.
  - **The underwear's top** (#373, decided by the owner on 2026-12-26) has a setting at the top of the Body tab,
    the same for everybody: **Automatic**, the default, **On** and **Off**. Under Automatic the top
    [follows the body](gear.md#underwear), live: on with a bust, off with a flat chest. While a slider is held it
    waits until the chest is a little past the limit, so that it doesn't flicker. On and Off stay as chosen,
    whatever the sliders, Randomise and Reset do. The words speak of the clothes and the body, and never of men and
    women: there is no choice between those anywhere in the game.
  - **The underwear itself** (#300) is chosen there too: a set from the list, and its colour, as it comes, one of the
    dyes or any other ([Underwear](gear.md#underwear)). Every set is there for everybody. Until the player picks one it
    is the set that is usual for the race. What is picked is worn in the game and saved; if the top is off, it is in
    the pack, dyed as well.
  - **Picking a race** keeps as much of the look as the new race allows
    (`set_race`), except when the look is still the old race's preset:
    then it becomes the new race's preset, so picking a race first shows
    that race. The colours, the hairstyle and the beard are kept either way.
  - **Back** (or the close knob, or Esc) returns to the main menu and
    creates nothing; the save on disk is left alone. **Confirm**, once
    there is a name, starts a new game in a game session with the name,
    the look and the underwear (`SaveSystem.new_game(start)`) and opens the world. There
    the player's `set_appearance` puts a fresh base body baked to the look
    in place of the model, and the game saves it in the `appearance`
    section; a load bakes it again.

![The character creator: the human preset, a randomised elf on the Face tab, its face close-up with chosen colours, and the same elf in the village after Confirm](../images/character_creator.jpg)

- **Baked appearance**: outside the creator, the chosen appearance is baked
  into a fixed mesh, so a unique character costs no more to draw than a stock
  model (#36). `CharacterAppearance.bake(model)` replaces each part's mesh
  with a copy that has the sliders' shapes baked in and no blend shapes but
  the [expressions](#faces-that-move), keeping its
  skinning, materials and levels of detail (the shapes leave the topology
  alone, so the base body's simplified index lists still fit); the moved
  joints and the head scale stay on the skeleton. A baked model animates as
  before but cannot be re-shaped. Baking takes 60–100 ms per character, at
  load time. Measured (#36, 1280×720 on the dev machine's laptop GPU): 10
  walking base bodies take about 0.19 ms of GPU time a frame, 10 baked
  random characters about 0.23 ms, and 10 live blend-shaped ones about
  2.2 ms.
- **Culling a live body** (#53): the renderer culls a skinned mesh by its
  bones' bounds, which the mesh keeps for its unshaped vertices; blend shapes
  do not move them. A shape that moves a whole part (height moves the eyes,
  brows and lashes up to half a metre) leaves that part's bounds behind, so
  in a close-up it was culled. `apply` therefore grows each live part's cull
  box (`extra_cull_margin`) by `CharacterAppearance.cull_margin`: each
  shape's furthest vertex move times its weight, summed, times the head
  scale. A soft gear piece put on a live body gets the same. A baked part's
  bounds fit its shaped vertices, so `bake` sets its margin back to 0.
- **Animation** for the new rig: the Quaternius Universal Animation Library,
  retargeted at import (see [Art direction](art-direction.md)). The base body
  walks at 1.6 m/s, a brisk walk for the walk clip, and runs (sprints) at
  6.5 m/s on the jog clip; each plays at the speed at which its feet keep
  pace with the ground (`CharacterAnimations.GROUND_SPEEDS`), so they do not
  slide. A body with other legs has another stride (#47):
  `CharacterAnimations.ground_speed_on` scales a clip's ground speed by the
  body's thigh and shin lengths next to the base body's
  (`CharacterAppearance.leg_scales`), weighted per clip
  (`STRIDE_THIGH_SHARES`). The clips keep their joint rotations on any body,
  so a planted foot's speed is the sum of what the thigh's and the shin's
  swing give it; the weights are fitted to the planted-foot speeds of 17
  bodies, the walk's within 6.3% and the jog's within 2% (refitted for the
  retarget of #155, and #165). A foot is planted in the same frames on
  every body, the ones where the base body's foot is at its lowest: the
  foot turns the same way on any legs. Picked again on each body by the
  foot's height, the frames moved with its proportions, and since the
  jog's planted ankle speeds up through the stance, the jog of every body
  at height −1 or +1 measured 7-13% faster than the fit (#165). The hips'
  height alone does not do: it predicts the walk but misses the jog by
  over 40%, where the thigh's swing works against the shin's while the
  foot is down.
- **Movement speed per body** (#51, decided): shorter legs walk and sprint
  slower. A body moves at the base body's speeds times the square root of
  its leg length (hip to ankle) next to the base body's
  (`CharacterAppearance.speed_scale`, from its `leg_length_scale`):
  the Froude rule, under which bodies of one build but another size move
  with gaits that look alike. Short legs still step a little faster than the
  base body, but far less than at one shared speed, where the dwarf preset
  walked at 2.5× the walk clip's rate and the shortest legs the sliders make
  (leg length and height both at −1) at 3×, which the owner judged too fast
  in the look test. Long legs move a little faster. The look test,
  `tools/render_walk_look_test.gd`, renders the base body, the dwarf preset
  and those shortest legs walking and then sprinting through the village,
  seen from the side and from the game's camera, as frame sequences, with
  each one's speed and steps per second; tune the rule with it. The
  player's walk and sprint follow it (`Player.body_speed_scale`), and so,
  since #103, do a base-body NPC's walk and wander: the `Npc` speeds (walk
  2 m/s, wander 1 m/s) are the base body's, and it moves at them times the
  same scale (`Npc.body_speed_scale`, which sets the navigation agent's
  `max_speed` too), so a dwarf villager walks like a dwarf player. A
  KayKit stand-in keeps those speeds.
- **NPCs use the same system** (#41, built): the same body, sliders, races
  and gear. An NPC sheet's `body` gives the look and the worn gear, the
  spawner builds the NPC from it, baked like the player (see
  [NPCs in the village](npcs.md#npcs-in-the-village) and
  [World data](world-building.md#world-data)).

![Eight appearances from the sliders debug scene: five random, all sliders at −1, all at +1, and a stocky one](../images/character_sliders.jpg)
![Walk frames of a random appearance: the knees bend where its long legs have them](../images/character_sliders_walk.jpg)
![One face with brown and with blue eyes: the eye colour changes the irises only](../images/eye_colors.jpg)

## The skin

How the skin is made and drawn is in [Art direction](art-direction.md#the-skin). What a character shows of it is set
by [`CharacterSkin`](../../scripts/characters/character_skin.gd) (#301), per instance, on the body and on the
[face](#faces-that-move) that is split off it:

- **The form follows the sliders**: muscles show more with the muscle slider and less with weight; bones show more on the
  thin, and less under muscles. A heavy body is soft. `CharacterAppearance` sets both whenever it shapes a
  body, so they move with a slider, and nothing is saved for them.
- **Traces of the world** are three amounts from 0 to 1: mud, sunburn and red with cold. The shader draws them, for
  weather and survival later; the game doesn't use them yet. They are not saved.
- **Water** is not one of them, because it is on the hair and the clothes too: [Wet and dry](#wet-and-dry).

### Freckles, scars, body hair and age

Decided in #360. They are sliders in [`sliders.json`](../../data/characters/sliders.json), like those of the body, with
`"skin": true` in place of the shapes they drive, so they are saved, checked, randomised and reset like the others, and
an NPC's sheet sets them in its `body`. All go from 0 to 1 and are 0 by default: **an old save, and a sheet that
says nothing, has the unmarked skin of a young adult**, as before.

- **Age** (`age`): lines on the forehead, round the eyes and from the nose past the mouth, bags under the eyes, rings and
  cords on the neck, spots, coarser pores, and bones and sinews that show more. It changes the skin, not the shape of
  the face, and not the colour of the hair.
- **Freckles** on the face and on the body apart (`freckles_face`, `freckles_body`), most on the nose, cheeks and shoulders.
- **Moles** (`moles`), up to about 55, and which ones (`moles_where`), so that two people with as many have them in other
  places.
- **Eleven scars**, each with its place and a slider of its own for how clear it is, from faded to just healed:
  through the left brow, across the nose, on the right cheek, from lip to chin, on the throat, claws on the left shoulder,
  on the belly, on the back, on the right forearm, a burn on the left hand, and on the right shin (`scar_brow` to
  `scar_shin`).
- **Body hair** on chest and belly, arms and legs (`body_hair_chest`, `body_hair_arms`, `body_hair_legs`), for anyone. Its colour is
  that of the hair, whatever that becomes, unless `body_hair_color` gives it its own (`""` is as the hair).
- **What the drawers cover has none of the hair, freckles or moles**, also when they are taken off. The chest has
  them, as not everybody wears a top (#373): its hair goes on from the breast down to the belly, without a gap where
  a chest band would be.
- **Random is not even here**: a slider with `odds` is above 0 only that often, and then more often a little than much,
  so most people have a mole or two, some have freckles, and few have a scar.

The village's NPCs don't have any yet. Whether they get some is up to the owner.

## Wet and dry

Decided in #361. [`CharacterWetness`](../../scripts/characters/character_wetness.gd) keeps it for the player, and
[`wet.gdshaderinc`](../../scenes/characters/wet.gdshaderinc) draws it on skin, hair, beards and gear.

- **Who swims gets wet all over**, also with the head above water. **Who wades gets wet up to the water**, on
  skin and clothes alike, with a ragged edge. In cloth the wet creeps some centimetres higher.
- **Rain wets who is out in it** bit by bit (#387): hard rain wets them through in 40 seconds, a drizzle never does, and they dry by themselves
  afterwards, or under a roof.
- **The line stays where it is on the body**: it goes by how high each place is on someone who stands with the arms
  down, whatever they do now. Each baked mesh knows that of its vertices (`CharacterWetness.places()`), at 12
  bytes a vertex. What is worn on the head or carried goes by how it is held.
- **What was in the water last is wettest.** Who swims, dries half and then wades to the knees has wet
  shins and damp shoulders. Up to four such lines are kept.
- **Everything dries in its own time**, in patches, and looks wet in its own way (`CharacterWetness.MATERIALS`):

  | | Dry after | Wet |
  |---|---|---|
  | Iron and brass | 45 s | keeps its colour, and carries drops |
  | Skin | 60 s | a little darker, with beads |
  | Wood | 90 s | darker |
  | Silk | 75 s | much darker and smoother, and never see-through; its brass clasps carry drops |
  | Linen | 110 s | much darker, and never see-through |
  | Leather | 120 s | darker and smoother, with a few drops |
  | Cotton | 130 s | much darker, and never see-through |
  | Hair and beards | 150 s | much darker, in heavier strands, with a clear band of light |
  | Other cloth | 150 s | much darker |
  | Wool | 260 s | much darker, and never see-through |

- **A piece of gear is of the material of its finish**, unless `GearPiece.OTHER_MATERIALS` says otherwise: the jerkin is
  of leather and the staff of wood. The straps of an iron piece are of leather.
- **It belongs to the body**: what is put on while wet is as wet as the body is, and what is in the pack is dry. It is not
  saved, and a loaded game begins dry.
- **Only the player gets wet so far.** An NPC would need a `CharacterWetness` of its own; none goes into water yet.
- What it costs is in [Art direction](art-direction.md#water-on-skin-hair-and-gear).

## Movement and liveliness

**The owner's direction of 2026-12-23 (#280), for the player and the NPCs. Most of it is
not built yet**: what is, is named below.

- **Poses are layered.** A clip is the base, and code puts the gaze, the hands and the
  lean on top of it, so a character can look at someone while it walks or works. Today
  code lays the [gaze](#the-gaze), [the feet on the ground](#feet-on-the-ground), the grip on a held weapon
  ([`weapon_hold.gd`](../../scripts/characters/weapon_hold.gd)) and the fit of the
  feet to the ground ([`toe_ground.gd`](../../scripts/characters/toe_ground.gd)) over
  the clips, and tips the body of a [swimmer](#swimming).
- **People have many small habits** on top of their routine, each person at their own
  moments, so that no two do the same thing at once. No habit needs an LLM call
  ([Idle behaviour needs no LLM](npcs.md#idle-behaviour-needs-no-llm)).
- **Hands and feet meet what they touch**: a hand lies on the wall or the tool, and a
  foot stands on the step or the slope. The feet do
  ([Feet on the ground](#feet-on-the-ground)), and on a [ladder](#climbing) the hands do too; elsewhere they don't yet.
- **Sources of clips**: besides the CC0 clip library, others may be used when their
  licence allows redistribution, such as MIT (Microsoft Rocketbox, for example) or
  CC-BY with a credit. Check each one's licence on its own page first, and follow
  [the licensing rules](../../CLAUDE.md#asset-licensing).

### Feet on the ground

The feet of the player and of every NPC, on both rigs, stand on the ground that is under them, on slopes and
steps too (#392; [`foot_ground.gd`](../../scripts/characters/foot_ground.gd)). The clips are made for a flat floor at the
bottom of the collision shape, and that touches a slope at its side, so the body used to hover up to 20 cm above it. **The owner approved
the look** on 2026-12-27, from films.

- **The body comes down** to the ground under its middle.
- **Each foot is as high above the ground under it as the clip has it above a flat floor**, and lies along the slope;
  the thigh and the shin turn for that. Seen from above the foot stays where the clip has it, so strides and
  [prints](world-building.md#tracks-in-snow-and-sand) are as they were.
- **The hips come down a little more** where a leg that stands is too short for its foot, as in a wide step downhill.
- **A step in the ground is followed in about a tenth of a second**, a slope at once. What is more than 45 cm higher or lower
  is not ground to put a foot on, but a table or the floor below an edge.
- **Only what is seen moves**, not the collision. In the air and in the water it does nothing.
- **Not there yet**: the upper body does not lean into a slope.

### The gaze

Every character on the base body can turn its head to a point, over whatever clip plays
(#281; [`gaze.gd`](../../scripts/characters/gaze.gd)). Whom an NPC looks at, and when, is in
[Looking at people](npcs.md#looking-at-people). The player looks at the NPC they talk with, and
at nobody else yet.

- **The neck takes 45% of the turn and the head the rest**, up to 65° to the side of the
  chest, 28° up and 32° down, less up and down the further it is to the side. Someone who
  goes round further than 105° is let go of. Hair, headgear, collars and the weapon hold were
  looked at in renders at those limits.
- **The turn is a spring**, so it eases in and out and never jumps, whatever the target does.
- **The clip's own movements of the head stay on top**: nods, breathing, the sway of a walk.
- **The head aims the face, and the eyes do the rest.** The face looks 14° above the head
  bone's forward axis, so that a head that looks straight ahead is upright, with the eyes a
  little up in it. `Gaze.for_eyes()` says where they have to turn to look right at the point.
  They are there within a tenth of a second and the head follows
  ([Faces that live](#faces-that-live)). Looking at nothing, they look ahead, about level:
  the clips bend the head forward, and the eyes would look at the ground.
- **The head can lean** to one side (`Gaze.tilt`), for a mood.
- **Why not Godot's `LookAtModifier3D`**: it turns one bone. One on the neck and one on the
  head made the head jump by 22° in a single frame when the target went round the character.

### Faces that move

Every character on the base body has a face that can move (#285): expression shapes, and eyes
that turn. [`CharacterFace`](../../scripts/characters/character_face.gd) sets both on a live or
a baked model; what plays them in the game is in [Faces that live](#faces-that-live).

- **18 shapes**, from MakeHuman's CC0 expression units (`EXPRESSIONS` in
  `build_base_body.py`): a blink for each eye, eyes narrowed and wide; each brow up, both
  down, worried (inner ends up) and angry (drawn together); the mouth's corners up and down,
  open, pressed, parted, rounded and wide; cheeks up and nose wrinkled. They change nothing at
  rest, and add to the sliders and to each other.
- **What is on the face follows**: the lashes, the eyebrows and the beards carry the shapes
  too. Gear and hairstyles don't.
- **A blink closes any eye.** How far a lid has to go depends on the sliders and on the other
  shapes, so `blend_shapes.json` says by what share each shape opens the eyes (`"lids"`), and
  `CharacterFace` makes a blink of 1 close just that much.
- **The eyes turn** 30° to each side, 20° up and 24° down, and the upper lids go with them.
- **The mouth has an inside**: teeth, gums and a tongue, the lower row turning with the jaw.
  It is a part of its own (`Mouth`), drawn only while a shape can part the lips and no helmet
  hides the face.
  The front teeth stand close behind the lips and go with them when a slider moves the mouth; they
  do not come through them with the sliders at their ends. The inside of the lips and cheeks is
  skin, and bright red, so the mouth has a dark lining just in front of it, which moves as that
  skin does (#341).
  Nothing hangs in it, on any face (#345). The fold inside the upper lip stays where it is as the
  mouth opens (`LIP_FOLD` in `build_base_body.py`; MakeHuman's own shape pulls it down, out under
  the lip of many faces). And a nose that points down over a high mouth, but hardly stands out, is held up:
  [`CharacterNose`](../../scripts/characters/character_nose.gd) gives the tip, and then the length,
  only as much of its slider as there is room for over the lip. A nose that hangs before the
  lip keeps all of it.
  It is wet, but the gums less than the teeth and the tongue: they are few, large triangles, on which a
  sharp highlight of the sun breaks into white streaks. Each has its roughness in a gradient in
  `mouth.tres` (#340).
- **A face for each mood** an NPC can answer with is in `CharacterFace.MOODS`, as a mix of
  shapes. Under a full beard the mouth hardly shows, so there the eyes and brows have to tell
  it.
- **A baked character keeps the shapes** ([`ExpressionBake`](../../scripts/characters/expression_bake.gd)).
  A shape costs 20 bytes of GPU memory for each vertex of its mesh, moved or not, so the baked
  body is split: the skin that a shape moves becomes the mesh `Face`, beside `Body`, with the
  same material. What is set on the one has to be set on the other. Each baked character takes
  about 2 MB more for it, or 3.5 MB with a full beard, and no measurable GPU time. The live
  body, shared by all, takes 10 MB more.
- **The look test**, `tools/render_face_look_test.gd`, renders the moods, each shape alone and
  the eyes on the three races, two faces with every slider at an end and two beards, and the
  moods on the villagers in a talk. Judge a change to the shapes or the moods with it.

### Faces that live

The player and every NPC on the base body have a [`FaceLife`](../../scripts/characters/face_life.gd)
that moves the face (#286), with no LLM call. Its numbers are at the top of that script, tuned by
eye. All its chances come from one seed, so everyone has moments of their own.

- **Blinks** come 1.8 to 6.5 s apart, now and then two together, and often as the eyes jump far.
- **The eyes** move over the face they look at, a degree or two at a time, and look away for about
  a second every 3 to 8 s, so that nobody stares: more often while speaking or sad, less when
  angry. Looking at nobody, they wander about straight ahead.
- **A mood** ([Moods and speech](npcs.md#moods-and-speech)) comes in about half a second, is
  strongest for its first 2 s and is then held at 60%. Moods go over into each other by a spring,
  so none jumps. Curious and sad also lean the head, by 8° and 4°.
- **While speaking** the mouth goes through sounds at random, in phrases with short rests; it
  doesn't match the words. The mood's own mouth is weaker meanwhile, and the brows stress a phrase
  now and then, which also shows over a full beard.
- **Only within 12 m of the camera.** Further off the face is put at rest. Twenty faces near it
  take about 1 ms of a frame's CPU time on the owner's laptop, and no GPU time that could be measured.
- **The character creator has none**: a face that is being shaped stays still. Nor have the
  portraits.
- **The look test** is `tools/render_gaze_look_test.gd`, scenes `moods`, `moods_beard`,
  `moods_elf` and `moods_game`: a talk through three moods, as a film.

## Camera and controls

- **Third-person, over the shoulder.** The camera is at the end of an arm
  behind and slightly right of the player's head, so walls pull it in instead
  of being clipped; when it is pulled into the character, the character hides.
  Beside a wall it comes nearer to the middle, so that it never looks from inside it (#383).
  It goes in at once and back slowly, or it would jump in [narrow rooms](houses.md#the-camera) (#492), and it comes from
  over the shoulder before the corner of a wall hides the player from it (#514).
  Mouse look with a captured cursor, pitch clamped, scroll wheel zoom within
  limits. It is put in its place in every frame, round the player
  [as that frame shows them](tech.md), so it goes on evenly at any frame rate and turns at
  once (#354). In a talk [another camera](conversation.md#the-camera) takes over, and gives the
  view back after it, and the player [steps up to the NPC](conversation.md#the-step-up-to-the-npc).
- **Movement is relative to the camera.** The character turns to face where it
  walks, and plays idle, walk or run by speed. Sprint, jump and gravity; steps
  up to about 35 cm are walked up without jumping, and ramps up to 45°.
- **Default keys:** WASD or arrows to move, Shift to sprint, Space to jump, C to
  dive (see [Swimming](#swimming)), forward and back to go up and down a [ladder](#climbing), T to light the [lantern](gear.md#the-lantern) or put it out, E to interact, I for the [inventory](items.md), B for the
  [recipe book](crafting.md), J for the [quest log](quests.md), Esc for the [settings](settings.md),
  F5 to save. Where there is no settings window (the test scenes), Esc
  releases the cursor and a click captures it again. Every
  input is an action in the project's Input Map; nothing hard-codes a key. The
  movement keys are bound by physical position, so AZERTY gets ZQSD.
- **Interaction:** anything usable (NPCs, crafting benches, doors) carries an
  `Interactable` node, with a verb (`prompt_verb`: "Talk", "Use",
  "Gather", "Take") and a name (`prompt_name`: "Crafting bench"). The player is
  offered the nearest one in front of them within 2 m, shown by the
  [HUD](ui.md)'s world prompt ("E  Use" with "Crafting bench" under it), and
  the interact action uses it. What it did is told in a toast
  (`Player.show_message(eyebrow, title, body, kind)`).
- The controller is `scenes/player/player.tscn`; `scenes/debug/player_test.tscn`
  is a test ground with a ramp, steps, a wall, a test workbench and two [ladders](#ladders). It starts at any place
  and in any body with `-- --at X,Y,Z --look DEGREES --body RACE,HEIGHT`.

### Gnomes and goblins

Two small races on the same body, rig, clips, gear and hair (#384).

![A human, a dwarf, two gnomes and two goblins, standing, and their faces](../images/races_small.jpg)

- **Gnome**: 0.9 m tall; the tallest that the sliders allow is about 1.0 m, so each
  fits through a gnome's [door of 1.25 m](peoples-and-settlements.md#sizes-and-who-can-go-in).
  Not a small dwarf: a dwarf is a wedge, broad at the shoulders, and a gnome a pear, with narrow
  shoulders over a round belly, on short, stubby legs, with large hands and
  feet, and a head that is half as large again for its body. The owner saw a slimmer one of 1.0 m first
  and found it too large and too skinny (2026-12-27). The face is a grown-up's, with a big
  round nose and ears that stick out. Extras: `gnome_build`, `gnome_nose` and `gnome_ears`.
- **Goblin**: 1.2 m tall and wiry, with long arms and fingers, the head held forward, a sharp face with
  a pointed chin, a long hooked nose and long ears that stand out to the sides and droop. The mouth goes up at the
  corners: lively, and not a monster. Its skin is always a green, light or dark, yellower or bluer: the owner
  didn't take an ochre one for a goblin. Extras: `goblin_build`,
  `goblin_nose`, `goblin_ears` (how long) and `goblin_ear_lift` (how high the tips are).
- **They are smaller as a whole**, by the race's `size` (0.555 and 0.68), and not by a blend shape. A shape
  that made a body this small would also have to shrink every expression, wrinkle and hem on
  it. `CharacterAppearance.apply` puts the joints of the skeleton nearer together, in true metres,
  and the skin's bind poses make everything on them as much smaller; no bone is scaled. The meshes, the
  sliders, the faces and the clothes stay those of the base body. What the game measures on
  the skeleton is right by itself; a constant in metres that belongs to the body goes times
  `CharacterAppearance.size_of(model)`.
- **`head`** (1.5 and 1.3) is how much larger the head is than that, before the head size slider. It
  scales the Head bone, so the face, the hair and what is worn on the head go with it.
  What of a beard or of long hair hangs on the neck's and the chest's bones follows by the shape `head_large`
  ([Hair and beards](hair.md)).
- **`skins`** are the race's own skin colours. The first is what it starts with, and the creator
  offers them in place of the usual row.
- **A goblin's skin is always greenish** (the owner, 2026-12-27), by the race's `skin_limits`: a range of
  hue, saturation and value. Whatever is picked with the free colour picker becomes the
  nearest green in it, and so does the skin of another race that is switched to goblin or of a save. A goblin
  NPC's sheet with another colour is an error. Races without `skin_limits` take any colour.
- **Weapons** are made smaller by three quarters of what the body is
  (`CharacterGear.WEAPON_SIZE_SHARE`): a gnome's staff is short, but not thin as a twig.
- **The camera** turns round a point 45 cm above the neck, or at its usual 1.5 m where that is lower
  (`Player.PIVOT_OVER_NECK`): for a gnome at about 1.16 m, a little over the head.
- **The room a body takes** follows its height: the collision shape of the player and of an NPC is never
  higher than 5 cm over the crown (`CharacterAppearance.fit_collision`), for every race.

### Swimming

The player wades, swims and dives (#295) wherever a scene tells them where the water is
(`Player.water`, a [`WaterLevel`](world-building.md#the-water-level)): on the
continent, and not yet in the village, whose shallow river they still walk through.

- **Wading** gets slower as the water rises, down to 45% of the walking speed. With the
  water **to the chest** the player floats and swims, and they stand again where it comes to
  just above the waist, 26 cm lower on the base body. The waves don't count for that. Both
  depths follow the height of the body's neck, so a dwarf swims where a human still wades.
- **At the surface** they swim with the head above water, at 1.4 m/s and with sprint at
  2.8 m/s, times the body's speed scale, and go up and down with the sea's waves.
- **Diving**: hold **C**, or swim on while looking down more than 40°. That second way can be
  turned off in the [settings](settings.md) (Controls, "Look down to dive"). Under water
  forward is where the camera looks, up and down too; **Space** comes up, C goes down. Who does
  nothing floats up slowly. There is no breath and no drowning yet.
- **Skin, hair and clothes get wet**, and dry on land; who wades gets wet up to the water: [Wet and dry](#wet-and-dry).
- **A river carries the swimmer along**, as fast as it runs there. One of more than 1.4 m/s is
  too strong to swim up, or 2.8 m/s with sprint: walk along the bank instead.
- **The body**: the library's two swimming clips are made round the surface of the water, so
  the model is put there ([`PlayerSwimming`](../../scripts/player/player_swimming.gd)), a little
  deeper than they were made. It needs no posture fix of its own: the import has that for
  every clip. The body tips the way a diver goes, and is kept off the bed at the hands
  and at the feet.
- **The feet's place is the player's place**, also while they swim: chest-deep under the
  surface. So nothing jumps where walking becomes swimming.
- **What is in the hand is put away** in the water, and is there again on land. It stays worn.
- **The camera** never lies in the surface. At the surface it is lifted to stay above it when
  one looks up, and it goes under only once the player has dived, and then comes nearer
  and looks less steeply down when there is little water over them. On its way through it
  skips the 7 cm on either side of the surface, so that no frame shows half of each
  (#296). That holds for every frame drawn, also those between two physics steps, and once
  through it stays on that side while the mouse turns it (#322). What it sees below is [the view under water](world-building.md#under-water).
- **Steps out of deep water carry who swims against them** (#500): at a landing stage one holds forward, and walks out.
- **A bank steeper than 45°** cannot be climbed out of the water, as it can't be on land: swim
  on to a place where the shore is less steep.

To judge it again, with the frames as films:

```sh
xvfb-run -a godot --path . --fixed-fps 30 --resolution 960x540 \
    -s tools/render_swim_look_test.gd -- --out DIR              # and --effects for SDFGI and the others
```

### Climbing

The player climbs a ladder (#584): any [`Ladder`](#ladders) in any scene.

- **Getting on**: at the foot and at the top there is the usual prompt ("E  Climb", "Ladder"). They step to it by themselves and take
  hold; at the top they turn round first, for they go down backwards. What is offered is the end on their own floor, in a gnome's low
  house too. Nobody gets on by walking past, or into it.
- **On it**, forward is up and back is down, whichever way the camera looks. Without a key they hang still, and sprint climbs faster.
  The mouse turns the camera as always.
- **Getting off**: go on in that direction. At the top they come to stand on the floor, clear of the hole, and at the foot they step
  off. **E or Space** lets go half way, and they drop; a fall does no harm.
- **What is in the hand is put away**, as in the water. Nobody talks or uses anything else meanwhile.
- **When something else takes the controls** (a window, a talk), they hang still, and go on after it. A game that is saved on a ladder
  loads with the player standing at its nearer end. Being moved, by a load or by a tool, ends the climb.
- **The body** has no clip of its own, for the rungs are not at the same place for a gnome as for an elf: over the idle clip, code puts the feet and the hands from
  rung to rung, and there they hold ([`PlayerClimbing`](../../scripts/player/player_climbing.gd) says where,
  [`LadderHold`](../../scripts/characters/ladder_hold.gd) bends the body to it). A leg takes as many rungs at once as it does easily: a gnome one, an elf two. The
  clip library that is used has none for a ladder. Mesh2Motion has one (CC0), for one size of body and one distance between the rungs.
- **Everything follows from how far they have climbed**, so going down is going up the other way round, and they can change
  their mind anywhere without a jump.
- **The camera** comes round behind them as they get on, unless the mouse turns it. In a hole of a metre there is no room behind them, so it waits under the floor, comes near,
  passes through quickly where their eyes are, and waits for them above. For about half a second the body is not seen. It never looks from inside the floor.
- **Not there yet**: NPCs don't climb.

To judge it, play it, here with the tallest elf before the high ladder; the low one is at `-14,0,-4`, and `--body gnome,0.0` is the smallest gnome:

```sh
godot scenes/debug/player_test.tscn -- --at 14,0,-4 --look 0 --body elf,1.0
```

Or as films, from their own camera, from the side and from behind:

```sh
xvfb-run -a godot --path . --fixed-fps 30 --resolution 960x540 \
    -s tools/render_climb_look_test.gd -- --out DIR             # and --ladder, --only, --view, --sprint
```

### Ladders

A [`Ladder`](../../scripts/interaction/ladder.gd) is a `Node3D` that any scene can have, for any height and any size of body. It makes what one sees, what one walks into, and the two places to
get on.

- **Where it goes**: its origin is on the lower floor, midway between the poles. They climb on its side of **+Z** and look to **-Z**. It leans to -Z, and at the top they go on
  that way, between the poles, onto the upper floor. Turn it as you like, but don't scale it.
- **Set before it is in the tree**:

  | | Everybody | Gnomes | What it is |
  |---|---|---|---|
  | `height` | 3.3 | 1.65 | from floor to floor, in metres |
  | `lean` | 0.5 | 0.25 | how far the top is behind the foot |
  | `width` | 0.5 | 0.42 | between the poles |
  | `gap` | 0.26 | 0.17 | between the rungs, about: they are spread evenly over the height |
  | `above` | 0.9 | 0.5 | how far the poles go on over the upper floor, to hold on to |
  | `thick` | 0.034 | 0.027 | half of a pole |
  | `variant` | | | another number is another ladder: no two are equally crooked |

- **Everybody fits both**: the smallest gnome climbs the high one and the tallest elf the low one (`tests/test_player_climbing.gd`).
- **The hole** is before the ladder. On the test ground it is 0.9 m wide and 1.0 m long, and the tallest elf and the camera go through. Its far edge, where they step off,
  is about 6 cm behind the ladder at that height: in the ladder's own space it goes from `z = -lean - 0.06` to `z = -lean + 0.94`. Nearer, and the poles stand in the floor.
- **Keep free**: 0.9 m of floor behind the top and 0.8 m before the foot. A rail round the hole stays open at the far edge.
- **With its own look**: with `material` it gets another wood. A scene with a light of its own, such as a house, sets `shows = false` and builds the mesh itself with
  `LadderShape.build(ladder)`, or piece by piece with `LadderShape.pieces(ladder)`, as [a house](houses.md#a-ladder-that-one-climbs) does. It has UVs (0.9 m to the whole texture), normals and tangents, and no colours.
- **It stops who walks into it**, on physics layer 2 ("ladders"), which bodies collide with and the camera does not. Put the rail round a small hole on that layer too: on layer 1 it holds the camera in the climber's
  eyes. Where such a rail is between them, the camera comes in right behind the climber (#585).
- **Cost** (RTX 5070 Laptop, 2027-01-02, one ladder on the test ground): 0.01 ms of the graphics card on Medium at 1920 x 1080, 0.04 to 0.1 ms with the owner's effects at
  2560 x 1440. Whoever climbs costs 0.05 ms of processor time a frame; nobody else pays for it.

![Player test scene: walking, climbing steps, camera against the wall, workbench prompt](../images/player_test.jpg)
