"""Cuts the hairstyles and beards out of the AI pipeline's mannequin busts and
fits them to the base body (docs/DESIGN.md, "Hair and beards").

    tools/blender/run.sh tools/blender/fit_hair.py [--only ID]... [--all] [--force] [--out DIR] [--review DIR]

Every style is listed in tools/blender/hair_styles.json, with the cleaned
model it comes from (assets/generated/<batch>/<model>.glb, an approved AI
pipeline asset; its LOD0). The hair_01 framing made each one on a bald,
pale mannequin bust (docs/ASSET_PIPELINE.md, "The hair_01 framing"), so
the bust has to be cut away first, and the hair (or beard) left fitted to
the base body's head. For each style:

1. Register: the template bust (hair_styles.json's "template", a buzz cut:
   the mannequin's own shape) is registered to the base body's cranium (a
   scale per axis and a move: the mannequin's head is narrower and taller
   than the base body's), and for a beard once more to its jaw and the
   front of its neck, where a beard is placed (the cranium's registration
   would squash it). The style's bust is registered to the template (a
   scale and a move fitted to the nearest REGISTER_KEEP of its points, so
   the hair standing off the bust counts for nothing; a beard that
   "covers_face" by the head around the beard only), and its neck and
   shoulders on their own (the image cuts every bust off differently).
2. Cut: each face of the bust is scored hair or bust by where it lies
   (the body zone it falls on, and how far it stands off the template's
   surface) and by its colour, against the bust's own colours: the bust
   is pale blue-grey, the hair warm grey (see segment()). Below a beard's
   face, where the bust's chest under the beard stands off the template's
   too, the colour counts the more the surer it tells the two apart, and
   must find the beard both as painted and with the light painted into
   the albedo taken out (unlit()). Then the scores are smoothed over the faces' neighbours, hair that
   doesn't reach the cranium (a beard: the face, unless it is surely
   beard) and small pieces are dropped, and small holes that aren't
   surely bust filled. The scores are spread to the vertices and the
   bust cut along the line where they cross 0, through the faces
   (split()), so the hairline and the cut edges are smooth rather than
   the faces' jagged edges. A hairstyle's cranium counts as hair unless
   the style says "bare" (a receding line, shaved sides), when its colour
   decides; as far as the colour can't tell (hair lying flat on the scalp
   painted the scalp's colour), the style's "hairline" does, if it gives
   one (behind_hairline()). A hairstyle stops at the shoulders and keeps
   nothing in front of the throat. A beard is only what lies in front of the ears, below
   the cheekbones and, below the face, within BEARD_HALF_WIDTH of the
   middle, so hair a beard's image grew on the head is dropped. A beard's
   body zone is the one of the template's surface under it: the busts'
   heads are large for their bodies, so their chests lie in front of the
   body's chin. A beard may give a "moustache": two heights (as the bust
   lies registered by the cranium) between which its moustache lies flat
   on the upper lip, no further off the template's face than the bust's
   own face is; between them the colour decides, as far as it is sure.
   Above them, within NOSE_HALF_WIDTH of the middle, lies the nose, which
   is never beard.
3. Fit: the hair is moved into the base body's space and pushed out of the
   neutral body to CLEARANCE above its skin (the ears may come through),
   spreading the push to the faces around so it bends rather than creases.
   A beard is also pushed clear of the thickest chest piece in
   assets/gear/ by CLEARANCE over the torso, so it lies on a breastplate
   rather than through it (it stands that far off a bare chest). Before
   that, a beard with a "moustache" is fitted to the body's upper lip
   (fit_moustache()): the busts' faces are not all where the template's
   is, and a moustache could land over the nose.
4. Write: a hairstyle is rigid: left in the neutral head's space, like a
   head piece; the game puts it on the head bone and scales and moves it
   by the head fit (CharacterGear.head_transform), so it follows the head
   size and the cranium. A beard is soft: skinned to the base body's rig
   with the body's skin weights (fit_gear.py's skin_to_body()), and given
   every body shape that moves it (transfer_shapes(): each vertex moves as
   the body's surface nearest it does), so it follows the jaw, chin and
   mouth sliders, and the chest under a long beard. Each style is written to assets/hair/
   (or --out DIR) as <id>.glb and its sidecar <id>.json:

       {"id", "name", "kind": "hair" or "beard", "fit": "rigid" or "soft",
        "mesh": "<id>.glb", "albedo": <the cleaned model's albedo, res://>,
        "shade": <the hair's mean linear luminance in it>,
        "bone": "head" (rigid), "shapes": <count> (soft),
        "source": "<batch>/<model>"}

   The game colours the hair with the character's hair colour: its albedo's
   light and dark, divided by "shade", times the colour
   (scenes/characters/painterly_hair.gdshader).

Without --only or --all, it fits the styles whose files are missing or
draft in tools/asset_manifest.json; it refuses to overwrite an approved
file without --force (tools/blender/asset_manifest.py). The cleaned busts
are never changed: a style is fitted again from them, as gear is from
assets/gear/src/, when the base body or this script changes. --review DIR
writes a render of each style's cut (the hair red on the grey bust) and of
it fitted on the base body, from the front, the side and the back, to check
by eye.
"""

import argparse
import json
import math
import os
import sys

import bmesh
import bpy
import numpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import asset_manifest  # noqa: E402
import build_base_body as body_build  # noqa: E402
import cleanup_generated as cleanup  # noqa: E402
import fit_gear  # noqa: E402

PROG = "fit_hair.py"
REPO = body_build.REPO
STYLES_JSON = os.path.join(HERE, "hair_styles.json")
GENERATED = os.path.join(REPO, "assets", "generated")
DEFAULT_OUT = os.path.join(REPO, "assets", "hair")
GEAR_DIR = os.path.join(REPO, "assets", "gear")
KINDS = {"hair": "rigid", "beard": "soft"}

# Registration (register_template(), register_bust()): points sampled on a
# surface, iterations, and the share of the nearest matches that count.
SAMPLES = 6000
ITERATIONS = 40
REGISTER_KEEP = 0.5
# The template's points below this share of its height don't count in a
# bust's registration: the images cut the busts off at different heights.
TEMPLATE_BELOW = 0.3
# The neck and shoulders are registered on their own: the template's points
# between these shares of its height. A face whose nearest template point
# (so registered) is below LOWER_SPLIT is measured against both.
LOWER_BOTTOM = 0.09
LOWER_TOP = 0.5
LOWER_SPLIT = 0.55
# Each axis's scale of that registration stays within these shares of the
# head's: where a beard or long hair covers the bust's chest, the fit would
# otherwise squash the chest flat to the matches it has left.
LOWER_SCALE = (0.8, 1.25)
# The template is registered to the body's cranium (and to its jaw, for a
# beard): the nearest POINTS_KEEP of the template's points to the body's
# vertices there, and the nearest BODY_KEEP of those vertices to the
# template. It starts from the top CRANIUM_TOP (metres) of each.
POINTS_KEEP = 0.5
BODY_KEEP = 0.9
CRANIUM_TOP = 0.06

