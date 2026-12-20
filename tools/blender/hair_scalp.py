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

The rest of the file is hair_clumps.py's: its header describes the layers and
braids.

The vertex colour's red is occlusion painted into the hair (the roots, the
creases between the clumps), its green the cover: the share of the strands
that is there (1: solid), which scenes/characters/painterly_hair_strands.
gdshader cuts the surface by, strand by strand, along the strand texture's
alpha. Its alpha is 1: no body zone (scenes/characters/painterly.gdshaderinc).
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
STRANDS = "strands"
# The cap stands this far off the skin (metres), less over CAP_EDGE
# (degrees) at the hairline, where it ends CAP_EDGE_LIFT off it.
CAP_LIFT = 0.003
CAP_EDGE = 12.0
CAP_EDGE_LIFT = 0.001
CAP_SUBDIVISIONS = 5
# The cap's strands run out from here unless the style has a "whorl", and the
# strand texture goes round it this often.
WHORL = (180.0, 62.0)
CAP_TURNS = 7
EDGE = {"fade": 9.0, "ragged": 3.5}
# The strand texture: its side (pixels), and how much hair (metres) one
# repeat of it covers across and along the strands.
TEXTURE_SIZE = 1024
TEXTURE_ACROSS = 0.16
TEXTURE_ALONG = 0.32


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
    line = style.get("hairline")
    if not isinstance(line, list) or len(line) < 2 or line[0][0] != 0 or line[-1][0] != 180 \
            or any(a[0] >= b[0] for a, b in zip(line, line[1:])):
        fail(f"{path}: a \"hairline\" is [azimuth, elevation] points from azimuth 0 to 180, in order")
    unknown = set(style.get("edge", {})) - set(EDGE)
    if unknown:
        fail(f"{path}: an \"edge\" has no {', '.join(sorted(unknown))}")
    return style


# --- The head ------------------------------------------------------------------


def direction(azimuth, elevation):
    """The unit vector from CENTRE at [azimuth] and [elevation] (degrees)."""
    a, e = math.radians(azimuth), math.radians(elevation)
    return numpy.array([math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)])


def angles(directions):
    """The azimuths (-180..180) and elevations of [directions] (n, 3)."""
    unit = directions / numpy.linalg.norm(directions, axis=1, keepdims=True)
    return (numpy.degrees(numpy.arctan2(unit[:, 0], -unit[:, 1])),
            numpy.degrees(numpy.arcsin(numpy.clip(unit[:, 2], -1.0, 1.0))))


def skin_radius(body, directions):
    """How far the skin lies from CENTRE in each of [directions]: the first
    skin met from inside the head, so the ears don't count."""
    from mathutils import Vector
    out = numpy.full(len(directions), numpy.nan)
    for i, towards in enumerate(directions):
        hit = body.tree.ray_cast(Vector(CENTRE), Vector(towards), 0.3)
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
    waves round the head, the same every time for a style's "seed"."""
    rng = numpy.random.default_rng(style.get("seed", 0) + 1)
    azimuth = numpy.radians(angles(directions)[0])
    out = numpy.zeros(len(directions))
    for waves, share in ((5, 0.35), (11, 0.35), (23, 0.3)):
        out += share * numpy.sin(waves * azimuth + rng.uniform(0, 2 * math.pi))
    return out * dict(EDGE, **style.get("edge", {}))["ragged"]


