"""Models the placeholder gear and fits it to the base body
(docs/design/gear.md).

    tools/blender/run.sh tools/blender/build_placeholder_gear.py [--only ID]... [--all] [--force] [--out DIR]

Models each piece in PIECES and writes it, through fit_gear.prepare() and
fit_gear.fit_from_src(), to assets/gear/ (or DIR): its modelled mesh and
spec in src/, its textures, and the fitted piece and its sidecar. It builds
the pieces named with --only, every one with --all, or else only those with
a file missing or draft in tools/asset_manifest.json, and refuses to
overwrite an approved file without --force (docs/design/assets.md). To fit
approved pieces again after the base body changed, run fit_gear.py, which does
not model them again. With --out outside the repo's assets/gear/, the manifest
is not read: every piece named, or every one, is built.

The pieces: a leather jerkin (to the hip, short sleeves) and an iron
breastplate (sleeveless) for the chest; a cap, a headscarf, an open helmet
and a full helm for the head; a sword, a hammer and a staff. They stand in
until AI-generated gear (#42).

- The chest pieces are shells grown from the neutral base body's own faces
  (shell()): the body is cut along the pieces' planes (hems, sleeve ends),
  the faces of the zones a piece covers are kept, and the shell is smoothed
  and pushed out to stay at least a gap away from the body, in turns, so it
  drapes over the hollows (cloth) or tents over the bumps (a plate, with
  more turns), then thickened.
- The head pieces are a sphere round the head, cut by their planes and
  shrink-wrapped onto it (dome()): each vertex moves towards the head's
  centre until it is a gap away from the body, then the same smoothing and
  pushing out.
- The weapons are modelled from primitives, lying flat in side view along
  +X, as the AI pipeline's images will show them, and turned off the axes,
  so fit_gear.normalise_weapon() has to find their long axis and grip.

Each face gets a channel material ("primary", "secondary" or "trim", which
becomes the tint mask; anything else stays untinted) with a painted
procedural colour. The painted bands (hems, cuffs, belts, rims, the eye
slit) are cut into the finished shell first (paint()), along planes or a
distance from its edge, so a band's edge is a smooth line through the faces
rather than a staircase of whole faces. Every setting is in this file;
nothing comes from a .blend.
"""

import argparse
import math
import os
import sys
from types import SimpleNamespace

import bmesh
import bpy
import numpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import fit_gear  # noqa: E402

# Shell and dome settings (metres): the gap kept to the body, the cloth or
# plate thickness, and how many turns of smoothing and pushing out take the
# body's detail out.
JERKIN = {"gap": 0.008, "thickness": 0.004, "smooth": 30}
# The jerkin's hem lies this far below the spine_01 joint (about the top of
# the hip bone); its short sleeves cover this share of the upper arm.
JERKIN_HEM_BELOW_WAIST = 0.075
JERKIN_SLEEVE = 0.42
# A point within this of the upper arm's line (metres) is on the arm.
ARM_REACH = 0.075
# The bands at the jerkin's hem and sleeve ends (secondary), and its front
# lacing (trim), half as wide as LACING, up to this far below the clavicle
# joints.
BAND = 0.022
LACING = 0.024
LACING_BELOW_CLAVICLES = 0.05

BREASTPLATE = {"gap": 0.006, "thickness": 0.005, "smooth": 40}
# The plate stands off further at the front and back than at the sides,
# where the arms hang.
BREASTPLATE_FRONT_GAP = 0.016
BREASTPLATE_HEM_BELOW_WAIST = 0.05
# A leather band at its hem (secondary) and a rim at its neck and armholes
# (trim).
BELT = 0.035
RIM = 0.015
# How many times the shell's edges are smoothed along themselves.
EDGE_SMOOTH = 6

# The body the chest pieces start from and are pushed out from (relaxed()):
# how often it is smoothed, and by how much it shrinks and swells again each time.
RELAX_TURNS = 150
RELAX_STEPS = (0.5, -0.51)
# Vertices of a shell nearer to each other than this (metres) become one, but not this near its edges.
SHELL_DETAIL = 0.005
SHELL_EDGE = 0.05

CAP = {"gap": 0.008, "thickness": 0.004, "smooth": 12}
# The cap's edge runs from this far above the brows at the front to this far
# above the ears' top at the back.
CAP_FRONT_ABOVE_BROWS = 0.035
CAP_BACK_ABOVE_EARS = 0.0
HEADSCARF = {"gap": 0.008, "thickness": 0.003, "smooth": 14}
# The headscarf's edge runs from this far above the brows at the front to
# this far below the ears' bottom at the nape, over the top of the ears. It
# is knotted at the nape (a knot of this radius, metres), with two tails of
# this length, width and thickness hanging from the knot.
HEADSCARF_FRONT_ABOVE_BROWS = 0.02
HEADSCARF_BACK_BELOW_EARS = 0.075
KNOT = {"radius": 0.018, "tail": 0.06, "width": 0.032, "depth": 0.004}
OPEN_HELMET = {"gap": 0.012, "thickness": 0.005, "smooth": 24}
# Down to this far below the ears' bottom at the sides and back, and at the
# front (ahead of the ears) to this far above the brows; a nasal (trim)
# runs from there down the nose, a gap off it.
OPEN_HELMET_BELOW_EARS = 0.012
OPEN_HELMET_ABOVE_BROWS = 0.012
NASAL = {"width": 0.018, "length": 0.055, "depth": 0.005, "gap": 0.008}
FULL_HELM = {"gap": 0.014, "thickness": 0.006, "smooth": 30}
# Down to the chin at the front (this far below its lowest point) and to this
# far under the ears' bottom at the nape, with a dark eye slit (untinted) this high around the
# eyes' height (EYES_BELOW_BROWS under the brows' top) and this wide, edged
# with trim, and a trim crest.
FULL_HELM_BELOW_CHIN = 0.002
FULL_HELM_BELOW_EARS = 0.01
# It is wrapped this far further down (metres) and cut at its rim after that: the
# wrap lifts a lower edge.
FULL_HELM_SPARE = 0.08
# How often the ears are smoothed to lie flat in the head (without_ears()).
EAR_TURNS = 400
EYES_BELOW_BROWS = 0.03
EYE_SLIT = {"height": 0.018, "width": 0.12, "edge": 0.008}
CREST = 0.008
# A vertex this close (metres) to a band's edge lies on it (cut_along()).
CUT_SNAP = 1e-5
# A band measured from a shell's edge is measured to points this far apart
# (metres) along it (distance_to_edge()).
EDGE_SAMPLE = 0.001
# The sphere the head pieces are wrapped from.
DOME_RADIUS = 0.24
DOME_SEGMENTS = (64, 40)