# Segmentation (segment()). Colour samples per face; how far (metres, in
# the template's space) a face must stand off the template to count as
# standing off; the smoothing passes; the smallest hair piece kept and the
# largest hole filled (shares of the hair's, and the bust's, area).
FACE_SAMPLES = 16
NEAR = 0.006
FAR = 0.012
SMOOTHING = 4
SMALLEST_PIECE = 0.02
LARGEST_HOLE = 0.015
# A beard's piece that doesn't reach the face is kept if its faces' mean
# (smoothed) score is above this.
PIECE_SURE = 0.4
# A hole is filled only if its faces' mean (smoothed) score is above this.
HOLE_DOUBT = -0.5
# The cut runs through the faces where the vertices' scores cross 0: each
# face's score, given at least this much of its label's sign, is spread to
# its vertices, which are then smoothed this many passes (vertex_scores()).
LABEL_MARGIN = 0.05
VERTEX_SMOOTHING = 2
# The colours tell hair from bust only when the bust's and the hair's
# typical colours lie at least this far apart (sRGB, 0..1), and surely
# from COLOUR_SURE on.
COLOUR_SEPARATION = 0.035
COLOUR_SURE = 0.12
# A bare style's "hairline" (hair_styles.json) turns from bald to hair over
# this width (metres) across it.
HAIRLINE_WIDTH = 0.01
# A beard lies in front of this plane (the body's y, metres: just in front
# of the ears) and below this height (the cheekbones), and below the face
# no further to either side than this (the body's x, metres: braids hang
# beside the jaw; the bust's own shoulders, which stand off the
# template's too, lie further out).
BEARD_FRONT = -0.05
BEARD_TOP = 1.69
BEARD_HALF_WIDTH = 0.12
# A hairstyle keeps nothing in front of the neck: in front of this plane
# (the body's y, metres: about the middle of the neck) and no further to
# either side than this (the body's x: about the neck's half width).
THROAT_FRONT = -0.03
THROAT_HALF_WIDTH = 0.06
# How far (metres, in the template's space) a beard stands off the face,
# and off the neck and chest below it.
BEARD_NEAR = 0.007
BEARD_FAR = 0.02
# Between a beard's "moustache" heights (hair_styles.json), a face of the
# face is beard where its colour (about -1 the bust's, 1 the hair's) times
# MOUSTACHE_COLOUR, less MOUSTACHE_DOUBT, is above 0, as far as the colours
# are sure.
MOUSTACHE_COLOUR = 1.5
MOUSTACHE_DOUBT = 0.3
# Above a beard's "moustache", no further to either side of the middle than
# this (the base body's x, metres: about the nose's half width), the face is
# the nose, never beard (#176).
NOSE_HALF_WIDTH = 0.022
# Fitting a moustache (fit_moustache()): the neutral body's upper lip's top,
# just under the nose, and the bottom of its chin (heights, metres), and how
# far (metres) the front of a moustache's middle lies in front of the lip.
MOUSTACHE_TOP = 1.625
CHIN = 1.555
MOUSTACHE_DEPTH = 0.006

# Fitting (push_out()): how far above the skin the hair stays (metres), how
# far a push spreads (rings of neighbours) and how much of it each ring
# keeps, and how many rounds it may take.
CLEARANCE = 0.004
SPREAD_RINGS = 8
SPREAD_KEEP = 0.8
PUSH_ROUNDS = 6
# A chest piece is looked for this far (metres) along the body's normal
# above the skin under a beard.
GEAR_REACH = 0.04
# The body zones a hairstyle and a beard are kept clear of.
HAIR_CLEAR = ("head", "face", "neck", "torso", "shoulders", "upper_arms")
BEARD_CLEAR = ("head", "face", "ears", "neck", "torso", "shoulders", "upper_arms")
CHEST_ZONES = ("torso",)
# A beard's vertices may lie this far (metres) from the body.
BEARD_REACH = 0.25
# Smoothing passes over a beard's shape moves (transfer_shapes()).
SHAPE_SMOOTHING = 10

LUMINANCE = numpy.array([0.2126, 0.7152, 0.0722])


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--out", metavar="DIR", default=DEFAULT_OUT,
                        help="where to write the styles (default: %(default)s); elsewhere, the manifest is not read "
                             "and every style named, or every style, is fitted")
    parser.add_argument("--review", metavar="DIR", help="also write review renders of each style to DIR")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


def fail(message):
    sys.exit(f"{PROG}: {message}")


def load_styles():
    with open(STYLES_JSON) as f:
        data = json.load(f)
    seen = set()
    for style in data["styles"]:
        for field in ("id", "name", "kind", "source"):
            if not isinstance(style.get(field), str) or not style[field]:
                fail(f"a style in {STYLES_JSON} needs a \"{field}\"")
        if style["kind"] not in KINDS:
            fail(f"{style['id']}: unknown kind \"{style['kind']}\" (expected one of {', '.join(KINDS)})")
        if style["id"] in seen:
            fail(f"{style['id']} is listed twice")
        seen.add(style["id"])
        if "hairline" in style and not valid_hairline(style):
            fail(f"{style['id']}: a \"hairline\" is two [y, height] points, given by a \"bare\" hairstyle")
        if "moustache" in style and not valid_moustache(style):
            fail(f"{style['id']}: a \"moustache\" is two heights [bottom, top], bottom below top, given by a beard")
        if not os.path.exists(source_path(style["source"])):
            fail(f"{style['id']}: no cleaned model {source_path(style['source'])}")
    return data


def valid_hairline(style):
    line = style["hairline"]
    if style["kind"] != "hair" or not style.get("bare") or not isinstance(line, list) or len(line) != 2:
        return False
    if not all(isinstance(point, list) and len(point) == 2
               and all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in point) for point in line):
        return False
    return line[0] != line[1]


def valid_moustache(style):
    band = style["moustache"]
    if style["kind"] != "beard" or not isinstance(band, list) or len(band) != 2:
        return False
    if not all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in band):
        return False
    return band[0] < band[1]


def source_path(source, suffix=".glb"):
    return os.path.join(GENERATED, source + suffix)


# --- Geometry helpers ---------------------------------------------------------


def coords(obj):
    return body_build.coords(obj.data)


def bvh(obj):
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())


def nearest(tree, points):
    """For each of [points]: the nearest point on [tree]'s surface, its
    normal and its face, as (n, 3), (n, 3) and (n,) arrays."""
    from mathutils import Vector
    count = len(points)
    location, normal, face = numpy.zeros((count, 3)), numpy.zeros((count, 3)), numpy.zeros(count, dtype=numpy.int64)
    for i, point in enumerate(points):
        found, towards, index, _ = tree.find_nearest(Vector(point))
        location[i], normal[i], face[i] = found, towards, index
    return location, normal, face


