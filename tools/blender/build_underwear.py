"""Makes underwear from cloth and fits it to the base body (docs/design/gear.md, "Underwear"; #299).

    tools/blender/run.sh tools/blender/build_underwear.py [--only ID]... [--all] [--force] [--out DIR]

It builds the pieces named with --only, every one with --all, or else only those with a file missing or
draft in tools/asset_manifest.json (docs/design/assets.md). With --out outside the repo's assets/gear/, the
manifest is not read. All of it is made here: no source asset, no .blend.

A piece is sewn in this order, on the neutral body:

1. Its cloth is cut: a sheet round the body, with an edge where the cloth has one and a seam where it is sewn
   (band_sheet(), drawers_sheet()). Its panels are laid flat, which gives the texture coordinates: one unit is
   "uv_metres" of cloth, the same everywhere, and up is up. So the weave has its true size (gear_linen.tres).
2. A finer copy of it falls round the body in Blender's cloth simulation (drape()): a little larger than it was
   cut, and held where a cord or a band holds it, so it folds as cloth does. The piece takes its shape, and a
   normal map the folds that are finer than its faces.
3. Every edge is turned in (hem()), so that the cloth has a thickness, and the cords are laid on (tube()).
4. What is sewn is drawn in the textures (paint()): hems, seams, stitches, the gathers under a drawstring and
   the thicker threads. A height map of it goes into the same normal map.

fit_gear.py then fits it to every shape of the body, as it does with other gear, and keeps it off the skin in
each (keep_off()). It writes, beside what fit_gear.py writes, <id>_normal.webp.

"linen_weave" is the weave of the cloth close by, a normal map that repeats and that every linen piece uses
(gear_linen.tres).
"""

import argparse
import heapq
import math
import os
import sys

import bmesh
import bpy
import numpy
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import build_base_body as body_build  # noqa: E402
import build_placeholder_gear as tailor  # noqa: E402
import build_skin  # noqa: E402
import fit_gear  # noqa: E402

PROG = "build_underwear.py"

PIECES = {
    "linen_chest_band": {
        "name": "Linen chest band", "slot": "under_top", "zones": [], "finish": "linen",
        "tints": {"primary": "#dfcba6", "secondary": "#cfb98f", "trim": "#a98d62"},
    },
    "linen_drawers": {
        "name": "Linen drawers", "slot": "under_bottom", "zones": [], "finish": "linen",
        "tints": {"primary": "#dfcba6", "secondary": "#cfb98f", "trim": "#a98d62"},
    },
}

WEAVE = "linen_weave"
WEAVE_FILE = "linen_weave_normal.webp"
# The threads each way in the texture of the weave, how far apart they lie, and its size (pixels).
WEAVE_THREADS = 32
WEAVE_THREAD = 0.0007
WEAVE_SIZE = 512

# Lengths are in metres.
# How far the outside of the cloth lies off the skin, and how thick the cloth is where it is turned in.
GAP = 0.0036
THICKNESS = 0.0016
TURNED_IN = 0.012
# The sides of the faces of the piece, about, and how often each is halved for the cloth simulation.
FACE = 0.011
FINER = 2

# The chest band: its edges at the front, under the arms and at the back (heights over the spine_03 joint),
# half of its opening at the front, at the bottom and at the top, and the strip of cloth behind that.
BAND_TOP = {"front": 0.183, "side": 0.128, "back": 0.165}
BAND_BOTTOM = {"front": 0.030, "side": 0.024, "back": 0.022}
BAND_OPENING = (0.007, 0.011)
BAND_AROUND = 88
BAND_UP = 15
# How much of a hollow across the body the band spans, as cloth under tension does: at the front, and at the back.
BAND_TAUT = (0.85, 0.3)
PLACKET = 0.026
# The lacing: pairs of eyelets, how far they lie from the opening and from the band's edges.
EYELETS = 5
EYELET_IN = 0.008
EYELET_FROM_EDGE = 0.012

# The drawers: the waist's height over the spine_01 joint at the front and at the back, the legs' ends under
# the thigh joints, how much wider than the skin a leg is at its end, and how far the seam between the legs
# hangs under the body.
WAIST = {"front": 0.002, "back": 0.016}
LEGS_END = 0.155
LEG_EASE = 0.008
CROTCH_DROP = 0.010
DRAWSTRING_BELOW_WAIST = 0.012
DRAWSTRING_EYELET = 0.017
# How far off the skin the cloth may hang: down to a little under a chest piece's hem, which must go over it, and at
# the legs' ends; and these two heights, from the spine_01 joint.
HANGS = (0.004, 0.017)
HANGS_AT = (-0.09, -0.16)
# How near the skin the cloth of the legs may lie: the thigh bulges in front when it is raised.
LEG_GAP = 0.0065
# Where the legs meet the cloth hangs this far under the skin, so that a stride doesn't bring the skin through it; from
# this far under the thighs' joints.
CROTCH_GAP = 0.013
CROTCH_FROM = 0.055
# Over this height above the spine_01 joint a chest piece hides the drawers, with their cord: they count as the torso
# there (its body zone), and a chest piece's hem lies at least 1 cm under it.
TUCKED = -0.036

CORD = 0.0017
CORD_SIDES = 6
CORD_STEP = 0.004
# The length of cord that the texture shows; every cord repeats it. The twist's length divides it.
CORD_STRIP = 0.064
CORD_TWIST = 0.008

ALBEDO_SIZE = 1024
NORMAL_SIZE = 2048
# Between two panels in the textures: the cloth that is turned in lies there.
PANELS_APART = 0.03
HEM = {"hem": 0.014, "waist": 0.024, "opening": 0.013}
STITCH = 0.0042
RIB = 0.0045


# --- Cloth ---------------------------------------------------------------------------------------


def smoothstep(values, low, high):
    share = numpy.clip((values - low) / (high - low), 0.0, 1.0)
    return share * share * (3.0 - 2.0 * share)


def snap_cut(work, value, keep_side=None, among=None):
    """Makes an edge of [work] along the line where value(point) is 0, by moving the nearest vertices onto it
    rather than by cutting slivers off, and with [keep_side] (1 or -1) takes the other side away. [among] (a
    function of a point) limits it. Returns the vertices on the line."""
    values = {v: value(v.co) for v in work.verts if among is None or among(v.co)}
    moves = {}
    for edge in work.edges:
        a, b = edge.verts
        if a not in values or b not in values or values[a] * values[b] >= 0.0:
            continue
        share = values[a] / (values[a] - values[b])
        near, to = (a, a.co.lerp(b.co, share)) if share < 0.5 else (b, a.co.lerp(b.co, share))
        if near not in moves or (to - near.co).length < (moves[near] - near.co).length:
            moves[near] = to
    on = {v for v in values if values[v] == 0.0}
    for vertex, to in moves.items():
        vertex.co = to
        on.add(vertex)
    for vertex in on:
        values[vertex] = 0.0
    for face in list(work.faces):
        corners = [v for v in face.verts if v in on]
        others = [values.get(v, 0.0) for v in face.verts]
        if len(corners) == 2 and min(others) < 0.0 < max(others) \
                and not any(corners[1] in edge.verts for edge in corners[0].link_edges):
            bmesh.utils.face_split(face, *corners)
    if keep_side is not None:
        drop = [f for f in work.faces if min(values.get(v, 0.0) * keep_side for v in f.verts) < 0.0]
        bmesh.ops.delete(work, geom=drop, context="FACES")
        bmesh.ops.delete(work, geom=[v for v in work.verts if not v.link_faces], context="VERTS")
    return {v for v in on if v.is_valid}


def coarser(work, shortest):
    """Makes one point of the ends of each edge of [work] that is shorter than [shortest], a few edges apart at a time, so
    that a row of short edges, as round a wrist, leaves its share of points and not a hole of one large face."""
    for _ in range(40):
        used, chosen = set(), []
        for edge in sorted((e for e in work.edges if e.calc_length() < shortest), key=lambda e: e.calc_length()):
            a, b = edge.verts
            beside = [{e.other_vert(v) for e in v.link_edges} for v in (a, b)]
            if a in used or b in used or len(beside[0] & beside[1]) > 2:
                continue
            chosen.append(edge)
            used |= beside[0] | beside[1]
        if not chosen:
            return
        bmesh.ops.collapse(work, edges=chosen)


def mark_seams(work, vertices):
    for edge in work.edges:
        if not edge.is_boundary and all(v in vertices for v in edge.verts):
            edge.seam = True


