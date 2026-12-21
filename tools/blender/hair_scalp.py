"""The head a hairstyle is made on (docs/DESIGN.md, "Hair and beards"): its
angles, the scalp cap, the parts a style is built of before it is written, and
the painted strand texture every procedural style shares. hair_clumps.py
sculpts the clumps over the cap; build_hair.py writes the styles.

A style's data file, tools/blender/hair/<id>.json, gives its "id", its "name"
(what the character creator shows), its "kind" ("hair", the default, or
"beard"), any old ids it "replaces" (a save or a character that names one
wears this style; HairStyle reads them from the sidecar), and its "hairline":
[azimuth, elevation] points in degrees, seen from CENTRE, the middle of the
base body's cranium: azimuth 0 is the face's front, 90 the character's left
(+x), 180 the back; elevation 0 is level, 90 the crown. One side is enough;
the other is its mirror image. The cap covers the scalp above the line. Its
strands run out from the "whorl" ([azimuth, elevation], at the back of the
crown unless the style says otherwise), and it ends softly (#202):

    "edge": {"fade": F, "ragged": R}    the cap thins out over F degrees about
                                        the line, which wanders R degrees

The cap itself may be shaped (#204; each field optional, the defaults give
the cap every style had before):

    "cap": {"lift": L,              it lies L cm off the scalp at the top
                                    (CAP_LIFT), easing down to its edge
            "subdivisions": [a, b, c],  how finely it follows the scalp at
                                    each level of detail (the LOD's own)
            "grain": [across, along],   how many times finer its strands
                                    run across the head and along them
            "cover": C,             the share of the strands that is there
            "tone": T,              how dark its occlusion is (1: as is)
            "dots": D}              drawn as short dots rather than strands
                                    (#222): stubble, a buzz cut

and a hairstyle may keep a second, shorter cap under its hair (shaved sides,
a crest's):

    "stubble": {"hairline": [...],  where the stubble grows: below the
                                    style's own hairline, down to this one
                "edge": {...},      its edge (the style's when left out)
                ... and a cap's fields}

A beard ("kind": "beard", #205) grows on the face, so its angles are seen
from BEARD_CENTRE instead, inside the jaw and level with the mouth: elevation 0
is the mouth's height, -90 straight down the neck. Its points on the skin lie
on the outer skin of the face, the head and the neck (Frame): from inside the
head a ray towards the chin would meet the inside of the mouth first. In place
of a "hairline" it gives its "area", where it grows, each line [azimuth,
elevation] points from azimuth 0 on, in order, one side only:

    "area": {"top": [...],      it grows below this line (under the nose,
                                across the cheek, up the sideburn)
             "bottom": [...],   and above this one (under the jaw, the neck)
             "mouth": [[azimuth, low, high], ...],
                                but not between low and high there (the lips;
                                optional)
             "back": [[elevation, azimuth], ...]}
                                and not behind this line (the sideburn's and
                                the jaw's back edge, from the bottom up, a
                                smooth curve through its points; optional,
                                #218, #225)

up to the azimuth where the shorter of the two lines ends, unless it has a
"back". Its cap lies on the skin there (skin_cap()), and its strands run out
from the "whorl" (straight up, BEARD_WHORL, unless it says otherwise): down
the chin and the cheeks, finer and shorter than a scalp's (BEARD_CAP; its
"cap" may give another "grain" or "cover"). Its "edge" is a hairline's, and
may say how far (cm, on the skin) its strands thin out over, in from where it
ends (#218; in place of the fade's degrees, which only move where it ends),
and how far at its back edge, the sideburn's (#225; "soft" unless given):

    "edge": {"fade": F, "ragged": R, "soft": S, "soft_back": B}

Where it thins out, and a little further in (EDGE_DOTS), the cap is drawn in
dots, as stubble is (#225): its strands, cut by the cover, ended in a comb of
dark tips along the cheek. A clump's strands thin out with it, near their
root, at its top and its back, from where the cap is solid (edge_cover(),
EDGE_CLUMPS): no clump's root shows past the cheek line, nor over the dots.

The rest of the file is hair_clumps.py's: its header describes the layers and
braids.

The vertex colour's red is occlusion painted into the hair (the roots, the
creases between the clumps), its green the cover: the share of the strands
that is there (1: solid), which scenes/characters/painterly_hair_strands.
gdshader cuts the surface by, strand by strand, along the strand texture's
alpha. Its blue repeats the red, except on a cap drawn in dots ("dots",
#222), where it is 0: the shader draws its strands there as short dots, each
there or not as the cover says, with the skin between them. Its alpha is 1:
no body zone (scenes/characters/painterly.gdshaderinc).
"""

import json
import math
import os
import sys

import bmesh
import bpy
import numpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_base_body as body_build  # noqa: E402
import hair_body  # noqa: E402

