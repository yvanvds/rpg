"""Makes the other underwear: more sets beside the linen one, for everybody (docs/design/gear.md, "Underwear"; #300).

    tools/blender/run.sh tools/blender/build_underwear_sets.py [--only ID]... [--all] [--force] [--out DIR]

It works as build_underwear.py does and sews with it: a sheet of cloth is cut round the neutral body, laid flat, falls in
the cloth simulation, gets hems, cords and buttons, and fit_gear.py fits it to every shape of the body. Here are only the
cuts, and what is drawn on them:

- shirt_sheet() cuts a shirt out of the body's own surface: a neck, and armholes or sleeves;
- a bodice, a camisole and a wrap are tubes round the trunk (tube_sheet()), the first two with straps;
- all trousers are drawers_sheet(), longer or shorter, and end at the same waist. So every top goes with every one.

A long top is tucked in: what lies under the waist is a body zone of its own (TUCKED_ZONE), which the game hides when
something is worn on the hips (CharacterGear).

"wool_knit" is the knitting of the wool close by, a normal map that repeats.
"""

import math
import os
import sys

import bmesh
import numpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_skin  # noqa: E402
import build_underwear as sewing  # noqa: E402
from build_underwear import GAP, THICKNESS, smoothstep, snap_cut, waist_height  # noqa: E402

COTTON = {"primary": "#ddd3bd", "secondary": "#b7a88a", "trim": "#8a6a48"}
WOOL = {"primary": "#a4584a", "secondary": "#82443a", "trim": "#d8c6a0"}
WRAP = {"primary": "#d6b98c", "secondary": "#a5593c", "trim": "#a5593c"}
SILK = {"primary": "#5f8a86", "secondary": "#46696a", "trim": "#c9a35a"}
PIECES = {
    "laced_bodice": {
        "name": "Laced bodice", "slot": "under_top", "zones": [], "finish": "cotton",
        "tints": {"primary": "#8c5f4e", "secondary": "#6d4639", "trim": "#cdb88f"},
    },
    "knee_drawers": {
        "name": "Knee-length drawers", "slot": "under_bottom", "zones": ["hips"], "finish": "linen",
        "tints": {"primary": "#dccfb4", "secondary": "#c4b18d", "trim": "#8d6f4c"},
    },
    "undershirt": {"name": "Sleeveless undershirt", "slot": "under_top", "zones": [], "finish": "cotton", "loose": 0.03,
                   "tints": COTTON},
    "shorts": {"name": "Shorts", "slot": "under_bottom", "zones": [], "finish": "cotton", "tints": COTTON},
    "wool_shirt": {"name": "Woollen undershirt", "slot": "under_top", "zones": ["shoulders", "upper_arms"], "finish": "wool",
                   "loose": 0.026, "tints": WOOL},
    "long_johns": {"name": "Long johns", "slot": "under_bottom", "zones": ["hips", "thighs"], "finish": "wool", "tints": WOOL},
    "chest_wrap": {"name": "Chest wrap", "slot": "under_top", "zones": [], "finish": "linen", "tints": WRAP},
    "hip_wrap": {"name": "Hip wrap", "slot": "under_bottom", "zones": ["hips"], "finish": "linen", "tints": WRAP},
    "silk_camisole": {"name": "Silk camisole", "slot": "under_top", "zones": [], "finish": "silk", "loose": 0.024,
                      "tints": SILK},
    "silk_drawers": {"name": "Silk drawers", "slot": "under_bottom", "zones": ["hips"], "finish": "silk", "tints": SILK},
}

KNIT = "wool_knit"
KNIT_FILE = "wool_knit_normal.webp"
# The stitches across and up in the texture of the knitting, and how wide one is (metres).
KNIT_STITCHES = (10, 14)
KNIT_STITCH = 0.0024

# The body zone of what is tucked in: the first index after the body's own (zones.json). CharacterGear.TUCKED_ZONE.
TUCKED_ZONE = 13
# Lengths are in metres. A tucked top is cut off this far under the edge of the waist (4 mm left slits of skin between the
# two in some bodies), where it lies this near the skin, and goes on to this far under the spine_01 joint. Over the waist it
# hangs a little loose.
TUCKED_UNDER = 0.011
TUCKED_GAP = 0.0012
SHIRT_END = 0.055
BLOUSE = 0.0085

# A shirt's neck: half as wide as this, and how deep it goes at the front and at the back, under NECK_TOP.
NECK_TOP = 1.50
SHIRT_NECK = {"wide": 0.082, "front": 0.135, "back": 0.060}
WOOL_NECK = {"wide": 0.070, "front": 0.050, "back": 0.010}
# An armhole without a sleeve: the strap's edge from the middle, and the hollow under it (its height, and half its size).
ARMHOLE = {"strap": 0.136, "height": 1.440, "wide": 0.066, "deep": 0.128}
# Where a sleeve is sewn on: from the middle, at the top and in the armpit; how far over the wrist it ends; how far off
# the arm it lies at least, from the elbow on; and how far on the shoulder and the upper arm, whose skin it hides, so that it
# fits in the sleeve of a jerkin.
SLEEVE = {"top": 0.186, "armpit": 0.166, "end": 0.020, "off": 0.0082, "close": 0.0024}
WOOL_MERGE = 0.018


# --- Small things ------------------------------------------------------------------------------------------------


def dome(work, front, at, rings, strip, size):
    """A button or a clasp's plate on the [front] at (to the left, up): [rings] of points (to the left, up, out) from its
    edge to its middle. In the textures it lies flat on the strip."""
    layer = work.loops.layers.uv.verify()
    made = [[work.verts.new(front.at(at[0] + x, at[1] + up, out)) for x, up, out in ring] for ring in rings]
    flat = [[(numpy.array([x, up]) + 0.0095 + strip) / size for x, up, _ in ring] for ring in rings]
    faces = []
    for ring, (outer, inner) in enumerate(zip(made, made[1:])):
        for i in range(len(outer)):
            j = (i + 1) % len(outer)
            faces.append(((outer[i], outer[j], inner[j], inner[i]),
                          (flat[ring][i], flat[ring][j], flat[ring + 1][j], flat[ring + 1][i])))
    faces.append((tuple(made[-1]), tuple(flat[-1])))
    for corners, places in faces:
        face = work.faces.new(corners)
        face.smooth = True
        face.material_index = 2
        for loop, place in zip(face.loops, places):
            loop[layer].uv = place


def circle(radius, out, points=10):
    return [(radius * math.cos(a), radius * math.sin(a), out) for a in (2.0 * math.pi * k / points for k in range(points))]


def button(work, front, at, strip, size, radius=0.0058):
    """A turned button: a rim, and a hollow in the middle."""
    dome(work, front, at, [circle(radius, 0.0002), circle(radius, 0.0020), circle(radius * 0.82, 0.0027),
                           circle(radius * 0.62, 0.0022), circle(radius * 0.2, 0.0019)], strip, size)