def signed_distance(tree, points):
    location, normal, face = nearest(tree, points)
    return ((points - location) * normal).sum(axis=1), location, normal, face


def fit_scale(p, q, per_axis):
    """The scale (3,) and move that take the points [p] nearest to [q]."""
    pm, qm = p.mean(axis=0), q.mean(axis=0)
    p0, q0 = p - pm, q - qm
    if per_axis:
        scale = (p0 * q0).sum(axis=0) / numpy.maximum((p0 * p0).sum(axis=0), 1e-12)
    else:
        scale = numpy.full(3, (p0 * q0).sum() / max((p0 * p0).sum(), 1e-12))
    return scale, qm - scale * pm


def import_lod0(path):
    """The LOD0 mesh of a cleaned model, welded (glTF splits it along its UV
    seams), its other LODs deleted."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = set(bpy.data.objects) - before
    lod0 = next((obj for obj in new if obj.type == "MESH" and obj.name.endswith("LOD0")), None)
    if lod0 is None:
        fail(f"{path} has no LOD0 mesh")
    for obj in new - {lod0}:
        bpy.data.objects.remove(obj)
    lod0.parent = None
    cleanup.weld(lod0)
    return lod0


def albedo_pixels(obj):
    """The albedo image of [obj]'s material as an (h, w, 3) float array
    (sRGB values, 0..1)."""
    material = obj.data.materials[0] if obj.data.materials else None
    nodes = material.node_tree.nodes if material is not None and material.node_tree else []
    for node in nodes:
        if node.type == "TEX_IMAGE" and node.image is not None and "albedo" in node.image.name:
            width, height = node.image.size
            pixels = numpy.empty(width * height * 4, dtype=numpy.float32)
            node.image.pixels.foreach_get(pixels)
            return pixels.reshape(height, width, 4)[..., :3]
    fail(f"{obj.name} has no albedo texture")


def face_samples(obj, count, seed=0):
    """[count] points on each of [obj]'s faces (by its triangles), their UVs,
    and each sample's face: (n, count, 3), (n, count, 2) and (n,) arrays,
    one row per triangle."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    n = len(mesh.loop_triangles)
    verts = numpy.empty(n * 3, dtype=numpy.int64)
    mesh.loop_triangles.foreach_get("vertices", verts)
    loops = numpy.empty(n * 3, dtype=numpy.int64)
    mesh.loop_triangles.foreach_get("loops", loops)
    faces = numpy.empty(n, dtype=numpy.int64)
    mesh.loop_triangles.foreach_get("polygon_index", faces)
    uv = numpy.empty(len(mesh.loops) * 2)
    mesh.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    rng = numpy.random.default_rng(seed)
    r1, r2 = numpy.sqrt(rng.random((n, count))), rng.random((n, count))
    weights = numpy.stack([1 - r1, r1 * (1 - r2), r1 * r2], axis=-1)
    points = numpy.einsum("nkj,njd->nkd", weights, coords(obj)[verts.reshape(-1, 3)])
    uvs = numpy.einsum("nkj,njd->nkd", weights, uv[loops.reshape(-1, 3)])
    return points, uvs, faces


def sample_image(image, uv):
    height, width = image.shape[:2]
    u = numpy.clip(((uv[..., 0] % 1.0) * width).astype(numpy.int64), 0, width - 1)
    v = numpy.clip(((uv[..., 1] % 1.0) * height).astype(numpy.int64), 0, height - 1)
    return image[v, u]


def srgb_to_linear(values):
    return numpy.where(values <= 0.04045, values / 12.92, ((values + 0.055) / 1.055) ** 2.4)


def face_neighbours(mesh):
    """Each face's neighbours across an edge, as lists of indices."""
    by_edge = {}
    for polygon in mesh.polygons:
        for key in polygon.edge_keys:
            by_edge.setdefault(key, []).append(polygon.index)
    neighbours = [[] for _ in mesh.polygons]
    for faces in by_edge.values():
        for a in faces:
            neighbours[a].extend(b for b in faces if b != a)
    return neighbours


def vertex_neighbours(mesh):
    neighbours = [[] for _ in mesh.vertices]
    for edge in mesh.edges:
        a, b = edge.vertices
        neighbours[a].append(b)
        neighbours[b].append(a)
    return neighbours


def pieces(labels, neighbours):
    """The connected pieces of the faces where [labels] is True: each
    face's piece (-1 where it is False) and the count."""
    piece = numpy.full(len(labels), -1, dtype=numpy.int64)
    count = 0
    for start in range(len(labels)):
        if not labels[start] or piece[start] >= 0:
            continue
        piece[start] = count
        stack = [start]
        while stack:
            face = stack.pop()
            for other in neighbours[face]:
                if labels[other] and piece[other] < 0:
                    piece[other] = count
                    stack.append(other)
        count += 1
    return piece, count


# --- The body -----------------------------------------------------------------


class Body:
    """The neutral base body (fit_gear.load_body()), its zones and its
    surface."""

    def __init__(self):
        from mathutils.kdtree import KDTree
        self.armature, self.mesh = fit_gear.load_body()
        self.zone_names = fit_gear.zone_names()
        self.vertex_zones = fit_gear.body_vertex_zones(self.mesh)
        self.co = coords(self.mesh)
        self.tree = bvh(self.mesh)
        self.kd = KDTree(len(self.co))
        for i, point in enumerate(self.co):
            self.kd.insert(point, i)
        self.kd.balance()
        first = numpy.array([polygon.vertices[0] for polygon in self.mesh.data.polygons])
        self.face_zones = self.vertex_zones[first]

    def zone_index(self, name):
        return self.zone_names.index(name)

    def zones_at(self, points):
        """The zone name of the body vertex nearest each of [points]."""
        names = numpy.array(self.zone_names)
        return names[[self.vertex_zones[self.kd.find(point)[1]] for point in points]]


def register_template(template, body):
    """The scale (per axis) and move that put the template bust's cranium on
    the body's: its points are matched to the body's head zone, and the
    head zone's vertices to its surface (so neither side can shrink away
    from the other), the nearest of each counted."""
    rng = numpy.random.default_rng(0)
    points = numpy.array(cleanup.surface_points(template, SAMPLES, rng))
    head = body.co[body.vertex_zones == body.zone_index("head")]
    top = points[:, 2].max()
    crown = points[points[:, 2] > top - CRANIUM_TOP]
    body_crown = head[head[:, 2] > head[:, 2].max() - CRANIUM_TOP]
    scale = numpy.full(3, numpy.ptp(body_crown[:, 0]) / numpy.ptp(crown[:, 0]))
    move = numpy.array([0.0, body_crown[:, 1].mean() - scale[1] * crown[:, 1].mean(),
                        body_crown[:, 2].max() - scale[2] * top])
    return register_points(points, bvh(template), head, (scale, move))


