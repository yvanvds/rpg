"""The base body as hair is fitted to it: its surface, its zones, its skin
weights and its shapes, the chest gear over it, and the mesh helpers the hair
tools share (docs/design/hair.md). Used by build_hair.py (the
procedural hair), hair_scalp.py and hair_clumps.py.

No style is read here: everything takes meshes and numbers.
"""

import json
import os
import sys

import bmesh
import bpy
import numpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_base_body as body_build  # noqa: E402
import fit_gear  # noqa: E402

REPO = body_build.REPO
GEAR_DIR = os.path.join(REPO, "assets", "gear")
# A chest piece is looked for this far (metres) along the body's normal above
# the skin.
GEAR_REACH = 0.04


# --- Geometry -------------------------------------------------------------------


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


def srgb_to_linear(values):
    return numpy.where(values <= 0.04045, values / 12.92, ((values + 0.055) / 1.055) ** 2.4)


def edge_array(mesh):
    """[mesh]'s edges as an (n, 2) array of vertex indices."""
    edges = numpy.empty(len(mesh.edges) * 2, dtype=numpy.int64)
    mesh.edges.foreach_get("vertices", edges)
    return edges.reshape(-1, 2)


def smooth_over(values, edges, passes):
    """[values] (one row per vertex) averaged [passes] times, half each with
    the mean of the vertex's neighbours along [edges] (from edge_array()).
    A vertex with no neighbours keeps its value."""
    values = numpy.array(values, dtype=float)
    count = numpy.zeros(len(values))
    numpy.add.at(count, edges[:, 0], 1)
    numpy.add.at(count, edges[:, 1], 1)
    alone = count == 0
    for _ in range(passes):
        total = numpy.zeros_like(values)
        numpy.add.at(total, edges[:, 0], values[edges[:, 1]])
        numpy.add.at(total, edges[:, 1], values[edges[:, 0]])
        around = total / numpy.maximum(count, 1).reshape((-1,) + (1,) * (values.ndim - 1))
        around[alone] = values[alone]
        values = 0.5 * values + 0.5 * around
    return values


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


def split(obj, value):
    """Splits [obj]'s faces along the line where the per-vertex [value]
    crosses 0 (each edge it crosses at the point its ends' values put it),
    so a cut follows a smooth line through the faces rather than the faces'
    edges. Returns which faces of the split mesh lie where [value] is above
    0."""
    work = bmesh.new()
    work.from_mesh(obj.data)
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
    work.to_mesh(obj.data)
    work.free()
    obj.data.update()
    return keep


def cut(obj, keep):
    """Deletes [obj]'s faces where [keep] is False, and loose vertices."""
    work = bmesh.new()
    work.from_mesh(obj.data)
    work.faces.ensure_lookup_table()
    bmesh.ops.delete(work, geom=[f for f in work.faces if not keep[f.index]], context="FACES")
    loose = [v for v in work.verts if not v.link_faces]
    bmesh.ops.delete(work, geom=loose, context="VERTS")
    work.to_mesh(obj.data)
    work.free()
    obj.data.update()


# --- The body -----------------------------------------------------------------


class Body:
    """The neutral base body (fit_gear.load_body()), its zones and its
    surface; with its expression shapes when [expressions]."""

    def __init__(self, expressions=False):
        self.armature, self.mesh = fit_gear.load_body(expressions)
        self.zone_names = fit_gear.zone_names()
        self.vertex_zones = fit_gear.body_vertex_zones(self.mesh)
        self.co = coords(self.mesh)
        self.tree = bvh(self.mesh)
        first = numpy.array([polygon.vertices[0] for polygon in self.mesh.data.polygons])
        self.face_zones = self.vertex_zones[first]

    def zone_index(self, name):
        return self.zone_names.index(name)

    def triangles(self, zones=None):
        """The body's triangles (n, 3) as vertex indices, only those whose
        zone (by their first vertex) is in [zones] when given."""
        mesh = self.mesh.data
        mesh.calc_loop_triangles()
        triangles = numpy.empty(len(mesh.loop_triangles) * 3, dtype=numpy.int64)
        mesh.loop_triangles.foreach_get("vertices", triangles)
        triangles = triangles.reshape(-1, 3)
        if zones is not None:
            wanted = numpy.isin(self.vertex_zones[triangles[:, 0]], [self.zone_index(z) for z in zones])
            triangles = triangles[wanted]
        return triangles

    def surface(self, zones=None):
        """The body's surface in [zones] (all when None) for nearest-point
        lookups: a Surface."""
        return Surface(self.co, self.triangles(zones))

    def weights(self, bones):
        """Each body vertex's skin weight for each of [bones] (names), as an
        (n, len(bones)) array."""
        out = numpy.zeros((len(self.co), len(bones)))
        groups = {group.index: bones.index(group.name) for group in self.mesh.vertex_groups if group.name in bones}
        for vertex in self.mesh.data.vertices:
            for element in vertex.groups:
                column = groups.get(element.group)
                if column is not None:
                    out[vertex.index, column] = element.weight
        return out


