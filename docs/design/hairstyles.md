# Hairstyles and beards

The procedural hairstyles and beards, group by group: which there are, what they
cost, and what was fixed in their look. How they are made and worn is in
[Hair and beards](hair.md).

## Short procedural hairstyles

Since #204 the short and cropped hairstyles are made by the same tool, each
from its data file in `tools/blender/hair/`, without a bust or a GPU, and are
`approved` since the owner's review (2026-12-21, #223), but those #226
changed were rebuilt and approved again on 2026-12-21 (#229), with the
buzz cut's new stubble (see [The look fixed](#the-look-fixed-226)). Each replaces a bust
cut, whose id still names it (`"replaces"`), and whose cut files are gone
(triangles since #223, or since #226 for those it changed):

| Style | Replaces | LOD0 | LOD1 | LOD2 |
|---|---|---|---|---|
| `hair_buzz_cut` | `hair_buzz_cut_3` | 11,584 | 928 | 250 |
| `hair_crop_side_part` | `hair_crop_side_part_3` | 14,880 | 2,048 | 554 |
| `hair_slicked_back` | `hair_slicked_back_4` | 10,080 | 2,842 | 854 |
| `hair_tousled` | `hair_tousled_short_1`, `hair_tousled_short_4` | 10,150 | 2,758 | 736 |
| `hair_pixie_cut` | `hair_pixie_cut_2` | 15,600 | 2,192 | 614 |
| `hair_short_curls` | `hair_short_curls_1` | 21,806 | 5,128 | 1,698 |
| `hair_springy_curls` | `hair_short_curls_2` | 23,998 | 5,556 | 1,850 |
| `hair_crest` | `hair_crest_1` | 20,865 | 2,857 | 652 |

- **One tousled style**: the two tousled busts (`hair_tousled_short_1`,
  "tousled", and `hair_tousled_short_4`, "tousled and swept") were nearly
  the same, so they became one style, which both old ids name.
- **What the tool gained** (each a field of the data file, not a case for one
  style; the defaults leave every style before it as it was, file for file):
  - *The cap* (`"cap"`): how far it lies off the scalp, how finely it
    follows it at each level of detail, how fine its strands are across the
    head and along them, how much of them there is and how dark it is. The
    buzz cut is its cap alone, close and fine-grained; the other short
    styles lay their clumps over a cap that shows between them.
  - *Stubble* (`"stubble"`): a second, short cap under the hair, down to a
    hairline of its own, for shaved sides: the crest's middle stands up from
    the stubble on either side. Full cover with a fine grain read as
    buzzed hair; partial cover did not read as stubble, as the strand
    texture's mask runs in streaks along the strands, so a thinner cover
    showed stripes. Since #222 stubble is drawn in dots (below).
  - *Curls that roll up* (a layer's `"roll"`, [radius in cm, turns, from
    where along the clump]): a clump's end winds into a spiral lying on the
    head, for short curls and the springier, tighter ones.
- **The known defects fixed** (#222), after the owner's review of the
  overview and the worn grids, in the tool where they were general and in
  a style's data where they were its own. Each new field is opt-in: every
  style that does not use one builds byte for byte as before (the three
  approved styles, the beards, and the tied-up and long styles but the
  shaved topknot).
  - *Stubble that reads as stubble, and a buzz cut that reads as one*
    (tool, and the data of the crest, the shaved topknot and the buzz
    cut): a cap's or the stubble's `"dots": true` draws its strands as
    short dots, with skin between them (see "The strands need a shader of
    their own" in [Hair and beards](hair.md)). The stubble lies 1 mm off the skin at 0.42 cover, the
    dots about 2 by 3 mm; the buzz cut is a cap of dots at full cover,
    which fill their cells and leave a little scalp showing, with a
    stippled hairline where the cover fades. It no longer reads as a close
    crop, nor the shaved sides as buzzed hair. The shaved topknot (#220)
    shares the stubble.
  - *Curls that cover the whole head* (tool, and the two curly styles'
    data). A rolled clump ends at its roll, and every clump ran to the
    guide's end, so the rolls sat between 45% and 78% of the guides: a
    ring round the top of the head, the crown only stalks, the nape and
    the forehead plain cap. A layer's `"scatter": true` now spreads its
    clumps' starts evenly over its `"start"` range and across its guides
    (a golden-ratio lattice), and its `"span"` gives each clump a share of
    the guide from where it begins, so that the clumps are short locks
    rooted all over the head, down to the nape and over the hairline. The
    short curls are such locks curling round their own line (`"curl"`):
    loose ringlets, 102 clumps. The springy curls are shorter locks whose
    ends roll up, and a roll's fourth number now stands the spiral up off
    the sheet (75 degrees), a loop over its root rather than a flat whorl,
    which read as a snail: 111 clumps over a darker cap.
  - *The crest's back* (data): its back locks lay out straight back off
    the head and hung off the nape in a bunch; they now lie down the back
    of the head, shorter towards the nape. *The pale dotted line* along
    the base of the spikes was the skin showing through where the
    crest's cap met the full stubble cap; with the stubble in dots it is
    gone.
  - *The side-parted crop's tuft* (data): the guides that cross the front
    of the crown stood 0.9 to 1.4 cm off it; now 0.4 to 1.0.
  - *The tousled fringe* (data) ends in pointed locks of unlike lengths,
    gathered in threes, closer to the forehead, rather than a blunt bowl.
    *Its bright dot* was the skin showing through a gap between clumps,
    behind the ear, where its coarse scalp cap (the LOD's own,
    subdivisions 3) came within 0.1 mm of the skin, one face's middle
    0.07 mm under it: its cap is now finer (`[4, 4, 3]`, 1.5 mm off the
    skin). The tool prints how far LOD0's cap lies off the skin
    (`hair_clumps.cap_clearance()`), and the short styles' must clear it
    by 0.3 mm. The coarse cap meets the skin at the same place on every
    style that keeps it, the approved ones too, under longer hair: that is
    #223.
- **The cap kept off the skin** (#223, in the tool). Wherever the middle of
  a face where the scalp cap is solid would lie less than 0.5 mm off the
  skin (`hair_scalp.CAP_CLEAR`), the tool splits that face's edges and
  places the cap again, up to four times, at LOD0 and LOD1 (`"clear"` in
  `hair_clumps.LODS`; LOD2 is seen from too far for it to show). The cap
  stays at its lift; only where it sagged is it finer. The stubble cap is
  held to the same. Every style that kept the coarse cap now lies at least
  0.54 mm off the skin at LOD0, rather than 0.07 mm under it behind the
  ear: the three approved long styles, the tied-up and long ones and the
  slicked-back crop, at about 30 more triangles at LOD0 and 35 to 50 at
  LOD1 (the crop 6 at each; the tables here and in [Hair and beards](hair.md)); the crest's and
  the shaved topknot's stubble, 1 mm off the skin, about 600 more at LOD1. The rest build byte for byte as before. The
  owner had the affected styles rebuilt, the approved ones included, and on
  2026-12-21 approved every procedural hairstyle and beard as they are
  now: all are `approved`.
- **What the tests hold them to** (the asset tests
  `tests/assets/test_short_hair.gd` and the tool's
  `tests/assets/test_build_hair.gd`; the old ids in
  `tests/test_character_hair.gd`): soft, in strands, riding the joints,
  their levels within the budget; the old ids still name them, and all 25
  hairstyle ids the creator offered before #203 still load and are worn;
  head pieces hide them; above the chin they follow the head alone, so they
  stay put on the head as it turns and as the legs' length moves it; they
  follow the head size slider, and over the cranium stay out of the head at
  either end of it (lower, around the ears, its smallest end pulls the skin
  in under any hair, the long styles' too); and on the three presets,
  standing, with the head turned and walking, at most 0.5% of a style lies
  inside the body at LOD0 and LOD1 (2.5% at LOD2), as the long styles. The
  buzz cut lies within 8 mm of the scalp; the crest's sides are stubble, and
  its middle stands at least 6 cm over the crown (on top of the head it may
  reach 22 cm from the cranium's middle, where the others keep within
  18 cm). Since #222: the curls cover every band of the scalp round the
  head, from the nape to the crown; the stubble, the shaved topknot's and
  the buzz cut are drawn in dots and no other hair is; the short styles'
  caps lie at least 0.3 mm off the skin (every style's since #223); and the
  approved styles are what the tool builds, byte for byte.

## Tied-up procedural hairstyles

Since #220 the tied-up hairstyles are made by the same tool, each from its
data file in `tools/blender/hair/`, without a bust or a GPU, and are
`approved` since the owner's review (2026-12-21, #223), but those #226
changed were rebuilt and approved again on 2026-12-21 (#229) (triangles
since #223, or since #226). Each
replaces a bust cut, whose id still names it
(`"replaces"`), and whose cut files are gone; none stops at the shoulders:

| Style | Replaces | LOD0 | LOD1 | LOD2 |
|---|---|---|---|---|
| `hair_topknot` | `hair_topknot_shaved_sides_2` | 8,162 | 2,384 | 748 |
| `hair_topknot_shaved` | `hair_topknot_shaved_sides_4` | 22,743 | 3,315 | 735 |
| `hair_top_bun` | `hair_top_bun_1`, `hair_top_bun_4` | 10,138 | 3,054 | 892 |
| `hair_braided_crown` | `hair_braided_crown_1` | 14,552 | 3,792 | 1,758 |
| `hair_half_up_knot` | `hair_half_up_knot_3` | 13,266 | 3,835 | 1,052 |
| `hair_high_ponytail` | `hair_high_ponytail_4` | 8,978 | 2,576 | 776 |
| `hair_low_ponytail` | `hair_low_ponytail_3` | 7,572 | 2,211 | 706 |

- **One top bun**: the two top buns of the busts (`hair_top_bun_1`, "top
  bun", and `hair_top_bun_4`, "round top bun", a little looser) were
  nearly the same, so they became one style, which both old ids name.
  Marta's sheet names it; she wears it under her headscarf, which hides it.
- **The two topknots**: the knot and the hair combed up to it all round
  the head (`hair_topknot`), and the same knot over a strip on top, the
  sides and the nape shaved to stubble (`hair_topknot_shaved`, the
  `"stubble"` of #204, as the crest's). Of the busts, the one named for
  shaved sides kept hair down to the ears, and the other shaved them; the
  ids follow the names.
- **The braided crown** is one thick braid round the whole head: over the
  top behind the hairline, behind the ears, round the back above the nape,
  its end over its start; the hair inside and below it is combed into it.
  The bust's was a braid from the parting down one side; the batch asked
  for a braid "wrapped around the head like a crown".
- **What the tool gained** (each a field of the data file, not a case for
  one style; the defaults leave every style before it as it was, file for
  file):
  - *Gathered hair* needs nothing new: a layer whose guides all end at the
    tie (`"p"` points round it). Its clumps keep most of their width to the
    very end (`"tip"` 0.7): ending in points, they left gaps to the sky
    between them where they lift off the scalp to the tie.
  - *Buns and knots* (`"buns"`): hair wound into a round mass about a
    centre and an axis, its size a radius and a height; its clumps wind
    round the axis from its foot up over its top, where they tuck in,
    each a little further in or out, the inner under the outer.
  - *Tails* (`"tails"`): hair that hangs from a tie along a path (a
    ponytail), its clumps spread round the path as far as its radius at
    the tie, at its widest and at its end, each its own length of it.
  - *Ties*: a short round band round a bun's foot or a tail's start,
    painted dark in the hair's colour (as the side braid's tie).
  - A bun's and a tail's clumps are lit and laid out as the mass they are
    part of (out from the bun's axis, the tail's path), not as the whole
    head of hair, whose way out runs along a bun's side.
  - *A braid without a tail* runs the whole path, untied: the crown.
- **Weights and shapes** are the hair's: the knots and the buns lie above
  the chin, so they are rigid on the head; the high ponytail hangs from
  the crown to the nape, nearly all above the chin, so it swings with the
  head; the low ponytail and the half-up knot's hair hang past the collar,
  so the head takes the hair on it along and the hair below the collar
  stays with the chest as the head turns.
- **What the tests hold them to** (`tests/assets/test_tied_hair.gd`; the old ids
  in `tests/test_character_hair.gd`; the tool in `tests/assets/test_build_hair.gd`):
  soft, in strands, riding the joints, their levels within the budget;
  the old ids name them; head pieces hide them; above the chin they stay
  on the head as it turns, as the body walks and as the legs' length moves
  it, and below the collar the hanging hair stays with the chest; they
  follow the head size slider and stay out of the cranium at either end of
  it; on the three presets, standing, with the head turned and walking,
  within the long styles' limits inside the body and in the iron
  breastplate (the hanging styles in every chest piece, and on the
  breastplate's collar, not under it: at most 1.45%, the half-up knot on
  the dwarf, standing; limit 1.5%); the knots and the bun stand over the
  crown, the ponytails hang behind the head, the braid stands off the head
  all round it and the shaved topknot's sides are stubble. Marta wears the
  new top bun.

## Long and braided procedural hairstyles

Since #221 the last five hairstyles cut from busts are made by the same
tool, each from its data file in `tools/blender/hair/`, without a bust or a
GPU, and are `approved` since the owner's review (2026-12-21, #223), but those #226
changed were rebuilt and approved again on 2026-12-21 (#229) (triangles
since #223, or since #226). Each
replaces a bust cut,
whose id still names it (`"replaces"`), and whose cut files are gone; none
stops at the shoulders but the bob, which is cut at the chin by design:

| Style | Replaces | LOD0 | LOD1 | LOD2 |
|---|---|---|---|---|
| `hair_chin_bob` | `hair_chin_bob_1` | 10,090 | 2,877 | 866 |
| `hair_straight_long` | `hair_straight_shoulder_3` | 21,154 | 6,069 | 1,578 |
| `hair_wavy_long` | `hair_wavy_shoulder_3` | 22,976 | 6,477 | 1,688 |
| `hair_long_braid` | `hair_long_braid_1` | 12,600 | 3,716 | 1,490 |
| `hair_twin_braids` | `hair_twin_braids_1` | 18,940 | 5,653 | 2,192 |

- **The bob**: straight hair from the crown down all round the head, cut
  level at the chin (above the collar, so it is rigid on the head, as the
  short styles), with a straight fringe over the forehead that ends above
  the brows.
- **Long and straight, long and wavy**: the busts' "to the shoulders" came
  of the cut, which stopped there. Both are parted in the middle and fall
  down the back to below the shoulder blades, with locks over both
  shoulders onto the chest. The straight hair is sleek and tucked behind
  the ears, so an elf's long ears show (Elowen's sheet names it); the wavy
  hair falls over the ears in loose waves.
- **The long braid** hangs down the middle of the back, the hair swept back
  from the face and gathered at the nape. The bust's braid lay over one
  shoulder, which is the side braid (#203, approved): a second braid over a
  shoulder would have been nearly the same style, so this one is the braid
  down the back instead. No two of the five were near enough to merge.
- **The twin braids**: parted in the middle, front and back, each half
  combed over the top of the ear into a braid that hangs in front of the
  shoulder, tied near its end; a few fine hairs slipped out in front of
  the ears. The bust's metal rings are ties in the hair's colour, as every
  tie is (the strand material takes one colour).
- **What the tool gained** (a field of the data file, not a case for one
  style; the defaults leave every style before it as it was, file for
  file): a braid's `"mirror"` makes it again on the other side, its
  path's mirror image, as a layer's does: the twin braids are one braid in
  the data. The rest needed nothing new: the long, settled hair over the
  shoulders and the braid are #203's and #213's.
- **Weights and shapes** are the hair's: the bob lies above the collar,
  nearly all of it above the chin; the others hang past the collar, so the
  head takes the hair on it along and the hair below the collar stays
  with the chest as the head turns.
- **What the tests hold them to** (`tests/assets/test_braided_hair.gd`; the old
  ids in `tests/test_character_hair.gd`; the tool in `tests/assets/test_build_hair.gd`,
  the mirrored braid too): soft, in strands, riding the joints, their
  levels within the budget; the old ids name them, and none of the 25
  hairstyle ids the creator offered before #203 names a bust cut any more;
  head pieces hide them; above the chin they stay on the head as it turns,
  as the body walks and as the legs' length moves it, and below the collar
  the hanging hair stays with the chest; they follow the head size slider
  and stay out of the cranium at either end of it; on the three presets,
  standing, with the head turned and walking, within the long styles'
  limits inside the body and in every chest piece (measured at LOD0: at
  most 0.19% inside the body, the straight hair on the elf with the head
  turned; 2.92% in the iron breastplate, the twin braids on the dwarf with
  the head turned), and on the breastplate's collar, not under it (at
  most 0.70%, the twin braids on the dwarf, standing; limit 1.5%); the bob
  ends between the chin and the collar with a fringe over the forehead;
  the others hang at least 15 cm past the collar: the long braid down the
  middle of the back, the twin braids in front of either shoulder, alike,
  and the straight and the wavy hair down the back and over both
  shoulders. Elowen wears the new straight hair, which stays out of her
  head and body with her long ears.
- **The rigid fit** stayed in `HairStyle` and `CharacterHair`, unused,
  until #228 removed it (see "One format" in [Hair and beards](hair.md)).

## The look fixed (#226)

After the owner's review of the procedural hairstyles (#223), what was left
of their look was fixed, in the tool where the cause was shared and in a
style's data where it was its own. The styles it changed (the top bun, both
topknots, the half-up knot, the high ponytail, the bob, the straight and the
wavy long hair, the crest, the springy curls and the tousled crop) are
`draft` until the owner has seen them; every other style and the beards
build byte for byte as before and stay as they were.

- **Buns wound as a rope** (the tool: a bun's `"rope"`, [radius cm, twists
  per turn], now required). A bun's clumps each wound round the mass side
  by side and read as coils stacked up it. They are now the strands of one
  rope, twisted once a turn and wound up the mass from its foot into its
  top, where it tucks in (`hair_clumps.BUN_TOP`); the hair runs across the
  rope. The knots wind one and a half turns and are a little larger (the
  topknots 3.0 by 5.4 cm, the half-up knot 2.6 by 4.6).
- **The high ponytail's speck** under its tie, seen from the side, was the
  sky through a seam between the hair combed up from the sides and from the
  back; the back's first lock now runs on over the side's last.
- **The bob's swirl at the crown** was its whorl, at the back of the crown,
  with the back and side hair rooted below it: the hair now springs from
  the crown and falls from there, the fringe from higher up.
- **The long hair's parting** showed skin where it met the forehead: the
  hairline comes down a little there (at the parting, to 17 degrees up the
  head on the straight hair and 15 on the wavy, from 22).
- **The crest's band** along the base of its strip was the head seen
  between the strip's clumps where they leave the scalp, each thin over its
  first 1.5 cm: the clumps now thicken within 0.4 cm, and the side locks
  are rooted further out, nearer the strip's edges.
- **The springy curls' cap** showed, light, between the curls on blond
  hair: the curls are wider (as wide as the budget allows: 23,998
  triangles at LOD0) and roll over a whole turn, and the cap is finer and
  darker.
- **The tousled fringe** read as even locks of a length: its locks now
  differ more in length, spread and how they end.
- **The stubble shimmered** in motion (the buzz cut, the crest's sides, the
  shaved topknot's): far off, a dot under a pixel was in some frames and
  not in others, so turning the head, the stubble twinkled. Where a dot's
  cell is under `dot_far` of a pixel, the strand shader now draws 2 by 2
  pixels at a time as the share of the skin the dots cover, a little more
  (`dot_far_cover`: each dot is a few hairs that stand off the skin), steady
  from frame to frame (the engine's alpha-antialiasing edge, which makes an
  even alpha all or nothing, is undone over the block). The shaved
  topknot's stubble on dark hair already read as stubble at overview size
  since #222's dots.
- Not #223's sag: the crest's band and the curls' cap were each their own
  cause, and lay well off the skin.

## Procedural beards

Since #205 the beards are made by the same tool as the hair, each from its
data file in `tools/blender/hair/` (`"kind": "beard"`), without a bust or a
GPU: the goatee, the handlebar moustache, the boxed beard, the short boxed
beard (new: its bust could not be cut, #170, #174), the forked, full, spade
and braided beards and the long wild beard. The owner approved them on
2026-12-21 (#223); #225 rebuilt every one with the fixes below, and the
owner approved them again as rebuilt on 2026-12-21 (#229). #230
rebuilt all nine for its collar fix and set them to `draft`; the owner
had already approved them, so they are `approved` again (#235). The tool's additions are
general, for the hair to come (#204) as much as the beards:

- **Their own frame.** A beard's angles and points are taken from
  `BEARD_CENTRE` (`hair_scalp.py`: in the middle of the jaw, at the
  mouth's height, 5 cm behind the lips), not the cranium's middle, where
  every point of the jaw lay nearly straight below. Rays from there would
  find the inside of the base body's mouth, so a beard sees only the outer
  skin of the face, the head and the neck (`OuterSkin`: the triangles a ray
  out from that point leaves from the outside, and of those the largest
  joined piece).
- **The area it grows on**, in place of the hairline: a `"top"` line (the
  cheeks and the sideburns, from the middle back to the ears) and a
  `"bottom"` line (under the chin and down the throat), each mirrored to
  the other side, and a `"mouth"` band left bare between them (its lower
  and upper edge at each azimuth). Its edge thins out strand by strand and
  wavers in height as well as along it (`"edge"`: `"fade"`, `"ragged"`),
  so the cheek line is soft and not a ruled edge. Since #218 a `"back"`
  line (`[elevation, azimuth]` points from the bottom up) gives the
  sideburns' back edge in front of the ear, which curves forward towards
  the cheekbone instead of running straight down, and `"edge"`'s
  `"soft"` thins the strands out over that many centimetres of skin in
  from where the cap ends, the same on every part of the face, where
  `"fade"`, in degrees, stretched over the cheek's slanted skin into
  2 to 3 cm teeth of strand tips. Since #225 the `"back"` line is a smooth
  curve through its points (drawn straight between them, it read as a
  ruled line), and `"soft_back"` thins the sideburn's back edge out over
  its own, longer distance.
- **The skin cap.** Under the clumps the outer skin itself is the cap
  (`hair_scalp.skin_cap`): its faces within the area, cut along the line,
  lifted off the skin and thinned out to the edge, so no skin shows
  through where the beard is dense. LOD0 splits the faces along the edge
  once more; LOD2 keeps a quarter of the faces (`"skin"` in
  `hair_clumps.LODS`). Since #225 it is drawn in dots where it thins out
  and a little further in (`hair_scalp.EDGE_DOTS`), as stubble is (#222),
  and its strands are finer and shorter than a scalp's (`BEARD_CAP`):
  cut by the cover, its strands ended in a comb of dark tips along the
  cheek, and at the scalp's grain the dots were dashes several
  millimetres long, still in one row. The clumps begin only where the cap
  is solid (`EDGE_CLUMPS`).
- **Weights.** A beard is weighted as the hair is, from lower down: down
  to under the chin (1.56 m on the neutral body) it follows the head bone
  alone, so the face part is rigid on the head; from there to 1.48 m it
  eases onto the neck bone (`neck_01`), which turns half as far as the
  head, and from there to the chest (1.32 m) onto the skin nearest it, by
  that skin's neck, spine and collarbone weights. At first a beard
  followed the skin nearest it all the way down (the head's weight too,
  smoothed, as the bust cuts did): with the head turned, a long beard
  folded where the chin's weight met the chest's, and the braids bent at a
  right angle. In #205 it went from the head straight to the chest
  (1.40 m): it bent, but its lower half swung sideways and the braids far
  out. Through the neck (#218) the lower beard follows the chin round
  with half the swing, the tip staying on the chest. Each vertex is
  weighted, and shaped, as the point on its clump's line before the clump
  waved and curled would be (`hair_clumps.Clump.anchors()`), so a curl
  moves as one rather than each of its turns as the skin nearest it. Its
  shapes and its riding the joints are the hair's (#215), so it follows
  the jaw, chin and mouth sliders, and the neck and chest under a long
  beard. Since #225 a braid hangs (`hair_clumps.hanging()`): where it
  would go onto the body it stays on the neck bone (all of it down to
  half its length, 60% at its end), so with the head turned it follows
  the chin round (its ends by half as far as the chin, where they moved a
  quarter as far) instead of swinging out diagonally from the chin to
  the chest; following the head all the way, it passed through the
  breastplate. And under a body shape a beard's hair slides along the
  skin with its root (`hair_body.transfer_shapes()`, `roots`), pushed out
  only by the skin under it: on the dwarf's short neck a long beard was
  squashed up from the chin to the chest, as the skin nearest it moved,
  and now hangs from the chin. Since #230 a beard follows the head alone
  down to the mouth (1.60 m), not the chin, and eases onto the neck bone
  by 1.52 m and onto the skin nearest it by 1.40 m (`BEARD_HEAD_DOWN_TO`,
  `BEARD_NECK_FROM`, `BEARD_BODY_FROM`); to the side it goes onto the
  skin as much higher as the jaw line is there than under the chin (the
  lowest skin the head carries, which rises from 1.55 m at the chin to
  1.63 m towards the ears; `build_hair.jaw_line()`). Above the mouth
  every vertex stays on the head (a moustache's curled ends too), and so
  does the hair within 2 cm of the skin the head carries, as that skin
  does (`BEARD_FACE_FROM`, `BEARD_HUG`), so the chin doesn't turn out
  through it. Rigid on the head down to the chin, the side of a long
  beard under the jaw swung out over the collar as the head turned and
  dipped behind a chest piece's collar on the dwarf, whose chin nearly
  sits on it.
- **The ids they replaced**: each names the bust cut it replaces
  (`"replaces"`), so a save, an NPC sheet or the creator naming
  `beard_goatee_4`, `beard_handlebar_moustache_3`, `beard_boxed_short_3`
  (now the boxed beard), `beard_forked_1`, `beard_full_round_2`,
  `beard_spade_4`, `beard_twin_braided_2` or `beard_wild_long_2` wears the
  new one, saved under its own id. Brannoc wears the braided beard.
  Their bust cuts are gone from `assets/hair/`.
- **Triangles** (within the hair's budget):

  | Triangles | LOD0 | LOD1 | LOD2 |
  |---|---|---|---|
  | `beard_goatee` | 4,027 | 1,185 | 406 |
  | `beard_handlebar_moustache` | 2,308 | 622 | 177 |
  | `beard_boxed_short` | 6,474 | 2,212 | 775 |
  | `beard_boxed` | 7,844 | 2,514 | 702 |
  | `beard_full` | 8,752 | 2,742 | 740 |
  | `beard_spade` | 9,166 | 2,916 | 786 |
  | `beard_forked` | 9,863 | 3,058 | 831 |
  | `beard_braided` | 14,247 | 4,558 | 1,706 |
  | `beard_wild_long` | 15,735 | 4,679 | 1,203 |

- **What the tests hold them to** (`tests/assets/test_beards.gd`, as the game
  wears them; `tests/assets/test_build_hair.gd`, the tool; the old ids and
  wearing one in `tests/test_character_hair.gd`): the moustache covers
  the middle of the upper lip and reaches up to the base of the nose and
  no higher than its tip; no beard lies over the nose; the long wild
  beard hangs well down the chest, and below the neck no beard reaches out
  past the chest; each follows the jaw, chin and mouth sliders, and above
  the mouth it stays on the head as it turns; the long beard lies on the
  breastplate, not under it, standing and walking
  (`tests/assets/test_beards.gd`). On the three
  presets, standing and at two points of the walk, at LOD0 at most 2% of a
  beard's vertices lie more than 3 mm under the skin (measured: 0.1% since
  #230; 0.8%, 1.2% in #205), and at most 2% have a chest piece in front of
  them within 10 cm (measured: 0.8% since #230; 0.6%, 1.1% in #205). Seen from the front is how a beard is held to lie on a piece: the
  hair's measure (a piece within 3 cm out along the skin's normal) counted
  a beard lying on the collar as under it, as the skin under the chin
  faces the collar. With the head turned 45 degrees either way, the jaw
  swings out over the collar and a long beard bends from the chin to the
  chest, which keeps its tip: on the dwarf, whose neck is short, the side
  of the long wild beard dips behind the breastplate's collar a little
  (2.7% of it at LOD0, 3.7% at LOD1 and 5.2% at LOD2, limits 4%, 5% and
  6%, since #230; 9.1% at LOD0 in #225, limit 10%; 10% in #205, 8.7% in
  #218), and at most 0.4% of a beard lies in the body at LOD0 and LOD1
  (limit 1%; 1.4% in #225, 2.4% in #205, 0.9% in #218), 1.4% at LOD2
  (limit 2%). Since #225 the braided
  beard's braids' ends follow the chin round at least 0.4 as far as the
  chin (measured: 0.49 on the human, 0.57 on the dwarf; 0.58 and 0.64
  since #230), and on the dwarf
  at most 5% of the edges of a long beard's LOD0 below the neck are
  squashed or stretched by more than 1.4 times against its median
  (measured: 2.6% to 4.9%; 6.9% to 18.7% before).
- **The known defects fixed** (#218), in the tool where they were
  general, in a beard's data where they were its own:
  - *The cheek edge*, a jagged comb of dark strand tips, worst on dark
    hair (tool): the skin cap thins out by distance on the skin
    (`"soft"`), and a clump rooted near the edge starts as thinly as the
    cap there (`hair_scalp.edge_cover()`), until 3 cm along it; in the
    data, the cheek clumps' strands begin over 1 cm, not 2.5 cm, and the
    edge wavers more (`"ragged"` 4).
  - *The sideburns' straight back edge* (tool and data): the `"back"`
    line, the same on the seven beards that have sideburns, and their
    outer cheek guides moved back to it.
  - *The head turned* (tool): the neck bone between the head and the
    chest, and the curls weighted and shaped as one (see "Weights").
  - *The dwarf's tangled long wild beard*: the curls moving as one (tool),
    and less twist, jitter and curl, and a narrower outer cheek (data).
  - *The weak fork, the wide goatee, the braids' gap, the full beard's
    flare at the jaw* (data): the forked beard's prongs part higher and
    spread wider; the goatee's area and clumps are narrower and lie
    closer; the braids start inside the beard mass, which comes down into
    them; the full beard's cheek clumps lie closer to the jaw.
  - *Skin at the mouth corners* (data): the bare mouth band ends 1.5
    degrees nearer the middle and narrows at the corners.
- **The renders**: `tools/render_hair.gd --sheet beards` draws each beard
  on the three presets, from the front, three-quarter and side, with the
  head turned, and from the player camera's distance: bare-chested without hair, and in the iron
  breastplate with a hairstyle (`--hair ID`, the receding long hair by
  default), so hair and beard are seen as one material.