STYLES_DIR = os.path.join(HERE, "hair")
KINDS = ("hair", "beard")
# The middle of the neutral body's cranium (metres; Blender's axes, -y the
# front), which every ray and every data file's angles start from.
CENTRE = numpy.array([0.0, -0.05, 1.72])
# A beard's (#205): inside the jaw, level with the mouth. It grows on the
# outer skin of BEARD_ZONES (OuterSkin). Its strands run out from
# BEARD_WHORL.
BEARD_CENTRE = numpy.array([0.0, -0.05, 1.60])
BEARD_ZONES = ("face", "head", "neck")
OUTER_REACH = 0.2
BEARD_WHORL = (0.0, 90.0)
# How far (degrees) outside a beard's area its skin cap starts from, before
# it is cut along the area's edge.
SKIN_MARGIN = 15.0
STRANDS = "strands"
# The cap stands this far off the skin (metres), less over CAP_EDGE
# (degrees) at the hairline, where it ends CAP_EDGE_LIFT off it.
CAP_LIFT = 0.003
CAP_EDGE = 12.0
CAP_EDGE_LIFT = 0.001
CAP_SUBDIVISIONS = 5
# The cap's faces are flat, and where the skull is not convex (behind the
# ear) a wide face sagged under the skin between its corners, which showed
# through a gap between the clumps (#222, #223). Wherever the middle of a
# face where the cap is solid lies less than CAP_CLEAR (metres) off the skin,
# the cap is made finer there, up to CAP_CLEAR_ROUNDS times (at the levels of
# detail that ask for it: hair_clumps.LODS).
CAP_CLEAR = 0.0005
CAP_CLEAR_ROUNDS = 4
# The cap's strands run out from here unless the style has a "whorl", and the
# strand texture goes round it this often.
WHORL = (180.0, 62.0)
CAP_TURNS = 7
EDGE = {"fade": 9.0, "ragged": 3.5, "soft": None, "soft_back": None}
# The strand texture: its side (pixels), and how much hair (metres) one
# repeat of it covers across and along the strands.
TEXTURE_SIZE = 1024
TEXTURE_ACROSS = 0.16
TEXTURE_ALONG = 0.32
# A style's "cap" and its "stubble" (#204): how the cap is made where it is
# the hair itself rather than what lies under the clumps. "lift" (cm off the
# skin; CAP_LIFT unless given), "subdivisions" (the icosphere's, at each level of detail; the
# LOD's own unless given), "grain" ([across, along]: how many times finer
# its strands are, and how many times shorter), "cover" (the share of its
# strands that is there), "tone" (how light it is painted) and "dots" (#222:
# whether its strands are short dots, so that skin shows between them, as
# stubble, rather than strands, which a thinner cover cuts into stripes).
CAP = {"lift": None, "subdivisions": None, "grain": [1, 1], "cover": 1.0, "tone": 1.0, "dots": False}
STUBBLE = dict(CAP, hairline=None, edge=None)
# A beard's skin cap (#225) has finer, shorter strands than a scalp's: its
# edge is drawn in dots (EDGE_DOTS), which at the scalp's grain were dashes
# several millimetres long, one row of them across the edge, still a comb.
BEARD_CAP = dict(CAP, grain=[1.5, 3])
# How far (degrees) the stubble reaches in under the hair's own cap, past
# where that is solid.
STUBBLE_UNDER = 4.0
# How finely (metres) from_edge() samples an edge, and how far from
# BEARD_CENTRE (metres) edge_cover() takes a beard's top and back edges to lie.
EDGE_STEP = 0.0005
EDGE_RADIUS = 0.08
# A beard's cap is drawn in dots (#225), as stubble is, where it thins out
# and on in for this many times its edge's "soft": its strands, cut by the
# cover, ended in a comb of dark tips along the cheek. The dots reach past
# where it is solid, as the vertex colour that says so is blended across a
# face.
EDGE_DOTS = 1.6
# A beard's clumps begin to show (edge_cover()) this many times its edge's
# "soft" in from where its cap ends, where the cap is solid (#225): begun
# where the cap's dots are, their strands showed as a comb over them.
EDGE_CLUMPS = 1.0
# How finely behind() draws a beard's "back" line.
BACK_SAMPLES = 200


def fail(message):
    sys.exit(f"hair_scalp.py: {message}")


def style_path(style_id):
    return os.path.join(STYLES_DIR, f"{style_id}.json")


def style_ids():
    return sorted(name[:-5] for name in os.listdir(STYLES_DIR) if name.endswith(".json"))


def load_style(path):
    """The style at [path], or an exit naming what is wrong with it."""
    with open(path) as f:
        style = json.load(f)
    for field in ("id", "name"):
        if not isinstance(style.get(field), str) or not style[field]:
            fail(f"{path} needs a \"{field}\"")
    if style["id"] != os.path.basename(path)[:-len(".json")]:
        fail(f"{path}: its \"id\" is \"{style['id']}\", not its file's name")
    if style.get("kind", "hair") not in KINDS:
        fail(f"{path}: a \"kind\" is one of {', '.join(KINDS)}")
    replaces = style.get("replaces", [])
    if not isinstance(replaces, list) or not all(isinstance(old, str) and old for old in replaces):
        fail(f"{path}: \"replaces\" is a list of the old ids it takes the place of")
    if style.get("kind", "hair") == "beard":
        area = style.get("area")
        if not isinstance(area, dict) or set(area) - {"top", "bottom", "mouth", "back", "_comment"} \
                or not all(line_ok(area.get(name), 2) for name in ("top", "bottom")) \
                or ("mouth" in area and not line_ok(area["mouth"], 3)) \
                or ("back" in area and not rising(area["back"])):
            fail(f"{path}: a beard's \"area\" has a \"top\" and a \"bottom\", [azimuth, elevation] points from "
                 "azimuth 0 on, in order, and may have a \"mouth\", [azimuth, low, high] points, and a \"back\", "
                 "[elevation, azimuth] points from the bottom up")
    else:
        line = style.get("hairline")
        if not line_ok(line, 2) or line[-1][0] != 180:
            fail(f"{path}: a \"hairline\" is [azimuth, elevation] points from azimuth 0 to 180, in order")
    unknown = set(style.get("edge", {})) - set(EDGE)
    if unknown:
        fail(f"{path}: an \"edge\" has no {', '.join(sorted(unknown))}")
    for name, fields in (("cap", CAP), ("stubble", STUBBLE)):
        unknown = set(style.get(name, {})) - set(fields) - {"_comment"}
        if unknown:
            fail(f"{path}: a \"{name}\" has no {', '.join(sorted(unknown))}")
    if "stubble" in style:
        stubble = style["stubble"]
        if style.get("kind", "hair") != "hair" or not line_ok(stubble.get("hairline"), 2) \
                or stubble["hairline"][-1][0] != 180:
            fail(f"{path}: a \"stubble\" is a hairstyle's, and has a \"hairline\" from azimuth 0 to 180")
        unknown = set(stubble.get("edge") or {}) - set(EDGE)
        if unknown:
            fail(f"{path}: the stubble's \"edge\" has no {', '.join(sorted(unknown))}")
    return style


