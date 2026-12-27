"""Grows the dryads' bodies: vines, moss and leaves on the base body's skeleton (docs/design/dryads.md; #385).

    tools/blender/run.sh tools/blender/build_dryad.py [--only ID]... [--all] [--force] [--out DIR]

It builds the assets named with --only, every one with --all, or else only those with a file missing or draft in
tools/asset_manifest.json (docs/design/assets.md). With --out outside the repo, the manifest is not read. All of it is
made here: no source asset, no .blend. The assets, in assets/characters/dryad/:

- "oldwood" and "withy" (<id>.glb): two bodies, of a few thick stems and of many thin shoots. Each has four meshes:
  Dryad_face (what the expressions move), Dryad_wood, Dryad_leaves and Dryad_branches (what may grow from the head).
- "leaves": the leaves of every kind of tree beside each other, stems down, and their normal map.
- "bark_furrowed", "bark_smooth": two barks that repeat, and their normal maps.

How a body grows:

1. The base body is made plain and less human (make_surface()): no anatomy on the torso, no ears, hardly a nose, lumps
   in the limbs. It stays as a dark core, set inwards, that shows between the vines.
2. Vines are traced over it (trace()), from the crown down the head, the torso, the legs and the arms, along a field
   made of the bones. On the head the field flows round the eyes and the mouth, as water would (flow_field()): the
   face is a place that the vines leave open, and not a mask.
3. Twigs, roots, moss, brackets of fungus and leaves grow where a plant has them: at nodes and ends, where light and
   damp come, in patches of noise. The owner's rule (#385): nothing imitates hair or clothing.
4. All of it is bound to the place on the skin where it grows. From there it takes the bones' weights and what the
   shapes of the sliders (SHAPES) and of the expressions do, so that the shared animations and moods move it.

Shapes of its own: dryad_slender (the mesh is as gnarled as it gets) and dryad_small (the head's branches at their
smallest).

The vertex colour, for scenes/characters/dryad_wood.gdshader: light (r), which tone (g), moss (b) and 1 for wood, 0.5
for fungus (a). For dryad_leaves.gdshader: light (r), which tone (g), how leafy a dryad must be to have the leaf (b)
and how far this end of it moves in the wind (a).

Space is base_body.glb's: metres, y up, z to the front and x to the character's left.
"""

import argparse
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import build_base_body as body_build  # noqa: E402
import build_skin  # noqa: E402
import glb_quantize  # noqa: E402
import skin_surface  # noqa: E402

PROG = "build_dryad.py"
OUT = os.path.join(body_build.REPO, "assets", "characters", "dryad")
BASE_GLB = os.path.join(body_build.DEFAULT_OUT, "base_body.glb")

HEAD, FACE, EARS, NECK, TORSO, HIPS, SHOULDERS, UPPER_ARMS, FOREARMS, HANDS, THIGHS, SHINS, FEET = range(13)
# How thick the vines are, by zone, next to those of the torso.
THICK = {HEAD: 0.52, FACE: 0.36, EARS: 0.5, NECK: 0.66, TORSO: 1.0, HIPS: 1.0, SHOULDERS: 0.95, UPPER_ARMS: 0.8,
         FOREARMS: 0.66, HANDS: 0.34, THIGHS: 0.95, SHINS: 0.8, FEET: 0.62}
# What the base body's own shapes do before anything grows: as few of the marks of a man or a woman as it has.
PLAIN_SHAPES = {"chest_neg": 1.0, "hips_neg": 0.5, "waist_pos": 0.5, "weight_neg": 0.0}
# The sliders that a dryad shares with the other races (races.json, "sliders"), by their shapes.
BODY_SHAPES = [f"{slider}_{end}" for slider in ("height", "weight", "muscle", "shoulders", "torso_length", "leg_length", "arm_length")
               for end in ("neg", "pos")]
FACE_SHAPES = [f"{slider}_{end}" for slider in ("eye_spacing", "jaw_width", "chin_length") for end in ("neg", "pos")]
SLENDER, SMALL = "dryad_slender", "dryad_small"
# How much further than a person's skin the wood of the face moves: its lines are coarser, and must be read as well.
MOVES_MORE = 1.7