def seam_down(start, off, among):
    """The edges of the shortest way from the vertex [start] to an edge of the cloth, by vertices for which
    among(point) is true, that stays near the line where off(point) is 0."""
    best, came, todo = {start: 0.0}, {}, [(0.0, 0, start)]
    count = 0
    while todo:
        cost, _, vertex = heapq.heappop(todo)
        if vertex.is_boundary:
            edges = []
            while vertex in came:
                edge, vertex = came[vertex]
                edges.append(edge)
            return edges
        if cost > best[vertex]:
            continue
        for edge in vertex.link_edges:
            other = edge.other_vert(vertex)
            if not among(other.co):
                continue
            further = cost + edge.calc_length() * (1.0 + abs(off(other.co)) / 0.002)
            if further < best.get(other, math.inf):
                best[other], came[other] = further, (edge, vertex)
                count += 1
                heapq.heappush(todo, (further, count, other))
    sys.exit(f"{PROG}: no way for a seam")


class Dummy:
    """The neutral body the cloth is cut on, without its small bumps."""

    def __init__(self):
        self.body = tailor.Body()
        smooth = tailor.relaxed(self.body)
        self.co = smooth.co
        self.faces = [tuple(face.vertices) for face in self.body.obj.data.polygons]
        # The body as it is, which the cloth must stay off, and the smooth one it is cut on.
        self.bvh = self.body.bvh
        self.smooth = smooth.bvh
        self.joint = self.body.joint

    def off(self, points, gap):
        """[points] moved out to at least [gap] off the skin, a distance or what gives one for a point."""
        out = numpy.array(points, dtype=numpy.float64)
        for i, point in enumerate(out):
            near, normal, _, _ = self.bvh.find_nearest(Vector(point))
            height = (Vector(point) - near).dot(normal)
            least = gap(point) if callable(gap) else gap
            if height < least:
                out[i] += numpy.array(normal) * (least - height)
        return out

    def within(self, points, limit):
        """[points] brought back to less than limit(point) off the skin; what is folded less stays as it is."""
        out = numpy.array(points, dtype=numpy.float64)
        for i, point in enumerate(out):
            near, _, _, _ = self.bvh.find_nearest(Vector(point))
            near = numpy.array(near)
            away = point - near
            height = float(numpy.linalg.norm(away))
            most = limit(point)
            if height > most * 0.6:
                out[i] = near + away / height * most * (0.6 + 0.4 * math.tanh((height - most * 0.6) / (most * 0.4)))
        return out


def hull_radii(radii, angles):
    """The radii of the convex hull round the ring ([angles], [radii]), at the same angles."""
    points = [(r * math.cos(a), r * math.sin(a)) for a, r in zip(angles, radii)]
    order = sorted(range(len(points)), key=lambda i: points[i])
    hull = []
    for sequence in (order, order[::-1]):
        part = []
        for i in sequence:
            while len(part) > 1:
                (ax, ay), (bx, by), (cx, cy) = points[part[-2]], points[part[-1]], points[i]
                if (bx - ax) * (cy - ay) - (by - ay) * (cx - ax) > 0.0:
                    break
                part.pop()
            part.append(i)
        hull += part[:-1]
    out = numpy.zeros(len(points))
    for n, i in enumerate(hull):
        a, b = numpy.array(points[i]), numpy.array(points[hull[(n + 1) % len(hull)]])
        for k, angle in enumerate(angles):
            ray = numpy.array([math.cos(angle), math.sin(angle)])
            system = numpy.array([ray, a - b]).T
            if abs(numpy.linalg.det(system)) < 1e-12:
                continue
            reach, share = numpy.linalg.solve(system, a)
            if reach > 0.0 and -1e-6 <= share <= 1.0 + 1e-6:
                out[k] = max(out[k], reach)
    return numpy.maximum(out, radii)


def around(shape, angle):
    """A height round the body: [shape]'s "front" at the front, "side" and "back"."""
    front = max(math.cos(angle), 0.0) ** 1.5
    back = max(-math.cos(angle), 0.0) ** 1.5
    return shape["side"] + (shape["front"] - shape["side"]) * front + (shape["back"] - shape["side"]) * back


def band_sheet(dummy):
    """The chest band: a strip round the chest, open at the front and sewn at both sides."""
    sides = (round(BAND_AROUND * 0.25), BAND_AROUND - round(BAND_AROUND * 0.25))
    return tube_sheet(dummy, BAND_TOP, BAND_BOTTOM, (BAND_AROUND, BAND_UP), BAND_OPENING, BAND_TAUT, sides,
                      base=dummy.joint["spine_03"][2]), \
        lambda edge: "opening" if abs(edge.verts[0].co.x) < 0.015 and abs(edge.verts[1].co.x) < 0.015 \
        and edge.verts[0].co.y < 0.0 else "hem"


def tube_sheet(dummy, top, bottom, faces, opening, taut, seams, ease=lambda _z: GAP, base=0.0):
    """A strip round the trunk between the heights [bottom] and [top] (around()) over [base], of [faces] (around, up). It is open at
    the front, where [opening] is half of the gap (at the bottom, at the top), or closed there when that is None.
    [taut] is as BAND_TAUT, [seams] are the columns where it is sewn, and ease(height) how far it lies off the skin.
    Angle 0 is the front."""
    around_, up = faces
    middle = numpy.array([0.0, dummy.joint["spine_03"][1] - 0.045])
    angles = numpy.linspace(0.0, 2.0 * math.pi, around_, endpoint=False)
    heights = numpy.array([[base + around(bottom, a) + (around(top, a) - around(bottom, a)) * k / up
                            for a in angles] for k in range(up + 1)])
    radii = numpy.zeros_like(heights)
    for k in range(up + 1):
        for i, a in enumerate(angles):
            ray = Vector((math.sin(a), -math.cos(a), 0.0))
            hit = dummy.smooth.ray_cast(Vector((*middle, heights[k, i])), ray)
            radii[k, i] = hit[3]
        hull = hull_radii(radii[k], angles)
        front = 0.5 + 0.5 * numpy.cos(angles)
        radii[k] += (hull - radii[k]) * (taut[1] + (taut[0] - taut[1]) * front)
    for _ in range(6):
        padded = numpy.concatenate([radii[:1], radii, radii[-1:]])
        soft = (padded[:-2] + 2.0 * padded[1:-1] + padded[2:]) / 4.0
        soft = (numpy.roll(soft, 1, 1) + 2.0 * soft + numpy.roll(soft, -1, 1)) / 4.0
        radii = numpy.maximum(soft, radii - 0.001)
    radii += numpy.vectorize(ease)(heights)

    def point(k, angle):
        at = angle / (2.0 * math.pi) * around_
        i = int(math.floor(at))
        share = at - i
        i, j = i % around_, (i + 1) % around_
        r = radii[k, i] * (1.0 - share) + radii[k, j] * share
        z = heights[k, i] * (1.0 - share) + heights[k, j] * share
        return Vector((middle[0] + math.sin(angle) * r, middle[1] - math.cos(angle) * r, z))

    work = bmesh.new()
    rows = []
    for k in range(up + 1):
        if opening is None:
            row = [work.verts.new(point(k, 2.0 * math.pi * i / around_)) for i in range(around_)]
            rows.append(row + row[:1])
            continue
        half = opening[0] + (opening[1] - opening[0]) * k / up
        start = math.asin(half / radii[k, 0])
        rows.append([work.verts.new(point(k, start + (2.0 * math.pi - 2.0 * start) * i / around_))
                     for i in range(around_ + 1)])
    for k in range(up):
        for i in range(around_):
            work.faces.new((rows[k][i], rows[k][i + 1], rows[k + 1][i + 1], rows[k + 1][i]))
    for column in seams:
        mark_seams(work, {row[column] for row in rows})
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    return work


def waist_height(dummy, y):
    """The height of the drawers' waist, at the front, the back or between."""
    front, back = (dummy.joint["spine_01"][2] + WAIST[side] for side in ("front", "back"))
    return front + (back - front) * float(smoothstep(numpy.array(y - dummy.joint["pelvis"][1]), -0.09, 0.09))