# The staff (make_staff(), metres along its length from the foot): the
# haft's radius at the foot and below the head, the wrap where the hand
# holds it (from, to) and its radius, the knots of the head (centre,
# radii), four leaves (base along the haft, tilt out from it in degrees,
# turns round it, length, width, thickness) and the crystal on top.
STAFF = {
    "foot_radius": 0.0145, "head_radius": 0.019,
    "wrap": (1.12, 1.38), "wrap_radius": 0.0205,
    "knots": [((1.45, 0.006, 0.004), (0.045, 0.032, 0.03)), ((1.5, -0.006, -0.005), (0.035, 0.028, 0.03))],
    "leaf_base": 1.47, "leaf_tilt": 35.0, "leaf_turns": (15.0, 105.0, 195.0, 285.0),
    "leaf": (0.095, 0.04, 0.004),
    "crystal": ((1.555, 0.0, 0.0), (0.045, 0.02, 0.02)),
}

PIECES = {
    "leather_jerkin": {
        "name": "Leather jerkin", "slot": "chest", "zones": ["torso", "shoulders"], "finish": "cloth",
        "tints": {"primary": "#7a5236", "secondary": "#3f2a1c", "trim": "#b89255"},
        "texture_size": 1024,
    },
    "iron_breastplate": {
        "name": "Iron breastplate", "slot": "chest", "zones": ["torso"], "finish": "metal",
        "tints": {"primary": "#8d9196", "secondary": "#5a3d27", "trim": "#b89255"},
        "texture_size": 1024,
    },
    "cap": {
        "name": "Cap", "slot": "head", "zones": [], "hides": ["hair"], "finish": "cloth",
        "tints": {"primary": "#5d6b3c", "secondary": "#3f2a1c", "trim": "#b89255"},
    },
    "headscarf": {
        "name": "Headscarf", "slot": "head", "zones": [], "hides": ["hair"], "finish": "cloth",
        "tints": {"primary": "#a8352a", "secondary": "#6e231c", "trim": "#a8352a"},
    },
    "open_helmet": {
        "name": "Open helmet", "slot": "head", "zones": [], "hides": ["hair", "ears"], "finish": "metal",
        "tints": {"primary": "#8d9196", "secondary": "#5a3d27", "trim": "#b89255"},
    },
    "full_helm": {
        "name": "Full helm", "slot": "head", "zones": ["head"], "hides": ["hair", "ears", "face"],
        "finish": "metal",
        "tints": {"primary": "#7f858c", "secondary": "#4a4f55", "trim": "#b89255"},
    },
    "sword": {
        "name": "Sword", "slot": "weapon", "finish": "metal",
        "tints": {"primary": "#c3c8cc", "secondary": "#4a3324", "trim": "#b89255"},
        "carry": {"down": 50},
    },
    "hammer": {
        "name": "Hammer", "slot": "weapon", "finish": "metal",
        "tints": {"primary": "#6f747a", "secondary": "#8a6440", "trim": "#b89255"},
        # Shorter than the sword: it can hang lower.
        "carry": {"down": 55},
    },
    "staff": {
        "name": "Staff", "slot": "weapon", "finish": "cloth",
        "tints": {"primary": "#6e5035", "secondary": "#4f6b3a", "trim": "#a8d8a0"},
        # As tall as its bearer: carried upright, like a walking staff (#70).
        "carry": {"upright": 10},
    },
}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="build_placeholder_gear.py")
    parser.add_argument("--out", metavar="DIR", default=fit_gear.DEFAULT_OUT,
                        help="where to write the pieces (default: %(default)s); elsewhere, the manifest is not "
                             "read and every piece named, or every piece, is built")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


# --- Painted materials -----------------------------------------------------------