def register_jaw(template, body, cranium):
    """The scale (per axis) and move that put the template bust's jaw and the
    front of its neck on the body's, starting from [cranium] (the
    cranium's registration): where a beard grows. The bust's head is
    longer than the body's, so the cranium's registration would squash a
    beard."""
    rng = numpy.random.default_rng(0)
    points = numpy.array(cleanup.surface_points(template, SAMPLES, rng))
    placed = points * cranium[0] + cranium[1]
    zone = body.zones_at(placed)
    front = placed[:, 1] < BEARD_FRONT
    jaw = front & numpy.isin(zone, ["face", "neck"]) & (placed[:, 2] < BEARD_TOP)
    lowest = placed[jaw, 2].min()
    target = numpy.isin(body.vertex_zones, [body.zone_index("face"), body.zone_index("neck")]) \
        & (body.co[:, 1] < BEARD_FRONT) & (body.co[:, 2] < BEARD_TOP) & (body.co[:, 2] > lowest)
    return register_points(points[jaw], bvh(template), body.co[target], cranium)


def register_points(points, tree, targets, start):
    """The scale (per axis) and move, from [start], that put [points] (on
    the surface [tree]) on the body's vertices [targets]: the points are
    matched to the vertices and the vertices to the surface (so neither
    side can shrink away from the other), the nearest of each counted."""
    from mathutils.kdtree import KDTree
    kd = KDTree(len(targets))
    for i, point in enumerate(targets):
        kd.insert(point, i)
    kd.balance()
    scale, move = numpy.array(start[0], dtype=float), numpy.array(start[1], dtype=float)
    for _ in range(ITERATIONS):
        placed = points * scale + move
        found = numpy.array([kd.find(point)[0] for point in placed])
        apart = numpy.linalg.norm(found - placed, axis=1)
        keep = apart <= numpy.percentile(apart, POINTS_KEEP * 100)
        back, _, _ = nearest(tree, (targets - move) / scale)
        back_apart = numpy.linalg.norm(back * scale + move - targets, axis=1)
        back_keep = back_apart <= numpy.percentile(back_apart, BODY_KEEP * 100)
        scale, move = fit_scale(numpy.concatenate([points[keep], back[back_keep]]),
                                numpy.concatenate([found[keep], targets[back_keep]]), per_axis=True)
    return scale, move


def register_bust(points, tree, height, low, high, per_axis, start=(1.0, numpy.zeros(3)), within=None, counts=None):
    """The scale and move that put the bust [points] on the template's
    surface [tree] (of [height]), counting only the matches on the
    template between [low] and [high] of its height (and where [counts],
    given the template's points, says True), the nearest REGISTER_KEEP of
    them. [within] (lowest, highest) bounds each axis's scale to those
    shares of [start]'s."""
    first = numpy.full(3, float(numpy.mean(start[0])))
    scale, move = first.copy(), numpy.array(start[1], dtype=float)
    for _ in range(ITERATIONS):
        found, _, _ = nearest(tree, points * scale + move)
        inside = (found[:, 2] >= low * height) & (found[:, 2] <= high * height)
        if counts is not None:
            inside &= counts(found)
        if inside.sum() < 50:
            break
        apart = numpy.where(inside, numpy.linalg.norm(found - (points * scale + move), axis=1), numpy.inf)
        keep = apart <= numpy.percentile(apart[inside], REGISTER_KEEP * 100)
        scale, move = fit_scale(points[keep], found[keep], per_axis)
        if within is not None:
            bounded = numpy.clip(scale, first * within[0], first * within[1])
            # The move that keeps the kept points' middle where the fit put it.
            move = move + (scale - bounded) * points[keep].mean(axis=0)
            scale = bounded
    return scale, move


# --- Segmentation ---------------------------------------------------------------


