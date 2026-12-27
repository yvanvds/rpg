# Trees and foliage

The procedural trees and bushes: the tool, the data and the look.
Which kinds the continent has, and where, is in [The nature of the continent](nature.md).

Decided on 2026-12-15 (#92): **trees and bushes are procedural.** The AI
pipeline can't reconstruct them (#88): a scanned oak came out in 797
pieces with about 39,000 non-manifold edges, and its leaves broke into
fragments however it was remeshed. So a tree is built from data instead: a
trunk and branch mesh, with **leaf cards** (quads textured with a clump of
leaves) along the last branches.

Since 2026-12-23 (#280), **new** trees, bushes and ground plants start from good CC0 or
CC-BY scans and models where a library has them, restyled to fit the rest
([Art direction](art-direction.md)). The method below is for what no library has, and
the approved species stay.

- **The tool**: [Cosmo Tree Gen](https://github.com/FrogCosmonaut/cosmo_tree_gen)
  (MIT), vendored in `addons/cosmo_tree_gen/` at **v1.1.1** (commit
  `33d6dc8`). [`tools/generate_trees.gd`](../../tools/generate_trees.gd)
  builds one **species** per data file, `data/trees/<id>.json`, into
  `assets/trees/<id>.scn`: the generator's trunk, branch-level and foliage
  parameters by name (its `CosmoTrunkParams`, `CosmoBranchLevel` and
  `CosmoFoliageParams`), a seed, the two materials, and optionally a
  trunk collider. Each tree gets three LODs (`_LOD0` to `_LOD2`) that swap
  at 50 and 100 m. Each species is an asset in the manifest, built and
  approved like any other (see [Asset lifecycle](assets.md)).
  Variations of a species are more files (or seeds), a parametric family.
- **Bark brightness varies from tree to tree** (#201, decided on
  2026-12-20): a species' optional `bark_brightness`, `[darkest,
  brightest]`, is the range of a factor on its bark texture's colour; the
  oak has `[0.45, 1.0]`, so its trees go from the texture's own pale bark
  to clearly darker. Without it, all trees of the species are alike. Each
  placed tree's value follows from its x and z in the world
  (`ProceduralTree.brightness_at()`, `scripts/world/procedural_tree.gd`),
  so it is the same after every load and in every LOD. All trees still
  share one bark material: the prop shader takes the value per instance,
  from the MultiMesh custom data that `Scatter` sets for each copy, or,
  for a tree placed by itself, from the instance uniform `brightness` that
  the tree's root (a `ProceduralTree`) sets on its LOD meshes. The tool
  stores the range in the tree's scene, so rebuild the species after
  changing it. The leaves don't vary.
- **The AI pipeline makes only the textures** for trees: a tiling bark and
  RGBA leaf-cluster images (the stem at the bottom centre), which image
  models do well (#99). Two asset kinds make a texture instead of a model:
  `bark` (made seamless by blending the image with itself turned half a
  tile round) and `leaf_cluster` (its background removed with BiRefNet,
  then trimmed with the stem on the bottom edge). They go into
  `assets/generated/<batch>/` like the pipeline's models; see
  [`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md#tree-textures). The oak has
  pipeline-made textures since 2026-12-20 (`trees_01`). The berry bush's
  leaves don't yet: they use a stand-in painted in code by
  [`tools/generate_tree_textures.gd`](../../tools/generate_tree_textures.gd)
  (`assets/trees/textures/`), and its recipe names the oak's bark.
- **The look**: the bark is in the [prop shader](art-direction.md)
  (`scenes/world/painterly_prop.gdshader`); the leaf cards are in
  `scenes/world/painterly_foliage.gdshader`, the same [light](art-direction.md#the-painterly-light) as
  characters and props, with alpha cut-out (`alpha_cutoff`), the
  generator's **canopy normals** (each card's normal bent towards a
  rounded shape round the whole crown, `leaf_canopy_normals`, so the
  light runs across the crown, not card by card), its inner-crown darkening
  (`leaf_inner_ao`, painted in by `inner_shade`), the light that comes through them from behind (`backlight_*`), and
  Cosmo Tree Gen's **wind sway** (the card's tip sways more than its stem,
  in a phase from its world position), as strongly as [the wind](wind.md) blows. The materials are hand-made,
  in `assets/trees/`: `oak_bark.tres` and `oak_leaves.tres` with the
  pipeline's textures, and `berry_leaves.tres` with the stand-in.
- **Bushes** are the same tool: a species without a trunk
  (`create_trunk: false`), one level of short stems from the ground, densely
  covered in cards. The sample `berry_bush` is #88's berry bush, with
  berries painted into its leaf clumps.
- **Hero trees**: a special tree that must look unique (a village's great
  oak, a dead tree in a story) can still be a **separate, hand-directed
  asset** outside the procedural tool. The tool is for the many trees of
  the world, not for every tree.

What the spike found, on Godot 4.8 (the addon was made on 4.6.2):

1. **Scripted and headless: yes, for building.** `CosmoTreeGen.new()`,
   `apply_preset()` and `generate()` run under `godot --headless -s`, a
   tree in about 30 ms (the oak: 6,338 / 2,530 / 954 triangles). The
   addon imports and parses cleanly on 4.8. Its own export,
   `export_gltf()`, runs only in the editor (it returns
   `ERR_UNAVAILABLE` outside, because it waits for the editor's import to
   write the LOD ranges and the external materials into the `.import`
   file), and a `.glb` can't keep shader materials anyway. So the tool
   saves a **Godot scene** (`.scn`) with the meshes in it and the
   materials linked; it needs no import step. Its bytes differ from build
   to build (Godot gives a saved scene's nodes random ids), but the same
   species always makes the same meshes. The addon's **impostor** (a
   billboard as the last LOD) needs a renderer to bake and is not used:
   LOD2 stays in view at any distance. The editor plugin is not enabled;
   the tool doesn't need it.
2. **Our own textures: yes.** The generator reads `albedo_texture` from
   whatever material it is given, a `ShaderMaterial` included: the bark's
   width and the species' `texel_density` set the bark's UV scale, and
   the leaf texture's aspect sets the cards' shape. The generator maps the
   bark by the distance round the trunk, so the grain slanted where the
   trunk widens and met in a V on the far side (#197). The tool therefore
   gives each trunk, branch and root a whole number of repeats round it,
   the same at every height, and leaves the addon unchanged: the grain
   follows the trunk, and the bark stretches a little at the flare and
   narrows towards the tips. The tool also **tapers the joins**: the
   generator starts a branch as a blunt tube inside its parent, so a thick
   one left the trunk like a sawn-off beam (#198). The underside of every
   branch that leans along its parent now starts two of its radii further
   down, in a point just under the parent's bark, in every LOD and for any
   species. Both our shaders name
   their albedo `albedo_texture`. The leaf textures are imported with
   mipmaps that keep their alpha-test coverage, so distant cards don't
   thin out.
3. **The painterly look: acceptable.** The crown reads as one soft mass,
   lighter on the sun's side, with the inner crown
   darker. Seen edge-on, some cards show as thin streaks, most in the
   bush. **Wind works when scattered**: `Scatter` draws trees as
   `MultiMeshInstance3D`s, and a MultiMesh instance's transform is part of
   `MODEL_MATRIX`, so each copy sways in its own phase
   (`tests/test_painterly_foliage.gd` renders scattered oaks twice, 0.3 s apart: the
   frames differ with wind and are the same without). Scattered, a tree
   keeps its LODs: each LOD's `MultiMeshInstance3D` gets the LOD's
   visibility range, so only the LOD for the distance is drawn (#98; see
   "Dressing").

The sample oak, side-lit from the left and back-lit from behind, beside the
base body; below, its LOD1 and LOD2
(`tools/render_tree_review.gd --lods`, under `xvfb-run`):

![The sample oak](../images/trees_oak.jpg)

A group of oaks under the game's own sun, each with its own bark brightness;
below, the same group without (`tools/render_tree_review.gd --group`):

![Oaks with and without bark variation](../images/trees_oak_group.jpg)

The sample berry bush, the same way as the single oak:

![The sample berry bush](../images/trees_berry_bush.jpg)

Build, import, and render for review (`--only` names the species):

```sh
godot --headless -s tools/generate_tree_textures.gd -- --only berry_leaves   # the stand-in texture
godot --headless --import
godot --headless -s tools/generate_trees.gd -- --only oak
xvfb-run -a godot --path . -s tools/render_tree_review.gd -- --only oak --lods
xvfb-run -a godot --path . -s tools/render_tree_review.gd -- --only oak --group
```

The village's trees and bushes (KayKit, Kenney and the Mossbrook bushes)
stay until species replace them, one asset at a time.
