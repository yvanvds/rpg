extends GutTest
## Tests for tools/blender/build_dryad.py (#385), on a small tube of its own, never on the base body or the dryads that
## the game has (#269). They need Blender, but not MPFB, and are skipped without.

const RUN_SH := "res://tools/blender/run.sh"
const SCRATCH := "user://test_build_dryad/"

## Vines over a tube of 60 cm along y, and the pictures of the leaves. Prints how far the stems' points are from the
## tube's skin, the share of their triangles that look outwards, whether the vines end up along the field, how far
## apart scatter() keeps its places, which way a leaf's front is, and of each leaf how much there is of it at its stem,
## in its middle and at its tip.
const SAMPLE := """
import json, sys
import numpy as np
sys.path.insert(0, %s)
import build_dryad as tool
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROUND, HIGH, RADIUS, TALL = 24, 30, 0.1, 0.6
angle = np.arange(ROUND) / ROUND * 2 * np.pi

class Body:
    points = np.array([(RADIUS * np.sin(a), 0.2 + TALL * j / HIGH, RADIUS * np.cos(a)) for j in range(HIGH + 1) for a in angle])
    corners = np.array([t for j in range(HIGH) for i in range(ROUND) for a, b in [(j * ROUND + i, j * ROUND + (i + 1) %% ROUND)]
                        for t in ((a, b, b + ROUND), (a, b + ROUND, a + ROUND))])

class Tube(tool.Ground):
    def __init__(self):
        self.body, self.points = Body, Body.points
        self.normals = tool.unit(self.points * [1, 0, 1])
        self.zone = np.full(len(self.points), tool.TORSO)
        self.field = np.tile([0.0, -1.0, 0.0], (len(self.points), 1))
        self.thick, self.open = np.ones(len(self.points)), np.zeros(len(self.points))
        self.tree = BVHTree.FromPolygons([Vector(p) for p in self.points], [tuple(int(i) for i in c) for c in Body.corners])
    def of_zones(self, table, steps=12):
        return np.array([float(table.get(z, 0.0)) for z in self.zone])

ground = Tube()
spec = dict(tool.BODIES["withy"], vines=[{"r": 0.012, "twist": 0, "apart": 1.9, "depth": -0.35}])
growth = tool.Growth(ground, spec)
growth.vines()
stems = growth.meshes[("Dryad_wood", 0)]
points, normals, faces = (np.concatenate(stems[k]) for k in ("p", "n", "f"))
far = np.hypot(points[:, 0], points[:, 2]) - RADIUS
a, b, c = (points[faces[:, i]] for i in range(3))
out = (np.cross(b - a, c - a) * normals[faces].mean(axis=1)).sum(axis=1)
ways = [centres[-1] - centres[0] for _, centres, *_ in growth.lines]
spread = np.array([p[0] for p in ground.scatter(np.random.default_rng(1), np.ones(len(ground.points)), 0.05)])
gaps = np.linalg.norm(spread[:, None] - spread[None], axis=-1) + np.eye(len(spread))

place = ground.at(np.array([0.0, 0.5, 0.1]))
growth.leaf("Dryad_leaves", place, place[0], [0, 1, 0], [0, 0, 1], 0.05, 0.5, lift=0.0, droop=0.0)
leaf = growth.meshes[("Dryad_leaves", 0)]
p, f = np.concatenate(leaf["p"]), np.concatenate(leaf["f"])
front = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])

tool.write_leaves(%s, "leaves")
import bpy
image = bpy.data.images.load(%s + "/leaves_albedo.png")
wide, tall = image.size
alpha = np.array(image.pixels[:]).reshape(tall, wide, 4)[..., 3]
cells = [alpha[:, i * wide // 4:(i + 1) * wide // 4] for i in range(4)]
print("SAMPLE " + json.dumps({
    "vines": len(growth.lines), "far": [float(far.min()), float(far.max())], "outwards": float((out > 0).mean()),
    "down": float(np.mean([w[1] < 0 for w in ways])),
    "gap": float(gaps.min()), "places": len(spread),
    "front": float(front[:, 2].min()),
    "leaves": [[float(cell[rows].mean()) for rows in (slice(0, 12), slice(tall // 3, tall * 2 // 3), slice(tall - 4, tall))] for cell in cells],
}))
"""


func after_all() -> void:
	OS.execute("rm", ["-rf", ProjectSettings.globalize_path(SCRATCH)])


func test_vines_lie_on_the_skin_and_leaves_look_up() -> void:
	if OS.execute("sh", ["-c", "command -v blender"]) != 0:
		pending("no Blender")
		return
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	var out := JSON.stringify(ProjectSettings.globalize_path(SCRATCH).trim_suffix("/"))
	var script := SCRATCH.path_join("sample.py")
	var file := FileAccess.open(script, FileAccess.WRITE)
	file.store_string(SAMPLE % [JSON.stringify(ProjectSettings.globalize_path("res://tools/blender")), out, out])
	file.close()
	var output := []
	OS.execute(ProjectSettings.globalize_path(RUN_SH), [ProjectSettings.globalize_path(script)], output, true)
	var line := ""
	for each: String in output[0].split("\n"):
		if each.begins_with("SAMPLE "):
			line = each.trim_prefix("SAMPLE ")
	assert_ne(line, "", output[0].right(1500))
	if line == "":
		return
	var found: Dictionary = JSON.parse_string(line)
	assert_gt(found.vines, 8.0, "the tube is covered")
	assert_gt(found.far[0], -0.05, "no stem goes deep into the body")
	assert_lt(found.far[1], 0.03, "and none leaves it")
	assert_gt(found.outwards, 0.98, "the stems' fronts are outside")
	assert_eq(found.down, 1.0, "they run along the field")
	assert_gt(found.places, 20.0)
	assert_gte(found.gap, 0.0499, "scattered places keep their distance")
	assert_gt(found.front, 0.0, "a leaf's front is its upper side")
	assert_eq(found.leaves.size(), 4)
	for leaf: Array in found.leaves:
		assert_between(leaf[0], 0.005, 0.2, "a stem at the bottom")
		assert_gt(leaf[1], leaf[0], "wider in the middle")
		assert_lt(leaf[2], 0.2, "and a tip")