def painted_material(name, light, dark, scale, distortion=0.0):
    """A material whose colour lies between two greys by a noise (strokes
    when [distortion] is high). The colour is light, so the tints carry the
    hue, and the two are near each other: the light shows larger patches as
    stains."""
    material = fit_gear.node_material(name)
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()
    coordinates = nodes.new("ShaderNodeTexCoord")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 3.0
    noise.inputs["Distortion"].default_value = distortion
    links.new(coordinates.outputs["Object"], noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[0].color = (dark, dark, dark, 1.0)
    ramp.color_ramp.elements[1].position = 0.7
    ramp.color_ramp.elements[1].color = (light, light, light, 1.0)
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.inputs["Metallic"].default_value = 0.0
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(shader.outputs[0], output.inputs[0])
    return material


def leather(name):
    return painted_material(name, 0.95, 0.8, 60.0, distortion=1.0)


def cloth(name):
    return painted_material(name, 0.95, 0.78, 90.0, distortion=0.5)


def metal(name):
    return painted_material(name, 0.97, 0.88, 30.0, distortion=0.5)


def wood(name):
    return painted_material(name, 0.95, 0.7, 6.0, distortion=6.0)


def set_materials(obj, materials):
    obj.data.materials.clear()
    for material in materials:
        obj.data.materials.append(material)



# --- Shells grown from the body ------------------------------------------------------


class Body:
    """The neutral body, its zones and the landmarks the pieces are cut by
    (Blender's axes: Z up, -Y front)."""

    def __init__(self):
        self.armature, self.obj = fit_gear.load_body()
        self.names = fit_gear.zone_names()
        self.zones = fit_gear.body_vertex_zones(self.obj)
        self.points = fit_gear.body_build.coords(self.obj.data)
        self.joint = {bone.name: numpy.array(bone.head_local) for bone in self.armature.data.bones}
        face = self.points[self.zones == self.zone("face")]
        ears = self.points[self.zones == self.zone("ears")]
        head = self.points[self.zones == self.zone("head")]
        # The face zone reaches FACE_ABOVE_BROWS over the brows' top.
        self.brow_top = face[:, 2].max() - fit_gear.body_build.FACE_ABOVE_BROWS
        self.eyes = self.brow_top - EYES_BELOW_BROWS
        self.ear_top = ears[:, 2].max()
        self.ear_bottom = ears[:, 2].min()
        self.ear_front = ears[:, 1].min()
        # The chin's underside is in the zone "neck" (under_jaw() in build_base_body.py).
        throat = self.points[(self.zones == self.zone("neck")) | (self.zones == self.zone("face"))]
        self.chin_front = throat[throat[:, 2] < self.ear_bottom, 1].min()
        self.chin = throat[throat[:, 1] < self.chin_front + fit_gear.body_build.CHIN_DEPTH, 2].min()
        self.front = face[face[:, 2] > self.brow_top - 0.01, 1].min()
        self.back = head[:, 1].max()
        self.head_centre = Vector((0.0, ears[:, 1].mean(), self.ear_top))
        self.bvh = BVHTree.FromObject(self.obj, bpy.context.evaluated_depsgraph_get())

    def zone(self, name):
        return self.names.index(name)


def plane_z(height):
    return (Vector((0.0, 0.0, height)), Vector((0.0, 0.0, 1.0)))


def plane_x(x):
    return (Vector((x, 0.0, 0.0)), Vector((1.0, 0.0, 0.0)))


def plane_y(y):
    return (Vector((0.0, y, 0.0)), Vector((0.0, 1.0, 0.0)))


def cut(work, planes):
    """Cuts every face of the bmesh [work] along [planes] ((point, normal)
    pairs), so the pieces' edges and bands run along them."""
    for point, normal in planes:
        geometry = list(work.verts) + list(work.edges) + list(work.faces)
        bmesh.ops.bisect_plane(work, geom=geometry, dist=1e-6, plane_co=point, plane_no=normal)


def plane_value(plane):
    """The signed distance from the plane [plane] ((point, normal))."""
    point, normal = plane
    return lambda co: (co - point).dot(normal)


def cut_along(work, value):
    """Cuts every face of the bmesh [work] along the line where value(point)
    is 0: each edge it crosses is split where the value, read linearly
    along the edge, is 0, and each face is split between the two new
    vertices. So every face then lies wholly on one side of the line."""
    values = {}
    for vertex in work.verts:
        v = value(vertex.co)
        values[vertex] = 0.0 if abs(v) < CUT_SNAP else v
    for edge in list(work.edges):
        a, b = edge.verts
        if values[a] * values[b] < 0.0:
            _, vertex = bmesh.utils.edge_split(edge, a, values[a] / (values[a] - values[b]))
            values[vertex] = 0.0
    for face in list(work.faces):
        on = [v for v in face.verts if values[v] == 0.0]
        if len(on) == 2 and not any(on[1] in edge.verts for edge in on[0].link_edges):
            bmesh.utils.face_split(face, on[0], on[1])


def paint(work, bands, channel):
    """Cuts the finished shell [work] along [bands], each a plane or a
    function of a point that is 0 along a band's edge, then sets each
    face's material index to channel(face centre). As every face lies on
    one side of each band's edge, the painted edges run smooth."""
    for band in bands:
        cut_along(work, band if callable(band) else plane_value(band))
    for face in work.faces:
        face.material_index = channel(numpy.array(face.calc_center_median()))


def distance_to_edge(work, keep_edge):
    """A function giving the distance from a point to the boundary of the
    bmesh [work], along its boundary edges for which keep_edge(midpoint) is
    true (sampled every EDGE_SAMPLE)."""
    points = []
    for edge in work.edges:
        if not edge.is_boundary or not keep_edge(numpy.array((edge.verts[0].co + edge.verts[1].co) / 2.0)):
            continue
        a, b = edge.verts[0].co, edge.verts[1].co
        steps = max(1, int(math.ceil((b - a).length / EDGE_SAMPLE)))
        points += [tuple(a.lerp(b, i / steps)) for i in range(steps + 1)]
    tree = KDTree(len(points))
    for i, point in enumerate(points):
        tree.insert(point, i)
    tree.balance()
    return lambda point: tree.find(tuple(point))[2]


def drop_faces(work, drop):
    """Deletes the faces of [work] for which drop(face) is true, and the
    vertices left loose."""
    work.faces.ensure_lookup_table()
    bmesh.ops.delete(work, geom=[face for face in work.faces if drop(face)], context="FACES")
    bmesh.ops.delete(work, geom=[v for v in work.verts if not v.link_faces], context="VERTS")


def smooth_edges(work, times):
    """Smooths the boundary loops along themselves: a hem cut along a plane
    stays on it, a jagged zone edge runs smooth."""
    for _ in range(times):
        moved = {}
        for vertex in work.verts:
            if not vertex.is_boundary:
                continue
            others = [edge.other_vert(vertex) for edge in vertex.link_edges if edge.is_boundary]
            if len(others) == 2:
                moved[vertex] = vertex.co * 0.5 + (others[0].co + others[1].co) * 0.25
        for vertex, co in moved.items():
            vertex.co = co


def push_out(work, body, gap_of):
    """Moves every vertex out along the body's normal until it is at least
    gap_of(nearest point, normal) from the body."""
    for vertex in work.verts:
        nearest, normal, _, _ = body.bvh.find_nearest(vertex.co)
        if nearest is None:
            continue
        gap = gap_of(nearest, normal)
        height = (vertex.co - nearest).dot(normal)
        if height < gap:
            vertex.co += normal * (gap - height)


def relaxed(body):
    """The body without its small bumps, for a shell to start from and for
    push_out(): it does not show them in its highlights. The body under a chest piece is
    cut away, so they do not come through it. Two steps a turn, one that
    smooths and one that swells it as much again, so it keeps its size."""
    mesh = body.obj.data
    co = numpy.zeros(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    edges = numpy.zeros(len(mesh.edges) * 2, dtype=int)
    mesh.edges.foreach_get("vertices", edges)
    edges = numpy.concatenate([edges.reshape(-1, 2), edges.reshape(-1, 2)[:, ::-1]])
    number = numpy.maximum(numpy.bincount(edges[:, 0], minlength=len(co)), 1)[:, None]
    for _ in range(RELAX_TURNS):
        for step in RELAX_STEPS:
            mean = numpy.stack([numpy.bincount(edges[:, 0], co[edges[:, 1], i], len(co)) for i in range(3)], axis=1) / number
            co = co + (mean - co) * step
    return SimpleNamespace(co=co, bvh=BVHTree.FromPolygons(co.tolist(), [tuple(face.vertices) for face in mesh.polygons]))


def settle(work, body, settings, gap_of=None):
    """Smoothing and pushing out in turns: the shell drapes over the body's
    hollows and tents over its bumps, and keeps its gap."""
    gap_of = gap_of or (lambda _point, _normal: settings["gap"])
    inner = [v for v in work.verts if not v.is_boundary]
    smooth_edges(work, EDGE_SMOOTH)
    push_out(work, body, gap_of)
    for _ in range(settings["smooth"]):
        bmesh.ops.smooth_vert(work, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        push_out(work, body, gap_of)


def to_object(work, name, materials):
    mesh = bpy.data.meshes.new(name)
    # The materials go on first: the faces' material indices past them
    # would be lost.
    for material in materials:
        mesh.materials.append(material)
    work.normal_update()
    work.to_mesh(mesh)
    work.free()
    # Keep only positions and faces: no shape keys, colours or UVs.
    for layer in list(mesh.uv_layers):
        mesh.uv_layers.remove(layer)
    for attribute in list(mesh.color_attributes):
        mesh.color_attributes.remove(attribute)
    for attribute in [a for a in mesh.attributes if a.name == "zone"]:
        mesh.attributes.remove(attribute)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if mesh.shape_keys:
        obj.shape_key_clear()
    return obj


def shell(body, name, materials, keep, settings, planes=(), gap_of=None, painter=None):
    """A shell with [materials] from the body faces for which keep(face
    centre, face zones) is true, after cutting the body along [planes];
    painter(work), if given, paints the finished shell."""
    smooth_body = relaxed(body)
    work = bmesh.new()
    work.from_mesh(body.obj.data)
    zone = work.verts.layers.int.new("zone")
    for vertex in work.verts:
        vertex[zone] = int(body.zones[vertex.index])
        vertex.co = smooth_body.co[vertex.index]
    cut(work, planes)
    drop_faces(work, lambda face: not keep(numpy.array(face.calc_center_median()), {v[zone] for v in face.verts}))
    # The skin's smallest faces would fold when the shell is thickened.
    edge_points = KDTree(sum(v.is_boundary for v in work.verts))
    for index, vertex in enumerate(v for v in work.verts if v.is_boundary):
        edge_points.insert(vertex.co, index)
    edge_points.balance()
    inside = [edge for edge in work.edges if all(edge_points.find(v.co)[2] > SHELL_EDGE for v in edge.verts)]
    bmesh.ops.dissolve_degenerate(work, edges=inside, dist=SHELL_DETAIL)
    settle(work, smooth_body, settings, gap_of)
    if painter:
        painter(work)
    return to_object(work, name, materials)


def uv_sphere(segments, radius):
    """A UV sphere as a bmesh, its faces and edges in a fixed order.
    bmesh.ops.create_uvsphere() gives the same vertices in the same order on
    every call, but its faces and edges in a different order, and every
    later cut, split and UV unwrap follows that order. So the faces are
    sorted by their vertex indices (each starting at its lowest, keeping
    its winding) and the sphere is rebuilt from them, its edges made in
    that order."""
    made = bmesh.new()
    bmesh.ops.create_uvsphere(made, u_segments=segments[0], v_segments=segments[1], radius=radius)
    made.verts.index_update()
    faces = []
    for face in made.faces:
        loop = [v.index for v in face.verts]
        start = loop.index(min(loop))
        faces.append(loop[start:] + loop[:start])
    work = bmesh.new()
    verts = [work.verts.new(v.co) for v in made.verts]
    for face in sorted(faces):
        work.faces.new([verts[i] for i in face])
    made.free()
    return work


def dome(body, name, materials, keep, settings, planes=(), painter=None):
    """A head piece with [materials]: a sphere round the head, cut along
    [planes], the faces for which keep(face centre) is false dropped, and
    the rest wrapped onto the head a gap away from it; painter(work), if
    given, paints it."""
    work = uv_sphere(DOME_SEGMENTS, DOME_RADIUS)
    bmesh.ops.translate(work, vec=body.head_centre, verts=work.verts)
    cut(work, planes)
    drop_faces(work, lambda face: not keep(numpy.array(face.calc_center_median())))
    for vertex in work.verts:
        towards = (body.head_centre - vertex.co).normalized()
        hit = body.bvh.ray_cast(vertex.co, towards)[0]
        if hit is not None:
            vertex.co = hit - towards * settings["gap"]
    settle(work, body, settings)
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    if painter:
        painter(work)
    return to_object(work, name, materials)


def without_ears(body):
    """[body] for a dome that hides the ears: they are smoothed until they
    lie flat in the side of the head, so that the metal does not follow their
    folds (#402)."""
    mesh = body.obj.data
    co = body.points.copy()
    edges = numpy.array([edge.vertices[:] for edge in mesh.edges])
    edges = numpy.concatenate([edges, edges[:, ::-1]])
    ears = body.zones == body.zone("ears")
    # And the skin round them, two vertices far.
    for _ in range(2):
        ears[edges[ears[edges[:, 0]], 1]] = True
    edges = edges[ears[edges[:, 0]]]
    number = numpy.bincount(edges[:, 0], minlength=len(co))[ears, None]
    for _ in range(EAR_TURNS):
        total = numpy.stack([numpy.bincount(edges[:, 0], co[edges[:, 1], i], len(co)) for i in range(3)], axis=1)
        co[ears] = total[ears] / number
    return SimpleNamespace(head_centre=body.head_centre,
                           bvh=BVHTree.FromPolygons(co.tolist(), [tuple(face.vertices) for face in mesh.polygons]))


def thicken(obj, thickness):
    """Gives the shell its thickness outwards, with a rim at its edges."""
    solidify = obj.modifiers.new("thickness", "SOLIDIFY")
    solidify.thickness = thickness
    solidify.offset = 1.0
    solidify.use_rim = True
    fit_gear.activate(obj)
    with bpy.context.temp_override(object=obj, active_object=obj):
        bpy.ops.object.modifier_apply(modifier=solidify.name)
        bpy.ops.object.shade_smooth()


# --- Chest pieces ------------------------------------------------------------------------


def arm_plane(body, side, share):
    """The plane across the upper arm [share] of the way from the shoulder
    joint to the elbow."""
    head = Vector(body.joint[f"upperarm_{side}"])
    tail = Vector(body.joint[f"lowerarm_{side}"])
    return (head + (tail - head) * share, (tail - head).normalized())


def arm_share(body, point):
    """How far along its side's upper arm [point] lies, 0 at the shoulder
    joint and 1 at the elbow, or -1 when it lies more than ARM_REACH from
    the upper arm's line (on the torso: the arm hangs down and out, so the
    lower torso lies far along it)."""
    side = "l" if point[0] > 0 else "r"
    head = body.joint[f"upperarm_{side}"]
    direction = body.joint[f"lowerarm_{side}"] - head
    share = float((point - head) @ direction / (direction @ direction))
    if numpy.linalg.norm(point - head - direction * share) > ARM_REACH:
        return -1.0
    return share


def make_jerkin(body):
    covered = {body.zone("torso"), body.zone("hips"), body.zone("shoulders"), body.zone("upper_arms")}
    hem = body.joint["spine_01"][2] - JERKIN_HEM_BELOW_WAIST
    arm = body.joint["lowerarm_l"] - body.joint["upperarm_l"]
    band_share = JERKIN_SLEEVE - BAND / float(numpy.linalg.norm(arm))
    lacing_top = body.joint["clavicle_l"][2] - LACING_BELOW_CLAVICLES
    planes = [plane_z(hem)] + [arm_plane(body, side, JERKIN_SLEEVE) for side in "lr"]
    bands = [plane_z(hem + BAND), plane_x(LACING / 2.0), plane_x(-LACING / 2.0), plane_z(lacing_top)]
    bands += [arm_plane(body, side, band_share) for side in "lr"]

    def keep(centre, zones):
        return bool(zones & covered) and centre[2] > hem and arm_share(body, centre) < JERKIN_SLEEVE

    def channel(centre):
        if centre[2] < hem + BAND or arm_share(body, centre) > band_share:
            return 1
        if abs(centre[0]) < LACING / 2.0 and centre[1] < 0.0 and centre[2] < lacing_top:
            return 2
        return 0

    obj = shell(body, "leather_jerkin", [leather("primary"), leather("secondary"), metal("trim")], keep, JERKIN,
                planes, painter=lambda work: paint(work, bands, channel))
    thicken(obj, JERKIN["thickness"])
    return obj


def make_breastplate(body):
    torso, hips = body.zone("torso"), body.zone("hips")
    hem = body.joint["spine_01"][2] - BREASTPLATE_HEM_BELOW_WAIST

    def keep(centre, zones):
        return centre[2] > hem and (torso in zones or hips in zones)

    def gap_of(_point, normal):
        # Front and back plates stand off; the sides, by the arms, less.
        return BREASTPLATE["gap"] + (BREASTPLATE_FRONT_GAP - BREASTPLATE["gap"]) * abs(normal.y)

    def painter(work):
        # The rim runs round the neck and armholes, not the hem.
        rim = distance_to_edge(work, lambda midpoint: midpoint[2] > hem + 0.01)

        def channel(centre):
            if centre[2] < hem + BELT:
                return 1
            return 2 if rim(centre) < RIM else 0

        paint(work, [plane_z(hem + BELT), lambda co: rim(co) - RIM], channel)

    obj = shell(body, "iron_breastplate", [metal("primary"), leather("secondary"), metal("trim")], keep,
                BREASTPLATE, [plane_z(hem)], gap_of, painter)
    thicken(obj, BREASTPLATE["thickness"])
    return obj


# --- Head pieces -------------------------------------------------------------------------


def tilted_plane(front, back):
    """The plane through the head's midline points [front] and [back]
    ((y, z) pairs) and the X axis, its normal up."""
    direction = Vector((0.0, back[0] - front[0], back[1] - front[1])).normalized()
    normal = Vector((1.0, 0.0, 0.0)).cross(direction)
    if normal.z < 0.0:
        normal = -normal
    return (Vector((0.0, front[0], front[1])), normal)


def above(plane, point, offset=0.0):
    return (Vector(point) - plane[0]).dot(plane[1]) > offset


def make_cap(body):
    edge = tilted_plane((body.front, body.brow_top + CAP_FRONT_ABOVE_BROWS),
                        (body.back, body.ear_top + CAP_BACK_ABOVE_EARS))
    band = (edge[0] + edge[1] * BAND, edge[1])
    obj = dome(body, "cap", [cloth("primary"), leather("secondary"), metal("trim")], lambda c: above(edge, c), CAP,
               [edge], lambda work: paint(work, [band], lambda c: 0 if above(band, c) else 1))
    thicken(obj, CAP["thickness"])
    # A button on the crown.
    top = max(obj.data.vertices, key=lambda v: v.co.z).co
    add_part(obj, sphere(Vector((0.0, top.y, top.z - 0.002)), 0.012), 2)
    return obj


def make_headscarf(body):
    edge = tilted_plane((body.front, body.brow_top + HEADSCARF_FRONT_ABOVE_BROWS),
                        (body.back, body.ear_bottom - HEADSCARF_BACK_BELOW_EARS))

    def painter(work):
        # A hem band all along the edge, measured from where the wrap put it.
        hem = distance_to_edge(work, lambda _midpoint: True)
        paint(work, [lambda co: hem(co) - BAND], lambda c: 1 if hem(c) < BAND else 0)

    obj = dome(body, "headscarf", [cloth("primary"), cloth("secondary"), cloth("trim")],
               lambda c: above(edge, c), HEADSCARF, [edge], painter)
    thicken(obj, HEADSCARF["thickness"])
    # The knot (trim) at the nape, on the hem's lowest point at the back,
    # with two tails hanging from it, splayed a little.
    nape = min((v.co for v in obj.data.vertices if abs(v.co.x) < 0.01 and v.co.y > body.head_centre.y),
               key=lambda co: co.z)
    knot = nape + Vector((0.0, KNOT["radius"] * 0.6, KNOT["radius"] * 0.3))
    add_part(obj, sphere(knot, KNOT["radius"]), 2)
    for side in (-1.0, 1.0):
        top = knot + Vector((side * KNOT["width"] * 0.3, 0.0, -KNOT["radius"] * 0.5))
        bottom = top + Vector((side * KNOT["tail"] * 0.3, KNOT["tail"] * 0.12, -KNOT["tail"]))
        add_part(obj, slab(top, bottom, KNOT["width"], KNOT["depth"]), 2)
    return obj


def make_open_helmet(body):
    bottom = body.ear_bottom - OPEN_HELMET_BELOW_EARS
    brow = body.brow_top + OPEN_HELMET_ABOVE_BROWS
    face = body.ear_front - 0.005
    planes = [plane_z(bottom), plane_z(brow), plane_y(face)]

    def keep(c):
        return c[2] > bottom and not (c[1] < face and c[2] < brow)

    def painter(work):
        # The rim runs round the whole edge, measured from where the wrap
        # put it: the wrap lifts the lower edge well above [bottom].
        rim = distance_to_edge(work, lambda _midpoint: True)
        paint(work, [lambda co: rim(co) - RIM], lambda c: 1 if rim(c) < RIM else 0)

    obj = dome(body, "open_helmet", [metal("primary"), leather("secondary"), metal("trim")], keep, OPEN_HELMET,
               planes, painter)
    thicken(obj, OPEN_HELMET["thickness"])
    # The nasal: from the brim at the front down the nose, a gap off it.
    front = min((v.co for v in obj.data.vertices if abs(v.co.x) < 0.01 and abs(v.co.z - brow) < 0.01),
                key=lambda co: co.y)
    low = brow - NASAL["length"]
    hit = body.bvh.ray_cast(Vector((0.0, front.y - 0.1, low)), Vector((0.0, 1.0, 0.0)))[0]
    bottom_point = Vector((0.0, (hit.y if hit else front.y) - NASAL["gap"] - NASAL["depth"] / 2.0, low))
    top_point = Vector((0.0, front.y - NASAL["depth"] / 2.0, brow + 0.01))
    add_part(obj, slab(top_point, bottom_point, NASAL["width"], NASAL["depth"]), 2)
    return obj


def make_full_helm(body):
    rim_plane = tilted_plane((body.chin_front, body.chin - FULL_HELM_BELOW_CHIN),
                             (body.back, body.ear_bottom - FULL_HELM_BELOW_EARS))
    spare = (rim_plane[0] - rim_plane[1] * FULL_HELM_SPARE, rim_plane[1])
    slit = EYE_SLIT
    half = slit["height"] / 2.0
    crest_from = body.joint["head"][2] + 0.1
    bands = [plane_z(body.eyes - half), plane_z(body.eyes + half),
             plane_z(body.eyes - half - slit["edge"]), plane_z(body.eyes + half + slit["edge"]),
             plane_x(slit["width"] / 2.0), plane_x(-slit["width"] / 2.0),
             plane_x(slit["width"] / 2.0 + slit["edge"]), plane_x(-slit["width"] / 2.0 - slit["edge"]),
             plane_x(CREST / 2.0), plane_x(-CREST / 2.0), plane_z(crest_from)]

    def painter(work):
        cut(work, [rim_plane])
        drop_faces(work, lambda face: not above(rim_plane, face.calc_center_median()))
        rim = distance_to_edge(work, lambda _midpoint: True)

        def channel(c):
            in_front = c[1] < body.ear_front - 0.01
            if in_front and abs(c[2] - body.eyes) < half and abs(c[0]) < slit["width"] / 2.0:
                return 3
            if (in_front and abs(c[2] - body.eyes) < half + slit["edge"]
                    and abs(c[0]) < slit["width"] / 2.0 + slit["edge"]):
                return 2
            if abs(c[0]) < CREST / 2.0 and c[2] > crest_from:
                return 2
            return 1 if rim(c) < RIM else 0

        paint(work, bands + [lambda co: rim(co) - RIM], channel)

    materials = [metal("primary"), metal("secondary"), metal("trim"), painted_material("slit", 0.06, 0.03, 20.0)]
    obj = dome(without_ears(body), "full_helm", materials, lambda c: above(spare, c), FULL_HELM, [spare], painter)
    thicken(obj, FULL_HELM["thickness"])
    return obj


# --- Primitives and weapons ----------------------------------------------------------------


def box(centre, size):
    work = bmesh.new()
    bmesh.ops.create_cube(work, size=1.0)
    bmesh.ops.scale(work, vec=Vector(size), verts=work.verts)
    bmesh.ops.translate(work, vec=Vector(centre), verts=work.verts)
    return work


def sphere(centre, radius):
    work = bmesh.new()
    bmesh.ops.create_icosphere(work, subdivisions=2, radius=radius)
    bmesh.ops.translate(work, vec=Vector(centre), verts=work.verts)
    return work


def cylinder_x(start, end, radius, segments=12):
    """A capped cylinder along X from x = start to x = end."""
    work = bmesh.new()
    bmesh.ops.create_cone(work, cap_ends=True, segments=segments, radius1=radius, radius2=radius,
                          depth=abs(end - start))
    bmesh.ops.rotate(work, cent=Vector(), matrix=Matrix.Rotation(math.pi / 2.0, 3, "Y"), verts=work.verts)
    bmesh.ops.translate(work, vec=Vector(((start + end) / 2.0, 0.0, 0.0)), verts=work.verts)
    return work


def add_part(obj, part, material_index):
    """Joins the bmesh [part] into [obj] with [material_index]."""
    for face in part.faces:
        face.material_index = material_index
        face.smooth = True
    work = bmesh.new()
    work.from_mesh(obj.data)
    scratch = bpy.data.meshes.new("part")
    part.to_mesh(scratch)
    part.free()
    work.from_mesh(scratch)
    bpy.data.meshes.remove(scratch)
    work.to_mesh(obj.data)
    work.free()


def blade(start, end, base_width, point_start, thickness):
    """A diamond-section blade along X, flat in side view (its width along
    Z), narrowing to a point."""
    work = bmesh.new()

    def ring(x, width):
        return [work.verts.new((x, 0.0, width / 2.0)), work.verts.new((x, thickness / 2.0, 0.0)),
                work.verts.new((x, 0.0, -width / 2.0)), work.verts.new((x, -thickness / 2.0, 0.0))]

    rings = [ring(start, base_width), ring(point_start, base_width * 0.8)]
    tip = work.verts.new((end, 0.0, 0.0))
    work.faces.new(list(reversed(rings[0])))
    for a, b in zip(rings, rings[1:]):
        for i in range(4):
            work.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    for i in range(4):
        work.faces.new((rings[-1][i], rings[-1][(i + 1) % 4], tip))
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    return work


def slab(top, bottom, width, depth):
    """A flat bar from [top] to [bottom] (its centre line), [width] across
    (along X) and [depth] thick."""
    work = bmesh.new()
    along = (bottom - top).normalized()
    across = Vector((1.0, 0.0, 0.0))
    out = along.cross(across).normalized()
    corners = []
    for end in (top, bottom):
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            corners.append(work.verts.new(end + across * (sx * width / 2.0) + out * (sy * depth / 2.0)))
    for face in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
        work.faces.new([corners[i] for i in face])
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    return work


def new_object(name, materials):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    set_materials(obj, materials)
    return obj


def make_sword(_body):
    obj = new_object("sword", [metal("primary"), leather("secondary"), metal("trim")])
    add_part(obj, sphere((0.0, 0.0, 0.0), 0.022), 2)
    add_part(obj, cylinder_x(0.018, 0.172, 0.014), 1)
    add_part(obj, box((0.186, 0.0, 0.0), (0.028, 0.024, 0.2)), 2)
    add_part(obj, blade(0.2, 0.97, 0.05, 0.86, 0.009), 0)
    # Lying off the axes, somewhere in the scene.
    obj.matrix_world = Matrix.Translation((0.4, 0.3, 0.8)) @ Matrix.Rotation(math.radians(20.0), 4, "Y") \
        @ Matrix.Rotation(math.radians(-12.0), 4, "Z")
    return obj


def make_hammer(_body):
    obj = new_object("hammer", [metal("primary"), wood("secondary"), metal("trim")])
    add_part(obj, cylinder_x(-0.6, 0.0, 0.016), 1)
    add_part(obj, box((-0.63, 0.0, 0.0), (0.08, 0.08, 0.17)), 0)
    add_part(obj, cylinder_x(-0.56, -0.53, 0.02), 2)
    add_part(obj, cylinder_x(-0.03, 0.0, 0.019), 2)
    obj.matrix_world = Matrix.Translation((-0.5, 0.2, 0.6)) @ Matrix.Rotation(math.radians(-30.0), 4, "X") \
        @ Matrix.Rotation(math.radians(160.0), 4, "Z")
    return obj


def cone_x(start, end, radius_start, radius_end, segments=12):
    """A capped, tapered cylinder along X from x = start (radius_start) to
    x = end (radius_end)."""
    work = bmesh.new()
    bmesh.ops.create_cone(work, cap_ends=True, segments=segments, radius1=radius_start, radius2=radius_end,
                          depth=abs(end - start))
    # The cone runs along Z from radius1 at -depth/2; turned about Y, +Z
    # becomes +X.
    bmesh.ops.rotate(work, cent=Vector(), matrix=Matrix.Rotation(math.pi / 2.0, 3, "Y"), verts=work.verts)
    bmesh.ops.translate(work, vec=Vector(((start + end) / 2.0, 0.0, 0.0)), verts=work.verts)
    return work


def ellipsoid(centre, radii, subdivisions=2):
    work = bmesh.new()
    bmesh.ops.create_icosphere(work, subdivisions=subdivisions, radius=1.0)
    bmesh.ops.scale(work, vec=Vector(radii), verts=work.verts)
    bmesh.ops.translate(work, vec=Vector(centre), verts=work.verts)
    return work


def leaf(base, direction, normal, length, width, thickness):
    """A flat leaf from [base] along [direction], [width] across at its
    widest, [thickness] thick along [normal]: a pointed oval in outline."""
    work = bmesh.new()
    along = Vector(direction).normalized()
    side = along.cross(Vector(normal)).normalized()
    out = side.cross(along).normalized()
    # (share of the length, share of the width) round the outline.
    outline = [(0.0, 0.0), (0.2, 0.35), (0.45, 0.5), (0.7, 0.38), (1.0, 0.0), (0.7, -0.38), (0.45, -0.5),
               (0.2, -0.35)]
    layers = []
    for lift in (thickness / 2.0, -thickness / 2.0):
        layers.append([work.verts.new(Vector(base) + along * (t * length) + side * (w * width) + out * lift)
                       for t, w in outline])
    work.faces.new(layers[0])
    work.faces.new(list(reversed(layers[1])))
    count = len(outline)
    for i in range(count):
        j = (i + 1) % count
        work.faces.new((layers[0][j], layers[0][i], layers[1][i], layers[1][j]))
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    return work


def make_staff(_body):
    """A walking staff about 1.6 m long, lying along +X from its foot: a
    straight wooden haft (primary), thickening slightly towards the head,
    with a cloth wrap where the hand holds it (secondary); a knotted head
    (primary) with four leaves (secondary) round a crystal (trim)."""
    obj = new_object("staff", [wood("primary"), cloth("secondary"), metal("trim")])
    add_part(obj, cone_x(0.0, 1.44, STAFF["foot_radius"], STAFF["head_radius"]), 0)
    add_part(obj, cylinder_x(*STAFF["wrap"], STAFF["wrap_radius"]), 1)
    for centre, radii in STAFF["knots"]:
        add_part(obj, ellipsoid(centre, radii), 0)
    for turn in STAFF["leaf_turns"]:
        angle = math.radians(turn)
        out = Vector((0.0, math.cos(angle), math.sin(angle)))
        direction = Vector((1.0, 0.0, 0.0)) * math.cos(math.radians(STAFF["leaf_tilt"])) \
            + out * math.sin(math.radians(STAFF["leaf_tilt"]))
        base = Vector((STAFF["leaf_base"], 0.0, 0.0)) + out * 0.02
        add_part(obj, leaf(base, direction, out.cross(Vector((1.0, 0.0, 0.0))), *STAFF["leaf"]), 1)
    add_part(obj, ellipsoid(*STAFF["crystal"], subdivisions=1), 2)
    obj.matrix_world = Matrix.Translation((0.3, -0.2, 0.2)) @ Matrix.Rotation(math.radians(15.0), 4, "Y") \
        @ Matrix.Rotation(math.radians(25.0), 4, "Z")
    return obj


MAKERS = {
    "leather_jerkin": make_jerkin,
    "iron_breastplate": make_breastplate,
    "cap": make_cap,
    "headscarf": make_headscarf,
    "open_helmet": make_open_helmet,
    "full_helm": make_full_helm,
    "sword": make_sword,
    "hammer": make_hammer,
    "staff": make_staff,
}


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out)
    src_dir = os.path.join(out_dir, fit_gear.SRC)
    files = {piece_id: fit_gear.piece_files(piece_id, out_dir, src_dir) for piece_id in PIECES}
    in_repo = out_dir == fit_gear.DEFAULT_OUT
    manifest = asset_manifest.Manifest() if in_repo else None
    if manifest is not None:
        owned = {piece_id: [asset_manifest.res_path(f) for f in sum(files[piece_id], [])] for piece_id in PIECES}
        build = manifest.select("build_placeholder_gear.py", owned, args)
    else:
        for piece_id in args.only:
            if piece_id not in PIECES:
                sys.exit(f"build_placeholder_gear.py: no asset \"{piece_id}\" (expected one of {', '.join(PIECES)})")
        build = [piece_id for piece_id in PIECES if piece_id in args.only or not args.only]
    for piece_id in build:
        bpy.ops.wm.read_homefile(use_empty=True)
        body = Body()
        piece = MAKERS[piece_id](body)
        fit_gear.prepare(piece, dict(PIECES[piece_id], id=piece_id), out_dir, src_dir)
        fit_gear.fit_from_src(piece_id, out_dir, src_dir)
        if manifest is not None:
            modelled, fitted = files[piece_id]
            manifest.record([asset_manifest.res_path(f) for f in modelled], asset_manifest.tool_path(__file__))
            manifest.record([asset_manifest.res_path(f) for f in fitted], asset_manifest.tool_path(fit_gear.__file__))


if __name__ == "__main__":
    main()