def clasp(work, front, up, strip, size, half):
    """A small clasp of brass over an opening of twice [half]: a plate on each side, and a hook from one to the other."""
    def plate(wide, high, out):
        corners = [(1.0, 0.45), (0.72, 1.0), (-0.72, 1.0), (-1.0, 0.45), (-1.0, -0.45), (-0.72, -1.0), (0.72, -1.0), (1.0, -0.45)]
        return [(x * wide, y * high, out) for x, y in corners]

    for side in (1.0, -1.0):
        dome(work, front, (side * (half + 0.0070), up),
             [plate(0.0052, 0.0050, 0.0002), plate(0.0052, 0.0050, 0.0013), plate(0.0043, 0.0041, 0.0018),
              plate(0.0018, 0.0017, 0.0024)], strip, size)
    near = half + 0.004
    sewing.tube(work, front.line([(near, up, 0.0014), (near * 0.4, up, 0.0030), (-near * 0.5, up, 0.0030), (-near, up, 0.0014)]),
                strip, size, lambda _share: 0.0013)


def edge_points(work, kind_of, kinds):
    """The points of the edges of the cloth that are of one of [kinds]."""
    return numpy.array([v.co for edge in work.edges if edge.is_boundary and kind_of(edge) in kinds for v in edge.verts])


def holds(points, reach):
    """held() for sew(): what lies within [reach] of [points]."""
    return lambda co: 1.0 if numpy.linalg.norm(points - numpy.array(co), axis=1).min() < reach else 0.0


def on_part(part, held):
    """[held] (a function of a point), and all of the cloth of [part], a bmesh."""
    tree = BVHTree.FromBMesh(part)
    return lambda co: 1.0 if tree.find_nearest(co, 0.0006)[0] is not None else held(co)


def tuck(dummy, y):
    """The height at which a tucked top is cut off, at [y]."""
    return waist_height(dummy, y) - TUCKED_UNDER


def tucked_gap(dummy, point, least):
    """How near the skin a tucked top lies at least at [point]: [least], and at the waist TUCKED_GAP."""
    over = float(smoothstep(numpy.array(point[2] - tuck(dummy, point[1])), 0.010, 0.032))
    return TUCKED_GAP + (least - TUCKED_GAP) * over


def give_top_zones(obj, dummy, sleeves=False, tucked=True):
    """The body zones of a top (sewing.give_zones()): all of the trunk counts as the torso, so a chest piece hides it with
    its straps; a sleeve as the arm under it; what is tucked in is TUCKED_ZONE."""
    armpit = dummy.joint["upperarm_l"][2] - 0.13
    sewing.give_zones(obj, dummy, lambda co, _cord: not sleeves or abs(co.x) < 0.15 or (abs(co.x) < 0.2 and co.z < armpit))
    if tucked:
        colours = obj.data.color_attributes["Color"].data
        for vertex in obj.data.vertices:
            if vertex.co.z < tuck(dummy, vertex.co.y) - 0.0015:
                colours[vertex.index].color = (1.0, 1.0, 1.0, (TUCKED_ZONE + 0.5) / sewing.body_build.ZONE_LEVELS)


# --- What is drawn ---------------------------------------------------------------------------------------------------


def draw_placket(positions, there, height, light, wide, top, bottom):
    """A strip of cloth, twice [wide], sewn on down the middle of the front between two heights."""
    x, y, z = (positions[..., i] for i in range(3))
    front = there & (y < -0.02) & (z > bottom - 0.01) & (z < top + 0.02)
    inside = numpy.where(front, numpy.minimum(numpy.minimum(wide - numpy.abs(x), z - bottom), 0.02), -1.0)
    height = height + 0.0009 * smoothstep(inside, -0.0006, 0.0006)
    line = numpy.exp(-((inside - 0.0024) / 0.0008) ** 2)
    along = numpy.where(numpy.abs(x) > wide - 0.004, z, x)
    sewn = line * (numpy.abs((along / sewing.STITCH) % 1.0 - 0.5) < 0.33)
    height = height - 0.0004 * line - 0.0003 * sewn
    light = light * (1.0 - 0.22 * numpy.exp(-((inside + 0.0005) / 0.0009) ** 2) - 0.10 * sewn)
    return height, light


def draw_pulls(positions, there, height, spots, reach=0.03):
    """Small creases that a button at each of [spots] (to the left, up) pulls in the cloth beside it."""
    front = there & (positions[..., 1] < 0.0)
    for across, up in spots:
        aside = numpy.abs(positions[..., 0] - across)
        line = (positions[..., 2] - up) / (0.0035 + 0.12 * aside)
        pull = numpy.exp(-line ** 2) * numpy.exp(-aside / reach) * smoothstep(aside, 0.004, 0.012)
        height = height + numpy.where(front, 0.0007 * pull, 0.0)
    return height


def wound(positions, middle, start, pitch, waves):
    """A cloth wound round the trunk, from [start] up by [pitch] a turn: how far up its strip each place is, 0 at the edge
    that shows to 1 where the next turn covers it; and folds that run along it, -1..1 about."""
    turn = numpy.arctan2(positions[..., 0], -(positions[..., 1] - middle)) / (2.0 * math.pi)
    up = (positions[..., 2] - start) / pitch - turn
    folds = numpy.zeros_like(up)
    rng = numpy.random.default_rng(300)
    for _ in range(waves):
        folds += numpy.sin(2.0 * math.pi * (rng.integers(1, 5) * up + rng.integers(-3, 4) * turn + rng.random()))
    return up % 1.0, folds / math.sqrt(waves)


def draw_wound(share, folds, pitch, where, height, light, second):
    """Draws what wound() gives, where [where] is (0 to 1): the edge of each turn over the one below, and its stripe."""
    height = height + where * (0.0021 * (1.0 - share) + 0.0007 * folds * smoothstep(share, 0.0, 0.15))
    shadow = numpy.exp(-((1.0 - share) * pitch / 0.0024)) + 0.35 * numpy.exp(-((1.0 - share) * pitch / 0.009))
    light = light * (1.0 - where * (0.34 * shadow - 0.05 * numpy.clip(folds, -1.0, 1.0)))
    from_edge = share * pitch
    stripe = ((from_edge > 0.0055) & (from_edge < 0.0100)) | ((from_edge > 0.0122) & (from_edge < 0.0134))
    height = height - where * 0.0004 * numpy.exp(-((from_edge - 0.0028) / 0.0007) ** 2)
    return height, light, numpy.maximum(second, (stripe & (where > 0.5)).astype(numpy.float64))


# --- Shirts ----------------------------------------------------------------------------------------------------------


class Arm:
    """The left arm, seen for either side: how far down it a point is, and on which side of it."""

    def __init__(self, dummy):
        self.bones = [dummy.joint[name] for name in ("upperarm_l", "lowerarm_l", "hand_l")]
        self.end = numpy.linalg.norm(self.bones[1] - self.bones[0]) + numpy.linalg.norm(self.bones[2] - self.bones[1])

    def of(self, co):
        """(how far down the arm, how far before the middle of its under side, how far under it) for a point."""
        point = numpy.array([abs(co[0]), co[1], co[2]])
        best, before = None, 0.0
        for a, b in zip(self.bones, self.bones[1:]):
            length = numpy.linalg.norm(b - a)
            axis = (b - a) / length
            along = (point - a) @ axis
            inside = min(max(along, 0.0 if before else -1.0), length if before == 0.0 else 9.0)
            away = numpy.linalg.norm(point - a - axis * inside)
            if best is None or away < best[0]:
                down = numpy.array([0.0, 0.0, -1.0]) + axis * axis[2]
                down /= numpy.linalg.norm(down)
                best = (away, before + along, (point - a) @ numpy.cross(axis, down), (point - a) @ down)
            before += length
        return best[1:]