# Each body: its random seed; its layers of vines (radius in metres, twist in degrees, how far apart in radii, and how
# deep a vine's middle lies, in radii); how many stubs and twigs it has, and how leaves come.
BODIES = {
    "oldwood": {
        "seed": 23,
        "vines": [{"r": 0.0165, "twist": 13, "apart": 1.75, "depth": -0.35}, {"r": 0.0125, "twist": -24, "apart": 6.0, "depth": 0.5}],
        "stubs": 32, "stub": (0.03, 0.13), "stub_r": (0.0045, 0.0105), "loops": 26, "twigs": 60, "twig": (0.05, 0.17), "twig_r": 0.0032,
        "lumps": 0.017, "moss": 1.25, "fungi": 9, "patches": 0.16},
    "withy": {
        "seed": 8,
        "vines": [{"r": 0.0128, "twist": 20, "apart": 1.9, "depth": -0.35}, {"r": 0.0088, "twist": -36, "apart": 7.0, "depth": 0.7}],
        "stubs": 30, "stub": (0.02, 0.12), "stub_r": (0.003, 0.0065), "loops": 34, "twigs": 80, "twig": (0.09, 0.34), "twig_r": 0.0024,
        "lumps": 0.006, "moss": 0.45, "fungi": 0, "patches": 0.30},
}
LEAF_KINDS = ("oak", "beech", "birch", "willow")


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def ramp(x, a, b):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Ground:
    """What a dryad grows on: the base body made plain, with its places, fields, weights and shapes."""

    def __init__(self, lumps, seed, path=BASE_GLB):
        body = self.body = skin_surface.Body(path)
        gltf, binary = self.base = glb_quantize.read_glb(path)
        mesh = next(m for m in gltf["meshes"] if m["name"] == "Body")
        attributes = mesh["primitives"][0]["attributes"]
        read = lambda index: np.array(glb_quantize.accessor_values(gltf, binary, index), dtype=float)
        # The same order as Body.take()'s.
        _, first = np.unique(np.round(read(attributes["POSITION"]), 5), axis=0, return_index=True)
        joints, shares = read(attributes["JOINTS_0"]).astype(int)[first], read(attributes["WEIGHTS_0"])[first]
        self.names = list(body.joints)
        self.joints = {name: np.array(at) for name, at in body.joints.items()}
        self.weights = np.zeros((len(first), len(self.names)))
        for i in range(4):
            np.add.at(self.weights, (np.arange(len(first)), joints[:, i]), shares[:, i])
        self.weights /= self.weights.sum(axis=1, keepdims=True)
        self.zone = np.floor(body.shade[:, 3] * 16 + 1e-4).astype(int)
        skin = next(s for s in gltf["skins"] if s.get("name") == "Eyes")
        self.eye = np.linalg.inv(read(skin["inverseBindMatrices"]).reshape(-1, 4, 4)[0].T)[:3, 3]
        self.eye[0] = abs(self.eye[0])
        self.mouth = self.eye[1] - 0.077
        self.head = self.joints["head"]
        self.make_surface(lumps, seed)
        self.make_fields()
        self.expressions = [n for n in mesh["extras"]["targetNames"] if n.startswith(body_build.EXPRESSION_PREFIX)]
        self.make_shapes()

    def of_zones(self, table, steps=12):
        """A number for each vertex, from one for each zone, soft where zones meet."""
        return self.body.spread(np.array([float(table.get(z, 0.0)) for z in self.zone]), steps)

    def diffuse(self, values, mask, steps):
        """[values] smoothed over the surface, where [mask] says how much."""
        a, b = self.body.edges.T
        count = np.maximum(np.bincount(np.concatenate([a, b]), minlength=len(values)), 1).astype(float)
        values = values.copy()
        for _ in range(steps):
            mean = np.stack([np.bincount(a, c[b], len(count)) + np.bincount(b, c[a], len(count)) for c in values.T], axis=1) / count[:, None]
            values += mask[:, None] * 0.5 * (mean - values)
        return values

    def face_place(self, points):
        """Where points on the head are, seen from the front: across (metres round the head) and up."""
        return np.arctan2(points[..., 0], points[..., 2] - self.head[2] - 0.005) * 0.085, points[..., 1]

    def round_eyes(self, points):
        """How far points are from the nearest eye's middle, 1 at its lids' edge; and from the mouth's."""
        across, up = self.face_place(points)
        eye_across = math.atan2(self.eye[0], self.eye[2] + 0.012 - self.head[2] - 0.005) * 0.085
        near = np.minimum(*(np.hypot((across - sign * eye_across) / 0.0215, (up - self.eye[1]) / 0.0125) for sign in (-1, 1)))
        return near, np.hypot(across / 0.029, (up - self.mouth) / 0.0085)

    def make_surface(self, lumps, seed):
        body = self.body
        points = body.points + body.moves(**{n: w for n, w in PLAIN_SHAPES.items() if w})
        self.plain = self.of_zones({TORSO: 1.0, HIPS: 1.0}, 10)
        points = self.diffuse(points, self.plain, 90)
        ears = np.clip(self.of_zones({EARS: 1.0}, 3) * 2.0, 0, 1)
        points = self.diffuse(points, ears, 220)
        # The nose sinks into a ridge, the lips into a split in the wood.
        eyes, mouth = self.round_eyes(body.points)
        across, up = self.face_place(body.points)
        front = np.isin(self.zone, [FACE]).astype(float) * ramp(eyes, 1.2, 1.7)
        nose = front * (1 - ramp(np.hypot(across / 0.019, (up - self.eye[1] + 0.034) / 0.030), 0.75, 1.3))
        points = self.diffuse(points, nose, 160)
        points = self.diffuse(points, front * (1 - ramp(mouth, 1.0, 1.9)) * 0.6, 7)
        toes = np.isin(self.zone, [FEET]) * ramp(points[:, 2] - self.joints["foot_l"][2], 0.05, 0.11)
        points = self.diffuse(points, toes, 14)
        normals = body.normals_of(points)
        rough = self.of_zones({TORSO: 1.0, HIPS: 1.0, SHOULDERS: 1.3, UPPER_ARMS: 0.8, FOREARMS: 0.5, THIGHS: 1.0, SHINS: 0.6, HEAD: 0.5}, 5)
        # Nothing is the mirror image of its other side.
        lump = 0.9 * build_skin.noise(points, 0.19, seed + 2) + build_skin.noise(points, 0.085, seed) + 0.5 * build_skin.noise(points, 0.035, seed + 1)
        self.points = points + normals * (lumps * lump * rough)[:, None]
        self.normals = self.body.normals_of(self.points)
        self.tree = BVHTree.FromPolygons([Vector(p) for p in self.points], [tuple(int(i) for i in c) for c in body.corners])

    def make_fields(self):
        joints, way = self.joints, {}
        for s in "lr":
            chains = [[f"clavicle_{s}", f"upperarm_{s}", f"lowerarm_{s}", f"hand_{s}", f"middle_01_{s}"], [f"thigh_{s}", f"calf_{s}", f"foot_{s}", f"ball_{s}"]]
            chains += [[f"{finger}_0{i}_{s}" for i in (1, 2, 3)] for finger in ("index", "middle", "ring", "pinky", "thumb")]
            for chain in chains:
                for a, b in zip(chain, chain[1:]):
                    way[a] = unit(joints[b] - joints[a])
                way.setdefault(chain[-1], way[chain[-2]])
            way[f"ball_{s}"] = np.array([0.0, -0.1, 1.0])
        for a, b in (("spine_01", "pelvis"), ("spine_02", "spine_01"), ("spine_03", "spine_02"), ("neck_01", "spine_03"), ("head", "neck_01")):
            way[a] = unit(joints[b] - joints[a])
        way["pelvis"] = np.array([0.0, -1.0, 0.0])
        field = self.body.spread(self.weights @ np.stack([way.get(n, np.zeros(3)) for n in self.names]), 8)
        x = self.points[:, 0]
        field[:, 0] += 0.5 * np.sign(x) * ramp(np.abs(x), 0.0, 0.05) * self.of_zones({HIPS: 1.0}, 6)
        head = self.of_zones({HEAD: 1.0, FACE: 1.0, EARS: 1.0}, 3)[:, None]
        self.field = field * (1 - head) + self.flow_field() * head
        self.thick = self.of_zones(THICK, 6)
        eyes, mouth = self.round_eyes(self.points)
        self.open = np.isin(self.zone, [FACE]) * np.maximum(1 - ramp(eyes, 1.0, 1.35), 1 - ramp(mouth, 1.0, 1.4))
        # On the face itself, where the vines must be fine enough to show a mood.
        middle = np.isin(self.zone, [FACE]) * (1 - ramp(np.minimum(eyes * 0.6, mouth * 0.5), 0.9, 2.2))
        self.thick *= 1 - 0.28 * self.body.spread(middle, 3)

    def flow_field(self):
        """Down the head, and round the eyes and the mouth as water flows round stones."""
        across, up = self.face_place(self.points)
        eye_across = math.atan2(self.eye[0], self.eye[2] + 0.012 - self.head[2] - 0.005) * 0.085
        side, down = np.zeros(len(across)), -np.ones(len(across))
        for cx, cy, wide, tall in ((eye_across, self.eye[1], 0.026, 0.0165), (-eye_across, self.eye[1], 0.026, 0.0165), (0.0, self.mouth, 0.033, 0.013)):
            dx, dy = (across - cx) / wide, (up - cy) / tall
            far = np.maximum(dx * dx + dy * dy, 1.0) ** 2
            # A stream downwards past a cylinder.
            side += 2.0 * dx * dy / far * (wide / tall) * 0.9
            down += -(dx * dx - dy * dy) / far * 0.9
        radial = unit(np.stack([self.points[:, 0], np.zeros(len(across)), self.points[:, 2] - self.head[2] - 0.005], axis=1))
        round_ = np.stack([radial[:, 2], np.zeros(len(across)), -radial[:, 0]], axis=1)
        # On the crown it comes from the middle.
        return unit(round_ * side[:, None] + np.array([0.0, 1.0, 0.0]) * down[:, None] + 0.6 * radial)

    def make_shapes(self):
        """How far each shape moves each vertex. What the sliders add to the torso has no anatomy either."""
        torso = np.clip(self.plain * 1.2, 0, 1)
        eyes, _ = self.round_eyes(self.body.points)
        more = 1.0 + (MOVES_MORE - 1.0) * ramp(eyes, 1.05, 1.8)
        self.shapes = {}
        for name in BODY_SHAPES + FACE_SHAPES:
            self.shapes[name] = self.diffuse(self.body.moves(**{name: 1.0}), torso, 60)
        for name in self.expressions:
            self.shapes[name] = self.body.moves(**{name: 1.0}) * more[:, None]

    # --- Places on the surface ------------------------------------------------------

    def at(self, point):
        """The place on the surface nearest to [point]: (point, triangle, its corners' shares)."""
        found, _, index, _ = self.tree.find_nearest(Vector(point))
        found = np.array(found)
        a, b, c = self.points[self.body.corners[index]]
        v0, v1, v2 = b - a, c - a, found - a
        d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
        area = d00 * d11 - d01 * d01
        if area < 1e-16:
            return found, index, np.array([1.0, 0.0, 0.0])
        v, w = (d11 * d20 - d01 * d21) / area, (d00 * d21 - d01 * d20) / area
        shares = np.clip([1 - v - w, v, w], 0, 1)
        return found, index, shares / shares.sum()

    def value(self, field, place):
        return place[2] @ field[self.body.corners[place[1]]]

    def normal(self, place):
        return unit(self.value(self.normals, place))

    def scatter(self, rng, density, apart, tries=40000):
        """Places on the surface, at least apart / density from each other; none where [density] is 0."""
        corners = self.body.corners
        a, b, c = (self.points[corners[:, i]] for i in range(3))
        area = np.linalg.norm(np.cross(b - a, c - a), axis=1) * (density[corners].mean(axis=1) > 0.02)
        if area.sum() <= 0:
            return []
        picked = rng.choice(len(corners), tries, p=area / area.sum())
        u, v = rng.random(tries), rng.random(tries)
        turn = u + v > 1
        u[turn], v[turn] = 1 - u[turn], 1 - v[turn]
        shares = np.stack([1 - u - v, u, v], axis=1)
        points = np.einsum("ij,ijk->ik", shares, self.points[corners[picked]])
        dense = np.einsum("ij,ij->i", shares, density[corners[picked]])
        chance = rng.random(tries)
        kept, grid = [], {}
        for i in range(tries):
            if dense[i] < 0.05 or chance[i] > dense[i] * 1.5:
                continue
            gap = apart / max(dense[i], 0.3)
            key = tuple((points[i] // gap).astype(int)) if apart == gap else tuple((points[i] // apart).astype(int))
            reach = int(math.ceil(gap / apart))
            around = (grid.get((key[0] + x, key[1] + y, key[2] + z), ()) for x in range(-reach, reach + 1)
                      for y in range(-reach, reach + 1) for z in range(-reach, reach + 1))
            if any(((points[j] - points[i]) ** 2).sum() < gap * gap for cell in around for j in cell):
                continue
            grid.setdefault(tuple((points[i] // apart).astype(int)), []).append(i)
            kept.append(i)
        return [(points[i], int(picked[i]), shares[i]) for i in kept]


class Growth:
    """One dryad's meshes, as they grow on a Ground."""

    def __init__(self, ground, spec):
        self.ground, self.spec = ground, spec
        self.rng = np.random.default_rng(spec["seed"])
        self.meshes = {}
        self.lines = []
        points, normals = ground.points, ground.normals
        damp = 0.75 * normals[:, 1] + 0.45 * np.sign(spec["seed"] % 2 - 0.5) * normals[:, 0] - 0.25 * normals[:, 2]
        patches = build_skin.noise(points, 0.11, spec["seed"] + 5) + 0.4 * build_skin.noise(points, 0.04, spec["seed"] + 6)
        still = 1 - ground.of_zones({HANDS: 1.0, FEET: 0.8, FACE: 1.0, NECK: 0.6}, 3)
        self.mossy = np.clip(ramp(0.55 * damp + 0.8 * patches, 0.42, 0.85) * still * spec["moss"], 0, 1)
        # Where leaves grow: in patches, more of them where the light comes. Not in the outline of anything worn.
        sprouting = build_skin.noise(points, 0.17, spec["seed"] + 9) + 0.5 * build_skin.noise(points, 0.07, spec["seed"] + 10)
        light = 0.35 * normals[:, 1] + 0.12 * np.abs(points[:, 0]) / 0.2
        self.leafy = ramp(sprouting + light, 0.55 - 2 * spec["patches"], 0.95 - spec["patches"]) * still
        # Least of all where they would look like a belt, a skirt or a top.
        self.leafy *= 1 - 0.85 * ground.of_zones({HIPS: 1.0, TORSO: 0.5}, 8)

    # --- Meshes ------------------------------------------------------------------------

    def add(self, mesh, points, normals, tangents, uv, colours, faces, places, slender=None, small=None, surface=0):
        """[places] are where on the skin each vertex is bound. [slender] are the points of the most slender dryad, and
        [small] those of the smallest branches; without them the shape doesn't move it."""
        s = self.meshes.setdefault((mesh, surface), {k: [] for k in ("p", "n", "t", "uv", "c", "f", "tri", "sh", "slender", "small")} | {"count": 0})
        for key, values in (("p", points), ("n", normals), ("t", tangents), ("uv", uv), ("c", colours), ("f", faces + s["count"]),
                            ("tri", np.array([p[1] for p in places])), ("sh", np.array([p[2] for p in places])),
                            ("slender", points if slender is None else slender), ("small", points if small is None else small)):
            s[key].append(values)
        s["count"] += len(points)

    def tube(self, mesh, centres, normals, r, places, sides=5, tone=None, moss=None, buried=1.0, slender=None, small=None, bright=1.0, bark=0.12, surface=0, open_=False):
        """A stem along [centres], of radius [r] at each. [slender] is (its centres, its radii) at the other end of the
        gnarl slider. The side that lies on the body gets little light, less when it is [buried], and is left out when it
        is [open_]."""
        count = len(centres)
        if count < 3:
            return
        ways = unit(np.gradient(centres, axis=0))
        out = unit(normals - ways * (normals * ways).sum(axis=1, keepdims=True))
        across = np.cross(ways, out)
        round_ = 0.68 if open_ else 1.0
        angles = (np.arange(sides + 1) / sides * 2 - 1) * math.pi * round_
        ring = np.cos(angles)[None, :, None] * out[:, None] + np.sin(angles)[None, :, None] * across[:, None]
        points = centres[:, None] + ring * np.asarray(r)[:, None, None]
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(centres, axis=0), axis=1))]) + self.rng.random()
        m = sides + 1
        uv = np.stack([np.broadcast_to(np.arange(m) / sides, (count, m)), np.broadcast_to(along[:, None] / bark, (count, m))], axis=-1)
        light = 1.0 - buried * 0.62 * (1.0 - ramp(np.cos(angles), -0.4, 0.85))
        colour = np.ones((count, m, 4))
        colour[..., 0] = light[None] * bright
        colour[..., 1] = self.rng.random() if tone is None else tone
        colour[..., 2] = 0.0 if moss is None else np.asarray(moss)[:, None] * ramp(np.cos(angles), -0.5, 0.5)[None]
        i, j = np.mgrid[0:count - 1, 0:sides]
        a = (i * m + j).ravel()
        faces = np.concatenate([np.stack([a, a + 1, a + m], 1), np.stack([a + 1, a + m + 1, a + m], 1)])
        tangent = np.concatenate([np.cross(np.broadcast_to(ways[:, None], ring.shape), ring), np.ones(points.shape[:2] + (1,))], axis=-1)
        thin = None if slender is None else (slender[0][:, None] + ring * np.asarray(slender[1])[:, None, None]).reshape(-1, 3)
        self.add(mesh, points.reshape(-1, 3), ring.reshape(-1, 3), tangent.reshape(-1, 4), uv.reshape(-1, 2), colour.reshape(-1, 4), faces,
                 [places[k] for k in np.repeat(np.arange(count), m)], thin, None if small is None else small(points.reshape(-1, 3)), surface)

    # --- Vines -------------------------------------------------------------------------

    def trace(self, start, layer, taken, sign, longest=1.7):
        """A line over the surface from the place [start], along the field turned by the layer's twist."""
        ground, line, place, before, gone = self.ground, [], start, None, 0.0
        phase = self.rng.random() * 6.28
        while gone < longest:
            normal, way = ground.normal(place), ground.value(ground.field, place)
            way = way - normal * (way @ normal)
            if np.linalg.norm(way) < 0.12:
                break
            way = unit(way)
            zone = ground.zone[ground.body.corners[place[1]][int(np.argmax(place[2]))]]
            # Round the eyes and the mouth a vine keeps to the flow.
            twist = layer["twist"] * (0.35 if zone == FACE else 1.0)
            angle = math.radians(twist * (1 + 0.6 * math.sin(gone * 21 + phase)) + 9 * math.sin(gone * 47 + 2 * phase))
            way = sign * (way * math.cos(angle) + np.cross(normal, way) * math.sin(angle))
            if before is not None:
                way = unit(0.6 * before + 0.4 * way)
            thick = max(ground.value(ground.thick, place), 0.2) * layer["r"]
            if ground.value(ground.open, place) > 0.5 or (before is not None and way @ before < 0.2):
                break
            if len(line) > 3 and self.near(taken, place[0], normal, thick * layer["apart"] * 0.55):
                break
            line.append((place, thick))
            step = min(max(thick * 2.0, 0.0085), 0.023)
            onward = ground.at(place[0] + way * step)
            if np.linalg.norm(onward[0] - place[0]) < step * 0.3:
                break
            before, place, gone = way, onward, gone + step
        return line

    @staticmethod
    def near(taken, point, normal, gap):
        key = (point // 0.03).astype(int)
        for x in (-1, 0, 1):
            for y in (-1, 0, 1):
                for z in (-1, 0, 1):
                    for other, towards in taken.get((key[0] + x, key[1] + y, key[2] + z), ()):
                        if towards @ normal > 0.2 and ((other - point) ** 2).sum() < gap * gap:
                            return True
        return False

    def vines(self):
        ground = self.ground
        for layer in self.spec["vines"]:
            taken = {}
            seeds = ground.scatter(self.rng, 1.0 - np.clip(ground.open, 0, 1), layer["r"] * 0.8, 26000)
            seeds.sort(key=lambda s: -ground.value(ground.thick, s) + self.rng.random() * 0.15)
            for seed in seeds:
                normal = ground.normal(seed)
                if self.near(taken, seed[0], normal, max(ground.value(ground.thick, seed), 0.2) * layer["r"] * layer["apart"]):
                    continue
                line = self.trace(seed, layer, taken, -1)[::-1] + self.trace(seed, layer, taken, 1)[1:]
                if len(line) < 5:
                    continue
                for place, _ in line:
                    taken.setdefault(tuple((place[0] // 0.03).astype(int)), []).append((place[0], ground.normal(place)))
                self.lay(line, layer)

    def lay(self, line, layer):
        """A line of trace() as a stem, that rises and sinks along its way and ends inside the body. It is in the face's mesh
        when it comes near the face."""
        ground, count = self.ground, len(line)
        places = [p for p, _ in line]
        s, phase = np.arange(count), self.rng.random() * 6.28
        end = np.minimum(np.minimum(s, count - 1 - s) / 2.0, 1.0)
        thick = np.array([t for _, t in line]) * self.rng.uniform(0.75, 1.3)
        normals = np.array([ground.normal(p) for p in places])
        knots = 0.16 * np.sin(s * 1.5 + phase) + 0.10 * np.sin(s * 2.7 + 2 * phase)
        depth = layer["depth"] + 0.4 * np.sin(s * self.rng.uniform(0.12, 0.26) + phase) - 1.6 * (1 - end)
        taper = 0.4 + 0.6 * end
        base = np.array([p[0] for p in places])
        # Slender: thinner stems, closer to the bone; gnarled: thicker, knottier ones that stand out.
        fine = np.clip((thick - 0.002) / 0.006, 0.0, 1.0)
        r = thick * taper * (1.12 + knots * 1.5)
        r_slender = thick * taper * (0.72 + 0.4 * knots)
        centres = base + normals * (thick * depth + 0.10 * thick * knots)[:, None]
        slender = base + normals * (r_slender * depth - 0.0075 * fine)[:, None]
        moss = np.array([ground.value(self.mossy, p) for p in places])
        centres[:, 1] = np.maximum(centres[:, 1], r * 0.9)
        slender[:, 1] = np.maximum(slender[:, 1], r_slender * 0.9)
        head = [ground.zone[ground.body.corners[p[1]][0]] in (HEAD, FACE, EARS) for p in places]
        mesh = "Dryad_face" if np.mean(head) > 0.3 else "Dryad_wood"
        self.tube(mesh, centres, normals, r, places, sides=4 if thick.mean() > 0.0036 else 3, open_=layer["depth"] < 0, moss=moss, buried=1.0 if layer["depth"] < 0 else 0.7,
                  slender=(slender, r_slender), bright=0.8 if layer["depth"] < 0 else 1.0)
        self.lines.append((places, centres, slender, r, layer))

    # --- What grows from them -----------------------------------------------------------

    def shoot(self, mesh, place, way, length, r, blunt=0.25, bend=0.10, rise=0.03, step=0.016, small=None, deep=0, split=0.0, leaves=None, surface=0, start=None, sides=4):
        """A twig from [place] towards [way]; it bends, may split, and has leaves near its end. Returns its points."""
        point = place[0] - self.ground.normal(place) * r * 0.8 if start is None else start
        path, way = [point], unit(way)
        steps = max(int(length / step), 3)
        for k in range(steps):
            way = unit(way + self.rng.normal(0, bend, 3) + np.array([0, rise, 0]))
            path.append(path[-1] + way * length / steps)
            if deep < 3 and 1 < k < steps - 1 and self.rng.random() < split:
                aside = unit(way + 0.95 * unit(np.cross(way, self.rng.normal(0, 1, 3))) + np.array([0, 0.15, 0]))
                self.shoot(mesh, place, aside, (length - k * length / steps) * self.rng.uniform(0.55, 0.9), r * (1 - 0.6 * k / steps) * 0.7,
                           0.25, bend * 1.2, rise, step, small, deep + 1, split * 1.15, leaves, surface, path[-1], max(sides - 1, 3))
        path = np.array(path)
        along = np.linspace(0, 1, len(path))
        thick = r * (1 - (1 - blunt) * along) * (1 + 0.14 * np.sin(np.arange(len(path)) * 1.9 + r * 999))
        out = np.tile(unit(np.cross(way, self.rng.normal(0, 1, 3))), (len(path), 1))
        moss = np.full(len(path), self.ground.value(self.mossy, place)) * (1 - along)
        self.tube(mesh, path, out, thick, [place] * len(path), sides=sides, moss=moss, buried=0.35, small=small, surface=surface)
        if leaves:
            for k in range(1, len(path)):
                if self.rng.random() < leaves * (0.35 + 0.9 * along[k]):
                    heading = unit(path[k] - path[k - 1])
                    self.cluster(place, path[k], unit(heading + self.rng.normal(0, 0.25, 3)), int(self.rng.integers(1, 4)), small=small,
                                 mesh="Dryad_leaves" if mesh == "Dryad_wood" else mesh, surface=0 if mesh == "Dryad_wood" else 1, order=self.rng.random() * 0.8)
        return path

    def stubs(self):
        """The crown: stems of the head that go on, and end torn off, unevenly. They stand up as a pollard's do."""
        ground, spec = self.ground, self.spec
        x, y, z = ground.points.T
        crown = np.isin(ground.zone, [HEAD, EARS]) * ramp(y - ground.eye[1], 0.028, 0.07) * (0.4 + 0.6 * ramp(build_skin.noise(ground.points, 0.05, spec["seed"] + 3), -0.3, 0.5))
        for place in ground.scatter(self.rng, crown, 0.017, 9000)[:spec["stubs"]]:
            out = ground.normal(place) * np.array([1.0, 0.5, 1.0])
            long_ = self.rng.uniform(*spec["stub"]) * (0.55 + 0.9 * self.rng.random() ** 2)
            self.shoot("Dryad_wood", place, 0.55 * out + np.array([0, 0.9, -0.1]) + self.rng.normal(0, 0.28, 3), long_, self.rng.uniform(*spec["stub_r"]),
                       blunt=self.rng.uniform(0.35, 0.75), bend=0.13, step=0.014, split=0.10, sides=5)

    def twigs(self):
        """Twigs all over, where it sprouts, and none that hangs like hair."""
        ground, spec = self.ground, self.spec
        where = np.clip(0.25 + self.leafy, 0, 1) * (1 - ground.of_zones({HANDS: 1.0, FEET: 1.0, FACE: 1.0, HIPS: 0.5}, 2))
        # Where limbs swing past, only short ones.
        inside = np.clip(-np.sign(ground.points[:, 0]) * ground.normals[:, 0], 0, 1) * ground.of_zones({UPPER_ARMS: 1.0, FOREARMS: 1.0, THIGHS: 1.0, SHINS: 1.0}, 3)
        up = ramp(ground.points[:, 1], 0.7, 1.4)
        where = where * (1 - 0.95 * inside)
        for place in ground.scatter(self.rng, where, 0.045, 20000)[:spec["twigs"]]:
            normal = ground.normal(place)
            reach = 0.35 + 0.65 * ground.value(up, place)
            limb = ground.value(ground.field, place)
            self.shoot("Dryad_wood", place, 0.7 * normal + np.array([0, 0.75, 0]) - 0.25 * limb + self.rng.normal(0, 0.22, 3),
                       self.rng.uniform(*spec["twig"]) * reach, spec["twig_r"] * self.rng.uniform(0.8, 1.4), bend=0.12, rise=-0.01, split=0.07, leaves=0.55)

    def loops(self):
        """Stems that leave the body and come back to it further on, or end in the air."""
        ground, spec = self.ground, self.spec
        away = ground.of_zones({HANDS: 1.0, FEET: 1.0, FACE: 1.0, HEAD: 1.0, NECK: 1.0}, 3)
        where = 1 - away
        # Not where an arm or a leg swings past.
        where *= ramp(ground.normals[:, 0] * np.sign(ground.points[:, 0]), -0.35, 0.1)
        for start in ground.scatter(self.rng, np.clip(where, 0, 1), 0.075, 9000)[:spec["loops"]]:
            count, reach = 11, self.rng.uniform(0.12, 0.30)
            normal, way = ground.normal(start), ground.value(ground.field, start)
            way = unit(unit(way - normal * (way @ normal)) + 0.7 * self.rng.normal() * unit(np.cross(normal, way)))
            places, place = [start], start
            for _ in range(count - 1):
                normal = ground.normal(place)
                way = unit(way - normal * (way @ normal))
                place = ground.at(place[0] + way * reach / (count - 1))
                places.append(place)
            if max(ground.value(away, p) for p in places) > 0.4:
                continue
            t = np.linspace(0, 1, count)
            normals = np.array([ground.normal(p) for p in places])
            base = np.array([p[0] for p in places])
            r = self.spec["vines"][1]["r"] * self.rng.uniform(0.35, 0.7) * (1 - 0.35 * t)
            high = self.rng.uniform(0.010, 0.032)
            off = high * np.sin(math.pi * t) - 0.004 if self.rng.random() < 0.75 else 1.4 * high * t ** 1.5 - 0.004
            out = base + normals * off[:, None] + self.rng.normal(0, 0.0022, (count, 3))
            moss = np.array([ground.value(self.mossy, p) for p in places])
            self.tube("Dryad_wood", out, normals, r, places, sides=4, moss=moss, buried=0.3, slender=(out - normals * 0.006, r * 0.75))

    def branches(self):
        """The head's branches, which not every dryad has: one side is larger, and none is another's mirror image."""
        ground = self.ground
        top = ground.points[:, 1].max()
        for sign, back, out, rise, long_, r in ((-1, 0.0, 0.8, 1.0, 0.30, 0.0125), (-1, -0.05, 0.5, 1.0, 0.17, 0.008), (1, -0.02, 0.95, 0.8, 0.21, 0.0105),
                                                (1, 0.035, 0.6, 1.0, 0.11, 0.0065), (-1, 0.03, 1.1, 0.35, 0.10, 0.006), (1, -0.07, 0.3, 0.9, 0.13, 0.007)):
            place = ground.at(np.array([sign * (0.045 + 0.025 * out), top - 0.035, ground.head[2] + 0.03 + back]))
            root = place[0]
            self.shoot("Dryad_branches", place, np.array([sign * out, rise, back * 3 - 0.2]), long_, r, blunt=0.3, bend=0.12, rise=0.05, step=0.014,
                       small=lambda points, root=root: root + (points - root) * 0.42, split=0.14, leaves=0.22, sides=5)

    def roots(self):
        """Feet that end in roots, and fingers in twigs."""
        ground = self.ground
        for s, sign in (("l", 1), ("r", -1)):
            foot, ball = ground.joints[f"foot_{s}"], ground.joints[f"ball_{s}"]
            for k in range(9):
                angle = math.radians(self.rng.uniform(-28, 28) + (k - 4) * 38)
                way = np.array([math.sin(angle), 0.0, math.cos(angle)])
                centre = ball if way[2] > -0.2 else foot
                place = ground.at(np.array([centre[0], 0.02, centre[2]]) + way * np.array([0.05, 0, 0.07]))
                # Not far ahead: the toes tip over in a walk.
                long_ = self.rng.uniform(0.035, 0.085) * (0.45 if way[2] > 0.7 else 1.0)
                count, r = 7, self.rng.uniform(0.0065, 0.011)
                t = np.linspace(0, 1, count)
                side = np.array([way[2], 0, -way[0]]) * self.rng.uniform(-0.35, 0.35)
                path = place[0] + way * (t * long_ - 0.012)[:, None] + side * (t * t * long_)[:, None]
                thick = r * (1 - 0.72 * t)
                path[:, 1] = np.maximum(place[0][1] * (1 - t) ** 2, thick * 0.75)
                self.tube("Dryad_wood", path, np.tile([0.0, 1.0, 0.0], (count, 1)), thick, [place] * count, buried=0.8)
            for finger in ("index", "middle", "ring", "pinky", "thumb"):
                joint, before = ground.joints[f"{finger}_03_{s}"], ground.joints[f"{finger}_02_{s}"]
                way = unit(joint - before)
                place = ground.at(joint + way * 0.022)
                self.shoot("Dryad_wood", place, way, self.rng.uniform(0.022, 0.045), 0.0052, blunt=0.2, bend=0.05, rise=0.0, step=0.009, start=joint + way * 0.010)

    def brows(self):
        """Two knotted roots over the eyes, that go up into the crown: they carry most of a mood."""
        ground = self.ground
        for sign in (-1, 1):
            x = np.concatenate([np.linspace(0.006, 0.052, 9), np.linspace(0.058, 0.078, 5)])
            t = np.linspace(0, 1, len(x))
            wild = self.rng.uniform(0.7, 1.4)
            up = 0.018 + 0.010 * np.sin(np.minimum(x / 0.052, 1) * 2.3) + 0.05 * wild * ramp(x, 0.05, 0.085) + self.rng.normal(0, 0.0009, len(x))
            places = [ground.at(np.array([sign * a, ground.eye[1] + b, ground.eye[2] + 0.055 - 9.0 * a * a])) for a, b in zip(x, up)]
            normals = np.array([ground.normal(p) for p in places])
            r = (0.0066 - 0.0022 * t) * (1 + 0.22 * np.sin(np.arange(len(x)) * 1.7 + sign)) * np.where(t < 0.08, 0.6, 1.0)
            base = np.array([p[0] for p in places])
            self.tube("Dryad_face", base + normals * (r * 0.55)[:, None], normals, r, places, sides=7, buried=0.75, bright=1.1,
                      slender=(base + normals * (r * 0.3)[:, None], r * 0.62))

    def rims(self):
        """The mouth is a split in the wood: a ragged edge above it and one below, that run on past its corners."""
        ground = self.ground
        for upper in (1, -1):
            x = np.linspace(-0.040 - 0.006 * upper, 0.044 + 0.005 * upper, 19)
            past = ramp(np.abs(x), 0.022, 0.044)
            up = ground.mouth + upper * (0.0072 - 0.004 * past) + past * upper * 0.016 * np.where(x > 0, 1.0, 0.3) + self.rng.normal(0, 0.0013, len(x))
            places = [ground.at(np.array([a, b, ground.eye[2] + 0.07 - 14 * a * a])) for a, b in zip(x, up)]
            normals = np.array([ground.normal(p) for p in places])
            r = 0.0034 * (1 - 0.5 * past) * (1 + 0.45 * np.sin(np.arange(len(x)) * 2.1 + 2 * upper))
            base = np.array([p[0] for p in places])
            self.tube("Dryad_face", base + normals * (r * 0.1)[:, None], normals, r, places, sides=5, buried=0.8, bright=0.8, slender=(base, r * 0.8))
        # Behind the split it is dark, however far it opens.
        skull = ground.at(np.array([0.0, ground.points[:, 1].max(), ground.head[2] + 0.02]))
        angles = np.arange(12) / 12 * 2 * math.pi
        lips = ground.at(np.array([0.0, ground.mouth, ground.eye[2] + 0.07]))[0]
        # A bowl, whose edge is under the skin round the lips.
        rings = [lips + np.stack([wide * np.sin(angles), tall * np.cos(angles) - 0.006, -deep - 14 * (wide * np.sin(angles)) ** 2], axis=1)
                 for wide, tall, deep in ((0.034, 0.026, 0.006), (0.030, 0.024, 0.022), (0.016, 0.014, 0.034))]
        points = np.concatenate(rings + [[lips + np.array([0.0, -0.006, -0.036])]])
        a, on = np.arange(12), (np.arange(12) + 1) % 12
        faces = [np.stack([k + a, k + on, k + a + 12], axis=1) for k in (0, 12)] + [np.stack([k + on, k + on + 12, k + a + 12], axis=1) for k in (0, 12)]
        faces.append(np.stack([24 + a, 24 + on, np.full(12, 36)], axis=1))
        self.add("Dryad_wood", points, np.tile([0.0, 0.0, 1.0], (37, 1)), np.tile([1.0, 0.0, 0.0, 1.0], (37, 1)), points[:, :2] / 0.12,
                 np.tile([0.14, 0.2, 0.0, 1.0], (37, 1)), np.concatenate(faces), [skull] * 37)

    # --- Leaves --------------------------------------------------------------------------

    def leaf(self, mesh, place, base, along, normal, length, order, lift=20.0, droop=30.0, roll=0.0, shift=None, small=None, surface=0):
        """One leaf from [base], its midrib along [along] and its upper side towards [normal]: 8 triangles. It is as wide as
        long; the picture on it is as wide as the kind of tree has it."""
        along = unit(along)
        normal = unit(normal - along * (normal @ along))
        side = np.cross(normal, along)
        c, s = math.cos(math.radians(roll)), math.sin(math.radians(roll))
        side, normal = side * c + normal * s, normal * c - side * s
        rows = 3
        angle = np.radians(lift - droop * np.linspace(0, 1, rows))
        ways = np.cos(angle)[:, None] * along + np.sin(angle)[:, None] * normal
        ups = np.cos(angle)[:, None] * normal - np.sin(angle)[:, None] * along
        ribs = base + np.concatenate([[np.zeros(3)], np.cumsum((ways[:-1] + ways[1:]) / 2 * length / (rows - 1), axis=0)])
        offs = np.array([-0.36, 0.0, 0.36]) * length
        points = (ribs[:, None] + offs[None, :, None] * side + np.abs(offs)[None, :, None] * 0.4 * ups[:, None]).reshape(-1, 3)
        normals = unit(ups[:, None] + np.array([0.5, 0.0, -0.5])[None, :, None] * side).reshape(-1, 3)
        v = np.linspace(1.0, 0.0, rows)
        uv = np.stack(np.broadcast_arrays(np.array([0.0, 0.5, 1.0])[None, :], v[:, None]), axis=-1).reshape(-1, 2)
        colour = np.ones((rows * 3, 4))
        colour[:, 0] = np.repeat([0.5, 0.85, 1.0], 3)
        colour[:, 1], colour[:, 2] = self.rng.random(), order
        colour[:, 3] = np.repeat([0.0, 0.45, 1.0], 3)
        a = np.array([i * 3 + j for i in range(rows - 1) for j in range(2)])
        faces = np.concatenate([np.stack([a, a + 3, a + 1], 1), np.stack([a + 1, a + 3, a + 4], 1)])
        tangent = np.concatenate([np.tile(side, (rows * 3, 1)), np.ones((rows * 3, 1))], axis=1)
        self.add(mesh, points, normals, tangent, uv, colour, faces, [place] * len(points), None if shift is None else points + shift,
                 None if small is None else small(points), surface)

    def cluster(self, place, base, way, count, shift=None, small=None, mesh="Dryad_leaves", surface=0, order=0.0, size=(0.034, 0.062)):
        """A few leaves from one bud."""
        for k in range(count):
            along = unit(way + self.rng.normal(0, 0.55, 3))
            up = unit(self.rng.normal(0, 0.45, 3) + np.array([0, 1.0, 0]) + 0.5 * self.ground.normal(place))
            self.leaf(mesh, place, base, along, up, self.rng.uniform(*size), min(order + 0.12 * k, 1.0), lift=self.rng.uniform(0, 30),
                      droop=self.rng.uniform(15, 60), roll=self.rng.normal(0, 25), shift=shift, small=small, surface=surface)

    def sprouts(self):
        """Leaves from the buds of the upper vines, in patches: thick here, and none there."""
        ground = self.ground
        for places, centres, slender, r, layer in self.lines:
            if layer["depth"] < 0:
                continue
            k = int(self.rng.integers(1, 5))
            while k < len(places) - 1:
                here = ground.value(self.leafy, places[k])
                if self.rng.random() < here * 1.15:
                    normal = ground.normal(places[k])
                    way = unit(centres[k + 1] - centres[k - 1])
                    way = unit(way * self.rng.choice([-0.6, 1.0]) + np.cross(normal, way) * self.rng.uniform(-1, 1) + normal * 0.6 + np.array([0, 0.25, 0]))
                    order = float(np.clip(1.0 - here + self.rng.uniform(-0.25, 0.35), 0.02, 1.0))
                    self.cluster(places[k], centres[k] + normal * r[k] * 0.6, way, int(self.rng.integers(1, 5)), shift=slender[k] - centres[k], order=order)
                k += int(self.rng.integers(1, 5))

    # --- Moss and fungi --------------------------------------------------------------------

    def moss(self):
        """Cushions between the vines and over them, with short blades."""
        ground, density = self.ground, self.mossy
        corners = ground.body.corners[density[ground.body.corners].max(axis=1) > 0.05]
        used, faces = np.unique(corners, return_inverse=True)
        lump = build_skin.noise(ground.points[used], 0.03, self.spec["seed"] + 12)
        rise = 0.9 * self.spec["vines"][0]["r"] * ground.thick[used]
        points = ground.points[used] + ground.normals[used] * ((rise + 0.003 * lump) * density[used] - 0.006 * (1 - density[used]))[:, None]
        normal = unit(ground.normals[used] + 0.35 * np.stack([build_skin.noise(ground.points[used], 0.02, self.spec["seed"] + n) for n in (13, 14, 15)], axis=1))
        colour = np.stack([0.62 + 0.18 * lump, 0.5 + 0.4 * lump, np.ones(len(used)), np.ones(len(used))], axis=1)
        tangent = np.concatenate([unit(np.cross(normal, [0.0, 1.0, 0.1])), np.ones((len(used), 1))], axis=1)
        identity = np.eye(3)
        spots = {}
        for face, triangle in enumerate(ground.body.corners):
            for k, vertex in enumerate(triangle):
                spots.setdefault(int(vertex), (face, k))
        places = [(ground.points[v], spots[int(v)][0], identity[spots[int(v)][1]]) for v in used]
        uv = np.stack([ground.points[used][:, 0] + ground.points[used][:, 2], ground.points[used][:, 1]], axis=1) / 0.12
        self.add("Dryad_wood", points, normal, tangent, uv, np.clip(colour, 0, 1), faces.reshape(-1, 3), places, points - ground.normals[used] * 0.005)
        for place in ground.scatter(self.rng, np.clip(density, 0, 1), 0.0052, 60000):
            normal = ground.normal(place)
            way = unit(normal + self.rng.normal(0, 0.5, 3))
            side = unit(np.cross(way, self.rng.normal(0, 1, 3)))
            here = ground.value(density, place)
            base = place[0] + normal * (0.9 * self.spec["vines"][0]["r"] * ground.value(ground.thick, place) * here - 0.003)
            tall = self.rng.uniform(0.006, 0.014)
            blade = np.array([base - side * 0.0021, base + side * 0.0021, base + way * tall])
            tone = self.rng.random()
            colour = np.array([[0.6, tone, 1, 1], [0.6, tone, 1, 1], [1.0, tone, 1, 1]])
            for faces in (np.array([[0, 1, 2]]), np.array([[0, 2, 1]])):
                self.add("Dryad_wood", blade, np.tile(unit(normal * 1.6 + way), (3, 1)), np.tile(np.append(side, 1.0), (3, 1)), np.zeros((3, 2)), colour, faces,
                         [place] * 3, blade - normal * 0.005)

    def fungi(self):
        """Brackets, in groups over each other, on the sides that get little sun."""
        ground, left = self.ground, self.spec["fungi"]
        where = ground.of_zones({SHOULDERS: 1.0, TORSO: 0.7, THIGHS: 0.6, SHINS: 0.6}, 3) * ramp(-ground.normals[:, 2], -0.2, 0.5) * (np.abs(ground.normals[:, 1]) < 0.5)
        for root in ground.scatter(self.rng, where, 0.2, 4000):
            for k in range(int(self.rng.integers(2, 4))):
                if left <= 0:
                    return
                left -= 1
                place = ground.at(root[0] + np.array([self.rng.normal(0, 0.012), 0.024 * k, 0]))
                normal = unit(ground.normal(place) * [1, 0.2, 1])
                side, wide = np.cross([0.0, 1.0, 0.0], normal), self.rng.uniform(0.018, 0.034)
                angles = np.linspace(-1.75, 1.75, 9)
                rim = place[0] + normal * 0.006 + (np.cos(angles)[:, None] * normal * 0.85 + np.sin(angles)[:, None] * side) * wide
                heart = place[0] + normal * 0.002
                for up, faces in ((1.0, "top"), (-1.0, "under")):
                    points = np.concatenate([[heart + np.array([0, 0.010 * up, 0])], rim])
                    n = unit(np.concatenate([[[0, up, 0]], unit(rim - heart) * 0.7 + np.array([0, up, 0])]))
                    a = np.arange(1, 9)
                    fan = np.stack([np.zeros(8, int), a, a + 1], 1) if up > 0 else np.stack([np.zeros(8, int), a + 1, a], 1)
                    colour = np.stack([np.append(0.55, np.full(9, 1.0)) * (1.0 if up > 0 else 0.75), np.full(10, self.rng.random()), np.zeros(10), np.full(10, 0.5)], axis=1)
                    self.add("Dryad_wood", points, n, np.tile([1.0, 0, 0, 1], (10, 1)), points[:, [0, 2]] / 0.12, colour, fan, [place] * 10)

    # --- The core -----------------------------------------------------------------------------

    def core(self):
        """The dark body between the vines; on the head it is the face's own wood, round the eyes and the mouth."""
        ground, body = self.ground, self.ground.body
        identity = np.eye(3)
        head = np.isin(ground.zone, [HEAD, FACE, EARS])
        spots = {}
        for face, triangle in enumerate(body.corners):
            for k, vertex in enumerate(triangle):
                spots.setdefault(int(vertex), (face, k))
        inset = 0.75 * self.spec["vines"][0]["r"] * ground.thick
        eyes, mouth = ground.round_eyes(ground.points)
        face = np.isin(ground.zone, [FACE]) * np.maximum(1 - ramp(eyes, 1.2, 2.0), 1 - ramp(mouth, 1.3, 2.2))
        # Round the eyes it is where the lids need it; elsewhere it sinks behind the vines.
        points = ground.points - ground.normals * (inset * (1 - face))[:, None]
        slender = points - ground.normals * (0.0055 * (1 - ground.of_zones({HEAD: 1.0, FACE: 1.0, HANDS: 1.0, FEET: 1.0}, 4)))[:, None]
        across, up = ground.face_place(ground.points)
        light = 0.42 + 0.20 * face
        light *= 1 - 0.55 * (1 - ramp(eyes, 0.7, 1.5)) * (ground.zone == FACE)
        slit = (ground.zone == FACE) * (1 - ramp(np.abs(up - ground.mouth) / 0.0045, 0.4, 1.0)) * (1 - ramp(np.abs(across), 0.024, 0.032))
        light *= 1 - 0.75 * slit
        normals = body.normals_of(points)
        uv = np.stack([across / 0.09, up / 0.12], axis=1)
        # Round the eyes the grain runs in rings, as round a knot.
        eye_across = math.atan2(ground.eye[0], ground.eye[2] + 0.012 - ground.head[2] - 0.005) * 0.085
        dx, dy = np.abs(across) - eye_across, up - ground.eye[1]
        far = np.hypot(dx, dy)
        knot = np.stack([far / 0.05, 0.12 * dx / np.maximum(far, 1e-6)], axis=1)
        round_ = (1 - ramp(far, 0.024, 0.036))[:, None]
        uv = knot * round_ + uv * (1 - round_)

        def part(faces, mesh):
            used, corners = np.unique(faces, return_inverse=True)
            colour = np.stack([light[used], np.full(len(used), 0.4), 0.4 * self.mossy[used], np.ones(len(used))], axis=1)
            tangent = np.concatenate([unit(np.cross([0.0, 1.0, 0.05], normals[used])), np.ones((len(used), 1))], axis=1)
            self.add(mesh, points[used], normals[used], tangent, uv[used], colour, corners.reshape(-1, 3),
                     [(ground.points[v], spots[int(v)][0], identity[spots[int(v)][1]]) for v in used], slender[used])

        part(body.corners[head[body.corners].any(axis=1)], "Dryad_face")
        # Below the head it is only dark: a coarse one does.
        rest = body.corners[~head[body.corners].all(axis=1)]
        vertices, faces = coarser(points, rest, 3200)
        places = [ground.at(v) for v in vertices]
        n = np.array([ground.normal(p) for p in places])
        limbs = ground.of_zones({HANDS: 1.0, FEET: 1.0}, 3)
        shade = np.array([ground.value(limbs, p) for p in places])
        colour = np.stack([0.26 + 0.34 * shade, np.full(len(n), 0.3), np.zeros(len(n)), np.ones(len(n))], axis=1)
        tangent = np.concatenate([unit(np.cross([0.0, 1.0, 0.05], n)), np.ones((len(n), 1))], axis=1)
        self.add("Dryad_wood", vertices, n, tangent, np.stack([vertices[:, 0] + vertices[:, 2], vertices[:, 1]], 1) / 0.12, colour, faces, places,
                 vertices - n * (0.0055 * (1 - shade))[:, None])

    def grow(self):
        for part in (self.core, self.vines, self.brows, self.rims, self.stubs, self.loops, self.twigs, self.branches, self.roots, self.sprouts, self.moss, self.fungi):
            before = self.triangles()
            part()
            print(f"{PROG}:   {part.__name__}: {self.triangles() - before} triangles")
        return self

    def triangles(self):
        return sum(len(f) for s in self.meshes.values() for f in s["f"])


def coarser(points, faces, triangles):
    """The surface of these faces with about so many [triangles], by Blender's Decimate."""
    used, corners = np.unique(faces, return_inverse=True)
    mesh = bpy.data.meshes.new("core")
    mesh.from_pydata([tuple(p) for p in points[used]], [], [tuple(int(i) for i in c) for c in corners.reshape(-1, 3)])
    piece = bpy.data.objects.new("core", mesh)
    bpy.context.scene.collection.objects.link(piece)
    decimate = piece.modifiers.new("coarser", "DECIMATE")
    decimate.ratio = min(triangles / len(faces), 1.0)
    decimate.use_collapse_triangulate = True
    small = piece.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    vertices = np.array([v.co[:] for v in small.vertices])
    small.calc_loop_triangles()
    out = np.array([t.vertices[:] for t in small.loop_triangles])
    piece.to_mesh_clear()
    bpy.data.objects.remove(piece)
    return vertices, out


# --- Files --------------------------------------------------------------------------------


def shapes_of(mesh, ground):
    if mesh == "Dryad_face":
        return BODY_SHAPES + FACE_SHAPES + ground.expressions + [SLENDER]
    if mesh == "Dryad_branches":
        return BODY_SHAPES + [SMALL]
    return BODY_SHAPES + [SLENDER]


def write_glb(path, growth):
    """The meshes of [growth] on the base body's own skeleton."""
    ground = growth.ground
    base, base_binary = ground.base
    data, views, accessors = bytearray(), [], []

    def store(values, kind, type_, target=None, bounds=False):
        raw = np.ascontiguousarray(values).tobytes()
        data.extend(b"\0" * (-len(data) % 4))
        view = {"buffer": 0, "byteOffset": len(data), "byteLength": len(raw)}
        if target is not None:
            view["target"] = target
        views.append(view)
        data.extend(raw)
        accessor = {"bufferView": len(views) - 1, "componentType": kind, "count": len(values), "type": type_}
        if bounds:
            accessor["min"], accessor["max"] = values.min(axis=0).tolist(), values.max(axis=0).tolist()
        if kind == glb_quantize.UNSIGNED_BYTE and type_ == "VEC4" and target == "colour":
            accessor["normalized"] = True
        accessors.append(accessor)
        return len(accessors) - 1

    # The skeleton: every node of the base body's but its meshes and its eyes' bones.
    skin = next(s for s in base["skins"] if s.get("name") != "Eyes")
    parents = {child: i for i, node in enumerate(base["nodes"]) for child in node.get("children", [])}
    kept = []
    for joint in skin["joints"]:
        while joint is not None and joint not in kept:
            kept.append(joint)
            joint = parents.get(joint)
    kept.sort()
    number = {old: new for new, old in enumerate(kept)}
    nodes = []
    for old in kept:
        node = {k: v for k, v in base["nodes"][old].items() if k not in ("mesh", "skin", "children")}
        children = [number[c] for c in base["nodes"][old].get("children", []) if c in number]
        if children:
            node["children"] = children
        nodes.append(node)
    roots = [number[old] for old in kept if parents.get(old) not in number]
    armature = roots[0]
    binds = np.array(glb_quantize.accessor_values(base, base_binary, skin["inverseBindMatrices"]), np.float32)
    meshes, float_ = [], glb_quantize.FLOAT
    for name in ("Dryad_face", "Dryad_wood", "Dryad_leaves", "Dryad_branches"):
        shapes = shapes_of(name, ground)
        primitives = []
        for (mesh, surface), s in sorted(growth.meshes.items()):
            if mesh != name:
                continue
            points = np.concatenate(s["p"])
            triangles, shares = np.concatenate(s["tri"]), np.concatenate(s["sh"])
            corners = ground.body.corners[triangles]
            weights = np.einsum("ij,ijk->ik", shares, ground.weights[corners])
            best = np.argsort(-weights, axis=1, kind="stable")[:, :4]
            top = np.take_along_axis(weights, best, axis=1)
            top /= top.sum(axis=1, keepdims=True)
            best[top == 0] = 0
            attributes = {
                "POSITION": store(points.astype(np.float32), float_, "VEC3", glb_quantize.ARRAY_BUFFER, True),
                "NORMAL": store(unit(np.concatenate(s["n"])).astype(np.float32), float_, "VEC3", glb_quantize.ARRAY_BUFFER),
                "TANGENT": store(np.concatenate(s["t"]).astype(np.float32), float_, "VEC4", glb_quantize.ARRAY_BUFFER),
                "TEXCOORD_0": store(np.concatenate(s["uv"]).astype(np.float32), float_, "VEC2", glb_quantize.ARRAY_BUFFER),
                "COLOR_0": store(np.round(np.clip(np.concatenate(s["c"]), 0, 1) * 255).astype(np.uint8), glb_quantize.UNSIGNED_BYTE, "VEC4", glb_quantize.ARRAY_BUFFER),
                "JOINTS_0": store(best.astype(np.uint8), glb_quantize.UNSIGNED_BYTE, "VEC4", glb_quantize.ARRAY_BUFFER),
                "WEIGHTS_0": store(top.astype(np.float32), float_, "VEC4", glb_quantize.ARRAY_BUFFER)}
            accessors[attributes["COLOR_0"]]["normalized"] = True
            targets = []
            for shape in shapes:
                if shape == SLENDER:
                    moves = np.concatenate(s["slender"]) - points
                elif shape == SMALL:
                    moves = np.concatenate(s["small"]) - points
                else:
                    moves = np.einsum("ij,ijk->ik", shares, ground.shapes[shape][corners])
                targets.append({"POSITION": store(moves.astype(np.float32), float_, "VEC3", None, True)})
            primitives.append({"attributes": attributes, "targets": targets, "material": 0 if (name != "Dryad_leaves" and surface == 0) else 1,
                               "indices": store(np.concatenate(s["f"]).astype(np.uint32).reshape(-1, 1), glb_quantize.UNSIGNED_INT, "SCALAR", 34963)})
        meshes.append({"name": name, "primitives": primitives, "extras": {"targetNames": shapes}, "weights": [0.0] * len(shapes)})
        nodes.append({"name": name, "mesh": len(meshes) - 1, "skin": 0})
        nodes[armature].setdefault("children", []).append(len(nodes) - 1)
    gltf = {"asset": {"version": "2.0", "generator": PROG}, "scene": 0, "scenes": [{"name": "Scene", "nodes": roots}], "nodes": nodes, "meshes": meshes,
            "materials": [{"name": "wood"}, {"name": "leaves", "doubleSided": True}],
            "skins": [{"name": skin.get("name", "Armature"), "joints": [number[j] for j in skin["joints"]], "inverseBindMatrices": store(binds, float_, "MAT4")}],
            "accessors": accessors, "bufferViews": views}
    gltf["buffers"] = [{"byteLength": len(data)}]
    glb_quantize.write_glb(path, gltf, bytes(data))
    glb_quantize.quantize(path)
    return {m["name"]: sum(accessors[p["indices"]]["count"] // 3 for p in m["primitives"]) for m in meshes}


def normal_map(relief):
    dx = (np.roll(relief, -1, 1) - np.roll(relief, 1, 1)) / 2
    dy = (np.roll(relief, -1, 0) - np.roll(relief, 0, 0) + relief - np.roll(relief, 1, 0)) / 2
    return unit(np.stack([-dx, dy, np.ones_like(dx)], axis=2)) * 0.5 + 0.5


def write_leaves(out, _):
    """A leaf of every kind beside each other, stems down."""
    size = 256
    v, u = np.mgrid[0:size, 0:size]
    # The leaf's cloth is 0.72 as wide as long.
    v, u = 1 - (v + 0.5) / size, ((u + 0.5) / size * 2 - 1) * 0.72
    pictures, reliefs = [], []
    for number, kind in enumerate(LEAF_KINDS):
        t = np.clip(v, 0, 1)
        veins, slant = 7, 0.45
        if kind == "oak":
            half = 0.62 * np.sin(np.pi * t ** 1.25) ** 0.65 * (0.70 + 0.30 * np.cos(2 * np.pi * (4.0 * v - 0.15)))
            veins, slant = 4, 0.3
        elif kind == "beech":
            half = 0.56 * np.sin(np.pi * t ** 0.85) ** 0.85 * (1 - 0.03 * np.cos(2 * np.pi * v * 9))
            veins = 9
        elif kind == "birch":
            half = 0.62 * np.clip(np.minimum((v - 0.13) / 0.22, 1.0), 0, 1) ** 0.6 * np.clip((1 - v) / 0.72, 0, 1) ** 0.85 * (1 - 0.12 * ((v * 13) % 1))
        else:
            half = 0.155 * np.sin(np.pi * t ** 0.8) ** 0.8 * (1 - 0.06 * ((v * 24) % 1))
            veins, slant = 14, 0.7
        half = np.maximum(half, 0.022 * (v < 0.2))
        place = (v - slant * np.abs(u)) * veins + (0.65 if kind == "oak" else 0.0)
        f = place - np.floor(place)
        vein = np.exp(-(np.minimum(f, 1 - f) / veins * size / 1.9) ** 2)
        rib = np.exp(-(np.abs(u) * size / 2 / (1.5 + 2.0 * (1 - v))) ** 2)
        mark = np.clip(np.maximum(rib, 0.6 * vein), 0, 1)
        grain = np.random.default_rng(number).normal(0, 1, (size // 8, size // 8)).repeat(8, 0).repeat(8, 1)
        grain = skin_surface.Pixels._gauss(grain, 5.0)
        tone = 0.78 + 0.09 * np.sin(f * np.pi) + 0.2 * grain - 0.16 * ramp(np.abs(u) / np.maximum(half, 1e-3), 0.72, 1.0)
        rgb = tone[..., None] + mark[..., None] * np.array([0.22, 0.20, 0.06])
        soft = np.clip((half - np.abs(u)) * size / 3 + 0.5, 0, 1)
        # Alpha 0.5 at the edge; what lies outside has the leaf's own tone, so that far off it gets no pale rim.
        pictures.append(np.concatenate([np.clip(rgb, 0, 1), soft[..., None]], axis=2))
        reliefs.append((0.9 * np.sin(f * np.pi) - mark) * (np.abs(u) < half))
    body_build.write_png(os.path.join(out, "leaves_albedo.png"), np.concatenate(pictures, axis=1))
    relief = skin_surface.Pixels._gauss(np.concatenate(reliefs, axis=1), 1.0)
    build_skin.save_pixels(normal_map(relief * 2.0), os.path.join(out, "leaves_normal.webp"))


def write_bark(out, name):
    """A bark that repeats, up along the stem in the picture. It is grey: the tree gives it its colour."""
    size = 512
    rng = np.random.default_rng(4 if name == "bark_furrowed" else 6)
    y, x = np.mgrid[0:size, 0:size] / size * 2 * np.pi
    waves = np.zeros((size, size))
    for _ in range(150):
        across, along = int(rng.integers(2, 34)), int(rng.integers(-3, 4))
        waves += np.sin(across * x + along * y + 1.3 * np.sin(int(rng.integers(1, 4)) * y + rng.random() * 6.28) + rng.random() * 6.28) / across ** 0.65
    waves = (waves - waves.mean()) / waves.std()
    if name == "bark_furrowed":
        ridges = 1 - np.abs(np.tanh(waves * 0.9))
        tone, relief = 1.0 - 0.42 * ridges ** 3 + 0.05 * waves, -ridges ** 2 * 6.0
    else:
        # Smooth, with short dark lines across the stem.
        lines = np.zeros((size, size))
        for _ in range(70):
            cx, cy, wide, tall = rng.random() * 6.28, rng.random() * 6.28, rng.uniform(0.12, 0.6), rng.uniform(0.018, 0.045)
            dx, dy = np.angle(np.exp(1j * (x - cx))), np.angle(np.exp(1j * (y - cy + 0.05 * np.sin(3 * x))))
            lines = np.maximum(lines, np.clip(1.4 - (dx / wide) ** 2 - (dy / tall) ** 2, 0, 1))
        tone, relief = 0.93 + 0.035 * waves - 0.62 * lines, -2.5 * lines + 0.25 * waves
    build_skin.save_pixels(np.clip(tone, 0, 1)[..., None].repeat(3, 2), os.path.join(out, f"{name}_albedo.webp"))
    build_skin.save_pixels(normal_map(relief), os.path.join(out, f"{name}_normal.webp"))


def write_body(out, name):
    spec = BODIES[name]
    growth = Growth(Ground(spec["lumps"], spec["seed"]), spec).grow()
    print(f"{PROG}: {name}: triangles {write_glb(os.path.join(out, name + '.glb'), growth)}")


ASSETS = {
    "oldwood": (write_body, ["oldwood.glb"]),
    "withy": (write_body, ["withy.glb"]),
    "leaves": (write_leaves, ["leaves_albedo.png", "leaves_normal.webp"]),
    "bark_furrowed": (write_bark, ["bark_furrowed_albedo.webp", "bark_furrowed_normal.webp"]),
    "bark_smooth": (write_bark, ["bark_smooth_albedo.webp", "bark_smooth_normal.webp"]),
}


def main():
    parser = argparse.ArgumentParser(prog=PROG)
    asset_manifest.add_arguments(parser)
    parser.add_argument("--out", default=OUT)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    out = os.path.abspath(args.out)
    in_repo = out.startswith(body_build.REPO + os.sep)
    manifest = asset_manifest.Manifest() if in_repo else None
    owned = {name: [asset_manifest.res_path(os.path.join(out, f)) if in_repo else f for f in files] for name, (_, files) in ASSETS.items()}
    if in_repo:
        build = manifest.select(PROG, owned, args)
    else:
        unknown = [name for name in args.only if name not in ASSETS]
        if unknown:
            sys.exit(f"{PROG}: no asset \"{unknown[0]}\" (expected one of {', '.join(ASSETS)})")
        build = args.only or list(ASSETS)
    os.makedirs(out, exist_ok=True)
    for name in build:
        ASSETS[name][0](out, name)
        if in_repo:
            manifest.record(owned[name], asset_manifest.tool_path(__file__))


if __name__ == "__main__":
    main()