def rising(line):
    """Whether [line] is [elevation, azimuth] points from the bottom up."""
    return isinstance(line, list) and len(line) >= 2 and all(isinstance(p, list) and len(p) == 2 for p in line) \
        and all(a[0] < b[0] for a, b in zip(line, line[1:]))


def line_ok(line, size):
    """Whether [line] is points of [size] numbers from azimuth 0 on, in
    order."""
    return isinstance(line, list) and len(line) >= 2 and all(isinstance(p, list) and len(p) == size for p in line) \
        and line[0][0] == 0 and all(a[0] < b[0] for a, b in zip(line, line[1:]))


# --- The head ------------------------------------------------------------------


class Frame:
    """Where a style's angles are seen from (its "centre", metres) and the
    skin its points on the head lie on (its "tree", a BVH; its "skin", an
    OuterSkin for a beard)."""

    def __init__(self, centre, tree, skin=None):
        self.centre = numpy.asarray(centre, dtype=float)
        self.tree = tree
        self.skin = skin


def frame_of(style, body):
    """[style]'s Frame on [body]: a hairstyle's is the cranium's middle and
    the whole skin, a beard's BEARD_CENTRE and the outer skin of
    BEARD_ZONES."""
    if style.get("kind", "hair") == "beard":
        skin = OuterSkin(body, BEARD_ZONES, BEARD_CENTRE)
        return Frame(BEARD_CENTRE, skin.tree, skin)
    return Frame(CENTRE, body.tree)


class OuterSkin:
    """The [body]'s outer skin in [zones]: the triangles of the largest
    piece of it whose corners, looking away from [centre], do not see the
    body's skin from inside within OUTER_REACH (the base body has the inside
    of a mouth). Holds the body's vertices ("co") and a BVH of the
    triangles ("tree")."""

    def __init__(self, body, zones, centre):
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        self.co = body.co
        triangles = body.triangles(zones)
        outer = numpy.zeros(len(self.co), dtype=bool)
        for i in numpy.unique(triangles):
            away = self.co[i] - centre
            away /= max(numpy.linalg.norm(away), 1e-9)
            hit, normal, _, _ = body.tree.ray_cast(Vector(self.co[i] + away * 0.0005), Vector(away), OUTER_REACH)
            outer[i] = hit is None or numpy.dot(normal, away) < 0
        self.triangles = largest_piece(triangles[outer[triangles].all(axis=1)])
        self.tree = BVHTree.FromPolygons([tuple(p) for p in self.co], [tuple(t) for t in self.triangles])


def largest_piece(triangles):
    """The [triangles] (n, 3) of their largest piece joined by shared
    corners."""
    parent = {}

    def root(i):
        while parent.setdefault(i, i) != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a, b, c in triangles:
        for other in (b, c):
            parent[root(other)] = root(a)
    pieces = numpy.array([root(t[0]) for t in triangles])
    values, counts = numpy.unique(pieces, return_counts=True)
    return triangles[pieces == values[numpy.argmax(counts)]]


def direction(azimuth, elevation):
    """The unit vector from CENTRE at [azimuth] and [elevation] (degrees)."""
    a, e = math.radians(azimuth), math.radians(elevation)
    return numpy.array([math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)])


def angles(directions):
    """The azimuths (-180..180) and elevations of [directions] (n, 3)."""
    unit = directions / numpy.linalg.norm(directions, axis=1, keepdims=True)
    return (numpy.degrees(numpy.arctan2(unit[:, 0], -unit[:, 1])),
            numpy.degrees(numpy.arcsin(numpy.clip(unit[:, 2], -1.0, 1.0))))


def skin_radius(frame, directions):
    """How far the skin lies from the centre of [frame] (a Frame) in each of
    [directions]: the first of its skin met from inside the head, so the
    ears don't count."""
    from mathutils import Vector
    out = numpy.full(len(directions), numpy.nan)
    centre = Vector(frame.centre)
    for i, towards in enumerate(directions):
        hit = frame.tree.ray_cast(centre, Vector(towards), 0.3)
        if hit[0] is not None:
            out[i] = hit[3]
    return out


def above_hairline(style, directions):
    """How far (degrees) each of [directions] lies above the hairline."""
    azimuth, elevation = angles(directions)
    line = numpy.array(style["hairline"], dtype=float)
    return elevation - numpy.interp(numpy.abs(azimuth), line[:, 0], line[:, 1])