def neck_line(neck):
    """What is below 0 in the hole for the neck."""
    def value(co):
        deep = neck["back"] + (neck["front"] - neck["back"]) * float(smoothstep(numpy.array(-co.y), -0.01, 0.05))
        under = max(NECK_TOP - co.z, 0.0) / deep
        return (math.sqrt((co.x / neck["wide"]) ** 2 + under ** 2) - 1.0) * neck["wide"]
    return value


def armhole_line(co):
    """What is below 0 outside the armhole of a shirt without sleeves."""
    hole = ARMHOLE
    if co.z >= hole["height"]:
        return hole["strap"] - abs(co.x)
    if abs(co.x) >= hole["strap"] + hole["wide"]:
        return hole["height"] - hole["deep"] - co.z
    across = (abs(co.x) - hole["strap"] - hole["wide"]) / hole["wide"]
    return (math.sqrt(across ** 2 + ((co.z - hole["height"]) / hole["deep"]) ** 2) - 1.0) * hole["wide"]


def islands(work):
    """The parts of [work] that hang together, each a set of faces."""
    left, found = set(work.faces), []
    while left:
        part, todo = set(), [left.pop()]
        while todo:
            face = todo.pop()
            part.add(face)
            for edge in face.edges:
                for other in edge.link_faces:
                    if other in left:
                        left.remove(other)
                        todo.append(other)
        found.append(part)
    return found