class Surface:
    """Triangles of the body (by vertex index into [co]): the nearest point
    on them to a point, as the triangle's corners and their weights."""

    def __init__(self, co, triangles):
        from mathutils.bvhtree import BVHTree
        self.co = co
        self.triangles = triangles
        self.tree = BVHTree.FromPolygons([tuple(p) for p in co], [tuple(t) for t in triangles])

    def nearest(self, points):
        """For each of [points]: the corners (n, 3) of the triangle nearest
        it, the barycentric weights (n, 3) of its nearest point there, that
        point (n, 3) and the triangle's normal (n, 3)."""
        from mathutils import Vector
        corners = numpy.zeros((len(points), 3), dtype=numpy.int64)
        weights = numpy.zeros((len(points), 3))
        location = numpy.zeros((len(points), 3))
        normal = numpy.zeros((len(points), 3))
        for i, point in enumerate(points):
            found, towards, index, _ = self.tree.find_nearest(Vector(point))
            a, b, c = self.co[self.triangles[index]]
            corners[i] = self.triangles[index]
            weights[i] = barycentric(numpy.array(found), a, b, c)
            location[i], normal[i] = found, towards
        return corners, weights, location, normal


def transfer_shapes(piece, body, surface=None, smoothing=10, least=0.0, carried=None, anchors=None, roots=None):
    """Gives [piece] every body blend shape that moves it as a shape key of
    the same name: each vertex moves as the body's surface nearest it does at
    that shape (the body's move there, interpolated across its triangle),
    smoothed [smoothing] passes over the piece's own vertices so neighbours
    that fall on different parts of the body (the chin and the chest) don't
    tear apart. [surface] (Body.surface()) limits the parts of the body that
    count; the whole body when None. A move shorter than [least] (metres) is
    left out, so the file keeps only the vertices a shape moves, and a shape
    that moves none further is dropped. Surface Deform, as fit_gear.py fits
    gear, swings a vertex that hangs centimetres off the body with the
    surface under it, and moved a long beard several times as far as the
    face moved. [carried] (shape name -> an (n, 3) array) is how far the
    joints a shape moves carry each vertex, when the piece rides them
    (build_hair.py): the shape keeps only the rest of its move. [anchors]
    ((n, 3); the vertices themselves unless given) are where the skin each
    vertex moves as is looked for (#218: a beard's curls, by their clump's
    line, move as one). With [roots] ((n, 3); #225), a vertex moves as the
    skin at its root does, but for the part of its anchor's skin's move out
    of that skin, which still pushes it out: hair hanging from the chin
    slides down the neck with the chin, rather than squashing up where a
    shorter neck moved its skin up under it, and is still pushed out by a
    broader neck or chest. Returns the names of the shapes kept."""
    surface = surface or body.surface()
    co = coords(piece)
    corners, weights, _, normal = surface.nearest(co if anchors is None else anchors)
    if roots is not None:
        root_corners, root_weights, _, _ = surface.nearest(roots)
    edges = edge_array(piece.data)
    base = body.co
    shapes = {}
    for key in body.mesh.data.shape_keys.key_blocks[1:]:
        shaped = numpy.empty(len(base) * 3)
        key.data.foreach_get("co", shaped)
        move = shaped.reshape(-1, 3) - base
        delta = (move[corners] * weights[:, :, None]).sum(axis=1)
        if roots is not None:
            along = (move[root_corners] * root_weights[:, :, None]).sum(axis=1)
            delta = along + normal * ((delta - along) * normal).sum(axis=1, keepdims=True)
        delta = smooth_over(delta, edges, smoothing)
        if carried is not None and key.name in carried:
            delta = delta - carried[key.name]
        length = numpy.linalg.norm(delta, axis=1)
        delta[length < least] = 0.0
        if length.max() > max(fit_gear.SHAPE_EPSILON, least):
            shapes[key.name] = co + delta
    piece.shape_key_add(name="Basis", from_mix=False)
    for name, shaped in shapes.items():
        key = piece.shape_key_add(name=name, from_mix=False)
        key.data.foreach_set("co", shaped.astype(numpy.float32).ravel())
    piece.data.shape_keys.use_relative = True
    return list(shapes)


# --- Chest gear -------------------------------------------------------------------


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