def ragged(style, directions):
    """How far (degrees) the hairline wanders at each of [directions]: a few
    waves round the head, the same every time for a style's "seed". A
    beard's edge is short and runs up and down as much as across, so it
    wanders in finer waves, both round the head and up it (#205): an edge
    that runs up the face (a sideburn's) would otherwise be straight."""
    rng = numpy.random.default_rng(style.get("seed", 0) + 1)
    azimuth, elevation = (numpy.radians(a) for a in angles(directions))
    out = numpy.zeros(len(directions))
    if style.get("kind", "hair") == "beard":
        for waves, share in ((13, 0.2), (29, 0.15), (61, 0.15)):
            out += share * numpy.sin(waves * azimuth + rng.uniform(0, 2 * math.pi))
            out += share * numpy.sin(waves * elevation + rng.uniform(0, 2 * math.pi))
    else:
        for waves, share in ((5, 0.35), (11, 0.35), (23, 0.3)):
            out += share * numpy.sin(waves * azimuth + rng.uniform(0, 2 * math.pi))
    return out * dict(EDGE, **style.get("edge", {}))["ragged"]


def cap_of(style, name="cap"):
    """[style]'s "cap" or "stubble" ([name]), its fields filled in from CAP
    or STUBBLE."""
    return dict(CAP if name == "cap" else STUBBLE, **style.get(name, {}))


def scalp_cap(style, body, covered=None, occlusion=0.62, soft=False, subdivisions=CAP_SUBDIVISIONS, refine=0,
              spec=None, clear=None):
    """The scalp cap: the cranium's own surface above the hairline, off the
    skin by its [spec]'s lift (cap_of(); CAP_LIFT unless given), as a Piece of
    the strand material. Its strands run out from the whorl, as fine and as
    short as its grain. [covered] (a function of directions, positive where
    there is hair) trims it further; [occlusion] is how light it is painted.
    A [soft] cap thins out along the hairline, for a shader that knows the
    cover. Along the hairline its faces are split [refine] times more
    (#213): the cover is drawn between the vertices, and on the cap's wide
    faces the line it thins out along showed as steps. With [clear]
    (metres), where the middle of a face where the cap is solid would lie
    less than that off the skin, its edges are split too (#223), up to
    CAP_CLEAR_ROUNDS times."""
    spec = spec or CAP
    fade = dict(EDGE, **style.get("edge", {}))["fade"] if soft else 0.0
    top = CAP_LIFT if spec["lift"] is None else spec["lift"] / 100

    def above(directions):
        wander = ragged(style, directions) if soft else 0.0
        return above_hairline(style, directions) + wander + fade / 2

    def place(towards):
        """Where the cap's vertices in [towards] (unit directions from
        CENTRE) lie, and how far (degrees) inside its edge each is."""
        value = above(towards)
        if covered is not None:
            value = numpy.minimum(value, covered(towards))
        radius = skin_radius(Frame(CENTRE, body.tree), towards)
        value = numpy.where(numpy.isnan(radius), -1.0, value)
        lift = CAP_EDGE_LIFT + (top - CAP_EDGE_LIFT) * numpy.clip(value / CAP_EDGE, 0.0, 1.0)
        return CENTRE + towards * (numpy.nan_to_num(radius, nan=0.1) + lift)[:, None], value

    work = bmesh.new()
    bmesh.ops.create_icosphere(work, subdivisions=subdivisions, radius=1.0)
    # A face's width (degrees) on the icosphere, the margin either side
    # of the line that is split.
    margin = 63.4 / 2 ** (subdivisions - 1)
    for _ in range(refine):
        work.verts.ensure_lookup_table()
        points = numpy.array([v.co[:] for v in work.verts])
        value = above(points / numpy.linalg.norm(points, axis=1, keepdims=True))
        near = sorted({edge.index for face in work.faces
                       if (value[[v.index for v in face.verts]] > -margin).any()
                       and (value[[v.index for v in face.verts]] < fade + margin).any()
                       for edge in face.edges})
        work.edges.ensure_lookup_table()
        bmesh.ops.subdivide_edges(work, edges=[work.edges[i] for i in near], cuts=1, use_grid_fill=True)
        for vertex in work.verts:
            vertex.co.normalize()
        margin /= 2
    bmesh.ops.triangulate(work, faces=work.faces[:])
    for _ in range(CAP_CLEAR_ROUNDS if clear else 0):
        work.verts.ensure_lookup_table()
        towards = numpy.array([v.co[:] for v in work.verts])
        placed, value = place(towards)
        # Where it is solid (cap_piece()'s cover) and the cut keeps it.
        solid = (value > 0) & (above(towards) >= fade)
        kept = [face for face in work.faces if solid[[v.index for v in face.verts]].all()]
        if not kept:
            break
        middles = numpy.array([placed[[v.index for v in face.verts]].mean(axis=0) for face in kept])
        depth = hair_body.signed_distance(body.tree, middles)[0]
        near = sorted({edge.index for face, lacks in zip(kept, depth < clear) if lacks for edge in face.edges})
        if not near:
            break
        work.edges.ensure_lookup_table()
        bmesh.ops.subdivide_edges(work, edges=[work.edges[i] for i in near], cuts=1, use_grid_fill=True)
        for vertex in work.verts:
            vertex.co.normalize()
        bmesh.ops.triangulate(work, faces=work.faces[:])
    mesh = bpy.data.meshes.new("cap")
    work.to_mesh(mesh)
    work.free()
    cap = bpy.data.objects.new("cap", mesh)
    bpy.context.scene.collection.objects.link(cap)
    placed, value = place(hair_body.coords(cap))
    body_build.set_coords(mesh, placed)
    hair_body.cut(cap, hair_body.split(cap, value))
    if not len(mesh.polygons):
        fail(f"{style['id']}: the cap is empty")
    return cap_piece(cap, CENTRE, style.get("whorl", WHORL), above, fade, occlusion, spec)