def shirt_sheet(dummy, neck, sleeves, ease, merge, gap=None):
    """A shirt, cut from the smooth body's own faces: front and back, sewn at the sides and on the shoulders, with a hole
    for the [neck], and armholes or [sleeves]. ease(point) is how far it lies off the skin, and gap(point) how far at least.
    Points nearer to each other than [merge] become one."""
    gap = gap or (lambda point: tucked_gap(dummy, point, GAP))
    arm = Arm(dummy)
    end = dummy.joint["spine_01"][2] - SHIRT_END
    names = ["torso", "hips", "shoulders", "neck"] + (["upper_arms", "forearms"] if sleeves else [])
    wanted = {dummy.body.names.index(name) for name in names}
    work = bmesh.new()
    verts = [work.verts.new(co) for co in dummy.co]
    for face in dummy.faces:
        if all(dummy.body.zones[i] in wanted for i in face) and dummy.co[list(face), 2].mean() > end - 0.04:
            work.faces.new([verts[i] for i in face])
    bmesh.ops.delete(work, geom=[v for v in work.verts if not v.link_faces], context="VERTS")
    if sleeves:
        sewing.coarser(work, merge)
    else:
        bmesh.ops.dissolve_degenerate(work, edges=work.edges, dist=merge)
    bmesh.ops.triangulate(work, faces=[f for f in work.faces if len(f.verts) > 4])
    bmesh.ops.subdivide_edges(work, edges=work.edges, cuts=1, use_grid_fill=True, smooth=0.0)
    snap_cut(work, lambda co: co.x, among=lambda co: abs(co.x) < 0.05)
    snap_cut(work, neck_line(neck), keep_side=1, among=lambda co: abs(co.x) < 0.14 and co.z > 1.30)
    bmesh.ops.delete(work, geom=[f for f in work.faces if f.calc_center_median().z > NECK_TOP + 0.03], context="FACES")
    snap_cut(work, lambda co: co.z - tuck(dummy, co.y))
    snap_cut(work, lambda co: co.z - end, keep_side=1)
    # Front and back.
    middle = dummy.joint["upperarm_l"][1]
    mark = snap_cut(work, lambda co: co.y - middle + 0.002, among=lambda co: abs(co.x) < (0.172 if sleeves else 0.3))
    if sleeves:
        def sewn_on(co):
            share = float(smoothstep(numpy.array(co.z), 1.33, 1.46))
            return abs(co.x) - (SLEEVE["armpit"] + (SLEEVE["top"] - SLEEVE["armpit"]) * share)

        ring = snap_cut(work, sewn_on, among=lambda co: co.z > 1.27)
        snap_cut(work, lambda co: arm.end - SLEEVE["end"] - arm.of(co)[0], keep_side=1, among=lambda co: abs(co.x) > 0.3)
        ring = {v for v in ring if v.is_valid}
        for edge in work.edges:
            if all(v in mark and sewn_on(v.co) < 0.004 for v in edge.verts) or all(v in ring for v in edge.verts):
                edge.seam = True
        for side in (1.0, -1.0):
            def under(co, side=side):
                return co.x * side > SLEEVE["armpit"] - 0.02 and arm.of(co)[2] > -0.005

            snap_cut(work, lambda co: arm.of(co)[1], among=lambda co, under=under: under(co) and abs(co.x) > 0.19)
            start = min((v for v in ring if v.is_valid and v.co.x * side > 0.0), key=lambda v: v.co.z)
            for edge in sewing.seam_down(start, lambda co: arm.of(co)[1], under):
                edge.seam = True
    else:
        snap_cut(work, armhole_line, keep_side=1, among=lambda co: abs(co.x) > 0.10 and co.z > 1.27)
        sewing.mark_seams(work, {v for v in mark if v.is_valid})
    # What the cuts left loose beside the piece.
    whole = max(islands(work), key=len)
    bmesh.ops.delete(work, geom=[f for f in work.faces if f not in whole], context="FACES")
    bmesh.ops.delete(work, geom=[v for v in work.verts if not v.link_faces], context="VERTS")
    work.normal_update()
    centre = {v for v in work.verts if abs(v.co.x) < 1e-4}
    for vertex, out in [(v, v.normal * ease(v.co)) for v in work.verts]:
        vertex.co = vertex.co + out
    inner = [v for v in work.verts if not v.is_boundary]
    for _ in range(10):
        bmesh.ops.smooth_vert(work, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        moved = dummy.off([v.co for v in work.verts], gap)
        for vertex, co in zip(work.verts, moved):
            vertex.co = Vector((0.0 if vertex in centre else co[0], co[1], co[2]))
    bmesh.ops.recalc_face_normals(work, faces=work.faces)

    def kind_of(edge):
        co = (edge.verts[0].co + edge.verts[1].co) * 0.5
        if co.z < end + 0.02 and abs(co.x) < 0.25:
            return "hem"
        return "cuff" if sleeves and abs(co.x) > 0.3 else "binding"

    return work, kind_of


def blouse(dummy, least):
    """ease() for a tucked top: [least], more over the waist, and TUCKED_GAP at it."""
    def ease(co):
        over = co.z - tuck(dummy, co.y)
        swell = math.exp(-((over - 0.057) / 0.032) ** 2)
        return tucked_gap(dummy, co, least + (BLOUSE - least) * swell)
    return ease


def shirt_limit(dummy, most):
    """limit() for sew(): how far off the skin a tucked top hangs at most."""
    def limit(point):
        over = float(smoothstep(numpy.array(point[2] - tuck(dummy, point[1])), 0.006, 0.040))
        return 0.0024 + (most - 0.0024) * over
    return limit


def make_undershirt(dummy, out_dir):
    sheet = shirt_sheet(dummy, SHIRT_NECK, False, blouse(dummy, 0.0052), 0.007)
    held = holds(edge_points(*sheet, ("binding", "hem")), 0.0045)
    settings = {"grow": 0.030, "frames": 36, "quality": 12, "stiff": 15.0, "bending": 0.35, "gravity": 1.0, "finer": 1,
                "limit": shirt_limit(dummy, 0.018), "gap": lambda point: tucked_gap(dummy, point, GAP * 0.85)}
    look = {"hems": {"binding": 0.0105, "hem": 0.012}, "slubs": 0.35}
    obj, metres = sewing.sew("undershirt", sheet, dummy, held, settings, out_dir, lambda *_: None, lambda _obj: [], look=look)
    give_top_zones(obj, dummy)
    return obj, metres


def buttoned(dummy, heights, wide, top, bottom):
    """draw() and cords() for sew(): a strip of cloth down the front with a button at each of [heights]."""
    def draw(positions, there, height, light, second):
        height, light = draw_placket(positions, there, height, light, wide, top, bottom)
        height = draw_pulls(positions, there, height, [(0.0, z) for z in heights], 0.02)
        return height, light, second, numpy.zeros_like(second)

    def buttons(work, obj, strip, size):
        front = sewing.Front(obj, dummy, 0.0)
        for z in heights:
            button(work, front, (0.0, z), strip, size)

    return draw, buttons


def make_wool_shirt(dummy, out_dir):
    def on_arm(point):
        return float(smoothstep(numpy.array(abs(point[0])), 0.135, 0.18))

    def off(point):
        # A forearm is thin: between two points of the cloth its skin stands out as far as this.
        elbow = dummy.joint["lowerarm_l"][0]
        return SLEEVE["close"] + (SLEEVE["off"] - SLEEVE["close"]) * float(
            smoothstep(numpy.array(abs(point[0])), elbow - 0.08, elbow - 0.02))

    def gap(point):
        # Beside the arm, over the shoulder blade, the trunk moves most.
        beside = 0.0024 * math.exp(-((abs(point[0]) - 0.115) / 0.030) ** 2)
        trunk = tucked_gap(dummy, point, GAP * 1.15 + beside)
        return trunk + (off(point) - trunk) * on_arm(point)

    body = blouse(dummy, 0.0050)

    def lies(point):
        return body(point) + (off(point) + 0.0008 - body(point)) * on_arm(point)

    sheet = shirt_sheet(dummy, WOOL_NECK, True, lies, WOOL_MERGE, gap)
    held = holds(edge_points(*sheet, ("binding", "hem", "cuff")), 0.0055)
    top = NECK_TOP - WOOL_NECK["front"]
    draw, buttons = buttoned(dummy, [top - 0.010 - 0.043 * i for i in range(4)], 0.0135, top, top - 0.165)
    settings = {"grow": 0.022, "frames": 36, "quality": 12, "stiff": 15.0, "bending": 0.8, "gravity": 0.7, "finer": 1,
                "limit": shirt_limit(dummy, 0.015), "gap": gap}
    look = {"hems": {"binding": 0.016, "hem": 0.012, "cuff": 0.045}, "ribbed": ("binding", "cuff"), "slubs": 0.0,
            "strip": "plain", "draw": draw}
    obj, metres = sewing.sew("wool_shirt", sheet, dummy, held, settings, out_dir, buttons, lambda _obj: [], look=look)
    give_top_zones(obj, dummy, sleeves=True)
    return obj, metres


# --- Tubes with straps ---------------------------------------------------------------------------------------------


def straps(dummy, x, wide, front, back, off, steps=26, across=4):
    """Two straps over the shoulders, [wide], as a bmesh: from the height [front] at x[0] from the middle, on the front, to
    [back] at x[1], on the back. [off] is how far they lie off the skin at their ends and on the shoulder."""
    work = bmesh.new()
    centre = numpy.array([-0.012, 1.395])
    for side in (1.0, -1.0):
        lines = []
        for k in range(across + 1):
            shift = wide * (k / across - 0.5)

            def hit(turn, share, shift=shift):
                at = Vector((side * (x[0] + (x[1] - x[0]) * share + shift), centre[0], centre[1]))
                return numpy.array(dummy.smooth.ray_cast(at, Vector((0.0, -math.cos(turn), math.sin(turn))))[0])

            def end(height, behind, share):
                turns = numpy.linspace(-1.2, 1.5, 200)
                turns = math.pi - turns if behind else turns
                return min(turns, key=lambda turn: abs(hit(turn, share)[2] - height))

            first, last = end(front, False, 0.0), end(back, True, 1.0)
            points = numpy.array([hit(first + (last - first) * i / steps, i / steps) for i in range(steps + 1)])
            # A strap goes straight over a hollow.
            for _ in range(60):
                mean = (points[:-2] + points[2:]) / 2.0
                more = ((mean - points[1:-1])[:, 1:] * (points[1:-1, 1:] - centre)).sum(axis=1) > 0.0
                points[1:-1][more] = mean[more]
            lines.append(points)
        rows = []
        for i in range(steps + 1):
            up = off[0] + (off[1] - off[0]) * max(math.sin(math.pi * i / steps), 0.0) ** 0.5
            row = []
            for line in lines:
                near, normal, _, _ = dummy.smooth.find_nearest(Vector(line[i]))
                height = max((Vector(line[i]) - near).dot(normal), 0.0)
                row.append(work.verts.new(near + normal * float(height + up)))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for k in range(across):
                work.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
    outwards(work, dummy)
    return work


def outwards(work, dummy):
    """Turns every face of [work] away from the body."""
    work.normal_update()
    for face in work.faces:
        if face.normal.dot(dummy.smooth.find_nearest(face.calc_center_median())[1]) < 0.0:
            face.normal_flip()
    work.normal_update()


def behind_opening(sheet, half, wide, bottom, top, rows):
    """The strip of cloth behind the opening of the tube [sheet] (a bmesh), from [bottom] to [top], as a bmesh.
    half(height) is half of the opening."""
    front = BVHTree.FromBMesh(sheet)
    work = bmesh.new()
    lines = []
    for k in range(rows + 1):
        z = bottom + (top - bottom) * k / rows
        edge = front.ray_cast(Vector((half(z) + 0.004, -1.0, z)), Vector((0.0, 1.0, 0.0)))[0]
        if edge is None:
            edge = front.find_nearest(Vector((half(z) + 0.004, -0.15, z)))[0]
        line = []
        for x in numpy.linspace(-wide, wide, 6):
            hit = front.ray_cast(Vector((x, -1.0, z)), Vector((0.0, 1.0, 0.0)))[0]
            y = (hit.y if hit is not None and abs(x) > half(z) + 0.004 else edge.y) + THICKNESS * 1.05
            line.append(work.verts.new((x, y, z)))
        lines.append(line)
    for a, b in zip(lines, lines[1:]):
        for i in range(5):
            work.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    return work


def together(*parts):
    """The bmeshes [parts] in one."""
    whole = bmesh.new()
    for part in parts:
        made = {v: whole.verts.new(v.co) for v in part.verts}
        for face in part.faces:
            whole.faces.new([made[v] for v in face.verts])
        part.free()
    whole.normal_update()
    return whole


# The bodice's edges (heights) and the number of its faces around and up; half of its opening, at the bottom and at the top.
BODICE_TOP = {"front": 1.368, "side": 1.322, "back": 1.366}
BODICE_BOTTOM = {"front": 1.078, "side": 1.086, "back": 1.094}
BODICE_FACES = (84, 24)
BODICE_OPENING = (0.006, 0.013)
BODICE_EYELETS = 7
EYELET_IN = 0.009


def make_bodice(dummy, out_dir):
    top, bottom, (low, high) = BODICE_TOP, BODICE_BOTTOM, BODICE_OPENING
    # Six panels: sewn at the sides, and down the middle of each half at the front and at the back.
    seams = [round(BODICE_FACES[0] * share) for share in (0.105, 0.25, 0.40, 0.60, 0.75, 0.895)]
    work = sewing.tube_sheet(dummy, top, bottom, BODICE_FACES, BODICE_OPENING, (0.9, 0.35), seams, lambda _z: GAP + 0.0004)

    def half(z):
        return low + (high - low) * (z - bottom["front"]) / (top["front"] - bottom["front"])

    # What lies on the straps, seen from anywhere.
    parts = together(behind_opening(work, half, 0.027, bottom["front"] + 0.001, top["front"] - 0.002, BODICE_FACES[1]),
                     straps(dummy, (0.098, 0.088), 0.034, 1.350, 1.348, (0.0021, 0.0040)))
    of_parts = BVHTree.FromBMesh(parts)

    def kind_of(edge):
        a, b = (v.co for v in edge.verts)
        if a.y < 0.0 and max(abs(a.x), abs(b.x)) < high + 0.004 and abs(a.z - b.z) > abs(a.x - b.x):
            return "opening"
        return "strap" if all(of_parts.find_nearest(co, 0.0006)[0] is not None for co in (a, b)) else "hem"

    # The bones that keep it upright lie in the seams, which keep their place too.
    edges = holds(edge_points(work, kind_of, ("opening", "hem")), 0.004)
    bones = holds(numpy.array([v.co for edge in work.edges if edge.seam for v in edge.verts]), 0.003)

    def held(co):
        return max(edges(co), 0.35 * bones(co))

    first = bottom["front"] + 0.046
    heights = [first + (top["front"] - 0.012 - first) * i / (BODICE_EYELETS - 1) for i in range(BODICE_EYELETS)]

    def places(obj):
        return [(side * (half(z) + EYELET_IN), sewing.on_front(obj, side * (half(z) + EYELET_IN), z), z)
                for z in heights for side in (1.0, -1.0)]

    def cords(work, obj, strip, size):
        front = sewing.Front(obj, dummy, 0.0)
        ends = [[(side * (half(z) + EYELET_IN), z) for z in heights] for side in (1.0, -1.0)]
        for i in range(BODICE_EYELETS - 1):
            for side in (0, 1):
                (x0, z0), (x1, z1) = ends[side][i], ends[1 - side][i + 1]
                over = 0.0046 if (i + side) % 2 else 0.0018
                line = [(x0, z0, -0.0008)] + [(x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, out)
                                              for t, out in ((0.12, 0.0016), (0.5, over), (0.88, 0.0016))] + [(x1, z1, -0.0008)]
                sewing.tube(work, front.line(line), strip, size)
        x0, z0 = ends[0][-1]
        sewing.tube(work, front.line([(x0, z0, -0.0008), (x0 * 0.6, z0, 0.0018), (-x0 * 0.6, z0, 0.0018), (-x0, z0, -0.0008)]),
                    strip, size)
        # It is tied at the bottom, under the lowest eyelets, so that the bow does not lie over the lacing.
        front.height = heights[0] - 0.010
        sewing.bow(work, front, strip, size, 0.74, (ends[0][0][0], 0.010), 0.042)

    settings = {"grow": 0.012, "frames": 24, "quality": 12, "stiff": 28.0, "bending": 2.0, "gravity": 0.3, "finer": 1}
    look = {"hems": {"hem": 0.011, "opening": 0.017, "strap": 0.0045}, "slubs": 0.4}
    obj, metres = sewing.sew("laced_bodice", (work, kind_of), dummy, on_part(parts, held), settings, out_dir, cords, places,
                             parts, look)
    give_top_zones(obj, dummy, tucked=False)
    return obj, metres


CAMISOLE_TOP = {"front": 1.352, "side": 1.318, "back": 1.330}
CAMISOLE_FACES = (84, 32)
CAMISOLE_OPENING = 0.0035
CLASPS = 5


def make_camisole(dummy, out_dir):
    end = dummy.joint["spine_01"][2] - SHIRT_END
    top = CAMISOLE_TOP
    sides = [round(CAMISOLE_FACES[0] * share) for share in (0.25, 0.75)]

    def ease(z):
        over = z - dummy.joint["spine_01"][2] - 0.009 + TUCKED_UNDER
        least = GAP + 0.0006 + 0.006 * math.exp(-((over - 0.057) / 0.035) ** 2)
        return TUCKED_GAP + (least - TUCKED_GAP) * float(smoothstep(numpy.array(over), 0.010, 0.032))

    work = sewing.tube_sheet(dummy, top, {"front": end, "side": end, "back": end}, CAMISOLE_FACES,
                             (CAMISOLE_OPENING, CAMISOLE_OPENING), (0.9, 0.35), sides, ease)
    for vertex in work.verts:
        # The top edge dips in the middle and rises to the straps.
        if vertex.co.y < -0.02:
            vertex.co.z += 0.016 * float(smoothstep(numpy.array(vertex.co.z), 1.22, 1.35)) \
                * math.exp(-((abs(vertex.co.x) - 0.098) / 0.036) ** 2)
    parts = together(behind_opening(work, lambda _z: CAMISOLE_OPENING, 0.018, end + 0.002, top["front"] - 0.002, CAMISOLE_FACES[1]),
                     straps(dummy, (0.098, 0.082), 0.013, 1.352, 1.318, (0.0021, 0.0036), across=2))
    of_parts = BVHTree.FromBMesh(parts)

    def kind_of(edge):
        a, b = (v.co for v in edge.verts)
        if a.y < 0.0 and max(abs(a.x), abs(b.x)) < 0.012 and abs(a.z - b.z) > abs(a.x - b.x):
            return "opening"
        if a.z < end + 0.02:
            return "hem"
        return "strap" if all(of_parts.find_nearest(co, 0.0006)[0] is not None for co in (a, b)) else "binding"

    held = on_part(parts, holds(edge_points(work, kind_of, ("opening", "hem", "binding")), 0.004))
    low = waist_height(dummy, -0.14) + 0.045
    heights = [low + (top["front"] - 0.016 - low) * i / (CLASPS - 1) for i in range(CLASPS)]

    def draw(positions, there, height, light, second):
        height = draw_pulls(positions, there, height, [(side * 0.012, z) for z in heights for side in (1.0, -1.0)], 0.035)
        # Tucks at the waist, sewn down: narrow pleats that open above.
        turn = numpy.arctan2(positions[..., 0], -(positions[..., 1] + 0.037))
        over = positions[..., 2] - waist_height(dummy, -0.03)
        pleats = numpy.cos(turn * 46.0) * smoothstep(over, 0.0, 0.01) * (1.0 - smoothstep(over, 0.03, 0.085))
        pleats *= 1.0 - smoothstep(numpy.abs(numpy.abs(turn) - 0.75), 0.24, 0.32)
        return height + numpy.where(there, 0.0008 * pleats, 0.0), light, second, numpy.zeros_like(second)

    def clasps(work, obj, strip, size):
        front = sewing.Front(obj, dummy, 0.0)
        for z in heights:
            clasp(work, front, z, strip, size, CAMISOLE_OPENING)

    settings = {"grow": 0.030, "frames": 34, "quality": 12, "stiff": 12.0, "bending": 0.12, "gravity": 1.0, "finer": 1,
                "limit": shirt_limit(dummy, 0.016), "gap": lambda point: tucked_gap(dummy, point, GAP * 0.85)}
    look = {"hems": {"hem": 0.010, "opening": 0.0125, "binding": 0.008, "strap": 0.0035}, "slubs": 0.0, "strip": "plain",
            "draw": draw}
    obj, metres = sewing.sew("silk_camisole", (work, kind_of), dummy, held, settings, out_dir, clasps, lambda _obj: [], parts, look)
    give_top_zones(obj, dummy)
    return obj, metres


WRAP_TOP = {"front": 1.380, "side": 1.322, "back": 1.362}
WRAP_BOTTOM = {"front": 1.200, "side": 1.196, "back": 1.200}
WRAP_FACES = (90, 17)
WRAP_PITCH = 0.047


def make_chest_wrap(dummy, out_dir):
    middle = dummy.joint["spine_03"][1] - 0.045
    start = WRAP_BOTTOM["front"] - 0.012
    work = sewing.tube_sheet(dummy, WRAP_TOP, WRAP_BOTTOM, WRAP_FACES, None, (0.8, 0.3), [WRAP_FACES[0] // 2], lambda _z: GAP + 0.0004)
    # The end of the cloth is tucked in under the last turn, and hangs out of it.
    front = BVHTree.FromBMesh(work)
    tail = bmesh.new()
    rows = []
    for k in range(9):
        down = k / 8.0
        row = []
        for i in range(5):
            x = 0.078 + (0.030 + 0.012 * down) * (i / 4.0 - 0.5) + 0.006 * down
            z = 1.318 - 0.082 * down - 0.008 * i / 4.0 * down
            hit, normal, _, _ = front.ray_cast(Vector((x, -1.0, z)), Vector((0.0, 1.0, 0.0)))
            normal = normal if normal.y < 0.0 else -normal
            fold = 0.0012 * math.cos(i * math.pi) * down
            row.append(tail.verts.new(hit + normal * float(0.0004 + 0.0038 * float(smoothstep(numpy.array(down), 0.0, 0.3)) + fold)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(4):
            tail.faces.new((a[i], b[i], b[i + 1], a[i + 1]))
    outwards(tail, dummy)
    of_tail = BVHTree.FromBMesh(tail)

    def kind_of(edge):
        return "tail" if all(of_tail.find_nearest(v.co, 0.0004)[0] is not None for v in edge.verts) else "hem"

    held = on_part(tail, holds(edge_points(work, lambda _edge: "hem", ("hem",)), 0.004))

    def draw(positions, there, height, light, second):
        share, folds = wound(positions, middle, start, WRAP_PITCH, 14)
        height, light, second = draw_wound(share, folds, WRAP_PITCH, there.astype(numpy.float64), height, light, second)
        return height, light, second, numpy.zeros_like(second)

    settings = {"grow": 0.014, "frames": 26, "quality": 12, "stiff": 22.0, "bending": 0.8, "gravity": 0.3, "finer": 1}
    look = {"hems": {"hem": 0.006, "tail": 0.003}, "seams": False, "slubs": 1.6, "strip": "cloth", "draw": draw}
    obj, metres = sewing.sew("chest_wrap", (work, kind_of), dummy, held, settings, out_dir, lambda *_: None, lambda _obj: [], tail, look)
    give_top_zones(obj, dummy, tucked=False)
    return obj, metres


# --- For the hips and the legs ------------------------------------------------------------------------------------


def leg_line(points):
    """A length by the height, from (height, length) pairs."""
    points = sorted(points)
    heights, lengths = [p[0] for p in points], [p[1] for p in points]
    return lambda z: float(numpy.interp(z, heights, lengths))


def make_bottom(piece_id, dummy, out_dir, legs_end, ease, most, settings, look, cords=lambda *_: None, places=lambda _obj: [],
                merge=0.007, evenly=False, extra=None, held_legs=0.006):
    """Drawers whose legs end [legs_end] under the thighs' joints: ease and most give, by the height, how far they lie off
    the skin before they fall, and at most when they did. [held_legs] is how much of the legs' ends is held."""
    base = dummy.joint["spine_01"][2]
    end = dummy.joint["thigh_l"][2] - legs_end
    sheet, sheet_kind = sewing.drawers_sheet(dummy, legs_end, ease, merge, evenly)
    legs = holds(edge_points(sheet, sheet_kind, ("hem",)), held_legs)
    of_extra = BVHTree.FromBMesh(extra) if extra is not None else None

    def kind_of(edge):
        if of_extra is not None and all(of_extra.find_nearest(v.co, 0.0004)[0] is not None for v in edge.verts):
            return "tail"
        return "hem" if edge.verts[0].co.z < end + 0.03 else "waist"

    def held(co):
        return 1.0 if waist_height(dummy, co.y) - co.z < sewing.HEM["waist"] * 0.8 else legs(co)

    def gap(point):
        leg = float(smoothstep(numpy.array(base + sewing.HANGS_AT[0] - point[2]), 0.0, 0.03))
        least = GAP * 0.8 + (min(sewing.LEG_GAP, ease(point[2])) - GAP * 0.8) * leg
        return least + (sewing.CROTCH_GAP - least) * sewing.at_crotch(dummy, point)

    def limit(point):
        return 0.03 if sewing.at_crotch(dummy, point) > 0.0 else most(point[2])

    settings = dict({"limit": limit, "gap": gap, "frames": 40, "quality": 12, "stiff": 15.0, "gravity": 1.0, "finer": 1}, **settings)
    return sewing.sew(piece_id, (sheet, kind_of), dummy, on_part(extra, held) if extra is not None else held, settings,
                      out_dir, cords, places, extra, look)


def bottom_zones(obj, dummy, also=lambda _co: False):
    base = dummy.joint["spine_01"][2]
    sewing.give_zones(obj, dummy, lambda co, is_cord: is_cord or co.z > base + sewing.TUCKED or also(co))


def make_knee_drawers(dummy, out_dir):
    base = dummy.joint["spine_01"][2]
    end = dummy.joint["thigh_l"][2] - 0.412
    front_z = base + sewing.WAIST["front"] - sewing.DRAWSTRING_BELOW_WAIST
    ease = leg_line([(end, 0.0058), (end + 0.020, 0.0064), (end + 0.055, 0.0150), (end + 0.14, 0.0150), (0.80, 0.0085),
                     (0.90, 0.0050), (base, GAP)])
    most = leg_line([(end, 0.0074), (end + 0.020, 0.0088), (end + 0.055, 0.022), (end + 0.14, 0.021), (0.80, 0.013),
                     (0.90, 0.0075), (base, 0.0040)])

    def places(obj):
        x = sewing.DRAWSTRING_EYELET
        return [(side * x, sewing.on_front(obj, side * x, front_z), front_z) for side in (1.0, -1.0)]

    def cords(work, obj, strip, size):
        sewing.bow(work, sewing.Front(obj, dummy, front_z), strip, size, 1.0, (sewing.DRAWSTRING_EYELET, 0.0), 0.07)

    obj, metres = make_bottom("knee_drawers", dummy, out_dir, 0.412, ease, most, {"grow": 0.055, "bending": 0.3},
                              {"hems": {"hem": 0.022}, "gathered": ("waist", "hem")}, cords, places, merge=0.0085, held_legs=0.020)
    bottom_zones(obj, dummy)
    return obj, metres


def make_shorts(dummy, out_dir):
    base = dummy.joint["spine_01"][2]
    end = dummy.joint["thigh_l"][2] - 0.118
    ease = leg_line([(end, 0.0075), (0.90, 0.0052), (base, GAP)])
    most = leg_line([(end, 0.0110), (0.90, 0.0080), (base, 0.0042)])
    top = base + sewing.WAIST["front"]
    draw, buttons = buttoned(dummy, [top - 0.012, top - 0.045, top - 0.076], 0.0150, top, top - 0.105)
    obj, metres = make_bottom("shorts", dummy, out_dir, 0.118, ease, most, {"grow": 0.035, "bending": 0.4},
                              {"hems": {"hem": 0.011}, "gathered": (), "slubs": 0.35, "strip": "plain", "draw": draw}, buttons)
    bottom_zones(obj, dummy)
    return obj, metres


def make_long_johns(dummy, out_dir):
    base = dummy.joint["spine_01"][2]
    end = dummy.joint["foot_l"][2] + 0.045
    ease = leg_line([(end, 0.0044), (end + 0.05, 0.0056), (0.40, 0.0076), (0.50, 0.0078), (0.80, 0.0062), (0.92, 0.0048), (base, GAP)])
    most = leg_line([(end, 0.0056), (end + 0.05, 0.0080), (0.40, 0.0115), (0.50, 0.0120), (0.80, 0.0100), (0.92, 0.0075), (base, 0.0042)])
    top = base + sewing.WAIST["front"]
    draw, buttons = buttoned(dummy, [top - 0.012, top - 0.048, top - 0.080], 0.0140, top, top - 0.105)
    obj, metres = make_bottom("long_johns", dummy, out_dir, dummy.joint["thigh_l"][2] - end, ease, most,
                              {"grow": 0.028, "bending": 0.8, "gravity": 0.8},
                              {"hems": {"hem": 0.050}, "gathered": (), "ribbed": ("waist", "hem"), "slubs": 0.0, "strip": "plain",
                               "draw": draw}, buttons, merge=0.0165, evenly=True)
    bottom_zones(obj, dummy)
    return obj, metres


# The knot of the hip wrap's sash (from the middle, and from the spine_01 joint up), and how high the sash is.
KNOT = (0.082, -0.022)
SASH = 0.050


def make_hip_wrap(dummy, out_dir):
    base = dummy.joint["spine_01"][2]
    end = dummy.joint["thigh_l"][2] - 0.215
    ease = leg_line([(end, 0.0125), (0.80, 0.0100), (0.90, 0.0060), (base, GAP)])
    most = leg_line([(end, 0.0190), (0.80, 0.0150), (0.90, 0.0085), (base, 0.0040)])
    knot = numpy.array([KNOT[0], base + KNOT[1]])
    edge = {"front": base + sewing.WAIST["front"], "side": base + 0.008, "back": base + sewing.WAIST["back"]}
    middle = dummy.joint["spine_03"][1] - 0.045
    sash_off = GAP + THICKNESS + 0.0022
    sash = sewing.tube_sheet(dummy, edge, {side: z - SASH for side, z in edge.items()}, (76, 5), None, (0.5, 0.3), [38],
                             lambda _z: sash_off)
    of_sash = BVHTree.FromBMesh(sash)
    tails = bmesh.new()
    for side, long, lean in ((1.0, 0.150, 0.016), (-1.0, 0.115, -0.010)):
        rows = []
        for k in range(14):
            down = k / 13.0
            wide = 0.018 + 0.030 * float(smoothstep(numpy.array(down), 0.0, 0.45))
            row = []
            for i in range(5):
                x = knot[0] + side * 0.006 + lean * down + wide * (i / 4.0 - 0.5)
                z = knot[1] - 0.004 - long * down - 0.010 * (i / 4.0) * down * side
                hits = [h[0].y - off for h, off in ((tree.ray_cast(Vector((x, -1.0, z)), Vector((0.0, 1.0, 0.0))), off)
                                                    for tree, off in ((of_sash, 0.0032), (dummy.smooth, 0.0145))) if h[0]]
                row.append(tails.verts.new((x, min(hits) - 0.0014 * (side > 0.0) - 0.0018 * math.cos(i * math.pi) * down, z)))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for i in range(4):
                tails.faces.new((a[i], b[i], b[i + 1], a[i + 1]))
    outwards(tails, dummy)
    of_tails = BVHTree.FromBMesh(tails)
    seam = {tuple(round(c, 6) for c in v.co) for e in sash.edges if e.seam for v in e.verts}
    extra = together(sash, tails)
    for one in extra.edges:
        one.seam = not one.is_boundary and all(tuple(round(c, 6) for c in v.co) in seam for v in one.verts)

    def draw(positions, there, height, light, second):
        x, y, z = (positions[..., i] for i in range(3))
        # The sash and its tails lie on panels of their own, further off than the cloth under them.
        on_sash, on_tails = numpy.zeros(there.shape), numpy.zeros(there.shape, dtype=bool)
        for row, column in zip(*numpy.nonzero(there & (z > base - 0.20))):
            point = Vector(positions[row, column])
            if z[row, column] > base - 0.056 and of_sash.find_nearest(point, 0.0009)[0] is not None:
                on_sash[row, column] = 1.0
            elif of_tails.find_nearest(point, 0.0009)[0] is not None:
                on_tails[row, column] = True
        share, folds = wound(positions, middle, base - 0.052, 0.028, 10)
        height, light, second = draw_wound(share, folds, 0.028, on_sash, height, light, second)
        # The wrap goes over from the one hip to the other thigh, and its folds run to the knot.
        legs = there & (on_sash < 0.5) & ~on_tails & (y < 0.02)
        away = numpy.hypot(x - knot[0], z - knot[1])
        turn = numpy.arctan2(x - knot[0], knot[1] - z)
        pleats = 0.5 * numpy.sin(turn * 17.0 + 1.0) + 0.5 * numpy.sin(turn * 29.0 + 2.2)
        height = height + numpy.where(legs, 0.0016 * pleats * numpy.exp(-away / 0.13) * smoothstep(away, 0.01, 0.05), 0.0)
        over = (knot[1] - 0.012 - z) - (knot[0] + 0.030 - x) * 1.05
        height = height + numpy.where(legs, 0.0016 * smoothstep(-over, -0.0006, 0.0006), 0.0)
        light = light * (1.0 - 0.30 * numpy.where(legs & (over > 0.0), numpy.exp(-numpy.maximum(over, 0.0) / 0.004), 0.0))
        stripe = legs & (((over < -0.0055) & (over > -0.0100)) | ((over < -0.0122) & (over > -0.0134)))
        ends = on_tails & (((knot[1] - z) % 0.034 < 0.005))
        return height, light, numpy.maximum(second, (stripe | ends).astype(numpy.float64)), numpy.zeros_like(second)

    def knots(work, obj, strip, size):
        front = sewing.Front(obj, dummy, 0.0)
        for points, thick in (([(-0.013, 0.006, 0.0015), (-0.005, 0.004, 0.0075), (0.004, -0.001, 0.0080), (0.012, -0.008, 0.0015)], 0.0068),
                              ([(0.012, 0.009, 0.0010), (0.003, 0.004, 0.0050), (-0.004, -0.006, 0.0050), (-0.006, -0.014, 0.0015)], 0.0060)):
            line = sewing.curve([front.at(knot[0] + x, knot[1] + up, out) for x, up, out in points], 0.003)
            sewing.tube(work, line, strip, size, lambda share, thick=thick: thick * (0.55 + 0.45 * math.sin(math.pi * share)))

    obj, metres = make_bottom("hip_wrap", dummy, out_dir, 0.215, ease, most, {"grow": 0.060, "bending": 0.25},
                              {"hems": {"hem": 0.012, "tail": 0.004, "waist": 0.010}, "gathered": (), "seams": False, "slubs": 1.6,
                               "strip": "cloth", "draw": draw}, knots, extra=extra, merge=0.0085)
    # The sash, its knot and its tails go with the trunk: a chest piece hides them, and no tail hangs out from under it.
    bottom_zones(obj, dummy, lambda co: co.z > base - SASH or of_tails.find_nearest(co, 0.0025)[0] is not None)
    return obj, metres


def make_silk_drawers(dummy, out_dir):
    base = dummy.joint["spine_01"][2]
    end = dummy.joint["thigh_l"][2] - 0.135
    ease = leg_line([(end, 0.0100), (0.90, 0.0056), (base, GAP)])
    most = leg_line([(end, 0.0150), (0.90, 0.0085), (base, 0.0040)])
    top = base + sewing.WAIST["front"]

    def draw(positions, there, height, light, second):
        x, y, z = (positions[..., i] for i in range(3))
        height, light = draw_placket(positions, there, height, light, 0.0175, top, top - 0.070)
        # A line of leaves sewn over the hem, in the darker thread.
        turn = numpy.arctan2(y + 0.035, numpy.abs(x) - 0.11)
        along = (turn * 0.095 / 0.017) % 1.0 - 0.5
        up = (z - end - 0.027) / 0.017
        leaf = there & (numpy.abs(up - along * 0.7) < 0.30 * (1.0 - (along * 2.0) ** 2))
        sewn = (leaf | there & (numpy.abs(up + 0.42) < 0.05)).astype(numpy.float64)
        height = height + 0.0005 * build_skin.blur(sewn, 1.0)
        return height, light, numpy.maximum(second, sewn), numpy.zeros_like(second)

    def clasps(work, obj, strip, size):
        front = sewing.Front(obj, dummy, 0.0)
        for z in (top - 0.0125, top - 0.040):
            clasp(work, front, z, strip, size, 0.0025)

    obj, metres = make_bottom("silk_drawers", dummy, out_dir, 0.135, ease, most, {"grow": 0.050, "bending": 0.12, "stiff": 12.0},
                              {"hems": {"hem": 0.009}, "gathered": (), "slubs": 0.0, "strip": "plain", "draw": draw}, clasps)
    bottom_zones(obj, dummy)
    return obj, metres


# --- Close by --------------------------------------------------------------------------------------------------------


def write_knit(path):
    """Knitted wool: each stitch is two threads that lean towards each other at the bottom, in columns."""
    size, (across, up) = sewing.WEAVE_SIZE, KNIT_STITCHES
    rng = numpy.random.default_rng(300)
    y, x = (numpy.mgrid[0:size, 0:size] + 0.5) / size
    column = numpy.floor(x * across).astype(int)
    u = x * across - column
    height = numpy.full((size, size), -0.6)
    thick = 1.0 + 0.10 * rng.normal(size=(across, up))
    for leg, sign in ((0.27, 1.0), (0.73, -1.0)):
        v = y * up + 0.16 * sign
        row = numpy.floor(v)
        share = v - row
        # Each thread begins under the one before.
        for before in (0.0, 1.0):
            at = share + before - 0.5
            line = leg + sign * 0.18 * (0.5 - at)
            width = 0.27 * numpy.clip(1.0 - (at / 1.02) ** 4, 0.0, 1.0) * thick[column % across, (row.astype(int) - int(before)) % up]
            round_ = 1.0 - ((u - line) / numpy.maximum(width, 1e-3)) ** 2
            twist = 0.10 * numpy.sin(2.0 * math.pi * (3.0 * at + 2.2 * (u - line)))
            shape = numpy.where(round_ > 0.0, numpy.sqrt(numpy.maximum(round_, 0.0)) * 0.8 + twist - 0.35 * at, -0.6)
            height = numpy.maximum(height, shape)
    height *= KNIT_STITCH * 0.22
    pixel = across * KNIT_STITCH / size
    for _ in range(3):
        height = sum(numpy.roll(height, step, axis) for step in (-1, 0, 1) for axis in (0, 1)) / 6.0
    right = (numpy.roll(height, -1, 1) - numpy.roll(height, 1, 1)) / (2.0 * pixel)
    down = (numpy.roll(height, -1, 0) - numpy.roll(height, 1, 0)) / (2.0 * pixel)
    normal = numpy.stack([-right, down, numpy.ones_like(down)], axis=-1)
    normal /= numpy.linalg.norm(normal, axis=-1, keepdims=True)
    build_skin.save_pixels(normal * 0.5 + 0.5, path)


MAKERS = {
    "laced_bodice": make_bodice, "knee_drawers": make_knee_drawers,
    "undershirt": make_undershirt, "shorts": make_shorts,
    "wool_shirt": make_wool_shirt, "long_johns": make_long_johns,
    "chest_wrap": make_chest_wrap, "hip_wrap": make_hip_wrap,
    "silk_camisole": make_camisole, "silk_drawers": make_silk_drawers,
}
CLOSE_BY = {KNIT: (KNIT_FILE, write_knit)}


if __name__ == "__main__":
    sewing.build(__file__, __doc__, PIECES, MAKERS, CLOSE_BY)
