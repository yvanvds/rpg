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
- **Painterly character materials** (#35, #317): the base body is painted by textures and
  shaders of its own, in [the light everything shares](#the-painterly-light).
  - **Skin**: `tools/blender/build_skin.py` takes the mean of MPFB's young
    light-skinned male and female skin textures, so it is neither; calms them once with a
    filter that keeps the edges; and evens out the red of the legs, which showed as a stain. What
    it adds to them, and how it is drawn, is in [The skin](#the-skin).
  - **Eyes**: `build_base_body.py` simplifies the texture with a Kuwahara filter. Then the irises
    are made grey (their light and dark kept, their mean brightness at 0.8)
    and an **iris mask** (`eyes_iris_mask.png`) marks them: the irises are
    the saturated part of MakeHuman's eye texture (`IRIS_SATURATION`,
    `IRIS_MASK_RADIUS`, `IRIS_BRIGHTNESS`).
  - **Brows and lashes** keep only their alpha and get one dark colour from the material.
    They are blended over the skin and have mipmaps: cut out, a lash that is thinner than a
    pixel came out ragged.
  - **Painted occlusion**: `build_base_body.py` casts rays from every body vertex and
    stores the ambient occlusion in the vertex colour; the shader darkens the
    albedo by it (`ao_strength`), so creases read as painted in.
  - **Shaders**: `scenes/characters/painterly_skin.gdshader` for the skin,
    `painterly.gdshader` for the mouth,
    `painterly_cutout.gdshader` for the brows and lashes,
    `painterly_eye.gdshader` for the eyes and `painterly_gear.gdshader` for
    gear (`painterly_woven_gear.gdshader` for linen, with a weave), all sharing `painterly.gdshaderinc` (the albedo, the vertex-colour occlusion
    and the body zones, which are the characters' alone). Hair has
    `painterly_hair_strands.gdshader` ([Hair](hair.md)).
  - **Materials**: one `ShaderMaterial` per surface in
    `assets/characters/base_body/` (`body_skin`, `eyes`,
    `eyebrows`, `eyelashes`, `mouth`), which the `.glb`'s import settings put on its
    surfaces. Tune the look there, in the editor, without rebuilding the
    body.
  - **Underwear** (#299) is cloth that shows as cloth: undyed linen with folds, hems, seams, stitches and a
    weave at its true size, held by cords. The pictures to judge it by are neutral, as in a clothing catalogue, and
    of adults only ([`tools/render_underwear.gd`](../../tools/render_underwear.gd)). How it is made is in
    [Gear](gear.md#underwear).

  The look test in the village, by day, walking, running, at night, a face
  close-up and next to Marta (then KayKit) for scale, rendered by
  `tests/test_base_body_village.gd` under `xvfb-run`:

  ![Base body look test](../images/base_body_look_test.jpg)
- **The painterly prop material** (#85, #317): `scenes/world/painterly_prop.gdshader`
  is for the AI asset pipeline's props, bark and rock: `albedo_texture` times `tint`,
  a `normal_texture` (tangent space, flat when unset) at `normal_strength`,
  and how the material answers [the light](#the-painterly-light).
  - **A `surface_texture` says that best**: R how open to the sky each place is, G its
    roughness, B its metal. `matt` and `metal_roughness` say what its roughness of 0 and 1 means for
    what is not metal and for metal; `metal_from` where metal begins; and `metal_tint` and
    `metal_most` what colour the metal is, and how far it mirrors the sky instead of showing its painted
    colour.
  - **Without one**, the shader takes the metal from the condition mask below, and makes what
    is painted darker a little rougher. What `tools/blender/cleanup_generated.py` makes has it so.
  - **Every generated prop is built in more detail** (#317, #318): `tools/blender/build_detailed_props.py`
    makes one from its raw scan, with a normal map of the scan itself and a `surface_texture`. Its numbers
    are in a material beside it (`<id>_<n>.tres`), which the tool starts and we tune by hand, and which the
    `.glb`'s import settings put on it. The script's description says how to add a prop.
  - **Metal is metal and wood is wood**: where the scan has it wrong, the tool's `"parts"` say what is what,
    by place and colour. The chest's bands are painted as wood in its source image, for example, and are made iron.
  - **Glass** has a shader of its own, `scenes/world/painterly_glass.gdshader`: what is behind it shows
    through, and it mirrors the sky. The tool finds the panes by their colour and gives them a material of
    their own (`<id>_<n>_glass.tres`). In a lantern the flame is painted on the glass, where the eye sees it
    through the pane: the instance uniform `burning` lights it, beside a light in the scene.
  - **The normal map of a cleaned prop carries broad forms only**: plank edges,
    bevels, a barrel's bulge. The generated
    albedo already has its shading painted in, so fine detail would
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
      (`<id>_<n>_condition.png`, a `.webp` for a prop built in more detail): **R cavities** (ambient occlusion, where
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
      saturation. Grime and rust are matt. Each effect spreads from where its mask is strongest
      (`wear_spread_floor`, `wear_spread_softness`), and the mask is read a
      mip level or two blurrier than the albedo (`mask_blur`), so the wear
      comes in broad strokes and still reads as painted. Colours and
      strengths are uniforms (`grime_*`, `scuff_*`, `rust_*`,
      `wear_desaturation`), tuned by eye.
    - **No mask, no wear**: the mask defaults to transparent and its alpha
      gates every effect, so props without one look as before.
    - Pixal3D's metallic marks only some metal, and some wood as metal: `"parts"` in
      `tools/blender/build_detailed_props.py` corrects it. So the chest's bands rust as its lock does.
      Brass tarnishes instead: the lantern's `rust_color` is a dark green-brown. Its glass gets dirty from the corners.

    The iron-bound chest and the brass lantern at wear 0, 0.5 and 1, under the same light.
    `tools/render_cleanup_review.gd --wear` renders such a row of any generated prop:

    ![Prop wear](../images/prop_wear.jpg)
  - The KayKit props keep their own materials; each moves to this shader
    when it is replaced, one asset at a time.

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
  the NPCs of the playable races (#41, #384); nobody in the village uses one any more.
  Game code names
  animations through `CharacterAnimations` (`scripts/characters/`), never by
  clip name.
- **Mossbrook props** (`assets/mossbrook_props/`, CC0): the steampunk accents
  (gears in three sizes, straight pipe, elbow, valve, boiler) and three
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
says what else is meant for it. Characters, props and foliage follow
[the painterly light](#the-painterly-light).

- **Recognisable first, then stylised.** Sand is clearly sand. Then its small noisy
  detail is calmed down, its shapes are made clear, and its colours are rich and
  shift gently. **Never visible brush strokes on the ground**: the style block
  `painterly_v5`, which asks for them, is not for ground.
- **Things have their true size next to a person**; the rejected grass had blades
  longer than an arm. Judge ground at eye level, with a person in the picture.
- **Ground textures come from CC0 scans first**, simplified and recoloured
  ([The ground's textures](world-building.md#the-grounds-textures)). The owner approved the
  look of three of them on 2026-12-25 (#282), as the recipe for the others (#305), and later that day
  all of them.

## Made by hand, not with a ruler

What is built and larger than a person, a house or not, has rules of its own on top of these: [Buildings](buildings.md).

The owner's verdict of 2026-12-30 on the first plots (#495). It holds for **everything that people make, build, plant or
put down**: houses, fences, gardens, streets, fields, market stalls, and what stands on them.

> "Everything is rectangular. It's all straight lines and 90 degrees turns. The real world does not work that way. It
> needs bending. [...] The crops are too neatly placed. The hay is stacked too perfect. [...] it needs to be messy. Who
> places all their bee hives in a perfect line? Or oval. [...] why would the poppies be in a perfect circle. Linen hanging
> out drying has the same problem: it's just sheets, all equally large."

- **Ask of every line, row and circle who made it so, and why.** A fence bends because it follows a lane, goes round a
  tree, or was moved out when a room was added. Without such a reason the shape is wrong, also when it is not straight: an oval
  is as much a drawing as a square.
- **What there are many of stands in loose groups**, where somebody had a reason: out of the wind, in the sun, next to the
  last one. Not in a line, on an arc, or all as far apart.
- **Nothing is all of one size or one age.** Washing is the clothes of the people who live there; a bed has gaps, weeds
  and a corner that was picked; flowers sow themselves, in drifts and strays.
- **Heaps sag**, lean, and are taken from at one side. What fell off lies next to them.
- **Edges are worn.** No model has a corner that could cut.
- **A tidy household is tidier, never ruled.** "Messy" doesn't mean in the way: one still walks everywhere.
- **It is the generator that bends**, so that no data file can give a ruled line, and the data starts from a good shape
  too: a wavy rectangle is still a rectangle. Look at each layout from straight above and at eye level before
  the owner sees it. For plots, `tools/plots/plot_hand.gd` does the bending, and
  `tools/plots/check_plots.gd` says what is too straight or too neat ([Plots](plots.md#nothing-is-straight)).
- **Messy, but whole** (the owner on 2026-12-31, about sheds). What is built from parts holds together, a prop as much as a house: the sides
  of a roof meet under a ridge, the roof lies on its walls or posts, walls reach the roof and the ground, corners close,
  and nothing floats. A slit between old boards is fine; one that looks like a missing piece is not. The shared code
  does it (`gable_roof()` and `_board_wall()` for plots), never the one place where it was seen.
- **No closer than a player**: judge that from where the game's camera can be, and leave what looks fine from there.
- **Triangles are a trade-off.** Close a gap by placing the parts better, not by adding any, and give a small thing few:
  what counts is how large it is on the screen.

## The skin

Decided in #301: a body to look at from near, on which pores, bones and muscles show, and which is still
painterly, a little calmer and richer than a photograph. The owner has not judged its look yet.
[`painterly_skin.gdshader`](../../scenes/characters/painterly_skin.gdshader) puts it together from ten textures of
[`tools/blender/build_skin.py`](../../tools/blender/build_skin.py), in `assets/characters/base_body/`:

- **Colour** varies over the body: redder where blood shows (nose, cheeks, ears, knuckles, elbows, knees, toes), faint
  veins, and soft patches. Its mean stays what it was, so a skin tint means the same as before.
- **Form**: collarbones, shoulder blades, ribs, the spine, muscles, sinews, knees and elbows are sculpted in numbers
  ([`skin_form.py`](../../tools/blender/skin_form.py)), in two layers, one of muscles and one of bones. The game shows
  as much of each [as the sliders say](player-character.md#the-skin). They are only slopes and shade: **the shape of the
  body is unchanged**, so silhouettes, gear and hair are too. What underwear covers has none of it.
- **From near**, a tile of furrows and pores that repeats, strongest on the nose and cheeks. It fades out
  between 1.8 and 3.2 m from the eye, where a pixel no longer shows it.
- **Light comes through** ears and fingers with a light behind them, faintly, and only within about 3 m of the eye:
  farther off the shadow map is too coarse, and an ear in its head's shadow glowed.
- **No seams**: everything that is added, but for the pores, is made in space
  ([`skin_surface.py`](../../tools/blender/skin_surface.py)) and not on the texture, so both sides of a seam are the same
  place. The MakeHuman skins themselves are painted differently on both sides of a seam, which showed as a
  light line down a bare back; `matched()` makes the two sides alike.
- **What one has and another has not** (#360,
  [the choices](player-character.md#freckles-scars-body-hair-and-age)) is drawn once for all, by
  [`skin_marks.py`](../../tools/blender/skin_marks.py), in space too: every freckle, hair and mole has a rank, and a slider
  lets them up one after the other, so nothing moves over the skin. Scars are cuts with a slope of their own. A hair is
  drawn along the skin, the way it lies there. Past 5 m hair is only a shade, and past 20 m (10 m without skin
  detail) freckles, moles and scars are not drawn. Someone who has none of it costs next to nothing more.
- **Old skin is sculpted in numbers** as well. MakeHuman has old skins, but all of them have the wrinkles of the same
  photograph, so they are not used.
- **No scans**: the only pictures in it are the CC0 MakeHuman skins that were there already.

**What it costs**: the graphics card's time for a picture of 1920 × 1080 with 20 people in underwear, with the sun
and the sky and nothing else, on the owner's RTX 5070 Laptop GPU at its full clock (2026-12-26, the least of 10 to 16
rounds, old and new by turns), in milliseconds:

| | Before | Now | Skin detail off | Wet |
|---|---|---|---|---|
| 20 people, from 4 m | 1.12 | 1.16 | 1.16 | 1.19 |
| The same, close by | 1.74 | 1.83 | 1.81 | 1.88 |

At 24 m the difference is about 0.01 ms. The textures take 19 MB instead of 16, once for all characters. So it
costs little, and the [setting](settings.md) that turns the detail off saves little too: on the Low preset most is
saved by leaving out the light under the skin.

The same with [freckles, moles, scars, hair and age](player-character.md#freckles-scars-body-hair-and-age) (#360),
measured in one run on 2026-12-26 (the least of 24 rounds, by turns; the card ran at about 1.9 GHz, so compare these
only with each other):

| | Before | Nobody has any | All have some | All, skin detail off |
|---|---|---|---|---|
| 20 people, from 4 m | 1.53 | 1.57 | 1.61 | 1.62 |
| The same, close by | 2.42 | 2.44 | 2.52 | 2.49 |
| The same, at 24 m | 0.62 | 0.63 | 0.64 | 0.63 |

Differences of 0.02 or less are noise. The four new textures take 7.7 MB, so all ten take 27 MB, once for all characters.

**Pictures** of people of every race, thin, strong and heavy, light and dark, dry or wet:

```sh
xvfb-run -a godot --path . -s tools/render_skin.gd -- --out DIR        # and --wet 1, --detail low, --marks no
```

**Still wrong** (2026-12-26):

- The face has pores and colour, but no form of its own beyond its shape: a thin face has no hollower cheeks, and
  a strong neck few cords.
- On the palest skin the face is whiter than the neck and the body, as it was before: the head keeps the colours of
  its MakeHuman skin.
- The form is light and shade, so it doesn't change the outline: a strong arm seen against the sky is as smooth as before.
- Muscles don't tense or move with a pose.
- Hair on the body is painted: it doesn't stand out from the outline of an arm, and on the darkest skin dark hair hardly shows.
- Freckles, moles, scars and the lines of age are for near by. At the distance of play little of them is left: some
  shade of the hair, and the lines beside the mouth.
- Age changes only the skin: no sunken cheeks or sagging jaw, and the eyebrows stay dark over grey hair.
- A scar through the eyebrow doesn't part its hair.

## Water on skin, hair and gear

Decided in #361; [the rules](player-character.md#wet-and-dry) are with the player. The owner has not judged the look yet.

- **Cloth and leather** get darker and richer in colour, and smoother. The weave shows less. Wet linen stays opaque.
- **Iron** keeps its colour. Drops stand on it, small ones and longer ones that run down; they are drawn up to about
  3 m from the eye, and farther off the iron only glistens a little more.
- **Hair** runs together in fewer, heavier strands, much darker, with a stronger and narrower band of light. Its shape
  stays the same.
- **Skin** has beads, as since #301, over freckles, scars and body hair alike.
- **Edges and patches** are made in space, as someone stands, and not on the textures: they run on from the skin over
  the clothes, without seams.

**What it costs**: the graphics card's time for a picture of 1920 × 1080 with 20 people in it, dressed and with hair, with
the sun and the sky and nothing else, on the owner's RTX 5070 Laptop GPU (2026-12-26, the least of three runs of 12 rounds,
old and new by turns), in milliseconds:

| | Before | Everyone dry | Wet all over | Waded to the hips |
|---|---|---|---|---|
| 20 people, from 4 m | 1.47 | 1.52 | 1.65 | 1.64 |
| The same, close by | 3.05 | 3.19 | 3.78 | 3.51 |
| The same, at 24 m | 0.62 | 0.63 | 0.67 | 0.67 |

Runs differ by up to 0.07. So 20 dry people cost 0.01 to 0.14 ms more, and look as before: the pictures before and after
are the same but for at most 15 pixels a view. The heights of the vertices take 0.7 MB for a dressed character
with long hair, and no time in the bake that can be measured.

**Pictures** of people who swim or wade, come ashore and dry, in the sun and at dusk, on the built continent:

```sh
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
    -s tools/render_wet_look_test.gd -- --out DIR      # --walk for the way ashore too, or --measure
```

**Still wrong** (2026-12-26):

- Wet hair and wet cloth keep their shape: hair doesn't lie flat against the head, and linen doesn't cling.
- Nothing drips, and there are no wet footprints.
- Black hair hardly changes when it gets wet, but for its shine.
- Eyebrows and lashes stay dry.
- Leather and the cap look blotchy while they dry.
- On long fair hair the band of light has a hard edge on a few strands.

## The painterly light

One light for skin, eyes, hair, gear, underwear, props and foliage: tried out on 2026-12-25 (#284), approved by
the owner that day ("the new light works much better, keep it"), and rolled out in #317, whose
rebuilt assets the owner approved the same day. The owner also approved the 24 props of #318,
the chest with its iron bands among them, that day (#350). The new light replaced light that fell off in a few hard steps on every material alike.

![Skin, hair, iron, leather, wood and brass in the sun, the shade, at dusk and by lamplight](../images/painterly_light.jpg)

- **It falls off smoothly** ([`painterly_light.gdshaderinc`](../../scenes/shaders/painterly_light.gdshaderinc)),
  and a little past the terminator: `reach`, per colour. On skin red reaches farther than blue, so it gets
  warm there, as where light scatters under the skin.
- **Materials differ by their roughness and metal**: skin, leather, iron and wood each have a highlight of
  their own, and the engine mirrors the sky and the ground in what is smooth. The opaque ones share their
  `light()` ([`painterly_surface_light.gdshaderinc`](../../scenes/shaders/painterly_surface_light.gdshaderinc));
  hair and leaves have their own, from the same parts.
- **Not physical on purpose**: a metal keeps some of its painted colour (`metal_most`) and takes less of the
  sky's blue (`metal_warmth`), or iron in the shade is as blue as the sky. Cloth and skin get a little light
  at their lit edges (`sheen_*`).
- **Dark skin at night**: the down on skin scatters light, as much on dark skin as on pale. By moonlight
  that is stronger than it really is (`down_night`), as a dark face had no shape at all then.
- **Leaves** let the light through from behind (`backlight_*`).
- **Ambient light, shadows and fog** come from the [shared environment](#palette-and-lighting) as for
  everything else, so it follows the day and night. With SDFGI on, the light also
  fills the shade ([Settings](settings.md), #251).
- **A lamp's shadow** is best not wholly dark: give a lamp a `shadow_opacity` of about 0.8. By
  lamplight there is nearly no other light, so whoever stands in someone's shadow is black
  otherwise.

**What it costs**: the whole frame at 1920 × 1080 on the owner's RTX 5070 Laptop GPU, in milliseconds, with
the light before it, and with this one with and without [light under the skin](settings.md) (measured on
2026-12-25, the median of six):

| | Defaults: before | now | without light under the skin | SDFGI: before | now | without |
|---|---|---|---|---|---|---|
| 20 people on the grassland | 5.0 | 5.5 | 5.1 | 11.8 | 12.4 | 11.9 |
| The same, close by | 5.4 | 5.9 | 5.5 | 12.4 | 12.7 | 12.2 |
| Among trees | 3.5 | 3.9 | 3.5 | 9.3 | 9.8 | 9.5 |
| The village's square | 1.2 | 1.5 | 1.2 | 4.4 | 4.8 | 4.4 |
| A character by an oak in the village | 1.7 | 2.1 | 1.7 | 5.3 | 5.8 | 5.4 |

So the light itself costs next to nothing more, and what it adds is a pass of the engine that spreads light
under the skin. That is a graphics setting, off in the Low preset.

**The engine's own light** on the same materials comes close. This light adds the warm terminator, the
sheen, the fill of the shade under SDFGI, and the down on dark skin.

The pictures of every view, time of day, skin and setting, and the frame times:

```sh
XDG_DATA_HOME=$HOME/.cache/rpg-worldgen/render xvfb-run -a -s "-screen 0 1920x1080x24" \
  godot --path . -s tools/render_light_review.gd -- --out DIR            # or --measure
```

**Still wrong** (2026-12-25):

- Dark skin at night has a shape again, but is still very dark, and so are all faces seen from the side in the
  village at night, which has no lamps yet.
- By lamplight, whoever stands in someone else's shadow is darker than in the light before, which had a floor under
  its shadows. A lamp's `shadow_opacity` of 0.8 keeps them readable, no more.
- The placeholder gear still shows some of the body's shape in the iron's highlight, and small creases under the
  breastplate's rim. Its shapes are only calmed ([Gear](gear.md)); real models will replace it.
- The generated props keep the highlights and shadows their images were painted with, which don't move with the light:
  on the goggles' lenses and the workbench's wood, for example. Only a new generation from a flatter image takes them away.
- Some small metal parts are still only painted, as neither the scan nor their colour tells them apart: the crate's
  nails, the hat's buckle and the studs on the gloves.
- The potion's glass and its liquid are one opaque surface, and its liquid is coloured in by the tool, as the scan lost it.
- Portraits have no light under the skin: the engine leaves it out where the background is see-through.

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
- what the pipeline makes is the project's, and is committed as **CC BY-NC-SA 4.0**
  (CC0 until #473), like the other generated assets, with one `CREDITS.md` row per batch.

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