def segment(bust, style, template, template_tree, to_body, body):
    """Which of [bust]'s faces are hair (or beard): a boolean per face. Also
    returns the bust's registration on the template (scale, move)."""
    beard = style["kind"] == "beard"
    height = float(coords(template)[:, 2].max())
    rng = numpy.random.default_rng(1)
    points = numpy.array(cleanup.surface_points(bust, SAMPLES, rng))
    # A beard that covers most of the face (the style says "covers_face")
    # is registered by the head around it: matching it to the template's
    # face would shrink the bust.
    counts = None
    if beard and style.get("covers_face"):
        def counts(found):
            at = found * to_body[0] + to_body[1]
            return ~((at[:, 1] < BEARD_FRONT) & (at[:, 2] < BEARD_TOP))
    upper = register_bust(points, template_tree, height, TEMPLATE_BELOW, 1.0, per_axis=False, counts=counts)
    lower = register_bust(points, template_tree, height, LOWER_BOTTOM, LOWER_TOP, per_axis=True, start=upper,
                          within=LOWER_SCALE)

    samples, uvs, triangle_faces = face_samples(bust, FACE_SAMPLES)
    count = len(bust.data.polygons)
    colours = numpy.median(sample_image(albedo_pixels(bust), uvs), axis=1)
    colour, centre, per = numpy.zeros((count, 3)), numpy.zeros((count, 3)), numpy.zeros(count)
    numpy.add.at(colour, triangle_faces, colours)
    numpy.add.at(centre, triangle_faces, samples.mean(axis=1))
    numpy.add.at(per, triangle_faces, 1)
    colour /= per[:, None]
    centre /= per[:, None]
    area = numpy.empty(count)
    bust.data.polygons.foreach_get("area", area)

    on_template = centre * upper[0] + upper[1]
    standoff, under, _, _ = signed_distance(template_tree, on_template)
    at = on_template * to_body[0] + to_body[1]
    # A face lies in the body zone at its place; a beard's in the zone of
    # the template's surface under it. The busts' heads are large for their
    # bodies, so the bust's chest lies in front of the body's chin, and the
    # body vertex nearest it is the chin's.
    zone = body.zones_at(under * to_body[0] + to_body[1] if beard else at)
    cranium, face, ears = zone == "head", zone == "face", zone == "ears"
    below = numpy.isin(zone, ["neck", "torso", "shoulders", "upper_arms", "hips"])
    # Below the head, the bust is measured against the template's neck and
    # shoulders registered on their own too, and stands off neither.
    low_standoff, low_found, _, _ = signed_distance(template_tree, centre * lower[0] + lower[1])
    low = below & (low_found[:, 2] < LOWER_SPLIT * height)
    standoff = numpy.where(low, numpy.minimum(standoff, low_standoff), standoff)

    # The bust's and the hair's own colours, from the faces that are surely
    # one or the other.
    far = standoff > FAR
    if beard:
        surely_hair = face & far & (at[:, 1] < BEARD_FRONT) & (at[:, 2] < BEARD_TOP)
        surely_bust = (cranium | (face & (at[:, 2] > BEARD_TOP))) & (numpy.abs(standoff) < NEAR)
    else:
        surely_hair = cranium & far
        surely_bust = face & (numpy.abs(standoff) < NEAR)
    hue, sure = colour_scores(colour, surely_hair, surely_bust)

    def off(threshold, width):
        return numpy.clip((standoff - threshold) / width, -1.0, 1.0)

    if beard:
        # Below the face, where the bust's chest under a beard stands off
        # the template's too, the colour counts the more against the
        # shape, the surer it is. It is read twice there, and both must
        # find the beard: as painted, and with the light painted into the
        # albedo taken out (unlit()), which finds the parts of a beard in
        # the light but takes the chest in the beard's shadow for hair.
        normal = numpy.empty(count * 3)
        bust.data.polygons.foreach_get("normal", normal)
        lit_hue, lit_sure = colour_scores(unlit(colour, normal.reshape(-1, 3), surely_bust), surely_hair, surely_bust)
        painted, lit = (0.7 + 0.8 * sure) * hue, (0.7 + 0.8 * lit_sure) * lit_hue
        colour_sure = sure
        sure = max(sure, lit_sure)
        region = (face | (below & (numpy.abs(at[:, 0]) < BEARD_HALF_WIDTH))) \
            & (at[:, 1] < BEARD_FRONT) & (at[:, 2] < BEARD_TOP)
        on_face = off(BEARD_NEAR, 0.004) + 0.7 * hue
        if "moustache" in style:
            # A moustache lying flat on the upper lip stands off the
            # template's face no more than the bust's own face does: between
            # the style's two heights, the colour decides, as far as it is
            # sure.
            low, high = style["moustache"]
            lip = (at[:, 2] >= low) & (at[:, 2] <= high)
            flat = colour_sure * (MOUSTACHE_COLOUR * hue - MOUSTACHE_DOUBT)
            on_face = numpy.where(lip, numpy.maximum(on_face, flat), on_face)
            # Above it, in the middle, lies the nose: a bust's face that
            # stands off the template's (as the boxed beard's does) or a
            # strand painted on it would put beard over the body's nose.
            nose = (at[:, 2] > high) & (numpy.abs(at[:, 0]) < NOSE_HALF_WIDTH)
            on_face = numpy.where(nose, -1.0, on_face)
        on_chest = (1.0 - 0.6 * sure) * (off(BEARD_FAR, 0.006) - 0.3) + 1.2 * numpy.minimum(painted, lit)
        # Outside the region nothing is beard, but it counts as no more than
        # surely bust in the smoothing, so it doesn't eat a braid beside it.
        score = numpy.where(region, numpy.where(face, on_face, on_chest), -1.0)
        anchor = face
    else:
        if style.get("bare"):
            # Where the colour can't tell the scalp's hair from the scalp
            # (hair lying flat on it hardly stands off the template), the
            # style's hairline decides, as far as the colour is unsure.
            shape = off(0.004, 0.004)
            if "hairline" in style:
                shape = sure * shape + (1.0 - sure) * behind_hairline(at, style["hairline"])
            scalp = 0.8 * hue + shape
        else:
            scalp = 1.0 + 0.5 * numpy.minimum(hue, 0.0) + 0.3 * off(0.004, 0.004)
        # A hairstyle stops at the shoulders: rigid on the head bone, hair
        # lying on them would cut through them when the head turns.
        # Nor does it come round in front of the neck: the ends of strands
        # lying on the bust's shoulders curl in front of the body's throat.
        neck = (zone == "neck") & ~((at[:, 1] < THROAT_FRONT) & (numpy.abs(at[:, 0]) < THROAT_HALF_WIDTH))
        score = numpy.select([cranium, face | ears, neck],
                             [scalp, off(0.010, 0.004) + 0.5 * hue - 0.2, off(FAR, 0.005) + 0.7 * hue - 0.4], -1.0)
        anchor = cranium
        region = numpy.ones(count, dtype=bool)

    neighbours = face_neighbours(bust.data)
    for _ in range(SMOOTHING):
        around = numpy.array([score[n].mean() if n else score[i] for i, n in enumerate(neighbours)])
        score = 0.5 * score + 0.5 * around
    hair = (score > 0.0) & region
    # A piece that doesn't reach the anchor is dropped, unless it is surely
    # beard (the end of a braid, cut off from the beard where it crosses
    # from the face to the chest).
    piece, found = pieces(hair, neighbours)
    for k in range(found):
        here = piece == k
        anchored = (here & anchor).any() or (beard and (score * area)[here].sum() > PIECE_SURE * area[here].sum())
        if area[here].sum() < SMALLEST_PIECE * area[hair].sum() or not anchored:
            hair[here] = False
    # A hole is filled when it is small and not surely bust (the bust's
    # chest between two braids is enclosed too).
    hole, found = pieces(~hair, neighbours)
    if found:
        sizes = numpy.bincount(hole[~hair], weights=area[~hair], minlength=found)
        doubt = numpy.bincount(hole[~hair], weights=(score * area)[~hair], minlength=found) / numpy.maximum(sizes, 1e-12)
        index = numpy.maximum(hole, 0)
        hair[(hole >= 0) & (sizes[index] < LARGEST_HOLE * area.sum()) & (doubt[index] > HOLE_DOUBT)] = True
    return vertex_scores(bust.data, numpy.clip(score, -1.0, 1.0), hair, area), upper


def fit_moustache(piece, co, style, cranium, to_body, body):
    """[co], the vertices of [piece] (a beard) placed on the body by
    [to_body], fitted so that its "moustache" lies on the body's upper lip
    (#173). The busts' faces are not all the template's (their heads are
    registered by the cranium): on a longer face the moustache landed over
    the body's nose, and where the upper lip lies further back than the
    template's, inside the body. So the beard above the body's chin is
    scaled in height (towards CHIN) to put the moustache's top, under the
    bust's nose, at MOUSTACHE_TOP, under the body's; and moved forward or
    back, the more the higher above the chin, to put the front of the
    moustache's middle MOUSTACHE_DEPTH in front of the body's upper lip,
    each measured where the body's middle plane crosses them. The
    moustache's heights are given as the bust lies registered by
    [cranium]."""
    if "moustache" not in style:
        return co
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree

    def placed(height):
        return (height - cranium[1][2]) / cranium[0][2] * to_body[0][2] + to_body[1][2]

    bottom, top = (placed(height) for height in style["moustache"])
    if top <= CHIN + 0.01:
        fail(f"{style['id']}: its moustache's top lands {(CHIN - top) * 100:.0f} cm below the body's chin")
    scale = (MOUSTACHE_TOP - CHIN) / (top - CHIN)
    co = co.copy()
    above = co[:, 2] > CHIN
    co[above, 2] = CHIN + (co[above, 2] - CHIN) * scale
    middle = CHIN + ((bottom + top) / 2 - CHIN) * scale
    start, towards = Vector((0.0, -1.0, middle)), Vector((0.0, 1.0, 0.0))
    tree = BVHTree.FromPolygons([tuple(p) for p in co], [tuple(p.vertices) for p in piece.data.polygons])
    hair, _, _, _ = tree.ray_cast(start, towards)
    skin, _, _, _ = body.tree.ray_cast(start, towards)
    if hair is None or skin is None:
        fail(f"{style['id']}: its moustache doesn't cross the body's middle plane at {middle * 100:.1f} cm")
    forward = (skin.y - MOUSTACHE_DEPTH) - hair.y
    co[:, 1] += forward * numpy.clip((co[:, 2] - CHIN) / (MOUSTACHE_TOP - CHIN), 0.0, 1.0)
    return co