def drawers_sheet(dummy, legs_end=LEGS_END, ease=None, merge=0.007, evenly=False):
    """The drawers: cut from the smooth body's own faces, halved until they are small, and widened down the
    legs. Sewn up the middle, front and back, and inside the legs. The legs end [legs_end] under the thigh joints;
    ease(height) is how far they lie off the skin. Points nearer to each other than [merge] become one, with [evenly] as
    in coarser()."""
    joint = dummy.joint
    waist_back = joint["spine_01"][2] + WAIST["back"]
    end = joint["thigh_l"][2] - legs_end
    names = dummy.body.names
    zones = dummy.body.zones
    wanted = {names.index(name) for name in ("torso", "hips", "thighs", "shins")}
    work = bmesh.new()
    verts = [work.verts.new(co) for co in dummy.co]
    for face in dummy.faces:
        if all(zones[i] in wanted for i in face) and end - 0.05 < dummy.co[list(face), 2].mean() < waist_back + 0.05:
            work.faces.new([verts[i] for i in face])
    bmesh.ops.delete(work, geom=[v for v in work.verts if not v.link_faces], context="VERTS")
    if evenly:
        coarser(work, merge)
    else:
        bmesh.ops.dissolve_degenerate(work, edges=work.edges, dist=merge)
    bmesh.ops.triangulate(work, faces=[f for f in work.faces if len(f.verts) > 4])
    bmesh.ops.subdivide_edges(work, edges=work.edges, cuts=1, use_grid_fill=True, smooth=0.0)
    snap_cut(work, lambda co: co.x)
    snap_cut(work, lambda co: co.z - waist_height(dummy, co.y), keep_side=-1)
    snap_cut(work, lambda co: co.z - end, keep_side=1)
    # Between the legs the cloth hangs lower, and down the legs it is wider.
    crotch = min(v.co.z for v in work.verts if abs(v.co.x) < 1e-4)
    work.normal_update()
    centre = {v for v in work.verts if abs(v.co.x) < 1e-4}
    for vertex in work.verts:
        co = vertex.co.copy()
        down = float(smoothstep(numpy.array(crotch + 0.12 - co.z), 0.0, 0.12 + crotch - end))
        vertex.co = co + vertex.normal * (GAP + LEG_EASE * down if ease is None else ease(co.z))
        under = max(0.0, 1.0 - abs(co.x) / 0.05) * max(0.0, 1.0 - max(co.z - crotch, 0.0) / 0.05)
        vertex.co.z -= CROTCH_DROP * under
        if vertex in centre:
            vertex.co.x = 0.0
        elif abs(vertex.co.x) < 0.0035 or vertex.co.x * co.x < 0.0:
            vertex.co.x = math.copysign(0.0035, co.x)
    inner = [v for v in work.verts if not v.is_boundary]
    for _ in range(12):
        bmesh.ops.smooth_vert(work, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        moved = dummy.off([v.co for v in work.verts], GAP)
        for vertex, co in zip(work.verts, moved):
            vertex.co = Vector((0.0 if vertex in centre else co[0], co[1], co[2]))
    # The seams: up the middle, and inside each leg from there to its end.
    mark_seams(work, centre)
    lowest = min(centre, key=lambda v: v.co.z)
    # A long leg's seam goes on along the inside of the leg's bones.
    bones = [joint[name] for name in ("foot_l", "calf_l")] + [(0.07, lowest.co.y - 0.016, lowest.co.z - 0.1)]
    bones = numpy.array(bones + [(0.07, lowest.co.y, lowest.co.z)])
    for side in (1.0, -1.0):
        def off(co):
            if legs_end < 0.2:
                return co.y - lowest.co.y - (co.z - lowest.co.z) * 0.16
            return co.y - float(numpy.interp(co.z, bones[:, 2], bones[:, 1]))

        def leg(co, side=side):
            wide = 0.07 if legs_end < 0.2 else float(numpy.interp(co.z, bones[:, 2], bones[:, 0]))
            return -1e-5 <= co.x * side < wide and co.z < lowest.co.z + 0.012

        snap_cut(work, off, among=leg)
        for edge in seam_down(lowest, off, leg):
            edge.seam = True
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    over = lowest.co.z + 0.05
    return work, lambda edge: "waist" if edge.verts[0].co.z > over else "hem"


# --- The panels, laid flat --------------------------------------------------------------------------


def lay_flat(obj):
    """Unwraps [obj] along its seams, each panel at the size of its cloth and the right way up, and places
    them side by side in the unit square. Returns how many metres one unit is, and where there is room for
    the cord (its strip's lower left corner)."""
    mesh = obj.data
    fit_gear.activate(obj)
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", fill_holes=False, margin=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    work = bmesh.new()
    work.from_mesh(mesh)
    layer = work.loops.layers.uv.active
    panels = []
    seen = set()
    for face in work.faces:
        if face in seen:
            continue
        panel, todo = [], [face]
        seen.add(face)
        while todo:
            one = todo.pop()
            panel.append(one)
            for edge in one.edges:
                for other in edge.link_faces:
                    if not edge.seam and other not in seen:
                        seen.add(other)
                        todo.append(other)
        panels.append(panel)
    placed = []
    for panel in panels:
        loops = [loop for face in panel for loop in face.loops]
        uv = numpy.array([loop[layer].uv for loop in loops])
        height = numpy.array([loop.vert.co.z for loop in loops])
        flat = sum(abs(sum(a[layer].uv.cross(b[layer].uv) for a, b in zip(f.loops, list(f.loops)[1:] + [f.loops[0]]))) / 2
                   for f in panel)
        uv *= math.sqrt(sum(face.calc_area() for face in panel) / flat)
        uv -= uv.mean(0)
        slope = numpy.linalg.lstsq(uv, height - height.mean(), rcond=None)[0]
        turn = math.atan2(slope[0], slope[1])
        uv = uv @ numpy.array([[math.cos(turn), math.sin(turn)], [-math.sin(turn), math.cos(turn)]])
        uv -= uv.min(0)
        placed.append((loops, uv, uv.max(0)))
    # In rows, the widest first, in the smallest square that holds them and the strip of cord.
    placed.sort(key=lambda panel: (-round(panel[2][1], 3), -panel[2][0]))
    size = 0.2
    while True:
        at, row = [PANELS_APART / 2.0, PANELS_APART / 2.0], 0.0
        corners = []
        for _, _, extent in placed + [(None, None, numpy.array([CORD_STRIP, 0.02]))]:
            if at[0] + extent[0] + PANELS_APART / 2.0 > size:
                at = [PANELS_APART / 2.0, at[1] + row + PANELS_APART]
                row = 0.0
            corners.append(tuple(at))
            at[0] += extent[0] + PANELS_APART
            row = max(row, extent[1])
        widest = max(panel[2][0] for panel in placed) + PANELS_APART
        if widest <= size and at[1] + row + PANELS_APART / 2.0 <= size:
            break
        size += 0.01
    for (loops, uv, _), corner in zip(placed, corners):
        for loop, value in zip(loops, uv):
            loop[layer].uv = (value + numpy.array(corner)) / size
    work.to_mesh(mesh)
    work.free()
    return size, numpy.array(corners[-1])


# --- How it falls -----------------------------------------------------------------------------------


def finer(obj, levels):
    """A copy of [obj] with each face cut in four, [levels] times; its first vertices are [obj]'s."""
    mesh = obj.data.copy()
    work = bmesh.new()
    work.from_mesh(mesh)
    source = work.verts.layers.int.new("source")
    for vertex in work.verts:
        vertex[source] = vertex.index + 1
    for _ in range(levels):
        bmesh.ops.subdivide_edges(work, edges=work.edges, cuts=1, use_grid_fill=True)
    work.verts.index_update()
    came = {v[source] - 1: v.index for v in work.verts if v[source] > 0}
    # What was put in between has the number of one of its ends: only the first of each counts.
    first = {}
    for v in work.verts:
        if v[source] > 0 and v[source] - 1 not in first and (v.co - obj.data.vertices[v[source] - 1].co).length < 1e-7:
            first[v[source] - 1] = v.index
    del came
    work.to_mesh(mesh)
    work.free()
    copy = bpy.data.objects.new(obj.name + "_fine", mesh)
    bpy.context.collection.objects.link(copy)
    return copy, numpy.array([first[i] for i in range(len(obj.data.vertices))])


def drape(obj, dummy, held, settings):
    """Lets [obj] fall round the body: it grows by settings["grow"], a share of its size, and folds, with the
    vertices for which held(point) is above 0 held that much. It changes [obj]'s vertices."""
    collider_mesh = bpy.data.meshes.new("dummy")
    collider_mesh.from_pydata(dummy.body.points.tolist(), [], dummy.faces)
    collider = bpy.data.objects.new("dummy", collider_mesh)
    bpy.context.collection.objects.link(collider)
    collider.modifiers.new("Collision", "COLLISION")
    collider.collision.thickness_outer = GAP * 0.55
    collider.collision.cloth_friction = 12.0
    pins = obj.vertex_groups.new(name="held")
    rng = numpy.random.default_rng(299)
    for vertex in obj.data.vertices:
        weight = held(vertex.co)
        if weight > 0.0:
            pins.add([vertex.index], weight, "REPLACE")
        else:
            # Cloth has no reason to fold one way or the other without it.
            soft = noise.noise(vertex.co * 38.0 + Vector((7.0, 1.0, 3.0)))
            vertex.co += vertex.normal * (0.0006 * (1.0 + soft) + 0.0001 * rng.random())
    cloth = obj.modifiers.new("Cloth", "CLOTH")
    values = cloth.settings
    values.quality = settings["quality"]
    values.mass = 0.0006
    values.tension_stiffness = values.compression_stiffness = settings["stiff"]
    values.shear_stiffness = settings["stiff"] * 0.5
    values.bending_stiffness = settings["bending"]
    values.vertex_group_mass = "held"
    values.pin_stiffness = 5.0
    values.shrink_min = -settings["grow"]
    values.effector_weights.gravity = settings["gravity"]
    cloth.collision_settings.distance_min = 0.0012
    cloth.collision_settings.collision_quality = 3
    cloth.collision_settings.use_self_collision = True
    cloth.collision_settings.self_distance_min = 0.0012
    cloth.point_cache.frame_end = settings["frames"]
    scene = bpy.context.scene
    for frame in range(1, settings["frames"] + 1):
        scene.frame_set(frame)
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    fallen = body_build.coords(evaluated.data)
    obj.modifiers.remove(cloth)
    scene.frame_set(1)
    bpy.data.objects.remove(collider)
    before = body_build.coords(obj.data)
    moved = numpy.linalg.norm(fallen - before, axis=1)
    print(f"{PROG}: {obj.name}: {len(fallen)} vertices of cloth moved {moved.mean() * 1000:.1f} mm, at most "
          f"{moved.max() * 1000:.1f} mm")
    if not numpy.isfinite(fallen).all() or moved.max() > 0.06:
        sys.exit(f"{PROG}: {obj.name}: the cloth fell apart")
    if "limit" in settings:
        fallen = dummy.within(fallen, settings["limit"])
    body_build.set_coords(obj.data, dummy.off(fallen, settings.get("gap", GAP * 0.9)))


# --- Edges and cords -------------------------------------------------------------------------------


def hem(obj, size):
    """Turns every edge of [obj]'s cloth in: THICKNESS thick, and TURNED_IN deep on the inside. In the
    textures it goes on outwards from the panel's edge."""
    work = bmesh.new()
    work.from_mesh(obj.data)
    layer = work.loops.layers.uv.active
    work.normal_update()
    tree = BVHTree.FromBMesh(work)
    edges = [edge for edge in work.edges if edge.is_boundary]
    faces = {edge: edge.link_loops[0] for edge in edges}
    out, uv_out = {}, {}
    for edge, loop in faces.items():
        # Out of the face, square to the edge: in the cloth's plane, and in the textures.
        along = (loop.link_loop_next.vert.co - loop.vert.co).normalized()
        away = along.cross(loop.face.normal)
        flat = loop.link_loop_next[layer].uv - loop[layer].uv
        flat_away = Vector((flat.y, -flat.x)).normalized()
        for corner, vertex in ((loop, loop.vert), (loop.link_loop_next, loop.link_loop_next.vert)):
            out[vertex] = out.get(vertex, Vector()) + away
            key = (vertex, corner[layer].uv.copy().freeze())
            uv_out[key] = uv_out.get(key, Vector((0.0, 0.0))) + flat_away
    rings = {}
    for vertex, away in out.items():
        away = away.normalized()
        inwards = -vertex.normal
        deep, normal, _, _ = tree.find_nearest(vertex.co - away * TURNED_IN)
        rings[vertex] = [(vertex.co + inwards * THICKNESS * 0.25 + away * THICKNESS * 0.3, 0.0008),
                         (vertex.co + inwards * THICKNESS * 0.8 + away * THICKNESS * 0.2, 0.0018),
                         (deep - normal * THICKNESS, 0.0018 + TURNED_IN)]
    made = {vertex: [vertex] + [work.verts.new(co) for co, _ in ring] for vertex, ring in rings.items()}
    for edge, loop in faces.items():
        a, b = loop.link_loop_next, loop
        ends = [(corner.vert, corner[layer].uv.copy().freeze()) for corner in (a, b)]
        for step in range(3):
            face = work.faces.new((made[a.vert][step], made[b.vert][step], made[b.vert][step + 1], made[a.vert][step + 1]))
            face.smooth = True
            face.material_index = 1
            far = [0.0] + [reach for _, reach in rings[a.vert]]
            for corner, (end, ring) in zip(face.loops, ((0, step), (1, step), (1, step + 1), (0, step + 1))):
                uv = ends[end][1]
                corner[layer].uv = uv + uv_out[ends[end]].normalized() * (far[ring] / size)
    work.to_mesh(obj.data)
    work.free()


def curve(points, step=CORD_STEP):
    """A smooth line through [points] (Catmull-Rom), a point each [step] of its length."""
    points = [numpy.array(p, dtype=numpy.float64) for p in points]
    points = [2.0 * points[0] - points[1]] + points + [2.0 * points[-1] - points[-2]]
    dense = []
    for a, b, c, d in zip(points, points[1:], points[2:], points[3:]):
        for t in numpy.linspace(0.0, 1.0, 24, endpoint=False):
            dense.append(0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t
                                + (3.0 * b - a - 3.0 * c + d) * t ** 3))
    dense = numpy.array(dense + [points[-2]])
    length = numpy.concatenate([[0.0], numpy.cumsum(numpy.linalg.norm(numpy.diff(dense, axis=0), axis=1))])
    at = numpy.linspace(0.0, length[-1], max(2, int(round(length[-1] / step)) + 1))
    return numpy.stack([numpy.interp(at, length, dense[:, i]) for i in range(3)], axis=1)