def stubble_cap(style, body, occlusion, subdivisions, refine=0, clear=None):
    """A style's "stubble" (#204): a second cap, below the hair's own, down
    to the stubble's hairline (shaved sides, a crest's), in its own lift,
    grain and cover (cap_of()). It reaches STUBBLE_UNDER degrees in under
    the hair's cap, past where that is solid, and no further."""
    stubble = cap_of(style, "stubble")
    own = dict(style, hairline=stubble["hairline"], edge=stubble["edge"] or style.get("edge", {}))
    fade = dict(EDGE, **style.get("edge", {}))["fade"]

    def under_hair(directions):
        return fade + STUBBLE_UNDER - (above_hairline(style, directions) + ragged(style, directions) + fade / 2)

    return scalp_cap(own, body, under_hair, occlusion * stubble["tone"], True, subdivisions, refine, stubble, clear)


def cap_piece(cap, centre, whorl, above, fade, occlusion, spec=None, cover=None, dots=None):
    """The cap object [cap] as a Piece: its strands run out from [whorl]
    ([azimuth, elevation] from [centre]), as fine and as short as [spec]'s
    grain, and as many as its cover (cap_of(); CAP unless given), and it
    thins out over [fade] degrees where [above] (a function of directions
    from [centre]) falls to 0, or as [cover] (per vertex) says. It is drawn
    in dots where its spec says, or where [dots] (per vertex) does."""
    spec = spec or CAP
    turns = int(round(CAP_TURNS * spec["grain"][0]))
    co = hair_body.coords(cap) - centre
    unit = co / numpy.linalg.norm(co, axis=1, keepdims=True)
    pole = direction(*whorl)
    side = numpy.cross(pole, [0.0, 0.0, 1.0] if abs(pole[2]) < 0.9 else [0.0, 1.0, 0.0])
    side /= numpy.linalg.norm(side)
    around = numpy.arctan2(unit @ numpy.cross(pole, side), unit @ side) / (2 * math.pi)
    out = numpy.arccos(numpy.clip(unit @ pole, -1.0, 1.0))
    uv = numpy.stack([around * turns, out * 0.1 / TEXTURE_ALONG * spec["grain"][1]], axis=1)
    if cover is None:
        cover = numpy.clip(above(unit) / fade, 0.0, 1.0) if fade else numpy.ones(len(co))
    piece = Piece.of(cap, uv, numpy.full(len(co), occlusion), STRANDS, cover * spec["cover"],
                     spec["dots"] if dots is None else dots)
    return piece.unwrapped(turns)


def in_area(style, directions):
    """How far (degrees) each of [directions] (from BEARD_CENTRE) lies inside
    a beard's "area": below its top, above its bottom, short of where they
    end and outside its mouth; negative outside."""
    area = style["area"]
    azimuth, elevation = angles(directions)
    side = numpy.abs(azimuth)
    top, bottom = (numpy.array(area[name], dtype=float) for name in ("top", "bottom"))
    value = numpy.minimum(numpy.interp(side, top[:, 0], top[:, 1]) - elevation,
                          elevation - numpy.interp(side, bottom[:, 0], bottom[:, 1]))
    value = numpy.minimum(value, behind(area, elevation) - side)
    if "mouth" in area:
        mouth = numpy.array(area["mouth"], dtype=float)
        outside = numpy.maximum(numpy.maximum(numpy.interp(side, mouth[:, 0], mouth[:, 1]) - elevation,
                                              elevation - numpy.interp(side, mouth[:, 0], mouth[:, 2])),
                                side - mouth[-1, 0])
        value = numpy.minimum(value, outside)
    return value


def behind(area, elevation):
    """The azimuth a beard's [area] ends at, at each of [elevations]: its
    "back" line, a smooth curve through its points (#225: drawn straight
    between them, the sideburn's back edge read as a ruled line), or where
    the shorter of its top and bottom ends."""
    if "back" in area:
        back = spline(area["back"], numpy.linspace(0.0, 1.0, BACK_SAMPLES))
        return numpy.interp(elevation, numpy.maximum.accumulate(back[:, 0]), back[:, 1])
    return min(area["top"][-1][0], area["bottom"][-1][0])


def spline(points, at):
    """The Catmull-Rom curve through [points] (n, k), at the
    parameters [at] (0..1)."""
    points = numpy.asarray(points, dtype=float)
    if points.ndim == 1:
        points = points[:, None]
    ends = numpy.concatenate([2 * points[:1] - points[1:2], points, 2 * points[-1:] - points[-2:-1]])
    where = numpy.clip(numpy.asarray(at), 0.0, 1.0) * (len(points) - 1)
    segment = numpy.minimum(where.astype(int), len(points) - 2)
    t = (where - segment)[:, None]
    a, b, c, d = (ends[segment + i] for i in range(4))
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3)