def behind_hairline(at, hairline):
    """How far each of the body-space points [at] lies behind (above 0) or
    in front of (below 0) a style's [hairline], two points (the body's y and
    height, metres) on its line in the side view, in HAIRLINE_WIDTHs,
    clamped to -1..1. A level line's hair lies above it."""
    (y0, z0), (y1, z1) = hairline
    along = numpy.array([y1 - y0, z1 - z0])
    across = numpy.array([along[1], -along[0]]) / numpy.linalg.norm(along)
    if across[0] < 0 or (across[0] == 0 and across[1] < 0):
        across = -across
    apart = (at[:, 1] - y0) * across[0] + (at[:, 2] - z0) * across[1]
    return numpy.clip(apart / HAIRLINE_WIDTH, -1.0, 1.0)


def unlit(colour, normal, reference):
    """[colour] with the light painted into the albedo taken out: the
    luminance of the [reference] faces (surely bust) is fitted as a
    linear function of their [normal]s, and each face's colour divided by
    that function at its own normal."""
    luminance = colour.mean(axis=1)
    if reference.sum() < 20:
        return colour
    design = numpy.concatenate([numpy.ones((len(normal), 1)), normal], axis=1)
    fit, *_ = numpy.linalg.lstsq(design[reference], luminance[reference], rcond=None)
    typical = float(numpy.median(luminance[reference]))
    light = numpy.maximum(design @ fit, 0.25 * typical)
    return colour * (typical / light)[:, None]


def colour_scores(colour, surely_hair, surely_bust):
    """How much each face's [colour] looks like the hair's rather than the
    bust's (about -1 for the bust's colour, 1 for the hair's), and how sure
    the colours are: 0 when the hair's and the bust's typical colours (the
    medians of [surely_hair]'s and [surely_bust]'s) lie no further apart
    than COLOUR_SEPARATION (the colour tells nothing), 1 from COLOUR_SURE
    on."""
    count = len(colour)
    if surely_hair.sum() <= 5 or surely_bust.sum() <= 5:
        return numpy.zeros(count), 0.0
    bust_colour = numpy.median(colour[surely_bust], axis=0)
    hair_colour = numpy.median(colour[surely_hair], axis=0)
    apart = numpy.linalg.norm(hair_colour - bust_colour)
    if apart <= COLOUR_SEPARATION:
        return numpy.zeros(count), 0.0
    hue = numpy.clip((numpy.linalg.norm(colour - bust_colour, axis=1)
                      - numpy.linalg.norm(colour - hair_colour, axis=1)) / apart, -1.5, 1.5)
    return hue, float(numpy.clip((apart - COLOUR_SEPARATION) / (COLOUR_SURE - COLOUR_SEPARATION), 0.0, 1.0))


def vertex_scores(mesh, score, hair, area):
    """Each vertex's score, for cutting along a line through the faces
    (split()) rather than between them: the faces' [score] around it,
    weighted by their [area], each first given the sign of its label
    [hair] (the pieces dropped and the holes filled change it), then
    smoothed over the vertex's neighbours."""
    signed = numpy.where(hair, numpy.maximum(score, LABEL_MARGIN), numpy.minimum(score, -LABEL_MARGIN))
    total, weight = numpy.zeros(len(mesh.vertices)), numpy.zeros(len(mesh.vertices))
    for polygon in mesh.polygons:
        for vertex in polygon.vertices:
            total[vertex] += signed[polygon.index] * area[polygon.index]
            weight[vertex] += area[polygon.index]
    value = total / numpy.maximum(weight, 1e-12)
    neighbours = vertex_neighbours(mesh)
    for _ in range(VERTEX_SMOOTHING):
        around = numpy.array([value[n].mean() if n else value[i] for i, n in enumerate(neighbours)])
        value = 0.5 * value + 0.5 * around
    return value


def split(bust, value):
    """Splits [bust]'s faces along the line where the per-vertex [value]
    crosses 0 (each edge it crosses at the point its ends' values put it),
    so the cut follows a smooth line through the faces rather than the
    faces' edges. Returns which faces of the split mesh lie where [value]
    is above 0."""
    work = bmesh.new()
    work.from_mesh(bust.data)
    bmesh.ops.triangulate(work, faces=work.faces[:])
    work.verts.ensure_lookup_table()
    layer = work.verts.layers.float.new("cut")
    # No vertex on the line itself: each face the line crosses then has
    # exactly two of its edges crossed.
    value = numpy.where(numpy.abs(value) < 1e-6, 1e-6, value)
    for vertex in work.verts:
        vertex[layer] = float(value[vertex.index])
    made = set()
    for edge in [e for e in work.edges if (e.verts[0][layer] > 0) != (e.verts[1][layer] > 0)]:
        a, b = edge.verts
        _, vertex = bmesh.utils.edge_split(edge, a, a[layer] / (a[layer] - b[layer]))
        vertex[layer] = 0.0
        made.add(vertex)
    for face in list(work.faces):
        on = [v for v in face.verts if v in made]
        if len(on) == 2:
            bmesh.utils.face_split(face, on[0], on[1])
    work.faces.ensure_lookup_table()
    keep = numpy.array([any(v[layer] > 0 for v in face.verts) for face in work.faces])
    work.verts.layers.float.remove(layer)
    work.to_mesh(bust.data)
    work.free()
    bust.data.update()
    return keep


def cut(bust, keep):
    """Deletes [bust]'s faces where [keep] is False, and loose vertices."""
    work = bmesh.new()
    work.from_mesh(bust.data)
    work.faces.ensure_lookup_table()
    bmesh.ops.delete(work, geom=[f for f in work.faces if not keep[f.index]], context="FACES")
    loose = [v for v in work.verts if not v.link_faces]
    bmesh.ops.delete(work, geom=loose, context="VERTS")
    work.to_mesh(bust.data)
    work.free()
    bust.data.update()


