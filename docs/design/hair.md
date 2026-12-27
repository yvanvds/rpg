# Hair and beards

How hair and beards are made and worn: the method, the tool, the shader and the
format, and the bust cut they replaced. The styles themselves are in
[Hairstyles and beards](hairstyles.md).

**Decided on 2026-12-20 (#179): hair is made procedurally**, as sculpted
clumps and braids swept along guide curves over a scalp cap, with a data file
per style. It replaces the hair cut from AI busts (#43). The first three
styles are in the game since #203, the beards since #205
([Procedural beards](hairstyles.md#procedural-beards)), the short and cropped
hairstyles since #204 ([Short procedural hairstyles](hairstyles.md#short-procedural-hairstyles))
the tied-up ones since #220
([Tied-up procedural hairstyles](hairstyles.md#tied-up-procedural-hairstyles)) and the
long or braided ones since #221
([Long and braided procedural hairstyles](hairstyles.md#long-and-braided-procedural-hairstyles)):
no hairstyle is cut from a bust any more, and #206 retired the bust cut
([below](#the-bust-cut-retired)).

- **Why not the bust cut**: image-to-3D fuses hair and mannequin into one
  surface, so the cut left holes, jagged edges and patches of mannequin, and
  each style needed hints of its own.
- **What was compared**: on three hard styles (long receding hair, a side
  braid, a wild mane), an AI bust on a bright blue mannequin, cut by its
  colour, against procedural clumps. Both were better than what the game had.
- **Why procedural**: it can still be improved, where the AI busts are
  probably as good as that method gets (the owner's review). The colour cut
  itself worked on all six busts, but the side of the hair the image doesn't
  show is made up, a style doesn't always come out as asked, and the hair is
  no longer than the bust. A data file gives the style it describes, at any
  length, the same every time, without a GPU.
- **What was improved first** (#202): in #179's prototypes all the hair at the
  front streamed to the back, which left a very big forehead. Now a style's
  guides can start behind the hairline and come down over it, or run from a
  parting across the forehead, so it can have a fringe, side-swept hair and
  loose locks. Clumps curl, lean together into bigger locks, and differ in
  width, length and strands. The hairline, the roots and the tips thin out
  strand by strand instead of ending in an edge. The owner approved the look
  on 2026-12-20 ("hair is good!"), with the triangle budget below.
- **The known defects fixed in the tool** (#213), after the owner saw the
  three styles in the game ("look ok generally, but fix the known defects
  first"), so the styles still to come gain from it too. The owner approved
  the three styles after these fixes on 2026-12-21 ("they are all good so
  far"); #215 rebuilt them without changing the look (it renders the same)
  and marked them `approved`:
  - *Settling*: once a style's clumps are made, they are settled layer by
    layer (in a layer, those that stand further off over those that lie
    closer; `hair_clumps.settle()`). A vertex that lies under the skin or a
    chest piece is moved 2.5 mm off it, its clump's edges too: the edges of
    wide locks dipped under the breastplate's collar. A vertex that lies
    under a clump settled before it (by less than its own clump's
    thickness) is moved 1.5 mm over it: wavy locks that crossed cut through
    one another in a stepped seam. Only the vertices move, eased along and
    across the clump, not its line, so the hair keeps its shape.
  - *Roots on the scalp*: a clump's lift off the head grows from nothing over
    its first 3 cm, wherever along its guide it begins; a clump that began
    partway along a guide that stands off the head began in the air, and
    stuck up off the crown. Its strands begin from none at the root, so
    where clumps begin side by side (a parting) no row of strands shows.
  - *The hairline*: the scalp cap's faces are split twice more along the
    hairline (LOD0): the cover is drawn between the vertices, and on the
    cap's wide faces the line the hair thins out along showed as steps.
  - *Tips*: a layer's `"tip"` says how much of its width a clump keeps at
    its very end; more, with more `"fray"`, ends a lock in a brush of
    strands rather than a point (the mane's fringe: `"tip": 0.6`).
  - *The braid* grows out of the hair gathered into it, instead of starting
    at its full width in a knob.
  - *The light at the edge* of the hair had a pale colour of its own in the strand shader: on
    dark hair it was several
    times as bright as the hair, and the top of the head, seen from the side
    or from above, showed a pale, flat wedge. It took the hair's own colour; since #317 there
    is no such light any more.
  - The styles' own: the mane's flyaways stand less far off, its fringe
    closes the forehead on the right, and the hair it lays under the rest
    is lighter; the side braid's sweep on the right is fuller, its braid
    starts lower and its fine hair at the nape is lighter and softer; the
    receding hair's locks over the shoulders are fuller and as long on
    either side.
- **The tool**: [`tools/blender/build_hair.py`](../../tools/blender/build_hair.py)
  builds each style from its data file in
  [`tools/blender/hair/`](../../tools/blender/hair) (`<id>.json`; the fields are
  described in the headers of `hair_scalp.py`, the scalp cap and the
  hairline, and `hair_clumps.py`, the clumps and braids) and writes
  `assets/hair/<id>.glb` and its sidecar `<id>.json`, like every asset tool
  (`--only`, `--all`, `--force`, the [manifest](assets.md)). All the
  styles share one strand texture, `assets/hair/hair_strands.png` (its own
  asset, `hair_strands`, `approved` by the owner on 2026-12-21, #229). A style may name the old ids it `"replaces"`: the
  sidecar keeps them, and a save, an NPC's sheet or the creator that names
  one gets the new style (`HairStyle.canonical_id`), which is saved under its
  own id. The helpers the hair tools share (the base body, its surface and
  weights, the shapes' transfer, the chest pieces) are in
  `tools/blender/hair_body.py` (#203).
- **Long hair moves with the body by skin weights** (#203). Above the chin
  (1.64 m on the neutral body) a vertex follows the head bone alone, so the
  hair on the head is rigid there, as a hat is; from the collar (1.49 m) down
  it follows the skin nearest it, by that skin's weights for the neck, the
  spine and the collarbones only, smoothed along the hair; in between, the
  one eases into the other. So, turned, the head takes the hair on it along
  and leaves the hair lying on the back and the chest where it lies; an arm
  swinging past doesn't drag the hair with it. Every body shape that moves
  the skin under the hair moves it too (each vertex as its nearest skin
  over the head, neck, torso and shoulders, smoothed), so it follows the
  race shapes and the head, neck, shoulder and chest sliders; and
  `build_hair.py` keeps the clumps off the outermost chest piece in
  `assets/gear/` over the torso and shoulders, as it does a beard's, so
  hair lies on a breastplate. A beard also follows the face's
  [expressions](player-character.md#faces-that-move) (#285), as the skin at
  its roots moves. Why not bones of its own (or
  physics): the engine animates no secondary bones, every animation would
  have to drive them, and the body's own weights already say how the skin
  under the hair moves; why not rigid on the head: hair on the shoulders
  would cut through them as the head turns.
- **The hair rides the joints the shapes move** (#215). `CharacterAppearance`
  moves the skeleton's joints with the body shapes (each shape's joint
  offsets in `blend_shapes.json`) and gives the body and the gear a
  fitted skin whose bind poses take the move back out, so their shapes
  carry the whole move and a mesh does not move twice. Every style (the
  beards too, since #205) rides the joints instead, and its sidecar says
  `"rides_joints": true` (see "One format" below): `CharacterHair`
  gives it the unshaped body's skin (`CharacterAppearance.original_skin`),
  which `apply` leaves on it (`CharacterAppearance.META_RIDES_JOINTS`), so
  skinning carries each vertex by its bones' joint offsets, weighted by its
  skin weights; and `build_hair.py` keeps in each shape only what is left
  of its move once that is taken out (where it is more than 0.2 mm). The
  shapes that only move the joints under the hair (leg length, foot size)
  drop out, and the others shrink to the vertices the joints do not carry
  far enough: a style's shapes store about half the vertices (the mane's
  levels 429,000 to 234,000), and the files are a third smaller again
  (`hair_receding_long` 3.27 to 2.31 MB, `hair_side_braid` 2.92 to 1.97 MB,
  `hair_wild_mane` 4.78 to 3.21 MB). A vertex one bone carries (all the hair
  above the chin) lands exactly where it did. One that several bones share
  lands where it did while they turn alike, as in the pose the hair is
  sculpted in; the game's rest and animations turn the neck, the spine and
  the collarbones a little apart, so there it lands up to 0.8 mm (the elf)
  or 2.6 mm (the dwarf, walking) off, 0.1 to 0.35 mm on average, which no
  render shows. In its own space such a mesh no longer stands where it is
  drawn, so code that measures it there adds the joints' move: `NpcBody.top`
  (the nameplate's height) moves the hair by the head joint's
  (`CharacterAppearance.joint_move`). The joint offsets are translations only: the cranium's
  scale (`"head"` in `blend_shapes.json`) stays in the shapes, as taking it
  out made the ears' shapes bigger.
- **What it was held to** when it was approved. No test measures it again
  (#269); [the check by hand](assets.md#the-check-by-hand) holds a new style to
  the limits per level in the poses below, but not to those at the ends of the
  sliders, nor to the tighter ones under the breastplate's collar. On the human,
  elf and dwarf presets, standing, with the head turned 45 degrees either
  way and at four points of the walk, in each chest piece: at LOD0 at most
  0.5% of a style's vertices lie more than 3 mm under the skin, and at most
  5% under a chest piece (measured: 0.38% and 4.5%, the latter the
  receding hair along the breastplate's collar on the dwarf, nearly all
  of it within 1 cm of the plate's surface). LOD1 and LOD2, drawn from 3 m
  and 12 m, may have more (0.5% and 12%, 2.5% and 15%); at either end of
  the neck, shoulder and chest sliders it keeps LOD0's limits. Under the
  iron breastplate's collar, the case #213 fixed, the limits are tighter:
  at LOD0 at most 0.5% as built (the bind pose) and 1.5% standing (measured
  since #215: 0.22% and 1.00%, both the receding hair on the dwarf; #213:
  0.20% and 1.01%; before, 0.99% and 3.3%). What is left standing comes of
  the pose: below the collar the hair follows the spine and the
  collarbones, the breastplate the arms too.
- **The strands need a shader of their own**:
  [`scenes/characters/painterly_hair_strands.gdshader`](../../scenes/characters/painterly_hair_strands.gdshader)
  (`assets/hair/hair_strands.tres`, every style's material: its sidecar
  says `"strands": true`). Its light is [the painterly light](art-direction.md#the-painterly-light),
  with a soft band of light across the strands (`gloss_*`), as hair has: it answers a light as a
  bundle of cylinders does, not as a smooth surface. It takes the hair colour as the bust cuts' shader
  did: the strand texture is painted in neutral greys, and the albedo's
  light and dark, divided by its mean luminance (the sidecar's `"shade"`),
  times the hair colour, is the colour. The share of the strands that is there is in the vertex colour's
  green, and which go first is in the strand texture's alpha. The surface is
  cut, not blended (an alpha scissor with alpha to coverage), so its edges
  need MSAA. The game draws 3D with 4× MSAA unless the player sets
  otherwise ([Anti-aliasing](settings.md#anti-aliasing)). **Without MSAA the hair falls
  back** to a plain cut at half cover (#212): alpha to coverage would cut the
  strands thin and ragged there. The cut's clean edges are what FXAA and SMAA
  can smooth; a dithered cut was tried, and they left its dots. Stubble far
  off, drawn as a share of the skin, keeps that share of its pixels. The
  shader reads the level from the global uniform `msaa_samples` (1 without
  MSAA), which `GraphicsApplier` sets with the player's setting.
  A clump's inner side is lit as its top, less the sky's light and without
  the gloss, which lit it pale (#203). Where the vertex
  colour's blue is 0 (elsewhere it repeats the red, the occlusion), the
  strands are short dots instead (#222): stubble and the buzz cut. Each dot
  is a short stroke along the strands, in a cell of its own, in its own
  tone; the cover says how many there are and how large, from a few small
  specks to dots that fill their cells. Far off, a dot under a pixel was
  kept by the pixels that meet it, and twinkled as the head moved; since
  #226 the dots there give way to blocks of 2 by 2 pixels drawn as the
  share of the skin they cover (see [The look fixed (#226)](hairstyles.md#the-look-fixed-226)). Fading the
  dots into a partial alpha does not work alone, as the alpha scissor (and
  the engine's alpha-antialiasing edge before it) cuts a surface that is
  evenly under half to nothing.
- **Levels of detail**: a style's `.glb` holds `<id>`, `<id>_lod1` and
  `<id>_lod2`, each skinned to the body; `CharacterHair` wears them as one
  `Hair` node with a mesh per level, each drawn over its stretch of distance
  by its visibility range (`HairStyle.LOD_DISTANCES`: LOD0 to 3 m, LOD1 to
  12 m, LOD2 beyond), as the trees' LODs are. The levels have no margin and
  share one box, 2 m wider than the hair at rest so that it holds any pose
  (`LodLevels`, `scripts/world/lod_levels.gd`), so that one is always drawn:
  with Godot's margins, none was after a camera cut to a hand-over (#309).
- **The import makes no levels of its own**: `build_hair.py` writes
  `meshes/generate_lods=false` in each style's `.import`, and
  `tools/check_asset.gd` checks it. Until #315 (2026-12-25) only the first three
  styles had it, and Godot thinned the others out further with distance. At
  1920 × 1080 that began at about 11 m with the setting "Model detail" on Medium,
  and between 5 and 8 m on Low, where loose curls lost some of their hair far
  off. It saved next to nothing: with twenty people in view, 1.5 to 20 m away,
  at most 0.04 ms of GPU time a frame (RTX 5070 Laptop), about as much as the
  runs differ among themselves.
- **Triangle budget** (proposed in #202, approved by the owner on 2026-12-20
  with the look): LOD0 at most 25,000, LOD1 8,000, LOD2 2,500. Every level is
  made from the same clumps, with fewer rings and faces, and LOD2 with half
  the clumps, wider. LOD0 is for close-ups (the creator, a conversation); at
  the player camera's distance (3.5 m) LOD1 already looks the same.

  | Triangles, cap included (#213) | LOD0 | LOD1 | LOD2 |
  |---|---|---|---|
  | `hair_receding_long` | 16,674 | 4,673 | 1,348 |
  | `hair_side_braid` | 14,672 | 4,234 | 1,602 |
  | `hair_wild_mane` | 23,760 | 7,328 | 1,986 |

  A clump gets at most 44 rings at LOD0 (48 until #213, when the cap's finer
  hairline took the mane's last triangles).

- **It grows with a larger head** (#384). A gnome's head is half as large again for its body, by the scale
  of the Head bone, and what hangs from it on the neck's and the chest's bones would stay small: the chin came
  through the beard. So each style has one shape that isn't a slider's, `head_large`, which puts every
  vertex as much further from the head joint as the head is larger: a beard's all the way down, a hairstyle's
  down to the chin, easing out to the shoulders. `CharacterAppearance.shape_weights` gives
  it the race's part.

- **The files are quantized** (#211). Most of a style's `.glb` is its body
  shapes (33 to 65 of the body's 95, each level of detail its own), and the
  shapes that move the whole body (height, weight, the legs' and the
  torso's length, `dwarf_build`) move every vertex. `build_hair.py`
  therefore stores, by
  [KHR_mesh_quantization](https://github.com/KhronosGroup/glTF/blob/main/extensions/2.0/Khronos/KHR_mesh_quantization/README.md)
  (`tools/blender/glb_quantize.py`), each shape's moves as sparse signed
  16-bit integers (a step of 0.03 mm, so a move is off by at most 0.015 mm
  an axis), and the normals and skin weights as 16-bit integers too, as
  fine as what Godot keeps of them. The rest is as Blender writes it. The
  files are a third smaller (4.3, 4.0 and 7.1 MB became 3.0, 2.7 and
  4.9 MB; 40% less in git, which compresses them) and the game reads the
  same hair, to 0.03 mm. Godot 4.8 decodes these types but does not list
  the extension, so it refuses such a file unless a `GLTFDocumentExtension`
  claims it: `KhrMeshQuantization`
  ([`scripts/gltf/khr_mesh_quantization.gd`](../../scripts/gltf/khr_mesh_quantization.gd)),
  registered for the import by the editor plugin
  `addons/khr_mesh_quantization/` (enabled in `project.godot`; a headless
  `--import` loads it too), and by code that reads such a file itself
  (`KhrMeshQuantization.ensure_registered()`). The other ways the issue
  named were measured on the three styles and left: dropping short moves
  saves little (5% at 1 mm, as the big shapes move every vertex by
  centimetres), and dropping those under a pixel where each level starts
  (4 mm for LOD1 at 3 m) saves about 12% but leaves a pixel-wide tear where
  a moved vertex meets an unmoved one. Moving the hair with the joints the
  shapes move, keeping in its shapes only what is left, changes how the
  game skins the hair, and came after (#215; see "The hair rides the
  joints the shapes move" above).
- **The renders**: `tools/render_hair.gd` draws each style as the game wears
  it, on the three presets, bare-chested and in each chest piece, standing,
  with the head turned, walking and from the player camera's distance, for
  the owner's review; with `--sheet closeups`, the head up close (the
  fringe, the hairline, the temple, the crown, the nape and the collar),
  bare-chested and in the iron breastplate (#213); with `--sheet overview`,
  every procedural hairstyle (or those `--only` names) on one sheet, a row
  each, from the front, three-quarters, the side and the back on the human,
  the elf and the dwarf presets, bare-chested (#204), with room above the
  head for a topknot (#220).
- **In the game.** `HairStyle`
  ([`scripts/characters/hair_style.gd`](../../scripts/characters/hair_style.gd))
  loads a style from its sidecar; `CharacterHair`
  ([`scripts/characters/character_hair.gd`](../../scripts/characters/character_hair.gd))
  puts it on a base body (a `Hair` or `Beard` mesh skinned to the body)
  and colours it: the character's hair colour is a per-instance
  parameter, so every character with a style shares its one material.
  `CharacterAppearance.apply` puts on the look's hairstyle and beard, and
  only swaps a style that changed.
- **One format** (decided in #228): every style is soft and drawn in
  strands; a sidecar must say `"fit": "soft"` and `"strands": true`, as
  `build_hair.py` writes it, or `HairStyle` refuses it. The two formats
  only the bust cuts used were removed rather than kept as supported
  formats, as nothing makes them any more: the rigid fit (a hairstyle on
  the head bone, placed like a head piece by `CharacterGear.head_transform`)
  and the material without strands (`assets/hair/hair.tres`,
  `painterly_hair.gdshader`). Hair rigid on the head stops at the
  shoulders, and a procedural style is rigid on the head above the chin
  by its skin weights anyway (see "Long hair moves with the body by skin
  weights" above). Saves are unaffected: they name ids, which
  `"replaces"` maps. Every style also rides the joints (decided in #231):
  a sidecar must say `"rides_joints": true`, or `HairStyle` refuses it.
  The other way, a style on the body's fitted skin whose shapes carry the
  whole move (as the body's and the gear's do), was removed rather than
  kept, as no style had used it since #215 and `build_hair.py` writes
  only shapes with the joints' move taken out, which on the fitted skin
  would leave the hair behind the body (see "The hair rides the joints
  the shapes move" above).
- **Head pieces hide them** ([Gear](gear.md)): the cap, the headscarf and
  the open helmet hide the hairstyle; the full helm, which hides the face,
  hides the beard too.
- **The NPCs** wear the style nearest their `appearance`: Brannoc long
  hair receding from the brow and the braided beard, Elowen long straight
  hair, Marta a top bun under her headscarf.

## The bust cut (retired)

From #43 (2026-12-19) until #221 the hairstyles, and until #205 the beards,
were cut from the AI asset pipeline's hair and beard busts (`queue_01`, hair
made on a bald mannequin bust; see [docs/ASSET_PIPELINE.md](../ASSET_PIPELINE.md),
"The hair_01 framing") by `tools/blender/fit_hair.py`, from a list in
`tools/blender/hair_styles.json`, and fitted to the base body. #206 retired
the tool, its list and its tests, and #179's prototypes (the colour cut of
the busts on a blue mannequin, `proto_hair_key.py`, and its comparison
grids, `render_proto_hair.gd`), once every style was procedural and the
owner had approved them (2026-12-21). #228 removed what only the bust cuts
used from the game: the rigid fit on the head bone and the material without
strands (see "One format" above).

Why it was dropped (#179): image-to-3D fuses the hair and the mannequin into
one surface, so the cut left holes, jagged edges and patches of the
mannequin; each style needed hints of its own (a hairline, a moustache's
height, a face the beard covers); the side of the hair the image does not
show is made up, the hair was no longer than the bust, and as a fused shell
a hairstyle could only be rigid on the head, so it stopped at the
shoulders. A procedural style can still be improved, at any length, the
same every time, without a GPU.

The ids of the cut styles still work: each procedural style names the bust
cuts it replaces (`"replaces"`), so a save, an NPC sheet or the creator that
names one gets the new style (`HairStyle.canonical_id`), which does not
read the busts.

The busts themselves stayed after #206, because the owner had tagged all 34
`keep` (#139). On 2026-12-21 the owner let them go: #227 deleted them from
`assets/generated/queue_01/` (their verdicts in `tools/asset_reviews.json`
are now `drop`, applied, with the `keep` before them kept as history), and
the cleanup's support for busts, which only rebuilt them
([Asset lifecycle](assets.md): "No mannequin busts any more"). The
test set's beard bust (`test3d_01/beard_full_1`) was not part of that
decision and stays, approved, though nothing uses it any more and the
cleanup can no longer rebuild it as it was made.
