# Art direction

The look of the 3D world: style, materials, palette and lighting; and the AI
asset pipeline that makes part of it, with the review of its output and its
licences.

Changed on 2026-12-12 from the flat-shaded low-poly look of the free packs,
which could not fill a whole world in one consistent style and read as too
cartoonish.

- **Painterly stylised realism.** Stylised materials (see
  [Painterly, for a material](#painterly-for-a-material)), stylised
  proportions, a strong palette and atmosphere. The style is described in our
  own words and copied from no one: no game's or artist's name ever goes into
  an asset prompt.
- **The bar for fidelity is what today's hardware and engine can do**, and the
  game should be **playable on a modest gaming laptop**: see
  [Ambition and hardware](#ambition-and-hardware).
- **Migrate one asset at a time.** The KayKit and Kenney assets described
  below stay until something replaces them, so a mixed look is expected for
  a while. There is no big-bang switch.
- Licensing rules are in [`CLAUDE.md`](../../CLAUDE.md#asset-licensing);
  attribution goes in [`CREDITS.md`](../../CREDITS.md).
- **The landscape starts from free assets** (decided on 2026-12-23, #280):
  rocks, trees, bushes and ground plants start from good CC0 or CC-BY scans and
  models (e.g. Poly Haven, Quaternius), **restyled into one family**, so that
  they look like one world. Scripts and the AI pipeline are for what no library
  has. Ground textures come from CC0 scans first
  ([below](#painterly-for-a-material)). Approved assets stay, the
  [procedural trees](trees-and-foliage.md) among them.
- **Other generic things**, such as furniture, may be free assets too, when they
  fit the painterly look.
- **Custom assets** are either modelled by scripts or made by the **AI asset
  pipeline**. Scripted models come from headless Blender, driven by Python
  (see [Tech choices](tech.md)), or from Godot
  ([`tools/generate_props.gd`](../../tools/generate_props.gd)). The AI asset
  pipeline (#42; its tools are built, its first paid run is the owner's)
  runs:
  1. Claude writes prompt batches (`asset_batches/<batch>.json`): one fixed
     style block, neutral flat lighting, a plain background and fixed
     framing (characters in an A-pose, weapons lying flat in side view,
     clothing worn by an invisible man), from
     `tools/asset_pipeline/styles.json`. What the first GPU session taught
     (2026-12-14, #90; details in
     [`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md#style-blocks)):
     - **The style block is `painterly_v5`**, the best of five versions
       tried on 36 assets: believable, lightly stylised proportions, soft
       visible brush strokes, a rich warm palette, a high-fantasy world
       with a light touch of early industrial invention. `painterly_v1`
       read as a mobile-game cartoon and is kept only for old batches, as
       is `painterly_v3`, which the test sets were made with (#139).
     - **A style block never names a concrete thing**, not even as an
       example or exception: the model puts it into every asset (named
       iron and brass ended up on a boulder and a tree). Materials and
       accents go in each asset's prompt; the scripts warn when a style
       block names one from a short list.
     - **Condition is not a style**: a weathered style block barely
       changed the images, so condition is per instance in the material
       (#89, below), and there are no weathered style blocks.
     - **The single-object framings ask for "exactly one"** object, as
       "a single" sometimes gave two, and for "no ground, grass or base
       under it" (untested yet; v5 still put grass tufts under mushrooms
       and a pine).
     - **Clothing (kind `gear`) is framed as worn by an invisible man**
       (`gear_ghost_3q`): a broad-shouldered male torso's shape, with no
       body, mannequin or stand visible. As a prop or on a dress form it
       failed (the model draws dress forms as female, and the form swallows
       or tints the garment); a dark male mannequin grew arms and hid steel
       armour. Partial armour must say what it leaves out, or it grows
       into a full suit.
     - **Hair and beards keep their mannequin-bust framing**: busts and
       beards looked good. (Since #179 hair is made procedurally, without
       the pipeline; see [Hair and beards](hair.md). Since #227
       the cleanup no longer supports the busts, and since #232 the kinds
       and the framing are retired: see "No mannequin busts any more"
       under [Asset lifecycle](assets.md).)
  2. Text-to-image (Z-Image Turbo) runs on a rented GPU (vast.ai), in one
     batched session. Claude may rent it unattended (#86), **only within a
     budget and a maximum duration the owner approved for that session**,
     through `tools/asset_pipeline/vast_session.py`, whose guard rails are:
     a price cap from the budget, machine checks before setup (the GPU
     rented, VRAM, `nvcc`, free disk, a memory integrity check; a failed
     machine is destroyed and the next tried, at most three), a dead-man
     switch on the instance that destroys it at the deadline whatever
     happens on the owner's side, destroy on every exit, and a modest
     prepaid credit with automatic billing off as the final cap. The API
     key (a restricted one) stays on the owner's machine.
  3. Claude culls the bad images in the session, following written
     criteria, and logs why each was kept or dropped (until 2026-12-15 the
     owner did it, from a contact sheet; see
     [Queue and triage](#queue-and-triage)).
  4. Image-to-3D (Pixal3D) turns the rest into models.
  5. Creatures are rigged (UniRig; **planned**, a later issue).
  6. Headless Blender cleans up (`tools/blender/cleanup_generated.py`, one
     process per model): turns the model upright and to face the front,
     drops a cast shadow that became flat plates at its base (#143) or a
     thin skirt of the shadow's grey fused to its foot (#144),
     scales it and sets its origin, squares up furniture and containers,
     rounds up vessels, remeshes it into a clean shell,
     simplifies it to an error tolerance under a triangle ceiling per kind,
     makes LODs, and bakes an albedo, a normal map of its broad forms and a
     condition mask, into `assets/generated/<batch>/`. Trees and other
     foliage are reported, not cleaned up (see
     [Asset lifecycle](assets.md)).
  7. The owner triages the cleaned models in a Godot triage app; see
     [Queue and triage](#queue-and-triage).

  The runbook, the batch format and the scripts are in
  [`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md); the models' licences are in
  [AI pipeline licences](#ai-pipeline-licences). Raw outputs stay out of
  git, in `$RPG_ASSET_DATA` (recommended `~/rpg-asset-data/`, outside the
  checkout, because the kept images can't be made again; `asset_runs/` in
  the repo when it is not set); raw models are kept Draco-compressed, and
  only the compressed ones are fetched from the GPU instance (#87). Only
  cleaned assets are committed, with one [`CREDITS.md`](../../CREDITS.md) row
  per batch.
- **Characters** are built on one parametric base body; see
  [Player character](player-character.md) and [Gear](gear.md).
- **Painterly character materials** (#35): the base body is painted by a
  stylised texture plus a Godot shader, not by photo skin.
  - **Texture**: `build_base_body.py` takes the mean of MPFB's young
    light-skinned male and female skin textures, so it is neither, and runs a
    Kuwahara filter over it twice (flat strokes of even colour that keep the
    edges), takes the local contrast down to 75% (the shader does the
    shading) and pulls the brightness into eight soft colour bands with a
    little more saturation. The eyes get the same filter; then their irises
    are made grey (their light and dark kept, their mean brightness at 0.8)
    and an **iris mask** (`eyes_iris_mask.png`) marks them: the irises are
    the saturated part of MakeHuman's eye texture (`IRIS_SATURATION`,
    `IRIS_MASK_RADIUS`, `IRIS_BRIGHTNESS`). The brows and
    lashes keep only their alpha and get one dark colour from the material.
    The knobs are the script's `KUWAHARA_RADIUS`, `CONTRAST`,
    `COLOUR_BANDS`, `BAND_SOFTNESS` and `SATURATION`.
  - **Painted occlusion**: the script casts rays from every body vertex and
    stores the ambient occlusion in the vertex colour; the shader darkens the
    albedo by it (`ao_strength`), so creases read as painted in.
  - **Shader**: `scenes/characters/painterly.gdshader` (and
    `painterly_cutout.gdshader` for the brows and lashes,
    `painterly_eye.gdshader` for the eyes and `painterly_gear.gdshader` for
    gear, all sharing `painterly.gdshaderinc`) replaces the lighting: direct
    light falls off in a few soft bands (`bands`, `band_softness`), wraps a
    little past the terminator (`wrap`), tints the terminator warm as if
    light scattered under the skin (`scatter_color`, `scatter_strength`) and
    adds a soft rim on the lit side (`rim_*`). The bands, wrap, rim and
    painted highlight are the **banded light characters and props share**
    (`scenes/shaders/painterly_light.gdshaderinc`, #85), so the two match;
    the skin scatter, the vertex-colour occlusion and the body zones are the
    characters' alone. Ambient light, shadows and fog come from the
    [shared environment](#palette-and-lighting) as for everything else, so
    it follows the day and night cycle. With SDFGI on, the banded light also
    fills the shade ([Settings](settings.md), #251).
  - **Materials**: one `ShaderMaterial` per surface in
    `assets/characters/base_body/` (`body_skin`, `underwear`, `eyes`,
    `eyebrows`, `eyelashes`), which the `.glb`'s import settings put on its
    surfaces. Tune the look there, in the editor, without rebuilding the
    body; the underwear's colour is its `tint`.

  The look test in the village, by day, walking, running, at night, a face
  close-up and next to Marta (then KayKit) for scale, rendered by
  `tests/test_base_body_village.gd` under `xvfb-run`:

  ![Base body look test](../images/base_body_look_test.jpg)
- **Painterly prop material** (#85): `scenes/world/painterly_prop.gdshader`
  is for the AI asset pipeline's props (a low-poly mesh with an albedo and a
  normal map baked from the dense raw model): `albedo_texture` times `tint`,
  a `normal_texture` (tangent space, flat when unset) at `normal_strength`,
  and the shared banded light, without the characters' skin scatter (a warm
  glow at the terminator would look wrong on wood or metal), vertex-colour
  occlusion or body zones.
  - **The normal map carries broad forms only**, subtly: plank edges,
    bevels, a barrel's bulge. `normal_strength` defaults to 0.5. With only
    about three light bands, fine normal detail makes the band edges
    zigzag, which reads as noise, not as painted steps; and the generated
    albedo already has its shading painted in, so a strong normal map would
    shade the surface twice. The cleanup (#88) bakes it that way: from the
    scan simplified to 30,000 triangles and shaded smooth.
  - **Condition is per instance, through the material** (#89, decided on
    2026-12-14): one model, and every instance of it anywhere from new to
    battered. A "weathered" style block, tried that day, barely changed the
    images, cost a generation and a cleanup per condition and tied
    condition to the mesh. So generated assets are made in their **normal
    condition**; only damaged *shapes* (a broken leg, a dented helmet) are
    separate assets.
    - The cleanup bakes a **condition mask** beside each `.glb`
      (`<id>_<n>_condition.png`): **R cavities** (ambient occlusion, where
      dirt collects), **G convex edges** (where the finish wears off
      first), **B metal** (Pixal3D's metallic, so only metal rusts). The
      shader reads it as `condition_mask`.
    - `wear` is an **instance uniform**, 0 (new) to 1 (battered), so every
      instance shares one material, like the gear's tints. Set it with
      `PropCondition.set_wear(node, value)`
      (`scripts/world/prop_condition.gd`), which sets it on every mesh of
      the prop. Gameplay (durability, use) will drive it later.
    - As wear rises, the cavities darken with grime, the edges get lighter
      and scuffed, the metal rusts, and the whole surface loses a little
      saturation. Each effect spreads from where its mask is strongest
      (`wear_spread_floor`, `wear_spread_softness`), and the mask is read a
      mip level or two blurrier than the albedo (`mask_blur`), so the wear
      comes in broad strokes and still reads as painted. Colours and
      strengths are uniforms (`grime_*`, `scuff_*`, `rust_*`,
      `wear_desaturation`), tuned by eye.
    - **No mask, no wear**: the mask defaults to transparent and its alpha
      gates every effect, so props without one look as before.
    - Pixal3D's metallic marks only some metal: on the test set's
      iron-bound chest the lock rusts, but the iron bands, painted brown in
      the image, aren't marked metal and only scuff.

    The iron-bound chest of the local test set at wear 0, 0.5 and 1, under
    the same light (`tools/render_cleanup_review.gd --wear`):

    ![Prop wear](../images/prop_wear.jpg)
  - The KayKit props keep their own materials; each moves to this shader
    when it is replaced, one asset at a time.

  The look test (#101), on the iron-bound chest of the local test set as
  `tools/blender/cleanup_generated.py` cleans it up: in the prop shader
  with its baked albedo, without its baked normal map, with it at the
  default `normal_strength` (0.5) and at 1.0; in the three-quarter view
  and from the front, under the same light from the front left
  (`tools/render_cleanup_review.gd --normal-strength`). The normal map
  stays on broad forms: it rounds the lid and lifts the bevels of the
  bands and the lock, and evens out a facet of the low-poly mesh across
  the front, with no fine noise, no zigzag in the bands and no second
  shading over the painted-in albedo. At 0.5 it is subtle; at 1.0 the lid
  reads rounder and the band edges harder.

  ![Painterly prop look test](../images/painterly_prop_look_test.jpg)
- **Animation**: no Mixamo; its files may not be redistributed (see
  [`CLAUDE.md`](../../CLAUDE.md#asset-licensing)). CC0 sources come first: the
  Quaternius Universal Animation Library, and the KayKit clips retargeted to
  the base body's rig. The base body uses the **Universal Animation Library**
  (Standard, the in-place clips, CC0) in
  `assets/quaternius_universal_animation_library/`, imported as an
  animation library. Both it and the base body are retargeted at import
  with a `BoneMap` onto Godot's `SkeletonProfileHumanoid`
  (`assets/characters/bone_maps/`), with the silhouette fix on, so their
  skeletons become `%GeneralSkeleton` with the profile's bone names and the
  clips play on the body. Its clips loop by their `_Loop` name suffix. The
  library has no gesture or "use item" clip, so `gesture` takes the talking
  idle and `use_item` the interact reach; the second Universal Animation
  Library has closer ones (a nod, eating and drinking) if they are wanted.
  The KayKit clips are not used on the base body.
  - **The clips keep their posture on the base body** (#155). The retarget
    carries each bone's turn from its rest over to the other rig, so a
    bone points the same way on both only if their rests do: the
    silhouette fix is what lines the rests up. Both imports set it the
    same way: **threshold 0°** (it lines up every bone of the profile, not
    only those more than 15° off) and a **filter** of `Hips`, `Chest`,
    `UpperChest`, `LeftShoulder`, `RightShoulder`, `LeftFoot` and
    `RightFoot`, which it leaves as modelled.
    With the default 15° it straightened different bones on the two rigs
    (the body's pelvis and lower back, the mannequin's upper chest), and on
    the base body the head stood 0.13 hip heights further ahead of the
    ankles than on the mannequin in every clip, the upper back and neck
    bent 9-13° further forwards. The filtered bones are not the same part
    on the two rigs, so lining them up turns the wrong thing: the pelvis
    bone's origin sits at the hip joints on the body and 5 cm behind them
    on the mannequin, so straightening it swings the spine about different
    points; the body's ribcage is one long bone from mid-back to the neck
    (`UpperChest`, 0.36 hip heights) where the mannequin's is two (0.19),
    and the profile aims `UpperChest` between the neck and the shoulders,
    which sit differently; the mannequin's clavicles run 38° back from a
    sternum 8 cm in front of its neck, the body's straight out from beside
    its neck, so lined up, the clips swung the body's shoulder blades 38°
    back against its ribcage in every clip; and the foot bone runs from
    the ankle to the ball, which sits lower over the sole on the body (a
    flat foot points it 27° down, the mannequin's 31°), so lined up, the
    body's foot tipped onto its toes. The choice was measured, not
    derived: with it, the head stands over the feet as on the mannequin
    (Idle, Walk and Jog within 0.03 hip heights), the limbs and neck point
    within 3°, the upper back (Chest joint to neck) within 5°, and the
    clavicles turn against the ribcage within 5° of the mannequin's
    (`tests/test_retarget_posture.gd` checks all four). The body's
    import also lifts it 1.2 cm (`base_height_adjustment`): with its legs
    lined up, the idle's soles sank 1.7 cm into the ground, and 0.6 cm
    with the lift, about as before. That lift raises the
    body, not its legs, so the ground speeds leave it out. At the walk's
    toe-off the clip points the trailing toes down as on the mannequin,
    whose own toes go 2.6 cm into the ground there; the base body's stay
    out, but bigger feet (the foot size slider) went 3 cm in, so the
    skeleton's `ToeGround` (#159) now runs on every body. (Bigger feet's
    ball went in too as the heel rose, before and after #155; `ToeGround`
    turns the foot up at the ankle for it since #164, and a smaller
    foot's planted foot down since #168.)
  - **The idle is the base body's own** (#109),
    `assets/characters/animations/base_body_idle.res`, built by
    `tools/build_base_body_idle.gd` from the library's idle and loaded as
    the `base_body` library (`CharacterAnimations` plays it as
    `base_body/Idle`). The library's idle is a fighter's stance: feet wide
    and one ahead of the other, knees bent, fists clenched, the right arm
    swung back. Before #155 the retarget made it worse: the base body's
    upper back and neck bent further forwards than the mannequin's (the
    head stood about a quarter of the hip height ahead of the hips, against
    a tenth on the mannequin). Since #155 the body plays it as the
    mannequin does. The rebuilt idle keeps only the clip's motion (its
    breathing, sway and the hips' bob, as each bone's turn from its mean),
    slowed 3.6 times (the clip breathes every 1.25 s, out of breath; the
    idle every 4.5 s, a 9 s loop of two breaths), over a relaxed pose of
    its own: the spine upright over the pelvis as it was modelled, the
    weight on the left leg (that hip up, the shoulders tilted
    back the other way), the shoulders at rest, the arms hanging loosely
    with relaxed hands (each finger curls gently, a little more towards the
    little finger, the thumb a quarter of the fist's way: a hand at rest,
    not a grip), the feet about hip-width apart, side by side and pointing
    straight ahead, planted by two-bone IK, and soft knees. The feet take the clip's pitch,
    counted from the rest's own (the rest points the foot 25° down, as it
    was modelled). Its pitches are measured from the retargeted rest, which
    stands the lower back and the neck straight up (13° and 19° back from
    the model), so they bring those forwards again; #155 re-tuned them to
    keep the stance the idle had. The forearms and hands keep the clip's
    turn in the body's space, so the weapon hold works over it as before.
    The creator, the player and the base-body NPCs all play it. Options for later: video-guided animation with
  Puppeteer (parts of which are non-commercial; see
  [AI pipeline licences](#ai-pipeline-licences)) and text-to-motion models (HY-Motion's licence may exclude the
  EU). Game code keeps naming animations through `CharacterAnimations`, never by clip name.

What is there now:

- **Starter set**: KayKit Adventurers (characters), KayKit Medieval Hexagon
  (buildings, fences, props, trees, rocks) and Kenney Survival Kit (workbench,
  anvil, tools, grass), under `assets/<pack>/` and listed in
  [`CREDITS.md`](../../CREDITS.md). The NPCs share the KayKit rig: one
  skeleton with separate head, body, arm and leg meshes. The
  [base body](player-character.md) has replaced them for the player and for
  the NPCs of the playable races (#41); Fizzwick, a gnome, still uses one.
  Game code names
  animations through `CharacterAnimations` (`scripts/characters/`), never by
  clip name.
- **Mossbrook props** (`assets/mossbrook_props/`, CC0): the steampunk accents
  (gears in three sizes, straight pipe, elbow, valve, boiler), a goods rack and three
  bushes. None of the free packs had brass gears or pipes, and their bushes
  were textured leaf cards that did not match the flat-shaded starter set, so
  these are modelled in code by
  [`tools/generate_props.gd`](../../tools/generate_props.gd), which writes the
  `.glb` files. Change a model there and rebuild only that model rather
  than editing the `.glb`, and never rebuild an approved one unless its
  issue says to (see [Asset lifecycle](assets.md)). They are built
  at 1 unit = 1 m, so they import at scale 1.
- **Mossbrook items** (`assets/mossbrook_items/`, CC0): the stock models of
  the base item types and the material shapes, and their icons, made by the
  same generator and by `tools/render_item_icons.gd` (see [Items](items.md)).
- **Scale**: 1 unit = 1 m. Characters are used as imported: the KayKit NPCs
  are about 2.3 m to the top of the oversized head, the player's base body
  about 1.8 m. Packs are brought to that scale in their
  `.import` files (`nodes/root_scale`): KayKit Medieval Hexagon ×5, Kenney ×4,
  so scenes place models at scale 1.

## Ambition and hardware

Decided by the owner on 2026-12-23 (#280). Earlier wording aimed lower, out of
worry about GPU performance, and that leads to outdated graphics.

- **Aim for what today's hardware and engine can do**, in the painterly style
  above. A technique or a level of detail is not left out only because a slower
  laptop can't run it: it follows the [graphics settings](settings.md).
- **"It should be playable on a modest gaming laptop."** That is a floor, reached
  with the graphics presets. It is not a ceiling on the high ones.
- **Working definition of the floor**, which the owner may still correct: a laptop
  GPU of the RTX 4050 class, at 1920 × 1080, on the preset Medium, runs at 60 fps,
  or at 30 fps in the heaviest places.
- **The owner's laptop (RTX 5070) is faster than that**, so a frame time measured on
  it is not yet proof for the floor. Say which GPU a figure comes from.
- The cost is managed with LODs, visibility ranges, baked lighting and textures, and
  the presets.

How characters should move is in
[Movement and liveliness](player-character.md#movement-and-liveliness).

## Painterly, for a material

The owner's direction of 2026-12-23 (#276), after rejecting the ground textures of
#267, which a script had painted in brush dabs. **The ground of the continent is made this
way** (#305); [The direction for the ground](world-building.md#the-direction-for-the-ground)
says what else is meant for it. The approved characters and props, and their shaders,
keep their look; [a trial](#the-trial-of-a-smoother-light) shows another beside it.

- **Recognisable first, then stylised.** Sand is clearly sand. Then its small noisy
  detail is calmed down, its shapes are made clear, and its colours are rich and
  shift gently. **Never visible brush strokes on the ground**: the style block
  `painterly_v5`, which asks for them, is not for ground.
- **Things have their true size next to a person**; the rejected grass had blades
  longer than an arm. Judge ground at eye level, with a person in the picture.
- **Ground textures come from CC0 scans first**, simplified and recoloured
  ([The ground's textures](world-building.md#the-grounds-textures)). The owner approved the
  look of three of them on 2026-12-25 (#282), as the recipe for the others (#305).

### The trial of a smoother light

Built on 2026-12-25 (#284), beside the light as it is: **a trial, which the owner has not
judged yet**. Nothing of it is used outside the walk on the continent. The question is
whether the banded light and the paint filter on the skin should go, for a
light that falls off smoothly on materials that differ.

```sh
godot --path . scenes/debug/world_walk.tscn -- --trial light
```

It opens before three people of the base body (a light, a dark and a green skin, in leather
and in iron), the iron-bound chest, and the brass lantern on a barrel. **L** goes between the
two lights, **T** through sun, shade, dusk, night, and night by the lantern, and **X** through
the expressions.

- **The light** ([`smooth_light.gdshaderinc`](../../scenes/shaders/light_trial/smooth_light.gdshaderinc)):
  smooth, and on skin red reaches farther past the terminator than blue (`reach`), so it
  gets warm there. A highlight as real materials have, from roughness and metal; the
  engine mirrors the sky and the ground in what is smooth.
- **The skin**: the same MPFB skins, calmed once by a filter that keeps edges, without
  bands, plus a normal map and a roughness map (lips, lids, knuckles). Its mean colour is the
  approved one's, so the tints give the same skins. A little of the engine's subsurface
  scattering (`under_skin`).
- **Gear, hair, eyes, brows and lashes** keep their textures and get the light, with a
  roughness and metal per tint channel (`FINISHES`). Hair has a soft band of light over
  the strands in place of the rim.
- **The chest and the lantern** are made again from their raw scans, without a GPU rental:
  15,920 and 23,880 triangles, normal maps of the raw model, and its roughness, metal and
  occlusion. The chest's bands are painted as wood in its source image, so only
  its lock is metal.
- **How it is built**: [`light_trial.gd`](../../scripts/debug/light_trial.gd) puts the trial's
  materials over the approved ones and takes them off again. Its files, in
  `assets/light_trial/`, are `draft`, and are made by
  `tools/blender/run.sh tools/blender/build_light_trial.py --only skin` (or
  `chest_ironbound_1`, `lantern_brass_1`), then `godot --headless --import`. The numbers of
  the look are that script's constants and those of `light_trial.gd`.
- **Not in it**: the [wear of a prop](assets.md), and any other asset.

The pictures, and the frame times below:

```sh
XDG_DATA_HOME=$HOME/.cache/rpg-worldgen/render xvfb-run -a -s "-screen 0 1920x1080x24" \
  godot --path . -s tools/render_light_trial.gd -- --out DIR            # or --measure
```

**Frame times**, at 1920 × 1080 on the owner's laptop (RTX 5070 Laptop, on mains, 2026-12-25),
with twenty people in view in the sun, the median of six runs in each light by turns; the
runs differ by at most 0.5 ms:

| | banded | smooth |
|---|---|---|
| Default settings, the whole crowd | 4.5 ms | 4.8 ms |
| Default settings, close by | 4.9 ms | 5.5 ms |
| With SDFGI and the heavier effects, the whole crowd | 10.2 ms | 11.0 ms |
| With SDFGI and the heavier effects, close by | 11.0 ms | 12.8 ms |

So the trial costs 0.3 to 1.7 ms there. It has not been measured on
[the floor's GPU](#ambition-and-hardware).

**Two alternatives**, on the sheets `choices_*`. The present light with six softer bands
loses most of its hard steps too, for no work on assets; skin, leather and iron
still answer the light alike, and the pale outline stays. The engine's own light on the trial's
materials comes close to the trial's: what that adds is the warm terminator and the sheen, and the
fill of the shade under SDFGI. So most of the gain is in the materials.

**Still wrong**: lashes and the tails of the brows are still a little ragged in a close-up. A
dark skin is nearly black at night, as in the present light. Iron in the shade is bluer than
the present light has it. The gear's painted patches show on the breastplate, and a
highlight shows the shape of the body through the placeholder gear. The lantern's glass is
opaque. By the lantern, whoever stands in someone's shadow is darker than in the present light.

## Queue and triage

Decided on 2026-12-15 (#132), with the owner, after PR #131. **All of it
is a work in progress**: the tag vocabulary, the recurrence threshold, the
culling criteria and the estimate's figures are first guesses, expected to
change as sessions teach us more.

Why: one evening of PRs (#101 #102 #111 #112 #125 #126 #129) all started
from looking closely at one crate, and each quirk found there became its
own measure-then-decide issue. That doesn't scale to thousands of models.
So whole batches are reviewed at once, and only **recurring** defects
become pipeline work; a one-off is rerolled.

1. **GPU sessions are separate from issues.** An issue asks for models
   (new ones, or regenerations) by adding requests to a **queue** (#133). A
   session empties the whole queue, and runs only when the owner says "run
   the queue". The owner still approves a budget and a maximum duration for
   each session (see [`CLAUDE.md`](../../CLAUDE.md)); the session's estimate
   (3) is what the owner sees before approving them.
2. **Claude culls the images in the session** (#136), following written
   culling criteria in the runbook, and logs every kept and dropped image
   with its reason (`cull.json`; `cull.py` moves the dropped images aside
   rather than deleting them). No session waits on the owner in the
   middle. The owner audits the culling log, from the contact sheet, for
   the first few sessions (the runbook starts at three; the owner ends the
   audit when satisfied).
3. **One estimate** (#134) of the time and cost to empty the queue. The time
   is how long the owner's **laptop must stay on**: setup, images,
   image-to-3D, fetching and the local Blender cleanup. Time matters more to
   the owner than cost. The real times are recorded after each session, to
   correct the figures.
4. **The owner triages the cleaned models** in a Godot triage app (#135),
   with a fixed vocabulary of tags, each mapped to an action, plus a
   free-text note:

   | Tag | Action |
   | --- | --- |
   | `keep` | The asset becomes `approved`. |
   | `reroll` | Same prompt, new seed; queued. |
   | `reprompt` | Claude rewrites the prompt before the next session (a note is required); queued. |
   | `cleanup:<defect>` (`leans`, `oval`, `holes`, `streaks`, `smear`, `fragments`, …) | Tallied across batches; becomes a pipeline issue only once it recurs past a threshold. Until then the asset is rerolled. |
   | `drop` | Not needed; removed. |

   The verdicts are committed build-time data (#133). When the owner marks
   a problem as already visible in the source image, that feeds the culling
   criteria (2). A `keep` or `drop` on a model (typically one that replaces an
   earlier `reroll` or `cleanup:` verdict) withdraws the request that makes
   that asset again, if it is still waiting (not yet taken by a session):
   `apply-reviews` does it on its own and says which request it withdrew,
   so a reroll the owner no longer wants costs no GPU time. There is no separate withdraw command (owner's
   decision, 2026-12-18, #148).
5. **The app triages; it does not run sessions.** Claude runs
   `vast_session.py` and the batch scripts within the approved budget, as
   before.

The owner's `keep` is what approves an AI pipeline asset; see
[Asset lifecycle](assets.md). That holds for test output too
(decided 2026-12-15, #139): a test set's models the owner keeps are
committed as game assets, not thrown away. Their batch is committed as it
was made, and a style block it names stays in `styles.json`, kept only for
old batches, so the provenance stays true; a reroll of a test asset uses
the current default style block. The procedures are in
[`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md#queue-and-triage), as the issues
above build them.

## AI pipeline licences

Read on 2026-12-13 for #42, from the LICENSE and NOTICE files and the
Hugging Face model cards themselves, not the repo badges. The commit or
model revision read is given for each. This is a record of what the files
say, not legal advice.

**Findings.** No licence the pipeline uses restricts a territory (the EU
included), forbids commercial use, or claims what the models make: Z-Image
Turbo is Apache-2.0 and Pixal3D MIT. But Pixal3D's default setup also
downloads two models whose weights are **non-commercial**: RMBG-2.0,
which its NOTICE does not mention, and MoGe-2, whose MIT code it lists but
not its weights' licence. And Puppeteer's rigging is **non-commercial research
and education only**. So (decided in #42):

- the pipeline **never loads RMBG-2.0 or MoGe-2**: `images_to_3d.py` gives
  Pixal3D the MIT BiRefNet weights for background removal (the default of
  Pixal3D's own BiRefNet loader) and the framing preset's field of view
  (Pixal3D's `--fov` path), and `setup_instance.sh` never fetches them;
- creatures will be rigged with **UniRig**, not Puppeteer;
- what the pipeline makes is the project's, and is committed as **CC0**,
  like the other generated assets, with one `CREDITS.md` row per batch.

The files:

- **Z-Image Turbo** (text to image). Code: `Tongyi-MAI/Z-Image` `LICENSE`
  (26f23ed), **Apache-2.0**, with no NOTICE file. Weights:
  `Tongyi-MAI/Z-Image-Turbo` (f332072), model card `license: apache-2.0`;
  the repo has no separate licence file. The weights bundle a Qwen3 text
  encoder and a VAE whose config names `flux-dev`; Black Forest Labs'
  `flux` README states that the FLUX.1 autoencoder weights are released
  under Apache-2.0. No territory, commercial-use or output clause.
- **Pixal3D** (image to 3D). Code: `TencentARC/Pixal3D` (f7cf384) `LICENSE`,
  **MIT** (© 2026 Tencent), and `NOTICE`, which adds a non-binding
  "Responsible Use" note (no non-consensual sexual content, content
  involving minors, impersonation and the like) and lists third-party
  components: TRELLIS.2, Direct3D-S2 and MoGe (MIT) and "dinov2"
  (Apache-2.0). Weights: `TencentARC/Pixal3D` (b0cb2e1), the same MIT
  `LICENSE` and a `NOTICE` without the Responsible Use note.
  - **The EU block is gone.** The repo's first `LICENSE` (d42dcaa,
    2026-05-12) allowed academic use only and said Pixal3D "IS NOT INTENDED
    FOR USE WITHIN THE EUROPEAN UNION". Commit 5098ba1 (2026-05-20,
    "update LICENSE") replaced it with MIT.
  - **TRELLIS.2** (`microsoft/TRELLIS.2`, 75fbf01): MIT. Pixal3D's `main`
    branch is built on its code. **Direct3D-S2** (`DreamTechAI/Direct3D-S2`,
    a1cf235, `LICENSE.txt`): MIT; only Pixal3D's `paper` branch uses it.
  - **The NOTICE does not cover every model Pixal3D downloads.** Its
    `pipeline.json` and `inference.py` also load:
    - **DINOv3** (`facebook/dinov3-vitl16-pretrain-lvd1689m`, ea8dc28,
      gated; `inference.py` uses the ungated mirror
      `camenduru/dinov3-vitl16-pretrain-lvd1689m`), under Meta's **DINOv3
      License** (`LICENSE.md`, 2025-08-19), not Apache-2.0. Worldwide; for
      users in the EEA the licensor is Meta Platforms Ireland. It allows
      use, modification and redistribution, commercial use included, makes
      the user the owner of derivatives they make, and claims nothing over
      outputs. It forbids uses that break trade controls or relate to
      "military or warfare purposes … or the development or use of guns or
      illegal weapons", and is governed by Californian law. The
      "dinov2" line in the NOTICE is MoGe's vendored DINOv2 code.
    - **RMBG-2.0** (`briaai/RMBG-2.0`, 6a88d6a, gated), the background
      remover named in `pipeline.json`: the Bria RMBG-2.0 licence, linked to
      **CC BY-NC 4.0**; the gate form says the weights are "open source for
      non commercial use only" and asks the user to acknowledge
      "non commercial use to be Personal use / Academy / Non profit".
      Pixal3D loads it whenever the pipeline is created, and runs it on any
      input image without a real alpha channel. The original BiRefNet
      weights (`ZhengPeng7/BiRefNet`, e2bf8e4) that the same loader
      defaults to are **MIT**.
    - **MoGe-2** (`Ruicheng/moge-2-vitl`, now `microsoft/moge-2-vitl`,
      5d29d9b): code MIT, weights **CC BY-NC-SA 4.0**, "for non-commercial
      use only" (MoGe README). `inference.py` uses it to estimate the camera
      field of view, unless `--fov` is given.
    - **NAF** (`valeoai/NAF`, 37f2dfc, fetched through `torch.hub`):
      Apache-2.0.
- **UniRig** (rigging). Code: `VAST-AI-Research/UniRig` (6793c66)
  `LICENSE`, **MIT** (© 2025 VAST-AI-Research), but it vendors Michelangelo
  code under **GPL-3.0** (`src/model/michelangelo/LICENSE`). Weights:
  `VAST-AI/UniRig` (36842e2), model card `license: mit`. GPL-3.0 binds
  redistributing the tool, which this project does not do; it does not
  cover the rigs the tool outputs.
- **Puppeteer** (rigging and video-guided animation). Code:
  `Seed3D/Puppeteer` (1c0f9fc) `LICENSE`, **Apache-2.0**. Weights:
  `Seed3D/Puppeteer` (d83b1b7), model card `license: apache-2.0`. Its
  submodules are not Apache-2.0:
  - **PartField** (skinning; NVIDIA License): "The Work and any derivative
    works thereof only may be used or intended for use non-commercially …
    for non-commercial research and educational purposes only";
  - **Michelangelo** (skeleton): GPL-3.0;
  - **CoTracker** (animation): CC BY-NC 4.0;
  - **Video Depth Anything** (animation): the small model Apache-2.0, the
    large one CC BY-NC 4.0;
  - ptlflow: Apache-2.0.

  So Puppeteer's rigging, which needs PartField, is limited to
  non-commercial research and education, a narrower grant than
  "personal use", and the pipeline does not use Puppeteer. Its
  video-guided animation (see Animation, above) would need CoTracker, also
  non-commercial.

## Palette and lighting

This is the look of the village as it is now, with the starter set. The
shared look lives in
[`scenes/env/world_environment.tscn`](../../scenes/env/world_environment.tscn);
every outdoor scene instances it rather than setting up its own light.

- **Sky**: procedural, mid blue at the top fading to a pale blue-grey horizon.
  Ambient light comes mostly from the sky, so shadows read cool.
- **Sun**: one warm (slightly yellow) directional light, about 50° up, with
  soft shadows, shining from +X/+Z towards -X/-Z.
- **Grading**: filmic tonemapping, contrast up 5%, saturation down 5%, and
  light blue-grey distance fog. This mutes the packs' different base colours
  towards one another.
- **Palette**: wood browns, stone greys, blue roofs, and teal-leaning greens
  for foliage (both KayKit and Kenney greens lean teal; Kenney's are lighter).
  Steampunk accents are warm brass and copper with dark iron, not metallic, so
  they read as painted props next to the wood.
  If a pack clashes, recolour its palette texture rather than adding
  per-scene lighting tweaks.
- **Richer techniques** (global illumination, ambient occlusion, volumetric
  fog, glow…) are off by default; the player turns them on in the
  [settings](settings.md). Their look is set in the same environment.
- No toon or outline shader for now.

[`scenes/debug/asset_showcase.tscn`](../../scenes/debug/asset_showcase.tscn) lays
out every imported model under this environment:

![Asset showcase](../images/asset_showcase.jpg)

The Mossbrook props up close, and placed around Fizzwick's workshop in the
village:

![Mossbrook props](../images/asset_showcase_props.jpg)

![Fizzwick's workshop](../images/village_workshop.jpg)