def shade(bust, image):
    """The mean linear luminance of [image] over [bust]'s surface."""
    samples, uvs, triangle_faces = face_samples(bust, 8, seed=2)
    a = samples[:, 1] - samples[:, 0]
    b = samples[:, 2] - samples[:, 0]
    weights = numpy.linalg.norm(numpy.cross(a, b), axis=1) + 1e-12
    luminance = srgb_to_linear(sample_image(image, uvs)) @ LUMINANCE
    return float((luminance.mean(axis=1) * weights).sum() / weights.sum())


# --- Fitting --------------------------------------------------------------------


def chest_trees():
    """The fitted chest pieces in assets/gear/, as surfaces (at the neutral
    body)."""
    trees = []
    for name in sorted(os.listdir(GEAR_DIR)):
        if not name.endswith(".json"):
            continue
        with open(os.path.join(GEAR_DIR, name)) as f:
            sidecar = json.load(f)
        if sidecar.get("slot") != "chest":
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(GEAR_DIR, sidecar["mesh"]))
        new = set(bpy.data.objects) - before
        for obj in new:
            if obj.type == "MESH":
                if obj.data.shape_keys:
                    for key in obj.data.shape_keys.key_blocks:
                        key.value = 0.0
                bpy.context.view_layer.update()
                trees.append(bvh(obj))
        for obj in new:
            bpy.data.objects.remove(obj)
    return trees


def gear_thickness(location, normal, trees):
    """How far the chest pieces stand off the body at each of [location]
    (along [normal]): the outermost surface within GEAR_REACH."""
    from mathutils import Vector
    thickness = numpy.zeros(len(location))
    for i, (point, towards) in enumerate(zip(location, normal)):
        start = Vector(point + towards * GEAR_REACH)
        for tree in trees:
            hit, _, _, distance = tree.ray_cast(start, Vector(-towards), GEAR_REACH)
            if hit is not None:
                thickness[i] = max(thickness[i], GEAR_REACH - distance)
    return thickness


def push_out(piece, body, clear_zones, gear=None):
    """Pushes [piece]'s vertices that lie under the body's skin, or less than
    CLEARANCE above it, out along the body's normal, where the skin is in
    [clear_zones]; [gear], surfaces of chest pieces, adds their thickness
    over the chest. The push spreads to the vertices around. Returns how
    far the furthest vertex was pushed."""
    neighbours = [numpy.array(n, dtype=numpy.int64) for n in vertex_neighbours(piece.data)]
    clear = numpy.isin(numpy.array(body.zone_names), clear_zones)
    chest = numpy.isin(numpy.array(body.zone_names), CHEST_ZONES)
    co = coords(piece)
    moved = numpy.zeros(len(co))
    for _ in range(PUSH_ROUNDS):
        depth, location, normal, face = signed_distance(body.tree, co)
        zones = body.face_zones[face]
        need = numpy.where(clear[zones], CLEARANCE, -numpy.inf)
        if gear:
            over = chest[zones]
            need[over] += gear_thickness(location[over], normal[over], gear)
        lack = numpy.maximum(need - depth, 0.0)
        if lack.max() < 1e-4:
            break
        for _ in range(SPREAD_RINGS):
            around = numpy.array([lack[n].max() if len(n) else 0.0 for n in neighbours])
            lack = numpy.maximum(lack, around * SPREAD_KEEP)
        co = co + lack[:, None] * normal
        moved += lack
    body_build.set_coords(piece.data, co)
    piece.data.update()
    return float(moved.max())


def transfer_shapes(piece, body):
    """Gives [piece] (a beard) every body blend shape that moves it as a
    shape key of the same name: each vertex moves as the body's surface
    nearest it does at that shape (the body's move there, interpolated
    across its triangle), smoothed over the piece's own vertices so
    neighbours that fall on different parts of the body (the chin and the
    chest) don't tear apart. Surface Deform, as fit_gear.py fits gear, swings
    a vertex that hangs centimetres off the body with the surface under it,
    and moved a long beard several times as far as the face moved. Returns
    the names of the shapes kept."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    mesh = body.mesh.data
    mesh.calc_loop_triangles()
    triangles = numpy.empty(len(mesh.loop_triangles) * 3, dtype=numpy.int64)
    mesh.loop_triangles.foreach_get("vertices", triangles)
    triangles = triangles.reshape(-1, 3)
    base = coords(body.mesh)
    tree = BVHTree.FromPolygons([tuple(p) for p in base], [tuple(t) for t in triangles])
    co = coords(piece)
    weights = numpy.zeros((len(co), 3))
    corners = numpy.zeros((len(co), 3), dtype=numpy.int64)
    for i, point in enumerate(co):
        found, _, index, _ = tree.find_nearest(Vector(point))
        a, b, c = base[triangles[index]]
        corners[i] = triangles[index]
        weights[i] = barycentric(numpy.array(found), a, b, c)
    neighbours = [numpy.array(n, dtype=numpy.int64) for n in vertex_neighbours(piece.data)]
    shapes = {}
    for key in body.mesh.data.shape_keys.key_blocks[1:]:
        shaped = numpy.empty(len(base) * 3)
        key.data.foreach_get("co", shaped)
        move = shaped.reshape(-1, 3) - base
        delta = (move[corners] * weights[:, :, None]).sum(axis=1)
        for _ in range(SHAPE_SMOOTHING):
            around = numpy.array([delta[n].mean(axis=0) if len(n) else delta[i] for i, n in enumerate(neighbours)])
            delta = 0.5 * delta + 0.5 * around
        if numpy.linalg.norm(delta, axis=1).max() > fit_gear.SHAPE_EPSILON:
            shapes[key.name] = co + delta
    piece.shape_key_add(name="Basis", from_mix=False)
    for name, shaped in shapes.items():
        key = piece.shape_key_add(name=name, from_mix=False)
        key.data.foreach_set("co", shaped.astype(numpy.float32).ravel())
    piece.data.shape_keys.use_relative = True
    return list(shapes)


def barycentric(point, a, b, c):
    """[point]'s barycentric weights in the triangle a, b, c (clamped to it)."""
    v0, v1, v2 = b - a, c - a, point - a
    d00, d01, d11 = v0 @ v0, v0 @ v1, v1 @ v1
    d20, d21 = v2 @ v0, v2 @ v1
    denominator = d00 * d11 - d01 * d01
    if abs(denominator) < 1e-18:
        return numpy.array([1.0, 0.0, 0.0])
    v = (d11 * d20 - d01 * d21) / denominator
    w = (d00 * d21 - d01 * d20) / denominator
    weights = numpy.clip(numpy.array([1.0 - v - w, v, w]), 0.0, 1.0)
    return weights / weights.sum()


def check_beard_reach(piece, body):
    location, _, _ = nearest(body.tree, coords(piece))
    apart = numpy.linalg.norm(coords(piece) - location, axis=1)
    if apart.max() > BEARD_REACH:
        fail(f"{piece.name}: a vertex lies {apart.max() * 100:.0f} cm from the body, more than "
             f"{BEARD_REACH * 100:.0f} cm: the cut kept something that is no beard")