def scalp_cap(style, body, covered=None, occlusion=0.62, soft=False, subdivisions=CAP_SUBDIVISIONS, refine=0):
    """The scalp cap: the cranium's own surface above the hairline, CAP_LIFT
    off the skin, as a Piece of the strand material. Its strands run out from
    the whorl. [covered] (a function of directions, positive where there is
    hair) trims it further; [occlusion] is how light it is painted. A [soft]
    cap thins out along the hairline, for a shader that knows the cover.
    Along the hairline its faces are split [refine] times more (#213): the
    cover is drawn between the vertices, and on the cap's wide faces the
    line it thins out along showed as steps."""
    fade = dict(EDGE, **style.get("edge", {}))["fade"] if soft else 0.0

    def above(directions):
        wander = ragged(style, directions) if soft else 0.0
        return above_hairline(style, directions) + wander + fade / 2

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
    mesh = bpy.data.meshes.new("cap")
    work.to_mesh(mesh)
    work.free()
    cap = bpy.data.objects.new("cap", mesh)
    bpy.context.scene.collection.objects.link(cap)
    towards = hair_body.coords(cap)
    value = above(towards)
    if covered is not None:
        value = numpy.minimum(value, covered(towards))
    radius = skin_radius(body, towards)
    value = numpy.where(numpy.isnan(radius), -1.0, value)
    edge = numpy.clip(value / CAP_EDGE, 0.0, 1.0)
    lift = CAP_EDGE_LIFT + (CAP_LIFT - CAP_EDGE_LIFT) * edge
    radius = numpy.nan_to_num(radius, nan=0.1)
    body_build.set_coords(mesh, CENTRE + towards * (radius + lift)[:, None])
    hair_body.cut(cap, hair_body.split(cap, value))
    if not len(mesh.polygons):
        fail(f"{style['id']}: the cap is empty")
    co = hair_body.coords(cap) - CENTRE
    unit = co / numpy.linalg.norm(co, axis=1, keepdims=True)
    pole = direction(*style.get("whorl", WHORL))
    side = numpy.cross(pole, [0.0, 0.0, 1.0] if abs(pole[2]) < 0.9 else [0.0, 1.0, 0.0])
    side /= numpy.linalg.norm(side)
    around = numpy.arctan2(unit @ numpy.cross(pole, side), unit @ side) / (2 * math.pi)
    out = numpy.arccos(numpy.clip(unit @ pole, -1.0, 1.0))
    uv = numpy.stack([around * CAP_TURNS, out * 0.1 / TEXTURE_ALONG], axis=1)
    cover = numpy.clip(above(unit) / fade, 0.0, 1.0) if fade else numpy.ones(len(co))
    piece = Piece.of(cap, uv, numpy.full(len(co), occlusion), STRANDS, cover)
    return piece.unwrapped(CAP_TURNS)


# --- Building the mesh ---------------------------------------------------------------


class Piece:
    """Part of a style before it is written: vertices, faces, per-vertex UVs,
    occlusion, normals and cover (solid unless given), and its material's
    name."""

    def __init__(self, vertices, faces, uv, occlusion, material, normals, cover=None):
        self.vertices = numpy.asarray(vertices, dtype=float)
        self.faces = [tuple(int(i) for i in face) for face in faces]
        self.uv = numpy.asarray(uv, dtype=float)
        self.occlusion = numpy.asarray(occlusion, dtype=float)
        self.material = material
        self.normals = numpy.asarray(normals, dtype=float)
        self.cover = numpy.ones(len(self.vertices)) if cover is None else numpy.asarray(cover, dtype=float)

    @staticmethod
    def of(obj, uv, occlusion, material, cover=None):
        """Takes [obj] out of the scene as a Piece."""
        normals = numpy.empty(len(obj.data.vertices) * 3)
        obj.data.vertices.foreach_get("normal", normals)
        piece = Piece(hair_body.coords(obj), [p.vertices[:] for p in obj.data.polygons], uv, occlusion, material,
                      normals.reshape(-1, 3), cover)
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
        return Piece(self.vertices[index], faces, uv, self.occlusion[index], self.material, self.normals[index],
                     self.cover[index])


def build_object(name, parts):
    """One mesh object of the [parts], a material per material name."""
    vertices = numpy.concatenate([part.vertices for part in parts])
    faces, slots, uv, occlusion, names = [], [], [], [], []
    start = 0
    for part in parts:
        if part.material not in names:
            names.append(part.material)
        faces += [tuple(i + start for i in face) for face in part.faces]
        slots += [names.index(part.material)] * len(part.faces)
        uv.append(part.uv)
        occlusion.append(part.occlusion)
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
    colour.data.foreach_set("color", numpy.stack([shades, cover, shades, numpy.ones(len(loops))],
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
