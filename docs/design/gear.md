# Gear

Armour, clothes and weapons on a character's body: how a piece is made and
fitted, and how a weapon is held. Items in general are in [Items](items.md).

Decided on 2026-12-12. Fitting is **built** (#39): chest, head and weapon
pieces that follow the body sliders, with placeholder pieces and a debug
scene. **Equipment slots** that tie gear to items are built too (#40): a
worn base type names its gear piece, and the player wears gear items in the
chest, head and weapon slots, in the item's colours (see
[Items](items.md)). [Underwear](#underwear) has two slots of its own (#299), and
[the lantern](#the-lantern) hangs from the left hand (#507).

- Crafted gear **shows on the character**. The first slots are **chest, head
  and weapon**.
- A gear piece is its base type's mesh plus **3 tint channels** (primary,
  secondary, trim), like dyes. This extends the single `tint` that
  [items](items.md) carry: an item's tint is its primary.
- Every soft gear piece carries the body sliders' shape keys, made in Blender
  with Surface Deform, so it fits any body the creator can make. The body and
  its gear are driven by the same slider weights.
- Gear **hides the body zones it covers**. A head piece declares whether it
  hides the hair, the ears or the face.
- Chest pieces stop at the hip for now: no long coats or robes.
- Weapons are rigid and attach to the hand bone at a normalised grip point.
  The hand closes round a held weapon's handle, and when not fighting it
  carries the weapon pointing down along the leg (#56). A weapon as tall as
  its bearer (a staff) is carried upright instead, like a walking staff
  (#70).
- Whether an NPC can `give_item` gear it is wearing, and whether gear given to
  an NPC is worn, is an [open question](../DESIGN.md#open-questions).

**Fitting a piece.** [`tools/blender/fit_gear.py`](../../tools/blender/fit_gear.py)
makes a piece in two steps (#73):

1. **Prepare** (once, when the piece is modelled): from the modelled mesh
   and its spec (id, name, slot, zones, hides, finish and tints), it turns
   a weapon to the convention (below), unwraps the piece and bakes
   `assets/gear/<id>_albedo.png` and `<id>_mask.png`, and keeps the
   modelled piece, unfitted, as `assets/gear/src/<id>.glb` (with its UVs)
   and `src/<id>.json` (its spec and a weapon's measures). These are the
   piece's authored content: approved, they are frozen. `src/` has a
   `.gdignore`, so Godot doesn't import it.
2. **Fit** (rerunnable): from `src/`, it fits the piece to the base body
   as it is now and writes `assets/gear/<id>.glb` and its sidecar
   `<id>.json`. It never models the piece again or touches its textures,
   so after a change to the base body every approved piece is refitted
   with one command, `tools/blender/run.sh tools/blender/fit_gear.py --all
   --force`.

`fit_gear.py --mesh FILE --spec FILE.json` prepares and fits a piece
modelled elsewhere; without `--mesh` it fits again pieces already in
`src/`. The slot decides the kind:

- **Soft** (chest, underwear):
  - Skin weights come from the base body through a Data Transfer, cleaned,
    limited to 4 bones and normalised.
  - The piece gets one shape key per body shape that moves it, race shapes
    included, through Surface Deform on the shaped body. A shape that moves
    the piece more than 1.5× as far as it moves the body (plus 5 mm) fails
    the fit. So does a vertex more than 10 cm from the body.
  - A chest piece is first made one surface again and loses its slivers, the triangles with a side under
    0.5 mm that the cuts for its painted bands left (#358). A sliver turns over in a shape, and its normals
    showed as a light or dark spot on a heavy build.
  - A chest piece **without sleeves** (it hides the torso, not the shoulders) is also evened out where thickening it
    folded its rim, and moves more smoothly round its armholes, so that they don't crease (#364). Its skin weights are
    evened out there too, so that a raised arm (swimming) doesn't tear the rim into points; the rim follows the arm a
    little more in the armpit and a little less on the shoulder, so that neither comes through it (#368). It gets a
    **lining**, in its secondary colour (the breastplate's leather): the body's own surface round the armhole, from
    just over the skin of the arm to 13 cm in under the piece. Without it one looks through the hidden torso, out at the
    other side. It shows as the edge of a leather vest under the plate.
  - The piece's binds are the body's, in the body's order.
- **Rigid** (head): left in the neutral head's space. The tool reports how
  far each shape pushes the visible head out under the piece.
- **Weapon**: the tool finds the long axis (from area-weighted samples of
  the surface) and the grip end (the rounder end). The handle is the run
  from that end that stays as thin as the narrowest slice. The weapon is
  turned to the convention, and the sidecar gives `grip_from_end` and
  `length`.
  - **Convention**: grip at the origin; the long axis along +Y (glTF and
    Godot axes), from the grip to the tip; the widest direction across the
    weapon (a blade's edge) along ±Z.
  - A weapon's spec may give its **carry**, `{"down": 50}`: carried, it
    points forwards, that many degrees below the horizontal (50 when left
    out). The sidecar keeps it. The sword's is 50; the shorter hammer's
    is 55.
  - Or `{"upright": 10}` (#70): carried upright like a walking staff, its
    head leaning that many degrees forwards. The carry is chosen by the
    piece, in its spec and sidecar, so any long-hafted piece can use it.
    The staff's is 10. Such a weapon's sidecar also gives `handle_length`,
    how far its handle runs from the grip end, as the hand slides along
    it (below).

The textures are baked in Cycles: the diffuse colour, ambient occlusion and
a tint mask, flattened into soft painterly bands. The mask's R, G and B are
the primary, secondary and trim channels. A bake goes on past its islands over the whole texture,
so a seam never shows black.

**In the light** (#317): smooth metal and leather show every bump of the body they are fitted to. So
`fit_gear.py` smooths what a shape key moves (`calming()`), the jerkin and the breastplate are
cut from a relaxed copy of the body, and the shader takes a piece's roughness and metal from its
material ([The painterly light](art-direction.md#the-painterly-light)).

**Placeholder gear.**
[`tools/blender/build_placeholder_gear.py`](../../tools/blender/build_placeholder_gear.py)
models nine pieces by script (CC BY-NC-SA 4.0), and prepares and fits each one through
`fit_gear.py`:

| Piece | Slot | Hides | How it is modelled |
|---|---|---|---|
| Leather jerkin | chest | torso, shoulders | Cut from the body's faces, with short sleeves; it stops at the hip. Lacing, hem and cuff bands. |
| Iron breastplate | chest | torso | Sleeveless, with a belt and rims; a leather lining shows in the armholes. |
| Cap | head | hair | — |
| Headscarf | head | hair | Covers the tops of the ears; a hem band, and a knot with two tails at the nape (#41, for Marta). |
| Open helmet | head | hair, ears | Has a nasal. |
| Full helm | head | head, hair, ears, face | Has a painted eye slit. The neck shows under it. |
| Sword | weapon | — | Modelled from primitives. |
| Hammer | weapon | — | Modelled from primitives. |
| Staff | weapon | — | About 1.6 m: a tapered wooden haft (primary) with a cloth wrap where the hand holds it, a knotted head with four leaves (secondary) round a crystal (trim). Carried upright (#70, for Elowen). |

- The chest pieces are shells cut from the body's own faces along planes.
  They are smoothed, alternating with pushes outward, so they drape over
  hollows instead of following them, and then thickened.
- The head pieces are a sphere shrink-wrapped onto the head.
- The painted bands (hems, cuffs, the lacing, the belt, rims, the eye slit
  and the crest) are cut into the finished shell before they are painted.
  Each band edge is cut along a plane, or for the rims (the breastplate's,
  and the open helmet's and full helm's) along a set distance from the
  shell's edge, so the edge is a smooth line across the faces rather than a
  staircase of whole faces. The helmets' rims are measured from the edge
  where the wrap onto the head put it, not from the plane the sphere was cut
  along: the wrap lifts the lower edge above that plane. The full helm is
  wrapped further down than it reaches and cut at its rim after that, so the rim
  is where it should be: just under the chin, and under the ears at the nape. It
  is wrapped onto a head whose ears are smoothed flat, or they would show as lumps
  in the metal (#402).

**At run time** (`scripts/characters/`):

- `GearPiece` loads a piece from its sidecar, checks the sidecar, and
  gives the mesh with a copy of its finish's material: `gear_cloth.tres` or
  `gear_metal.tres`, on `scenes/characters/painterly_gear.gdshader`, or `gear_linen.tres`,
  `gear_cotton.tres`, `gear_wool.tres` or `gear_silk.tres`, on `painterly_woven_gear.gdshader`, which adds the piece's normal map and the weave.
- `CharacterGear` puts pieces on a base-body model, one per slot:
  - **Soft**: a `MeshInstance3D` on the skeleton that uses the body's skin.
    Its blend shapes take the weights `CharacterAppearance.apply` gives the
    body. `bake` bakes it with the body, and a piece put on a baked model is
    baked at once.
  - **Rigid**: a `BoneAttachment3D` on the head. The piece is placed by the
    unshaped body's head bind pose, then scaled and moved about the head
    joint by the summed head fit of the applied weights. So it follows the
    head joint, the head-size bone scale and the cranium changes.
  - **Weapon**: a `BoneAttachment3D` on the right hand, with a `Grip` node
    in the palm. The grip sits 85% of the way from the wrist to the middle
    knuckle and 2.5 cm towards the palm. The weapon's +Y runs across the
    palm from the little knuckle to the index knuckle, slanted 40° towards
    the fingers, as a closed hand holds a handle; its +Z runs along the
    hand.
  - **Holding** (#56): wearing a weapon also puts a `WeaponHold` on the
    skeleton, a `SkeletonModifier3D` layered over whatever clip plays:
    - The fingers close round the handle, its radius measured from the
      mesh where it crosses the grip. All three joints of a finger bend
      together until a phalanx meets the handle; that joint and the ones
      before it stop, and the rest close on. The thumb closes over the
      other side. The fist is worked out from the hand's rests, so it fits
      any hand.
    - Every frame, the wrist bends the fist towards the little finger (up
      to 40°) or the thumb (up to 20°), so the weapon points as near as it
      can to its carry. Standing, it comes within 15° of the carry; while
      walking, it stays below the horizontal as the arm swings. It bends
      no further than keeps the weapon's lowest point 5 cm off the ground
      under the feet, so a dwarf holds the sword higher. That point is the
      lowest corner of the mesh's convex hull, not the end of its axis: a
      hammer's head sticks out to the side of it (#74). The wrist does not
      twist the hand: that turns a sword's guard into the thigh.
    - In the animation library's idle and walk, the hand hangs with its
      back to the thigh, so the fist holds the weapon clear of the leg.
    - Before the wrist bends, the arm is kept low enough for it (#58). The
      run swings the upper arm far back and lifts the forearm in front of
      the chest, past what a wrist can turn back. So past 35° from
      straight down, the upper arm's swing is eased in (never past 45°),
      and then the elbow opens until the forearm, too, is within 35° to
      45° of straight down. The arm still swings, less far, and the hand
      stays by the hip. The idle is left as it is, and the walk all but.
    - And the weapon is kept from pointing across the front of the hips
      (#63). As the run swings the arm forwards, the clip turns the palm
      down, and the wrist alone would leave the weapon pointing up to
      about 35° across the body, towards the other leg. So when it points
      more than 15° in from the body's side plane, the upper arm turns
      outwards (up to 30°) about the upright through the shoulder until
      it doesn't.
      That swings the hand out a little and the weapon's heading round
      without lifting it: turning the arm about its own line, or rolling
      the forearm, lifts it (the dwarf's weapon came above the
      horizontal). It changes neither arm's angle from straight down, so
      the eased swing above holds. The walk stays within 15° (about 11°
      at most), so it is left as it is.
    - A weapon carried **upright** (#70) is held like a walking staff
      instead, over every clip (idle, walk, run): the clip's arm is
      replaced. The upper arm hangs 10° back and 30° out from straight
      down. The hand turns so the weapon points up, leaning its carry
      forwards, with the knuckles forwards and the palm's normal square
      across the body, and the forearm turns with the hand, keeping the
      wrist's rest bend. So the forearm rises forwards to a fist at about
      chest height. Each frame the wrist goes to the same height above
      the soles, ahead of and beside the shoulder wherever the clip puts
      the shoulder, and the upper arm and elbow reach it (two-bone IK). So
      as the body bobs the weapon stays put, and its foot never dips.
    - The weapon slides along its axis in the fist so its lowest point is
      4 cm above the soles. The fist stays 5 cm short of the handle's end
      (`handle_length`), below the head; on a tall body, the wrist goes
      lower instead. The fingers close on the haft where the fist holds
      it. So the elf's fist is lower than the human's, and the dwarf's
      staff stands well above his head. The 30° keeps the staff clear of
      the run's swaying head and the dwarf's wide stance.
  - **Hung**: [the lantern](#the-lantern), on the left hand.
  - `apply` refits the head piece, the grip and the fist for a new look.
- Wearing a piece sets the zones it hides on the body and the underwear; what
  underwear hides only on the body, not on itself. It hides skin that it covers
  completely, such as the upper arms in the sleeves of the woollen undershirt:
  then none can come through, and the sleeve can lie close enough to go under a
  jerkin's. Hiding
  the face also hides the eyes, brows and lashes, and the beard. Hiding the
  hair hides any node on the skeleton named `Hair*` (the hairstyle). Taking
  the piece off shows them again. So the full helm hides the hairstyle and
  the beard, and the cap, the headscarf and the open helmet only the
  hairstyle ([Hair and beards](hair.md)).
- The three tints are per-instance shader parameters (`tint_primary`,
  `tint_secondary`, `tint_trim`), mixed in through the tint mask.

### The lantern

Everybody has a brass lantern to see by at night and in a cave (#507, built 2026-12-30). It has a slot of its own,
`off_hand`, so it goes with a sword or a staff in the other hand. What its light does to the night is in
[Day and night](day-and-night.md#the-lantern), and what kind of item it is in [Items](items.md).

- **The piece** is a prop, as it was approved: `lantern_brass_1` of the asset pipeline, at 0.72 of its size next to a
  human. `fit_gear.py` has no part in it. Its sidecar, `assets/gear/lantern.json`, is written by hand: the `model`,
  where the hand holds the handle (`hangs_at`), where the `flame` is, and the `size`. It takes no tints. A piece in this
  slot is of the kind `hung`.
- **It hangs upright** from the left hand whatever the arm does
  ([`Lantern`](../../scripts/characters/lantern.gd)). It sways like a weight on a thread, at most 11°, and comes
  to rest soon.
- **The arm carries it** ([`LanternHold`](../../scripts/characters/lantern_hold.gd), a `WeaponHold` for the left side):
  a little out from the side and the forearm forwards, so it hangs in front of the leg and beside it. The hand
  keeps its place at the body, and not at the shoulder, which a run throws to and fro; about a twentieth of the
  clip's swing is left. So the light is steady, and the lantern stays clear of the legs and the ground on every race,
  the gnome and the tallest elf included.
- **Its size** goes with the body, like a weapon's.
- **A swimmer** has it put away, as a weapon is.

T lights it and puts it out (the action `lantern`). Its item card says so, because the key does nothing until the lantern
is in the hand. It is out when it is taken in the hand, and it needs no oil. `Player.lantern_lit` is what
the player chose; in the water it is out all the same, and it comes on again after.

**An NPC sees it**, like the rest of what the player wears: "They are unarmed, carry a light (Brass lantern) and wear:
Leather jerkin."

### Underwear

Underwear is real clothing in slots of its own, `under_top` and `under_bottom` (#299, built 2026-12-26):
put on, taken off, swapped and tinted like other gear. The base body has none, and its surface there is
smooth and without anatomical detail. It is not modelled further.

**Who wears it:**

- **The plain set** is a chest band and short drawers of undyed linen (`Equipment.UNDERWEAR`;
  `CharacterGear.UNDERWEAR` for a model without equipment). An NPC whose sheet names nothing else has it. A new
  character starts in the set picked in the creator (#300, below), with at least its bottom on.
- **The top follows the bust, never a gender** (#373, decided by the owner on 2026-12-26): it is on when the body has
  a bust, and off when the chest is flat. The reason: the game has only sliders between feminine and masculine,
  and no hard choice, and that stays so; but a chest band on a flat-chested dwarf with a beard is absurd.
  A beard, a race or a name plays no part.
- **What a bust is** is measured on the body as all its sliders shape it
  ([`CharacterBust`](../../scripts/characters/character_bust.gd)): how far the chest stands out at its fullest, from
  halfway between where it begins and the fold under it. Broad chest muscles stand out over their whole
  height, so they count for little. From `limit_mm` on, in
  [`data/characters/bust.json`](../../data/characters/bust.json), it is a bust. The owner picked it on 2026-12-26 from the
  pictures of `tools/render_underwear.gd -- --sheet bust`: the top is on from the step of 31 mm and off at the one before
  it, 27 mm, so the limit is 29 mm. The untouched body of every race, at 23 to 24 mm, starts without the top. The creator, the game, the NPCs, the
  data check and the picture tools all ask `CharacterBust.has_bust()`.
- **The player always chooses.** The [character creator](player-character.md) has Automatic, On and Off for the top, for
  everybody. In the game the player can take off either piece and put it on again; who starts without the top has it in
  the pack. A save keeps an empty slot as `null`; a save from before there was underwear has no such slot, and
  opens with the plain set on.
- **An NPC** follows the same rule, unless its sheet names another piece in `body.equipment`, or says with `null` in
  `under_top` that there is no top. **One with a bust always wears a top**: the data check refuses a sheet that says
  otherwise. It also refuses one that empties `under_bottom`, and `Equipment.keeps_underwear` refuses to take off
  what is on. `NpcBody` dresses a model that has no equipment at all.
- **A character that is not an adult always wears both pieces**, whatever its body: an NPC whose sheet gives an `age`
  under 18 (`NpcBody.wears_top`). The playable races are adults, and so is every character that the creator makes.
- NPCs say nothing about it: `NpcPromptBuilder.gear_text` leaves it out.

**Under other gear** it is hidden where that gear covers it, through the body zones: each of its vertices has
the zone of the skin under it. The drawers' waistband, with the cord and its bow, counts as the torso, because every
chest piece reaches lower than that.

**The first set** is made by
[`tools/blender/build_underwear.py`](../../tools/blender/build_underwear.py), all of it from code (CC BY-NC-SA 4.0):

1. A sheet of cloth is cut round the neutral body, with seams where it is sewn. Its panels are laid flat at one
   scale, so the weave has its true size: threads 0.7 mm apart, from one small texture that repeats
   (`linen_weave_normal.webp`).
2. A finer copy, a little too large, falls round the body in Blender's cloth simulation, held where a band or a
   cord holds it. The piece takes its shape, and a normal map (`<id>_normal.webp`) the finer folds.
3. The edges are turned in, so the cloth has a thickness. The cords are cords, laid through their eyelets and
   tied.
4. Hems, seams, stitches, the gathers under the drawstring and the thicker threads of hand-spun linen are drawn in
   the textures. The hems are the secondary tint, the cords the trim.

| Piece | Slot | How it is cut |
|---|---|---|
| Linen chest band | under_top | A band round the chest, sewn at the sides, laced at the front over a strip of cloth. |
| Linen drawers | under_bottom | Two halves, sewn up the middle and inside the legs, gathered on a drawstring at the waist. |

**More sets** (#300, 2026-12-26; not yet approved) are cut and sewn in the same way by
[`tools/blender/build_underwear_sets.py`](../../tools/blender/build_underwear_sets.py). Each is a top and a bottom, two
items of their own, and any top goes with any bottom, because all bottoms end at the same waist:

| Set | Top | Bottom | Cloth | Usual for |
|---|---|---|---|---|
| Linen | Chest band | Short drawers | linen | humans |
| Laced | Bodice on straps, laced at the front over a strip of cloth | Knee-length drawers, gathered in a band | brushed cotton, linen | dwarves |
| Cotton | Sleeveless undershirt | Shorts with three buttons | cotton | |
| Wool | Undershirt with long sleeves and four buttons | Long johns to the ankles | knitted wool | |
| Wrap | A cloth wound round the chest | A cloth wrapped round hips and thighs, with a sash | linen | |
| Silk | Camisole with five brass clasps | Short drawers with an embroidered hem | dyed silk | elves |

- **Everybody can wear every set.** "Usual for" (`usual_for` in
  [`data/characters/underwear.json`](../../data/characters/underwear.json)) says only which one the creator begins with for a
  race, and nothing about a set asks for a body: the texts speak of the clothes.
- **A set can be dyed** (`UnderwearSets.items`): the dye is the primary tint, and the hems and bands get a
  darker shade of it. Cords, buttons and clasps keep their own colour. The dyes are in the same file, and the creator
  allows any colour.
- **An undershirt or camisole is tucked in.** What lies under the waist has a body zone of its own
  (`CharacterGear.TUCKED_ZONE`, after the body's own), which is hidden while something is worn on the hips, or a chest
  piece. A top like that also hangs from what stands out instead of following every hollow (`"loose"` in its spec).
- **NPCs**: a sheet names what somebody wears by race, region and trade, where it shows: the legs under a chest piece.
  Brannoc has the dwarves' knee-length drawers and Elowen the elves' silk ones.
- **Selling them** waits for a trade system: they are ordinary items, with an icon, a name and a tier.
- Cotton, wool and silk each get wet and dry [in their own way](player-character.md#wet-and-dry), and all of them stay
  opaque when wet.
- `tools/render_underwear.gd -- --sheet sets` makes one picture for each set, on a light and a heavy build of the three
  races, with a flat and a full chest.

There is one mesh for each piece. The body's shape keys make it a cut for each build: `fit_gear.py`
follows each shape more closely than it does for other gear, and keeps the cloth off the skin in it
(`keep_off()`). What is on the legs is also checked in the game's own strides, and moved out where a raised thigh
would come through it (`keep_off_in_stride()`), and between the legs its weights are evened out, so that a stride
doesn't tear the seam apart (`mend_weights()`).

**Debug scene.** `scenes/debug/gear_fitting.tscn` has a race picker, Random,
Reset, Walk and one toggle per piece. Turning a piece on takes off the other
piece in its slot. It starts in the plain underwear, both pieces on any body: the
scene is there to see how they fit.

**Clipping.** No body may show through a chest piece at the three race
presets, standing and walking. [The check by hand](assets.md#the-check-by-hand)
measures that for a new or refitted piece, and the game tests for a character
dressed in the game. The check (`GearClipping`, in `tools/`) skins the body and the piece on the CPU. A shown body vertex
counts when the piece's outer surface lies under its skin. These cases are
reported, not failed:

- Where the arm meets a sleeve's cuff or an armhole as it moves (up to
  about 2.5 cm deep, hidden by the arm).
- Any clipping on extreme bodies: judge those by eye, in the debug scene.

For underwear, the check also puts each chest piece over it: none of it may show through (#300).

The weapons get a check of their own (`GearClipping.weapon_through`): every
edge of the held weapon is cast against the body, in the pose the
`WeaponHold` gives the hand; the hand's own faces are skipped, since the
fist holds the handle. At the three race presets, through idle, walk and
run, neither weapon passes through the body or reaches the ground, and
walking and running it stays below the horizontal and points no more than
15° across the front of the hips. The staff stays upright through all
three, clear of the body, its foot off the ground and the fist at about
chest height (#70). A short-legged dwarf (Brannoc's build) walking keeps
the hammer's head off the ground too (#74). The check casts only against
the posed body's faces, not into the physics world, so a staff's foot near
the ground does not meet the world.

Both checks scale the faces and their rays up by 100 before they test one
against the other (#210). Godot's segment-triangle test takes a segment for
parallel to a triangle when a product of the segment's length and two of
the triangle's edges is below an absolute epsilon, so at their own size
most of the centimetre rays went through the body's 5 mm faces unseen.

Known gaps:

- On extreme bodies, the full helm shows the underside of the jaw below its rim.

![The three outfits, front and back, on the human, elf and dwarf presets (rows)](../images/gear_presets.jpg)
![The player in the village wearing a crafted jerkin, an open helmet and a sword](../images/equipment_village.jpg)