def edge_cover(style, directions):
    """How much of a beard's hair is there (0 to 1) at each of [directions]
    (from BEARD_CENTRE), as its area's top and back edges thin it out (#218):
    over its edge's "soft" ("soft_back" at its back edge; taken as degrees
    at EDGE_RADIUS), from EDGE_CLUMPS times that in from where its cap ends
    (#225). Its clumps' roots thin out with it: one that began at the cheek
    line showed past it as a comb of strand tips. All 1 without a "soft"."""
    edge = dict(EDGE, **style.get("edge", {}))
    if not edge["soft"]:
        return numpy.ones(len(directions))
    area = style["area"]
    azimuth, elevation = angles(directions)
    side = numpy.abs(azimuth)
    top = numpy.array(area["top"], dtype=float)
    wander = ragged(style, directions) + edge["fade"] / 2
    soft, back = (math.degrees(edge_soft(edge, at) / EDGE_RADIUS) for at in ("top", "back"))
    value = numpy.minimum((numpy.interp(side, top[:, 0], top[:, 1]) - elevation + wander) / soft,
                          (behind(area, elevation) - side + wander) / back)
    return numpy.clip(value - EDGE_CLUMPS, 0.0, 1.0)


def edge_soft(edge, part):
    """How far (metres) a beard's [edge] ("edge", filled in from EDGE)
    thins out over at [part] of its area ("top", "bottom", "mouth" or
    "back"): its "soft", or at the back its "soft_back" (#225), unless it
    has none."""
    if part == "back" and edge["soft_back"]:
        return edge["soft_back"] / 100
    return edge["soft"] / 100


def edge_part(style, directions):
    """Which edge of a beard's area lies nearest each of [directions] (from
    BEARD_CENTRE), in degrees: "top", "bottom", "back" or "mouth"."""
    area = style["area"]
    azimuth, elevation = angles(directions)
    side = numpy.abs(azimuth)
    top, bottom = (numpy.array(area[name], dtype=float) for name in ("top", "bottom"))
    parts = ["top", "bottom", "back"]
    values = [numpy.interp(side, top[:, 0], top[:, 1]) - elevation,
              elevation - numpy.interp(side, bottom[:, 0], bottom[:, 1]),
              behind(area, elevation) - side]
    if "mouth" in area:
        mouth = numpy.array(area["mouth"], dtype=float)
        parts.append("mouth")
        values.append(numpy.maximum(numpy.maximum(numpy.interp(side, mouth[:, 0], mouth[:, 1]) - elevation,
                                                  elevation - numpy.interp(side, mouth[:, 0], mouth[:, 2])),
                                    side - mouth[-1, 0]))
    nearest = numpy.argmin(numpy.abs(numpy.array(values)), axis=0)
    return numpy.array(parts)[nearest]