def tube(work, line, strip, size, radius=None):
    """Lays a cord along [line] (points) in the bmesh [work]; [radius] gives its radius at a share of its
    length. In the textures it runs along the strip of cord at [strip]."""
    radius = radius or (lambda _share: CORD)
    layer = work.loops.layers.uv.verify()
    line = numpy.array(line)
    along = numpy.gradient(line, axis=0)
    along /= numpy.linalg.norm(along, axis=1, keepdims=True)
    side = numpy.cross(along[0], (0.0, 1.0, 0.0) if abs(along[0][1]) < 0.9 else (1.0, 0.0, 0.0))
    rings, lengths = [], [0.0]
    for i, point in enumerate(line):
        side = side - along[i] * (side @ along[i])
        side /= numpy.linalg.norm(side)
        up = numpy.cross(along[i], side)
        r = radius(i / (len(line) - 1))
        rings.append([work.verts.new(point + r * (math.cos(a) * side + math.sin(a) * up))
                      for a in (2.0 * math.pi * k / CORD_SIDES for k in range(CORD_SIDES))])
        if i:
            lengths.append(lengths[-1] + float(numpy.linalg.norm(line[i] - line[i - 1])))
    round_ = 2.0 * math.pi * CORD
    for i in range(len(rings) - 1):
        start = lengths[i] % (CORD_STRIP - 2.0 * CORD_STEP)
        for k in range(CORD_SIDES):
            j = (k + 1) % CORD_SIDES
            face = work.faces.new((rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]))
            face.smooth = True
            face.material_index = 2
            for corner, (u, v) in zip(face.loops, ((0, k), (0, k + 1), (1, k + 1), (1, k))):
                corner[layer].uv = ((strip[0] + start + u * (lengths[i + 1] - lengths[i])) / size,
                                    (strip[1] + 0.003 + v / CORD_SIDES * round_) / size)
    for ring, turn in ((rings[0], -1), (rings[-1], 1)):
        face = work.faces.new(ring[::turn])
        face.material_index = 2
        for corner in face.loops:
            corner[layer].uv = strip / size + numpy.array([0.004, 0.004]) / size


def knotted(share):
    """A cord's radius with a knot at its end, and the end that sticks out of it."""
    return CORD * (1.0 + 1.1 * math.exp(-((share - 0.92) / 0.035) ** 2) - 0.25 * float(share > 0.97))


class Front:
    """Places cords on the front of a piece: (to the character's left, up, out of the cloth), in metres
    from a point on the middle of its front."""

    def __init__(self, obj, dummy, height):
        self.tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
        self.dummy = dummy
        self.height = height

    def at(self, x, up, out):
        start = Vector((x, -1.0, self.height + up))
        hits = [h for h in (tree.ray_cast(start, Vector((0.0, 1.0, 0.0))) for tree in (self.tree, self.dummy.bvh)) if h[0]]
        point, normal, _, _ = min(hits, key=lambda h: h[0].y)
        # A little up or down is as good: the cord is not to jump at every fold.
        normal = (normal if normal.y < 0.0 else -normal)
        normal = (normal + Vector((0.0, -2.0, 0.0))).normalized()
        return numpy.array(point + normal * out)

    def line(self, points):
        return curve([self.at(*point) for point in points])