def prepare_for_export(piece, style_id):
    """One plain material named after the style, smooth shading, no custom
    normals (the move and scale would bend them)."""
    piece.name = piece.data.name = style_id
    piece.data.materials.clear()
    piece.data.materials.append(bpy.data.materials.get(style_id) or bpy.data.materials.new(style_id))
    for polygon in piece.data.polygons:
        polygon.material_index = 0
        polygon.use_smooth = True
    if piece.data.has_custom_normals:
        fit_gear.activate(piece)
        with bpy.context.temp_override(object=piece, active_object=piece):
            bpy.ops.mesh.customdata_custom_splitnormals_clear()


def write_sidecar(path, style, extra):
    data = {
        "_comment": "Generated by tools/blender/fit_hair.py; do not edit.",
        "id": style["id"],
        "name": style["name"],
        "kind": style["kind"],
        "fit": KINDS[style["kind"]],
        "mesh": f"{style['id']}.glb",
        "albedo": asset_manifest.res_path(source_path(style["source"], "_albedo.png")),
    }
    data.update(extra)
    data["source"] = style["source"]
    with open(path, "w") as out:
        out.write(json.dumps(data, indent="\t") + "\n")


def style_files(style_id, out_dir):
    return [os.path.join(out_dir, f"{style_id}.glb"), os.path.join(out_dir, f"{style_id}.json")]


# --- Review renders --------------------------------------------------------------


def face_colours(obj, colours):
    mesh = obj.data
    attribute = mesh.color_attributes.get("review") or mesh.color_attributes.new("review", "FLOAT_COLOR", "CORNER")
    totals = numpy.empty(len(mesh.polygons), dtype=numpy.int64)
    mesh.polygons.foreach_get("loop_total", totals)
    rgba = numpy.concatenate([numpy.repeat(colours, totals, axis=0), numpy.ones((totals.sum(), 1))], axis=1)
    attribute.data.foreach_set("color", rgba.astype(numpy.float32).ravel())
    mesh.color_attributes.active_color = attribute


def render_views(objects, path, centre, size):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "VERTEX"
    scene.render.resolution_x = scene.render.resolution_y = 256
    camera = bpy.data.objects.get("review_camera")
    if camera is None:
        camera = bpy.data.objects.new("review_camera", bpy.data.cameras.new("review_camera"))
        scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = size
    for obj in scene.objects:
        obj.hide_render = obj.type == "MESH" and obj not in objects
    for yaw, view in ((0, "front"), (90, "side"), (180, "back")):
        turn = math.radians(yaw)
        camera.location = (centre[0] + 2 * math.sin(turn), centre[1] - 2 * math.cos(turn), centre[2])
        camera.rotation_euler = (math.radians(90), 0.0, turn)
        scene.render.filepath = f"{path}_{view}.png"
        bpy.ops.render.render(write_still=True)


# --- Main -------------------------------------------------------------------------


def fit_style(style, template_source, out_dir, review):
    bpy.ops.wm.read_homefile(use_empty=True)
    body = Body()
    template = import_lod0(source_path(template_source))
    template.name = "template"
    template_tree = bvh(template)
    cranium = register_template(template, body)
    to_body = register_jaw(template, body, cranium) if style["kind"] == "beard" else cranium

    bust = import_lod0(source_path(style["source"]))
    bust.name = style["id"]
    image = albedo_pixels(bust)
    value, (scale, move) = segment(bust, style, template, template_tree, cranium, body)
    keep = split(bust, value)
    if review:
        os.makedirs(review, exist_ok=True)
        face_colours(bust, numpy.where(keep[:, None], [0.9, 0.35, 0.2], [0.55, 0.6, 0.7]))
        render_views([bust], os.path.join(review, f"{style['id']}_cut"), (0.0, 0.0, 0.22), 0.5)
    if not keep.any():
        fail(f"{style['id']}: no hair found on the bust")
    cut(bust, keep)
    tone = shade(bust, image)
    co = coords(bust) * scale + move
    body_build.set_coords(bust.data, fit_moustache(bust, co * to_body[0] + to_body[1], style, cranium, to_body, body))
    bust.data.update()

    kind = KINDS[style["kind"]]
    if kind == "rigid":
        pushed = push_out(bust, body, HAIR_CLEAR)
    else:
        pushed = push_out(bust, body, BEARD_CLEAR, chest_trees())
        check_beard_reach(bust, body)
    prepare_for_export(bust, style["id"])
    bpy.data.objects.remove(template)
    extra = {"shade": round(tone, 4)}
    report = ""
    if kind == "rigid":
        extra["bone"] = fit_gear.BONES["rigid"]
    if review:
        face_colours(bust, numpy.tile([0.9, 0.35, 0.2], (len(bust.data.polygons), 1)))
        face_colours(body.mesh, numpy.tile([0.75, 0.75, 0.75], (len(body.mesh.data.polygons), 1)))
        render_views([bust, body.mesh], os.path.join(review, f"{style['id']}_fit"), (0.0, -0.05, 1.6), 0.6)
    if kind == "soft":
        fit_gear.skin_to_body(bust, body.armature, body.mesh)
        shapes = transfer_shapes(bust, body)
        extra["shapes"] = len(shapes)
        report = f", {len(shapes)} of {len(fit_gear.shape_names(body.mesh))} body shapes"
    os.makedirs(out_dir, exist_ok=True)
    glb, sidecar = style_files(style["id"], out_dir)
    fit_gear.export_piece(glb, bust, body.armature if kind == "soft" else None)
    write_sidecar(sidecar, style, extra)
    print(f"{PROG}: {style['id']} ({style['kind']}, {kind}): {len(bust.data.vertices)} vertices, "
          f"{len(bust.data.polygons)} faces, pushed out by up to {pushed * 1000:.0f} mm{report}")


def main():
    args = parse_args()
    data = load_styles()
    styles = {style["id"]: style for style in data["styles"]}
    out_dir = os.path.abspath(args.out)
    manifest = asset_manifest.Manifest() if out_dir == DEFAULT_OUT else None
    tool = asset_manifest.tool_path(__file__)
    if manifest is not None:
        owned = {sid: [asset_manifest.res_path(f) for f in style_files(sid, out_dir)] for sid in styles}
        build = manifest.select(PROG, owned, args)
    else:
        for sid in args.only:
            if sid not in styles:
                fail(f"no style \"{sid}\" in {STYLES_JSON}")
        build = [sid for sid in styles if sid in args.only or not args.only]
    for sid in build:
        fit_style(styles[sid], data["template"], out_dir, args.review)
        if manifest is not None:
            manifest.record([asset_manifest.res_path(f) for f in style_files(sid, out_dir)], tool)


if __name__ == "__main__":
    main()