def skin_cap(style, frame, occlusion=0.62, keep=1.0, refine=0):
    """A beard's cap (#205): the outer skin of [frame] (a beard's Frame)
    within its "area", lifted off it as the scalp cap is off the scalp,
    thinning out along the area's edge, as a Piece of the strand material.
    [keep] is the share of the skin's faces it keeps (fewer for a lower
    level of detail); along the edge its faces are split [refine] times
    more."""
    edge = dict(EDGE, **style.get("edge", {}))
    fade = edge["fade"]

    def above(directions):
        return in_area(style, directions) + ragged(style, directions) + fade / 2

    def value_at(points):
        towards = points - frame.centre
        return above(towards / numpy.linalg.norm(towards, axis=1, keepdims=True))

    skin = frame.skin
    near = value_at(skin.co)[skin.triangles].max(axis=1) > -SKIN_MARGIN
    if not near.any():
        fail(f"{style['id']}: its area lies on no skin")
    used, faces = numpy.unique(skin.triangles[near], return_inverse=True)
    mesh = bpy.data.meshes.new("cap")
    mesh.from_pydata([tuple(p) for p in skin.co[used]], [], [tuple(f) for f in faces.reshape(-1, 3)])
    cap = bpy.data.objects.new("cap", mesh)
    bpy.context.scene.collection.objects.link(cap)
    if keep < 1.0:
        fewer = cap.modifiers.new("fewer", "DECIMATE")
        fewer.ratio = keep
        reduced = bpy.data.meshes.new_from_object(cap.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        cap.modifiers.remove(fewer)
        cap.data = reduced
        bpy.data.meshes.remove(mesh)
        mesh = reduced
    work = bmesh.new()
    work.from_mesh(mesh)
    # A face's width (degrees, seen from the centre at about 10 cm), the
    # margin either side of the line that is split.
    margin = math.degrees(numpy.mean([e.calc_length() for e in work.edges]) / 0.1)
    for _ in range(refine):
        work.verts.index_update()
        work.edges.index_update()
        value = value_at(numpy.array([v.co[:] for v in work.verts]))
        near = sorted({e.index for face in work.faces
                       if (value[[v.index for v in face.verts]] > -margin).any()
                       and (value[[v.index for v in face.verts]] < fade + margin).any()
                       for e in face.edges})
        work.edges.ensure_lookup_table()
        bmesh.ops.subdivide_edges(work, edges=[work.edges[i] for i in near], cuts=1, use_grid_fill=True)
        for vertex in work.verts:
            vertex.co = frame.tree.find_nearest(vertex.co)[0]
        margin /= 2
    bmesh.ops.triangulate(work, faces=work.faces[:])
    work.to_mesh(mesh)
    work.free()
    mesh.update()
    co = hair_body.coords(cap)
    value = value_at(co)
    normals = numpy.empty(len(co) * 3)
    mesh.vertices.foreach_get("normal", normals)
    lift = CAP_EDGE_LIFT + (CAP_LIFT - CAP_EDGE_LIFT) * numpy.clip(value / CAP_EDGE, 0.0, 1.0)
    body_build.set_coords(mesh, co + normals.reshape(-1, 3) * lift[:, None])
    hair_body.cut(cap, hair_body.split(cap, value))
    if not len(mesh.polygons):
        fail(f"{style['id']}: the cap is empty")
    cover = dots = None
    if edge["soft"]:
        def soft_at(points):
            towards = points - frame.centre
            parts = edge_part(style, towards / numpy.linalg.norm(towards, axis=1, keepdims=True))
            return numpy.array([edge_soft(edge, part) for part in parts])

        apart = from_edge(cap, soft_at, EDGE_DOTS)
        cover = numpy.clip(apart, 0.0, 1.0)
        dots = apart < EDGE_DOTS
    return cap_piece(cap, frame.centre, style.get("whorl", BEARD_WHORL), above, fade, occlusion,
                     dict(BEARD_CAP, **style.get("cap", {})), cover, dots)


def from_edge(obj, soft=None, reach=1.0):
    """How far (metres) each vertex of [obj] lies from its edge: the
    nearest point of its open border, sampled every EDGE_STEP. With [soft]
    (a function of the border's points: how far, metres, the hair thins
    out over there; #225), in shares of that instead: the least, over the
    border, of a point's distance over its soft, as far as [reach] (inf
    beyond)."""
    from mathutils.kdtree import KDTree
    co = hair_body.coords(obj)
    work = bmesh.new()
    work.from_mesh(obj.data)
    samples = []
    for edge in work.edges:
        if edge.is_boundary:
            a, b = (numpy.array(v.co[:]) for v in edge.verts)
            count = max(int(numpy.linalg.norm(b - a) / EDGE_STEP), 1)
            samples += list(a + (b - a) * numpy.linspace(0.0, 1.0, count + 1)[:, None])
    work.free()
    if not samples:
        return numpy.full(len(co), numpy.inf)
    tree = KDTree(len(samples))
    for i, point in enumerate(samples):
        tree.insert(point, i)
    tree.balance()
    if soft is None:
        return numpy.array([tree.find(point)[2] for point in co])
    softs = soft(numpy.array(samples))
    out = numpy.full(len(co), numpy.inf)
    for i, point in enumerate(co):
        found = tree.find_range(point, softs.max() * reach)
        if found:
            out[i] = min(distance / softs[index] for _, index, distance in found)
    return out


# --- Building the mesh ---------------------------------------------------------------


class Piece:
    """Part of a style before it is written: vertices, faces, per-vertex UVs,
    occlusion, normals and cover (solid unless given), its material's name,
    and each vertex's anchor (the vertex itself unless given): the point
    whose skin it moves with (build_hair.py, #218). A curl's vertices are
    anchored on the clump's line before it curled, so the curl moves as one
    instead of each of its turns with the skin nearest it. A piece in
    [dots] (#222) is drawn as short dots rather than strands: all of it
    (True), or the vertices where a per-vertex array says so (#225: a
    beard's soft edge).

    A vertex may also hang (#225: a beard's braid): it stays on the neck
    bone by that share ("hang", 0 unless set; hung()) where it would go
    onto the body (build_hair.hair_weights()). And it has a root (#225; its
    anchor unless set, hung()): where the hair it is part of grows, whose
    skin it slides along with under a body shape (hair_body.
    transfer_shapes())."""

    def __init__(self, vertices, faces, uv, occlusion, material, normals, cover=None, anchors=None, dots=False):
        self.vertices = numpy.asarray(vertices, dtype=float)
        self.faces = [tuple(int(i) for i in face) for face in faces]
        self.uv = numpy.asarray(uv, dtype=float)
        self.occlusion = numpy.asarray(occlusion, dtype=float)
        self.material = material
        self.normals = numpy.asarray(normals, dtype=float)
        self.cover = numpy.ones(len(self.vertices)) if cover is None else numpy.asarray(cover, dtype=float)
        self.anchors = self.vertices if anchors is None else numpy.asarray(anchors, dtype=float)
        self.dots = dots if isinstance(dots, bool) else numpy.asarray(dots, dtype=bool)
        self.hang = numpy.zeros(len(self.vertices))
        self.roots = self.anchors

    def hung(self, hang=None, roots=None):
        """This piece, its vertices hanging by the shares [hang] ((n,), or
        one share), and rooted at [roots] ((n, 3), or one point), each
        unless None."""
        if hang is not None:
            self.hang = numpy.broadcast_to(numpy.asarray(hang, dtype=float), (len(self.vertices),)).copy()
        if roots is not None:
            self.roots = numpy.broadcast_to(numpy.asarray(roots, dtype=float), self.vertices.shape).copy()
        return self

    @staticmethod
    def of(obj, uv, occlusion, material, cover=None, dots=False):
        """Takes [obj] out of the scene as a Piece."""
        normals = numpy.empty(len(obj.data.vertices) * 3)
        obj.data.vertices.foreach_get("normal", normals)
        piece = Piece(hair_body.coords(obj), [p.vertices[:] for p in obj.data.polygons], uv, occlusion, material,
                      normals.reshape(-1, 3), cover, dots=dots)
        bpy.data.objects.remove(obj)
        return piece

    def unwrapped(self, turns):
        """This piece with the faces that cross the seam of a u going round
        [turns] times on vertices of their own, a whole round further."""
        further, faces = {}, []
        for face in self.faces:
            u = self.uv[list(face), 0]
            if u.max() - u.min() > turns / 2:
                face = tuple(further.setdefault(i, len(self.vertices) + len(further)) if self.uv[i, 0] < 0 else i
                             for i in face)
            faces.append(face)
        index = numpy.array(list(range(len(self.vertices))) + list(further))
        uv = self.uv[index]
        uv[len(self.vertices):, 0] += turns
        dots = self.dots if isinstance(self.dots, bool) else self.dots[index]
        return Piece(self.vertices[index], faces, uv, self.occlusion[index], self.material, self.normals[index],
                     self.cover[index], self.anchors[index], dots).hung(self.hang[index], self.roots[index])


def build_object(name, parts):
    """One mesh object of the [parts], a material per material name."""
    vertices = numpy.concatenate([part.vertices for part in parts])
    faces, slots, uv, occlusion, blue, names = [], [], [], [], [], []
    start = 0
    for part in parts:
        if part.material not in names:
            names.append(part.material)
        faces += [tuple(i + start for i in face) for face in part.faces]
        slots += [names.index(part.material)] * len(part.faces)
        uv.append(part.uv)
        occlusion.append(part.occlusion)
        blue.append(numpy.where(part.dots, 0.0, part.occlusion))
        start += len(part.vertices)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in vertices], [], faces)
    for material in names:
        mesh.materials.append(bpy.data.materials.get(material) or bpy.data.materials.new(material))
    mesh.polygons.foreach_set("material_index", slots)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    loops = numpy.empty(len(mesh.loops), dtype=numpy.int64)
    mesh.loops.foreach_get("vertex_index", loops)
    mesh.uv_layers.new(name="UVMap").data.foreach_set(
        "uv", numpy.concatenate(uv)[loops].astype(numpy.float32).ravel())
    shades = numpy.concatenate(occlusion)[loops]
    colour = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    cover = numpy.concatenate([part.cover for part in parts])[loops]
    blues = numpy.concatenate(blue)[loops]
    colour.data.foreach_set("color", numpy.stack([shades, cover, blues, numpy.ones(len(loops))],
                                                 axis=1).astype(numpy.float32).ravel())
    mesh.color_attributes.active_color = colour
    mesh.update()
    mesh.normals_split_custom_set_from_vertices(
        [tuple(n) for n in numpy.concatenate([part.normals for part in parts])])
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