def bow(work, front, strip, size, scale, eyelet, tails):
    """A cord out of two eyelets, tied in a bow in the middle."""
    s = scale
    for side in (1.0, -1.0):
        def on(points, side=side):
            return [(x * side * s, up * s, out) for x, up, out in points]
        tube(work, front.line([(eyelet[0] * side, eyelet[1], -0.001), (eyelet[0] * side * 0.8, eyelet[1] + 0.0005, 0.0022),
                               (eyelet[0] * side * 0.4, eyelet[1] * 0.4, 0.0028), (0.0, 0.0, 0.0032)]), strip, size)
        # One loop is larger than the other, and hangs lower: tied by hand.
        big = 1.0 if side > 0.0 else 0.86
        loop = [(0.0, 0.001, 0.0035), (0.012, 0.003, 0.0055), (0.028, -0.003, 0.0065), (0.037, -0.014, 0.0050),
                (0.034, -0.024, 0.0036), (0.024, -0.022, 0.0032), (0.011, -0.009, 0.0034), (0.0, -0.001, 0.0035)]
        tube(work, front.line(on([(x * big, up * big - 0.002 * float(side < 0.0), out) for x, up, out in loop])), strip, size)
        length = tails if side > 0.0 else tails * 0.84
        tail = [(0.0, 0.0, 0.0042), (0.004, -0.008, 0.0046), (0.009, -length * 0.4 / s, 0.0030),
                (0.008 if side > 0 else 0.014, -length * 0.75 / s, 0.0026), (0.012, -length / s, 0.0028)]
        tube(work, front.line(on(tail)), strip, size, knotted)
    # The knot: the cord round itself.
    knot = [(-0.0042, 0.0012, 0.0036), (-0.002, 0.0006, 0.0062), (0.002, -0.0006, 0.0062), (0.0042, -0.0012, 0.0036)]
    tube(work, curve([front.at(*p) for p in knot], 0.0014), strip, size, lambda t: CORD * (1.1 + 0.75 * math.sin(math.pi * t)))


def add_cords(obj, lay):
    """Joins the cords that lay(work) puts in a bmesh into [obj]."""
    work = bmesh.new()
    work.from_mesh(obj.data)
    lay(work)
    work.normal_update()
    work.to_mesh(obj.data)
    work.free()


# --- What is drawn on it -------------------------------------------------------------------------


def over_triangles(mesh, size, values, faces=None):
    """[values] (one row per vertex) drawn in a texture of [size] pixels by the mesh's coordinates in it (rows
    from the top), and where there is any."""
    mesh.calc_loop_triangles()
    uv = numpy.zeros(len(mesh.loops) * 2)
    mesh.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    uv = numpy.stack([uv[:, 0], 1.0 - uv[:, 1]], axis=1) * size - 0.5
    out = numpy.zeros((size, size, values.shape[1]))
    there = numpy.zeros((size, size), dtype=bool)
    for triangle in mesh.loop_triangles:
        if faces is not None and not faces(triangle):
            continue
        a, b, c = uv[list(triangle.loops)]
        low = numpy.clip(numpy.floor(numpy.minimum(numpy.minimum(a, b), c)).astype(int), 0, size - 1)
        high = numpy.clip(numpy.ceil(numpy.maximum(numpy.maximum(a, b), c)).astype(int), 0, size - 1)
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(area) < 1e-9:
            continue
        y, x = numpy.mgrid[low[1]:high[1] + 1, low[0]:high[0] + 1]
        u = ((b[0] - x) * (c[1] - y) - (b[1] - y) * (c[0] - x)) / area
        v = ((c[0] - x) * (a[1] - y) - (c[1] - y) * (a[0] - x)) / area
        inside = (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1.0 + 1e-6)
        rows, columns = y[inside], x[inside]
        weights = numpy.stack([u[inside], v[inside], 1.0 - u[inside] - v[inside]], axis=1)
        out[rows, columns] = weights @ values[list(triangle.vertices)]
        there[rows, columns] = True
    return out, there


def edge_lines(mesh, kind_of):
    """The panels' edges as lines in the textures: kind ("hem", "waist", "opening" or "seam") -> a list of
    lines, each a list of points (0..1)."""
    work = bmesh.new()
    work.from_mesh(mesh)
    layer = work.loops.layers.uv.active
    following = {}
    for edge in work.edges:
        kind = kind_of(edge) if edge.is_boundary else "seam" if edge.seam else None
        if kind is None:
            continue
        for loop in edge.link_loops:
            a = tuple(round(v, 6) for v in loop[layer].uv)
            b = tuple(round(v, 6) for v in loop.link_loop_next[layer].uv)
            following[(kind, a)] = b
    work.free()
    lines = {}
    ends = set((kind, b) for (kind, _), b in following.items())
    for start in sorted(following, key=lambda key: (key in ends, key)):
        if start not in following:
            continue
        kind, point = start
        line = [point]
        while (kind, point) in following:
            point = following.pop((kind, point))
            line.append(point)
        lines.setdefault(kind, []).append(numpy.array(line))
    return lines


def distances(lines, size, metres, reach):
    """How far each pixel is from the nearest of [lines], up to [reach], and how far along it that is (metres)."""
    away = numpy.full((size, size), reach)
    along = numpy.zeros((size, size))
    border = int(math.ceil(reach / metres * size)) + 1
    start = 0.0
    for line in lines:
        points = numpy.stack([line[:, 0], 1.0 - line[:, 1]], axis=1) * size - 0.5
        for a, b in zip(points, points[1:]):
            low = numpy.clip(numpy.floor(numpy.minimum(a, b)).astype(int) - border, 0, size)
            high = numpy.clip(numpy.ceil(numpy.maximum(a, b)).astype(int) + border + 1, 0, size)
            y, x = numpy.mgrid[low[1]:high[1], low[0]:high[0]]
            step = b - a
            length = float(numpy.linalg.norm(step))
            if length < 1e-9:
                continue
            share = numpy.clip(((x - a[0]) * step[0] + (y - a[1]) * step[1]) / length ** 2, 0.0, 1.0)
            far = numpy.hypot(x - a[0] - share * step[0], y - a[1] - share * step[1]) * metres / size
            window = (slice(low[1], high[1]), slice(low[0], high[0]))
            nearer = far < away[window]
            away[window][nearer] = far[nearer]
            along[window][nearer] = (start + share * length * metres / size)[nearer]
            start += length * metres / size
        start += 0.1
    return away, along


def wavy(at, lengths, seed):
    """A smooth random line through 0, -1..1 about: [at] metres along, with waves of these [lengths]."""
    rng = numpy.random.default_rng(seed)
    out = numpy.zeros_like(at)
    for length in lengths:
        values = rng.normal(size=4096)
        x = at / length
        i = numpy.floor(x).astype(int)
        t = x - i
        t = t * t * (3.0 - 2.0 * t)
        out += values[i % 4096] * (1.0 - t) + values[(i + 1) % 4096] * t
    return out / math.sqrt(len(lengths))


def stitches(away, along, at):
    """A row of stitches [at] metres from an edge: 1 in the middle of each."""
    lengthways = numpy.abs((along / STITCH) % 1.0 - 0.5) / 0.32
    across = numpy.abs(away - at) / 0.0007
    return numpy.clip(1.0 - numpy.maximum(lengthways, across) ** 4, 0.0, 1.0)


def threads(size, metres, seed):
    """The threads of hand-spun linen that are thicker than the others here and there, along and across, 0..1."""
    rng = numpy.random.default_rng(seed)
    total = numpy.zeros((size, size))
    for turned in (False, True):
        field = numpy.zeros((size, size))
        for _ in range(int(2600 * metres * metres / 0.36)):
            row, start = rng.integers(size), rng.integers(size)
            length = int(size * rng.uniform(0.008, 0.05) / metres)
            shape = numpy.sin(numpy.linspace(0.0, math.pi, max(length, 3))) * rng.uniform(0.25, 1.0)
            field[row, (start + numpy.arange(len(shape))) % size] += shape
        total += field.T if turned else field
    return numpy.clip(total, 0.0, 1.0)