# --- The strand texture ------------------------------------------------------------


def strand_mask(rng, size):
    """Which strands go first as the cover falls: hair-fine streaks along v
    from 0 (the first to go) to 1 (the last), every level as common, tiling
    both ways."""
    mask = numpy.zeros((size, size))
    rows = numpy.arange(size) / size
    for wide, wander, share in ((10, 8, 0.8), (5, 5, 1.0), (2, 3, 0.7)):
        count = size // wide
        levels = rng.random(count)
        lean = wander * (numpy.sin(2 * math.pi * (rows + rng.random())) + 0.5 * numpy.sin(
            4 * math.pi * (rows + rng.random())))
        x = (numpy.arange(size)[None, :] + lean[:, None]) / size * count
        low = numpy.floor(x).astype(int)
        blend = x - low
        blend = blend * blend * (3 - 2 * blend)
        mask += share * (levels[low % count] * (1 - blend) + levels[(low + 1) % count] * blend)
    order = numpy.empty(size * size)
    order[numpy.argsort(mask, axis=None, kind="stable")] = numpy.linspace(0.0, 1.0, size * size)
    return order.reshape(size, size)


def strand_texture(path=None, seed=179):
    """Paints the strands every procedural style shares: long brush strokes
    along v, in greys, tiling both ways, with strand_mask() as its alpha.
    Writes it to [path], when given. Returns its mean linear luminance (the
    sidecar's "shade"), the same with or without [path]: the same seed always
    paints the same texture."""
    size = TEXTURE_SIZE
    rng = numpy.random.default_rng(seed)
    grey = numpy.full((size, size), 0.46)
    # Broad strokes first, finer and lighter ones over them.
    for count, width, length, spread, strength in (
            (160, (26, 60), (0.5, 1.0), 0.10, 0.7), (420, (9, 24), (0.3, 0.8), 0.15, 0.7),
            (620, (3, 8), (0.2, 0.6), 0.20, 0.6)):
        for _ in range(count):
            half = rng.uniform(*width) / 2
            rows = int(rng.uniform(*length) * size)
            top, left = rng.integers(size), rng.uniform(0, size)
            tone = 0.47 + rng.normal(0, spread)
            t = numpy.linspace(0.0, 1.0, rows)
            taper = numpy.sin(math.pi * numpy.clip(t, 0.0, 1.0)) ** 0.6
            middle = left + rng.uniform(-14, 14) * numpy.sin(math.pi * t) + rng.uniform(-8, 8) * t
            reach = int(half + 20)
            offsets = numpy.arange(-reach, reach + 1)
            columns = numpy.floor(middle)[:, None] + offsets
            apart = numpy.abs(columns - middle[:, None]) / numpy.maximum(half * taper, 0.6)[:, None]
            # A dry brush: the bristles leave streaks.
            bristle = 0.75 + 0.25 * rng.random(len(offsets))
            cover = numpy.clip((1.15 - apart) * 3.0, 0.0, 1.0) * strength * bristle * taper[:, None] ** 0.5
            y = (top + numpy.arange(rows))[:, None] % size
            x = columns.astype(numpy.int64) % size
            grey[y, x] = grey[y, x] * (1 - cover) + tone * cover
    grey = numpy.clip(grey, 0.12, 0.9)
    rgba = numpy.ones((size, size, 4), dtype=numpy.float32)
    rgba[..., :3] = grey[..., None]
    rgba[..., 3] = strand_mask(rng, size)
    if path is not None:
        body_build.write_png(path, rgba)
    return float(hair_body.srgb_to_linear(grey).mean())