def paint(mesh, kind_of, metres, strip, size, eyelets, look):
    """The height (metres) of what is sewn, the light and dark of the cloth, and the tint channels. [look] is as sew()'s."""
    positions, there = over_triangles(mesh, size, body_build.coords(mesh))
    lines = edge_lines(mesh, kind_of)
    height = numpy.zeros((size, size))
    light = numpy.ones((size, size))
    second = numpy.zeros((size, size))
    hems, gathered = dict(HEM, **look.get("hems", {})), look.get("gathered", ("waist",))
    for kind, group in lines.items():
        if kind == "seam" and not look.get("seams", True):
            continue
        if kind == "seam":
            # Two panels sewn together, turned to one side and sewn down: a groove, and a ridge along it.
            away, along = distances(group, size, metres, 0.02)
            pucker = 0.75 + 0.25 * wavy(along, [0.006], 31)
            height += 0.0007 * numpy.exp(-((away - 0.0035) / 0.0026) ** 2) * pucker
            height -= 0.0008 * numpy.exp(-(away / 0.0011) ** 2)
            sewn = stitches(away, along, 0.0055)
            height -= 0.0004 * sewn
            light *= 1.0 - 0.30 * numpy.exp(-(away / 0.0010) ** 2) - 0.12 * sewn
            continue
        deep = hems[kind]
        reach = 0.09 if kind in gathered else 0.05
        away, along = distances(group, size, metres, reach)
        sewn = stitches(away, along, deep - 0.0022)
        pucker = wavy(along, [0.005, 0.011], 7) * 0.00035
        height += (0.0008 + pucker) * (1.0 - smoothstep(away, deep - 0.0008, deep + 0.0012))
        height -= 0.0005 * numpy.exp(-((away - deep + 0.0022) / 0.0013) ** 2) + 0.0004 * sewn
        light *= 1.0 - 0.20 * numpy.exp(-((away - deep - 0.0006) / 0.0011) ** 2) - 0.12 * sewn
        second = numpy.maximum(second, (away < deep).astype(numpy.float64))
        # Small creases run out of the stitches; under a drawstring the cloth is gathered.
        fade = numpy.exp(-numpy.maximum(away - deep, 0.0) / 0.009) * (1.0 - smoothstep(away, reach * 0.6, reach)) * smoothstep(away, deep - 0.001, deep + 0.004)
        height += 0.0005 * fade * wavy(along, [0.008, 0.013], 11)
        if kind in look.get("ribbed", ()):
            ribs = numpy.cos(2.0 * math.pi * along / RIB) * (1.0 - smoothstep(away, deep - 0.002, deep))
            height += 0.0005 * ribs
            light *= 1.0 + 0.05 * ribs
        if kind in gathered:
            gathers = wavy(along, [0.010, 0.016, 0.027], 23)
            fade = numpy.exp(-numpy.maximum(away - deep, 0.0) / 0.034) * (1.0 - smoothstep(away, reach * 0.6, reach))
            height += 0.0016 * gathers * fade * (0.35 + 0.65 * smoothstep(away, 0.0, deep + 0.006))
            light *= 1.0 + 0.07 * numpy.clip(gathers, -1.5, 1.0) * fade
    for centre in eyelets:
        far = numpy.linalg.norm(positions - numpy.array(centre), axis=2)
        far[~there] = 1.0
        height += 0.0009 * numpy.exp(-((far - 0.0034) / 0.0011) ** 2) - 0.0012 * numpy.exp(-(far / 0.0019) ** 2)
        light *= 1.0 - 0.75 * numpy.exp(-(far / 0.0021) ** 4) - 0.10 * numpy.exp(-((far - 0.0051) / 0.0009) ** 2)
        # The cord pulls at it: creases run off to the side.
        aside = numpy.abs(positions[..., 0]) - abs(centre[0])
        same = there & (positions[..., 0] * centre[0] > 0.0) & (positions[..., 1] < 0.0) & (aside > 0.0)
        across = (positions[..., 2] - centre[2]) / (0.0045 + 0.10 * numpy.maximum(aside, 0.0))
        pull = numpy.exp(-across ** 2) * numpy.exp(-aside / 0.045) * smoothstep(aside, 0.003, 0.010)
        height += numpy.where(same, 0.0013 * pull, 0.0)
    third = numpy.zeros((size, size))
    if "draw" in look:
        height, light, second, third = look["draw"](positions, there, height, light, second)
    slubs = threads(size, metres, 5) * look.get("slubs", 1.0)
    height += 0.00012 * build_skin.blur(slubs, 0.8) * 2.0
    light *= 1.0 - 0.10 * build_skin.blur(slubs, 0.7)
    # It was washed often: larger, faint patches.
    y, x = numpy.mgrid[0:size, 0:size] * metres / size
    patches = numpy.zeros((size, size))
    rng = numpy.random.default_rng(17)
    for _ in range(14):
        across, up, turn = rng.normal(0.0, 45.0), rng.normal(0.0, 30.0), rng.uniform(0.0, 7.0)
        patches += numpy.sin(across * x + up * y + turn)
    light *= 1.0 + 0.012 * patches

    # The cord: strands that turn round each other.
    left, low = strip / metres * size
    rows, columns = numpy.mgrid[0:size, 0:size]
    u, v = (columns + 0.5 - left) * metres / size, (size - rows - 0.5 - low) * metres / size
    cord = (u > -0.006) & (u < CORD_STRIP + 0.006) & (v > -0.006) & (v < 0.020)
    turns = u / CORD_TWIST + (v - 0.003) / (2.0 * math.pi * CORD)
    strand = numpy.abs(numpy.sin(math.pi * turns * 1.0))
    if look.get("strip", "cord") == "cord":
        height[cord] = (0.0009 * numpy.sqrt(strand))[cord]
        light[cord] = (0.62 + 0.38 * strand ** 0.6)[cord]
    elif look["strip"] == "cloth":
        # Twisted cloth: folds that run along it.
        folds = numpy.abs(numpy.sin(math.pi * ((v - 0.003) / 0.0036 + u / 0.05)))
        height[cord] = (0.0012 * numpy.sqrt(folds))[cord]
        light[cord] = (0.70 + 0.30 * folds ** 0.6)[cord]
    else:
        height[cord], light[cord] = 0.0, 1.0
    light *= 0.90
    mask = numpy.zeros((size, size, 4))
    mask[..., 0] = 1.0 - numpy.maximum(second, third)
    mask[..., 1] = numpy.where(third > 0.5, 0.0, second)
    mask[..., 2] = third
    mask[cord] = (0.0, 1.0, 0.0, 1.0) if look.get("strip") == "cloth" else (0.0, 0.0, 1.0, 1.0)
    mask[..., 3] = 1.0
    return height, light, mask, there


def bake_folds(fine, obj, size):
    """The folds of [fine] as a normal map over [obj] (rows from the top), and the light that gets into them."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.seed = 0
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.light_settings.distance = 0.03
    material = fit_gear.node_material("bake")
    for one in (fine, obj):
        one.data.materials.clear()
        one.data.materials.append(material)
        for polygon in one.data.polygons:
            polygon.use_smooth = True
            polygon.material_index = 0
        one.hide_render = False
    out = []
    for kind, samples, pixels in (("NORMAL", 1, size), ("AO", 32, size // 2)):
        scene.cycles.samples = samples
        image = bpy.data.images.new(kind, pixels, pixels, alpha=False, float_buffer=True)
        image.colorspace_settings.name = "Non-Color"
        target = material.node_tree.nodes.new("ShaderNodeTexImage")
        target.image = image
        material.node_tree.nodes.active = target
        bpy.ops.object.select_all(action="DESELECT")
        fine.select_set(True)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=0.004, max_ray_distance=0.009,
                            use_clear=True, margin=pixels // 32, margin_type="EXTEND")
        out.append(fit_gear.image_pixels(image)[..., :3].astype(numpy.float64))
        material.node_tree.nodes.remove(target)
        bpy.data.images.remove(image)
    out[1] = out[1].repeat(2, axis=0).repeat(2, axis=1)
    return out


def write_textures(out_dir, piece_id, folds, open_, height, light, mask, metres):
    size = NORMAL_SIZE
    normal = folds * 2.0 - 1.0
    # Where nothing was baked, it is flat.
    normal[numpy.linalg.norm(normal, axis=-1) < 0.5] = (0.0, 0.0, 1.0)
    # Rows go down and the map's green goes up.
    down, across = numpy.gradient(build_skin.blur(height, 0.7) / (metres / size))
    normal /= numpy.maximum(normal[..., 2:], 0.2)
    normal = numpy.stack([normal[..., 0] - across, normal[..., 1] + down, numpy.ones_like(down)], axis=-1)
    normal /= numpy.linalg.norm(normal, axis=-1, keepdims=True)
    build_skin.save_pixels(normal * 0.5 + 0.5, os.path.join(out_dir, f"{piece_id}_normal.webp"))
    # A hollow gets less light than what is round it.
    hollow = build_skin.blur(height, 9.0) - build_skin.blur(height, 1.5)
    light = light * (1.0 - numpy.clip(hollow / 0.0011, -0.10, 0.30)) * (0.45 + 0.55 * open_[..., 0])

    def smaller(values):
        step = size // ALBEDO_SIZE
        return values.reshape(ALBEDO_SIZE, step, ALBEDO_SIZE, step, -1).mean(axis=(1, 3))

    albedo = numpy.ones((ALBEDO_SIZE, ALBEDO_SIZE, 4))
    # What lies in a fold is a little warmer: light comes through the cloth.
    level = numpy.clip(smaller(light[..., None]), 0.0, 1.0)
    albedo[..., :3] = level ** numpy.array([0.93, 1.0, 1.10])
    albedo[..., :3] = numpy.round(fit_gear.linear_to_srgb(albedo[..., :3]) * 63.0) / 63.0
    body_build.write_png(os.path.join(out_dir, f"{piece_id}_albedo.png"), albedo)
    body_build.write_png(os.path.join(out_dir, f"{piece_id}_mask.png"), numpy.round(smaller(mask)))


# --- The pieces ----------------------------------------------------------------------------------------


def to_object(work, name):
    mesh = bpy.data.meshes.new(name)
    work.normal_update()
    work.to_mesh(mesh)
    work.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    return obj


def sew(piece_id, sheet, dummy, held, settings, out_dir, cords, eyelets, extra=None, look=None):
    """Makes the piece from its [sheet] ((bmesh, kind_of)). eyelets(obj) gives where its eyelets are, and
    cords(work, obj, strip, size) lays its cords. [extra] is more of its cloth, laid flat with it, that does
    not fall. [look] says what is drawn on the cloth: "hems" (as HEM), which of these are "gathered" and "ribbed",
    whether the "seams" show, how much there is of the thicker threads ("slubs"), what the cords are of ("strip":
    "cord", "cloth" or "plain"), and draw(positions, there, height, light, second), which gives the last three back
    with more on them, and where the third tint is. Returns the piece and how many metres one unit of its textures is."""
    work, kind_of = sheet
    obj = to_object(work, piece_id)
    fallen = len(obj.data.vertices)
    if extra is not None:
        part = to_object(extra, "part")
        bpy.ops.object.select_all(action="DESELECT")
        part.select_set(True)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.join()
    metres, strip = lay_flat(obj)
    fine, first = finer(obj, settings.get("finer", FINER))
    if extra is None:
        drape(fine, dummy, held, settings)
    else:
        behind = {i for i in range(fallen, len(obj.data.vertices))}
        tree_points = numpy.array([obj.data.vertices[i].co for i in behind])
        drape(fine, dummy, lambda co: 1.0 if numpy.linalg.norm(tree_points - numpy.array(co), axis=1).min() < 0.0008
              else held(co), settings)
    # The piece goes through the middle of what is finer than its own faces.
    points = body_build.coords(fine.data)
    edges = numpy.zeros(len(fine.data.edges) * 2, dtype=int)
    fine.data.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    edges = numpy.concatenate([edges, edges[:, ::-1]])
    count = numpy.bincount(edges[:, 0], minlength=len(points))[:, None]
    soft = points
    border = numpy.zeros(len(points), dtype=bool)
    work = bmesh.new()
    work.from_mesh(fine.data)
    for vertex in work.verts:
        border[vertex.index] = vertex.is_boundary
    work.free()
    for _ in range(2):
        mean = numpy.stack([numpy.bincount(edges[:, 0], soft[edges[:, 1], i], len(points)) for i in range(3)], 1) / count
        soft = numpy.where(border[:, None], points, soft * 0.5 + mean * 0.5)
    body_build.set_coords(obj.data, dummy.off(soft[first], settings.get("gap", GAP * 0.8)))
    subsurf = fine.modifiers.new("smooth", "SUBSURF")
    subsurf.levels = subsurf.render_levels = 1
    folds, open_ = bake_folds(fine, obj, NORMAL_SIZE)
    height, light, mask, _ = paint(obj.data, kind_of, metres, strip, NORMAL_SIZE, eyelets(obj), look or {})
    write_textures(out_dir, piece_id, folds, open_, height, light, mask, metres)
    bpy.data.objects.remove(fine)
    for _ in range(2):
        obj.data.materials.append(None)
    hem(obj, metres)
    add_cords(obj, lambda work: cords(work, obj, strip, metres))
    return obj, metres


def give_zones(obj, dummy, tucked=None):
    """Writes each vertex's body zone in its colour's alpha, as the body's are (build_base_body.ZONES): that of the
    skin under it, so gear hides it with that skin; and "torso" where tucked(point, is cord) is true."""
    mesh = obj.data
    cord = {i for polygon in mesh.polygons if polygon.material_index == 2 for i in polygon.vertices}
    attribute = mesh.color_attributes.new("Color", "BYTE_COLOR", "POINT")
    names = dummy.body.names
    for vertex in mesh.vertices:
        if tucked is not None and tucked(vertex.co, vertex.index in cord):
            zone = names.index("torso")
        else:
            _, _, face, _ = dummy.bvh.find_nearest(vertex.co)
            corners = dummy.faces[face]
            near = min(corners, key=lambda i: numpy.linalg.norm(dummy.body.points[i] - numpy.array(vertex.co)))
            zone = int(dummy.body.zones[near])
        attribute.data[vertex.index].color = (1.0, 1.0, 1.0, (zone + 0.5) / body_build.ZONE_LEVELS)
    mesh.color_attributes.active_color = attribute


def make_band(dummy, out_dir):
    base = dummy.joint["spine_03"][2]
    low = base + BAND_BOTTOM["front"] + EYELET_FROM_EDGE
    high = base + BAND_TOP["front"] - EYELET_FROM_EDGE
    heights = [low + (high - low) * i / (EYELETS - 1) for i in range(EYELETS)]

    def opening(z):
        share = (z - base - BAND_BOTTOM["front"]) / (BAND_TOP["front"] - BAND_BOTTOM["front"])
        return BAND_OPENING[0] + (BAND_OPENING[1] - BAND_OPENING[0]) * share

    sheet = band_sheet(dummy)
    front = BVHTree.FromBMesh(sheet[0])
    # The strip behind the opening.
    placket = bmesh.new()
    rows = []
    for k in range(BAND_UP + 1):
        z = base + BAND_BOTTOM["front"] + 0.001 + (BAND_TOP["front"] - BAND_BOTTOM["front"] - 0.003) * k / BAND_UP
        edge = front.ray_cast(Vector((opening(z) + 0.004, -1.0, z)), Vector((0.0, 1.0, 0.0)))[0]
        if edge is None:
            edge = front.find_nearest(Vector((opening(z) + 0.004, -0.15, z)))[0]
        row = []
        for x in numpy.linspace(-PLACKET, PLACKET, 6):
            hit = front.ray_cast(Vector((x, -1.0, z)), Vector((0.0, 1.0, 0.0)))[0]
            y = (hit.y if hit is not None and abs(x) > opening(z) + 0.004 else edge.y) + THICKNESS * 1.05
            row.append(placket.verts.new((x, y, z)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(5):
            placket.faces.new((a[i], a[i + 1], b[i + 1], b[i]))

    def held(co):
        z = co.z
        if co.y < 0.0 and abs(co.x) < opening(z) + 0.012:
            return 1.0
        angle = math.atan2(co.x, -(co.y - dummy.joint["spine_03"][1] + 0.045))
        top, bottom = base + around(BAND_TOP, angle), base + around(BAND_BOTTOM, angle)
        return 1.0 if min(top - z, z - bottom) < 0.004 else 0.0

    def places(_obj):
        return [(side * (opening(z) + EYELET_IN), on_front(_obj, side * (opening(z) + EYELET_IN), z), z)
                for z in heights for side in (1.0, -1.0)]

    def cords(work, obj, strip, size):
        front = Front(obj, dummy, 0.0)
        ends = [[(side * (opening(z) + EYELET_IN), z) for z in heights] for side in (1.0, -1.0)]
        for i in range(EYELETS - 1):
            for side in (0, 1):
                (x0, z0), (x1, z1) = ends[side][i], ends[1 - side][i + 1]
                over = 0.0046 if (i + side) % 2 else 0.0018
                line = [(x0, z0, -0.0008)] + [(x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, out)
                                              for t, out in ((0.12, 0.0016), (0.5, over), (0.88, 0.0016))] + [(x1, z1, -0.0008)]
                tube(work, front.line(line), strip, size)
        x0, z0 = ends[0][0]
        tube(work, front.line([(x0, z0, -0.0008), (x0 * 0.6, z0, 0.0018), (-x0 * 0.6, z0, 0.0018), (-x0, z0, -0.0008)]), strip, size)
        front.height = heights[-1] - 0.002
        bow(work, front, strip, size, 0.82, (ends[0][-1][0], 0.002), 0.055)

    settings = {"grow": 0.018, "frames": 26, "quality": 12, "stiff": 25.0, "bending": 1.2, "gravity": 0.3}
    obj, metres = sew("linen_chest_band", sheet, dummy, held, settings, out_dir, cords, places, placket)
    give_zones(obj, dummy)
    return obj, metres


def on_front(obj, x, z):
    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    hit = tree.ray_cast(Vector((x, -1.0, z)), Vector((0.0, 1.0, 0.0)))[0]
    return hit.y if hit is not None else 0.0


def at_crotch(dummy, point):
    """1 where the legs meet, 0 a little beside, before, behind and above it."""
    low = dummy.joint["thigh_l"][2]
    return float(smoothstep(numpy.array(-abs(point[0])), -0.045, -0.015)
                 * smoothstep(numpy.array(low - point[2]), CROTCH_FROM, CROTCH_FROM + 0.03)
                 * smoothstep(numpy.array(point[2] - low), -CROTCH_FROM - 0.07, -CROTCH_FROM - 0.045))


def make_drawers(dummy, out_dir):
    base = dummy.joint["spine_01"][2]
    front_z = base + WAIST["front"] - DRAWSTRING_BELOW_WAIST

    def held(co):
        return 1.0 if waist_height(dummy, co.y) - co.z < HEM["waist"] * 0.8 else 0.0

    def places(obj):
        return [(side * DRAWSTRING_EYELET, on_front(obj, side * DRAWSTRING_EYELET, front_z), front_z) for side in (1.0, -1.0)]

    def cords(work, obj, strip, size):
        bow(work, Front(obj, dummy, front_z), strip, size, 1.0, (DRAWSTRING_EYELET, 0.0), 0.07)

    def gap(point):
        leg = float(smoothstep(numpy.array(base + HANGS_AT[0] - point[2]), 0.0, 0.03))
        least = GAP * 0.8 + (LEG_GAP - GAP * 0.8) * leg
        return least + (CROTCH_GAP - least) * at_crotch(dummy, point)

    def limit(point):
        if at_crotch(dummy, point) > 0.0:
            return 0.03
        share = float(smoothstep(numpy.array(base + HANGS_AT[0] - point[2]), 0.0, HANGS_AT[0] - HANGS_AT[1]))
        return HANGS[0] + (HANGS[1] - HANGS[0]) * share

    settings = {"limit": limit, "gap": gap, "grow": 0.065, "frames": 40, "quality": 12, "stiff": 15.0, "bending": 0.25, "gravity": 1.0, "finer": 1}
    obj, metres = sew("linen_drawers", drawers_sheet(dummy), dummy, held, settings, out_dir, cords, places)
    give_zones(obj, dummy, lambda co, is_cord: is_cord or co.z > base + TUCKED)
    return obj, metres


def write_weave(path):
    """Threads over and under each other, each a little thicker here and thinner there, as spun by hand."""
    size, count = WEAVE_SIZE, WEAVE_THREADS
    rng = numpy.random.default_rng(41)
    at = (numpy.arange(size) + 0.5) / size

    def waves(lengths):
        """A row for each thread of a random line along it, that ends as it begins."""
        out = numpy.zeros((count, size))
        for k in lengths:
            out += numpy.cos(2.0 * math.pi * (k * at + rng.random((count, 1)))) * rng.normal(0.0, 1.0, (count, 1))
        return out / math.sqrt(len(lengths))

    height = numpy.full((size, size), -1.0)
    for turned in (False, True):
        place = numpy.arange(count)[:, None] + 0.5 + 0.07 * waves((1, 2, 3))
        width = 0.47 * (1.0 + 0.13 * waves((1, 2, 4, 6)) + 0.10 * rng.normal(0.0, 1.0, (count, 1)))
        layer = numpy.full((size, size), -1.0)
        for i in range(count):
            for near in (-count, 0, count):
                across = (at[:, None] * count - place[i] - near) / width[i]
                over = numpy.cos(math.pi * (at * count - 0.5 + i + (1.0 if turned else 0.0)))
                shape = numpy.sqrt(numpy.clip(1.0 - across ** 2, 0.0, 1.0)) * 0.5 + 0.35 * over
                layer = numpy.where(numpy.abs(across) < 1.0, numpy.maximum(layer, shape), layer)
        height = numpy.maximum(height, layer.T if turned else layer)
    height = numpy.maximum(height, -0.45) * WEAVE_THREAD * 0.5
    pixel = WEAVE_THREADS * WEAVE_THREAD / size
    for _ in range(2):
        height = sum(numpy.roll(height, step, axis) for step in (-1, 0, 1) for axis in (0, 1)) / 6.0
    across = (numpy.roll(height, -1, 1) - numpy.roll(height, 1, 1)) / (2.0 * pixel)
    down = (numpy.roll(height, -1, 0) - numpy.roll(height, 1, 0)) / (2.0 * pixel)
    normal = numpy.stack([-across, down, numpy.ones_like(down)], axis=-1)
    normal /= numpy.linalg.norm(normal, axis=-1, keepdims=True)
    build_skin.save_pixels(normal * 0.5 + 0.5, path)


MAKERS = {"linen_chest_band": make_band, "linen_drawers": make_drawers}
CLOSE_BY = {WEAVE: (WEAVE_FILE, write_weave)}


def parse_args(prog, about):
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=prog, description=about.splitlines()[0])
    parser.add_argument("--out", metavar="DIR", default=fit_gear.DEFAULT_OUT,
                        help="where to write the pieces (default: %(default)s)")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


def files_of(piece_id, out_dir, src_dir):
    modelled, fitted = fit_gear.piece_files(piece_id, out_dir, src_dir)
    return modelled + [os.path.join(out_dir, f"{piece_id}_normal.webp")], fitted


def build(script, about, pieces, makers, close_by):
    """Builds what the command line asks of [script] (its file; [about] is its docstring): [pieces], each its spec for
    fit_gear.py, made by [makers], and [close_by], the textures of the cloths close by: a file and what writes it."""
    prog = os.path.basename(script)
    args = parse_args(prog, about)
    out_dir = os.path.abspath(args.out)
    src_dir = os.path.join(out_dir, fit_gear.SRC)
    files = {piece_id: files_of(piece_id, out_dir, src_dir) for piece_id in pieces}
    files.update({name: ([os.path.join(out_dir, file)], []) for name, (file, _) in close_by.items()})
    manifest = asset_manifest.Manifest() if out_dir == fit_gear.DEFAULT_OUT else None
    if manifest is not None:
        owned = {piece_id: [asset_manifest.res_path(f) for f in modelled + fitted]
                 for piece_id, (modelled, fitted) in files.items()}
        chosen = manifest.select(prog, owned, args)
    else:
        unknown = [piece_id for piece_id in args.only if piece_id not in files]
        if unknown:
            sys.exit(f"{prog}: no asset \"{unknown[0]}\" (expected one of {', '.join(files)})")
        chosen = [piece_id for piece_id in files if piece_id in args.only or not args.only]
    os.makedirs(src_dir, exist_ok=True)
    for name in (one for one in chosen if one in close_by):
        close_by[name][1](files[name][0][0])
        if manifest is not None:
            manifest.record([asset_manifest.res_path(files[name][0][0])], asset_manifest.tool_path(script))
    for piece_id in (one for one in chosen if one in pieces):
        bpy.ops.wm.read_homefile(use_empty=True)
        dummy = Dummy()
        piece, metres = makers[piece_id](dummy, out_dir)
        spec = dict(pieces[piece_id], id=piece_id, normal=f"{piece_id}_normal.webp", uv_metres=round(metres, 4))
        fit_gear.store_modelled(piece, spec, src_dir)
        fit_gear.fit_from_src(piece_id, out_dir, src_dir)
        if manifest is not None:
            modelled, fitted = files[piece_id]
            manifest.record([asset_manifest.res_path(f) for f in modelled], asset_manifest.tool_path(script))
            manifest.record([asset_manifest.res_path(f) for f in fitted], asset_manifest.tool_path(fit_gear.__file__))


if __name__ == "__main__":
    build(__file__, __doc__, PIECES, MAKERS, CLOSE_BY)
